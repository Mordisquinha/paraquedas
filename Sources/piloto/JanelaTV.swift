import AppKit
import SwiftUI
import Nucleo

/// Da busca na rede até o controle na mão. Cada etapa segue sozinha quando a pessoa faz a parte dela na TV.
@MainActor final class EstadoTV: ObservableObject {
    enum Etapa: Equatable { case procurando, depuracao, aceite, codigo, liberar, som, pronta }
    @Published var etapa = Etapa.procurando
    @Published var tvs: [Aparelho] = []
    @Published var caixas: [Aparelho] = []
    @Published var alvo: Aparelho?
    @Published var conexao: Televisao.Conexao?
    @Published var negado = false
    @Published var demora = false
    @Published var erro: String?
    @Published var nivel = 0.0
    @Published var mudo = false
    @Published var temVolume = false
    /// O código que apareceu na TV, enquanto é digitado aqui.
    @Published var codigo = ""
    @Published var codigoErrado = false
    private var esperaCodigo: CheckedContinuation<String, Error>?
    var marca: FamiliaTV { (alvo ?? conexao?.tv)?.marca ?? .fireTV }
    /// Google TV mostra 6 letras e números; as outras, só números.
    var tamanhoDoCodigo: Int { marca == .google ? 6 : 4 }
    func enviarCodigo() { let c = codigo.trimmingCharacters(in: .whitespaces); guard c.count >= tamanhoDoCodigo, let k = esperaCodigo else { return }; esperaCodigo = nil; codigo = ""; k.resume(returning: c) }
    private func pedirCodigo() async throws -> String {
        esperaCodigo?.resume(throwing: CancellationError()); esperaCodigo = nil
        return try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { k in if Task.isCancelled { k.resume(throwing: CancellationError()) } else { esperaCodigo = k } } } onCancel: { Task { @MainActor [weak self] in self?.esperaCodigo?.resume(throwing: CancellationError()); self?.esperaCodigo = nil } }
    }
    /// A tecla que acabou de ser apertada.
    @Published var acesa: String?
    private let tv: Televisao, radar = Varredura(), som = Radar(.cast); private var trabalho: Task<Void, Never>?, vigia: Task<Void, Never>?, apaga: Task<Void, Never>?, fila = 0
    init(_ t: Televisao) { tv = t }

    /// `ja`: a TV que a pessoa acabou de aceitar no aviso; pula a busca.
    func comecar(_ ja: Aparelho? = nil) {
        conexao = tv.conexao; radar.aoMudar = { [weak self] in self?.achou() }; som.aoMudar = { [weak self] in self?.ouviuCaixas() }
        if let ja, conexao?.tv.id != ja.id { som.ligar(); tvs = [ja]; escolher(ja); return }
        if conexao != nil { etapa = .pronta; tv.aquecer(); espiar(); lerVolume() } else { procurar() }
    }
    func procurar() {
        trabalho?.cancel(); erro = nil; alvo = nil; demora = false; etapa = .procurando; radar.ligar(); som.ligar(); vigia?.cancel()
        vigia = Task { try? await Task.sleep(for: .seconds(7)); if !Task.isCancelled, tvs.isEmpty { demora = true } }
    }
    func parar() { trabalho?.cancel(); espia?.cancel(); vigia?.cancel(); radar.parar(); som.parar() }
    private func achou() { tvs = radar.achados; negado = radar.negado; if etapa == .procurando, alvo == nil, tvs.count == 1 { vigia?.cancel(); vigia = Task { try? await Task.sleep(for: .seconds(1.6)); if !Task.isCancelled, tvs.count == 1, alvo == nil { escolher(tvs[0]) } } } } // dá tempo de uma segunda aparecer
    private func ouviuCaixas() { caixas = som.achados }
    func escolher(_ a: Aparelho) {
        alvo = a; erro = nil; trabalho?.cancel()
        trabalho = Task {
            do { try await tv.parear(a, codigo: { [weak self] in guard let self else { throw CancellationError() }; return try await pedirCodigo() }) { [weak self] p in
                guard let self else { return }; let antes = etapa
                switch p { case .aceite: etapa = .aceite; case .depuracao: etapa = .depuracao; case .liberar: etapa = .liberar; case .codigo(let errado): codigoErrado = errado; etapa = .codigo; if antes != .codigo { NSApp?.activate(ignoringOtherApps: true) } }
            } } catch { if !Task.isCancelled { erro = error.localizedDescription; alvo = nil; etapa = .procurando }; return }
            guard !Task.isCancelled else { return }; conexao = tv.conexao; NSApp?.activate(ignoringOtherApps: true)
            guard marca == .fireTV else { etapa = .pronta; espiar(); lerVolume(); return } // nas outras, o volume é dela mesma
            if conexao?.som == nil { if caixas.isEmpty { try? await Task.sleep(for: .seconds(1.5)) }; etapa = caixas.isEmpty ? .pronta : .som } else { etapa = .pronta; espiar(); lerVolume() }
        }
    }
    func deQuem(_ a: Aparelho?) { tv.som(de: a); conexao = tv.conexao; etapa = .pronta; espiar(); lerVolume() }
    func trocarSom() { som.ligar(); etapa = .som }
    func esquecer() { espia?.cancel(); tela = nil; escondida = nil; semTela = nil; espiando = false; tv.esquecer(); conexao = nil; temVolume = false; radar.parar(); tvs = []; procurar() }
    private func lerVolume() { guard conexao?.som != nil || marca != .fireTV else { temVolume = false; return }; Task { if let v = try? await tv.volume() { nivel = Double(v.nivel); mudo = v.mudo; temVolume = true } } }

    /// A tela da TV de verdade, atualizada ao abrir, depois de cada tecla e quando a pessoa clica nela.
    @Published var tela: NSImage?
    /// O app que esconde o vídeo de quem captura, ou por que a imagem não veio.
    @Published var escondida: String?
    @Published var semTela: String?
    @Published var espiando = false
    private var espia: Task<Void, Never>?
    func espiar(_ daqui: Double = 0) {
        guard marca == .fireTV, conexao != nil else { return }; espia?.cancel()
        espia = Task {
            try? await Task.sleep(for: .seconds(daqui)); guard !Task.isCancelled else { return }; espiando = true
            do {
                let f = try await tv.foto(); guard !Task.isCancelled else { return }; espiando = false; semTela = nil
                tela = f.preta ? nil : NSImage(data: f.jpeg); escondida = f.preta ? f.app ?? "O app aberto" : nil
            } catch { guard !Task.isCancelled else { return }; espiando = false; tela = nil; escondida = nil; semTela = error.localizedDescription }
        }
    }
    /// O controle na tela. Segurar a seta não pode deixar uma fila de teclas correndo depois de soltar.
    func apertar(_ t: String) {
        guard fila < 2 else { return }; fila += 1; acesa = t; apaga?.cancel(); apaga = Task { try? await Task.sleep(for: .milliseconds(160)); if !Task.isCancelled { acesa = nil } }
        Task { defer { fila -= 1 }; do { try await tv.apertar(t); erro = nil; espiar(0.7) } catch { erro = error.localizedDescription } }
    }
    func mandar(_ s: String) { Task { do { _ = try await tv.fazer(s) { _ in false }; erro = nil; espiar(2) } catch { erro = error.localizedDescription } } }
    func volume(_ n: Double) { let v = max(0, min(100, n.rounded())); nivel = v; Task { do { let r = try await tv.volume(["level": v / 100]); nivel = Double(r.nivel); mudo = r.mudo; erro = nil } catch { erro = error.localizedDescription } } }
    func calar() { Task { if let r = try? await tv.volume(["muted": !mudo]) { mudo = r.mudo } } }
}

/// Uma televisão desenhada, com a tela contando o que está acontecendo ou o que a pessoa vai ver na dela.
private struct Televisor: View {
    let etapa: EstadoTV.Etapa; var marca = FamiliaTV.fireTV
    @Environment(\.accessibilityReduceMotion) private var calmo
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tinta.fundo)
                Image(nsImage: Marca.fundo).resizable().scaledToFill().frame(width: 320, height: 180).opacity(etapa == .pronta ? 0.95 : 0.5).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                cena.frame(width: 320, height: 180).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }.frame(width: 332, height: 192).shadow(color: Tinta.lilas.opacity(etapa == .pronta ? 0.45 : 0.22), radius: 34, y: 6)
            HStack { Capsule().frame(width: 34, height: 4).rotationEffect(.degrees(-28)); Spacer(); Capsule().frame(width: 34, height: 4).rotationEffect(.degrees(28)) }.foregroundStyle(.white.opacity(0.22)).frame(width: 220).padding(.top, 5)
        }.accessibilityHidden(true)
    }
    @ViewBuilder private var cena: some View {
        switch etapa {
        case .procurando:
            TimelineView(.animation(minimumInterval: 1 / 30, paused: calmo)) { t in
                let s = calmo ? 0.4 : t.date.timeIntervalSinceReferenceDate / 2.6
                ZStack { ForEach(0..<3, id: \.self) { i in let k = (s + Double(i) / 3).truncatingRemainder(dividingBy: 1); Circle().strokeBorder(Tinta.lilas.opacity((1 - k) * 0.7), lineWidth: 1.5).frame(width: 40 + k * 230, height: 40 + k * 230) }; paraquedas(46) }
            }
        case .depuracao:
            VStack(alignment: .leading, spacing: 6) {
                Text("OPÇÕES DO DESENVOLVEDOR").font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6)).padding(.bottom, 2)
                HStack { Text("Depuração ADB").font(.system(size: 14, weight: .semibold)); Spacer(); Text("ATIVADA").font(.system(size: 11, weight: .bold)) }.foregroundStyle(.black).padding(.horizontal, 12).frame(height: 36).background(.white, in: RoundedRectangle(cornerRadius: 5))
                HStack { Text("Instalar apps desconhecidos").font(.system(size: 13)); Spacer() }.foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 12).frame(height: 32)
            }.padding(.horizontal, 26)
        case .codigo:
            VStack(spacing: 10) { Text("Código do Paraquedas").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7)); Text(marca == .google ? "3 F 9 A 1 C" : "4 8 2 1").font(.system(size: 32, weight: .bold, design: .monospaced)).foregroundStyle(Tinta.nevoa) }
        case .liberar:
            VStack(alignment: .leading, spacing: 6) {
                Text("CONTROLE POR APPS MÓVEIS").font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6)).padding(.bottom, 2)
                HStack { Text("Ativado").font(.system(size: 14, weight: .semibold)); Spacer(); Image(systemName: "checkmark") }.foregroundStyle(.black).padding(.horizontal, 12).frame(height: 36).background(.white, in: RoundedRectangle(cornerRadius: 5))
                HStack { Text("Limitado").font(.system(size: 13)); Spacer() }.foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 12).frame(height: 32)
            }.padding(.horizontal, 26)
        case .aceite where marca != .fireTV:
            VStack(alignment: .leading, spacing: 11) {
                Text("Permitir que o Paraquedas controle esta TV?").font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) { Spacer(); Text(marca == .lg ? "RECUSAR" : "NEGAR").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)); Text(marca == .lg ? "ACEITAR" : "PERMITIR").font(.system(size: 11, weight: .bold)).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 24).background(Tinta.lilas, in: RoundedRectangle(cornerRadius: 4)) }
            }.padding(15).frame(width: 256).background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 8)).shadow(color: .black.opacity(0.6), radius: 16)
        case .aceite:
            VStack(alignment: .leading, spacing: 9) {
                Text("Permitir depuração USB?").font(.system(size: 14, weight: .semibold))
                HStack(spacing: 7) { Image(systemName: "checkmark.square.fill").foregroundStyle(Tinta.lilas); Text("Sempre permitir deste computador").font(.system(size: 11.5)) }
                HStack(spacing: 8) { Spacer(); Text("CANCELAR").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)); Text("OK").font(.system(size: 11, weight: .bold)).foregroundStyle(.black).padding(.horizontal, 16).frame(height: 24).background(Tinta.lilas, in: RoundedRectangle(cornerRadius: 4)) }.padding(.top, 4)
            }.padding(15).frame(width: 256).background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 8)).shadow(color: .black.opacity(0.6), radius: 16)
        case .som: Image(systemName: "speaker.wave.3.fill").font(.system(size: 54)).foregroundStyle(Tinta.nevoa).symbolEffect(.variableColor.iterative, isActive: !calmo)
        case .pronta: paraquedas(92) }
    }
    private func paraquedas(_ n: CGFloat) -> some View {
        Canvas { c, t in
            let d = Marca.traco(CGRect(origin: .zero, size: t), gomos: 5, fresta: n * 0.02, espessura: n * 0.022); c.translateBy(x: 0, y: t.height); c.scaleBy(x: 1, y: -1)
            c.stroke(Path(d.linhas), with: .color(Tinta.nevoa.opacity(0.75)), lineWidth: d.espessura); for (i, g) in d.gomos.enumerated() { c.fill(Path(g), with: .color(i % 2 == 0 ? Tinta.lilas : Tinta.nevoa)) }; c.fill(Path(d.carga), with: .color(.white))
        }.frame(width: n, height: n)
    }
}

struct VistaTV: View {
    @ObservedObject var e: EstadoTV
    var fechar: () -> Void = {}
    @FocusState private var digitando: Bool
    var body: some View {
        VStack(spacing: 18) {
            if e.etapa == .pronta { pronta } else {
                Televisor(etapa: e.etapa, marca: e.marca).padding(.top, 8)
                VStack(spacing: 6) {
                    Text(titulo).font(.system(size: 26, weight: .semibold, design: .serif)).multilineTextAlignment(.center)
                    Text(legenda).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }.accessibilityElement(children: .combine)
                meio
                HStack { botao(e.etapa == .som ? "Não controlar o som" : "Agora não", false) { if e.etapa == .som { e.deQuem(nil) } else { fechar() } }; Spacer()
                    if e.negado { botao("Abrir Ajustes", true) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!) } } else if e.etapa == .codigo { botao("Conectar", true) { e.enviarCodigo() }.disabled(e.codigo.count < e.tamanhoDoCodigo) } else if e.etapa == .depuracao || e.etapa == .aceite || e.etapa == .liberar { ProgressView().controlSize(.small); Text("Sigo sozinho quando você terminar").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)) } else if e.demora, e.tvs.isEmpty { botao("Procurar de novo", true) { e.procurar() } } }
            }
        }
        .padding(.horizontal, 32).padding(.top, 38).padding(.bottom, 24).frame(width: 560).foregroundStyle(.white).tint(Tinta.lilas)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
    }
    private var titulo: String { switch e.etapa {
        case .procurando: e.negado ? "Libere a rede local" : e.tvs.count > 1 ? "Escolha a TV que vai obedecer" : e.demora ? "Nenhuma TV respondeu" : "Fale, e a TV obedece"
        case .depuracao: "Ligue uma opção na TV"
        case .codigo: e.codigoErrado ? "Esse código não bateu" : "Digite o código da TV"
        case .liberar: "Libere o controle na Roku"
        case .aceite: e.marca == .fireTV ? "Escolha OK na TV" : e.marca == .lg ? "Escolha Aceitar na TV" : "Escolha Permitir na TV"
        case .som: "Escolha de onde sai o som"
        case .pronta: "Fale, e a TV obedece" } }
    private var legenda: String {
        if let x = e.erro { return x }
        return switch e.etapa {
        case .procurando: e.negado ? "O macOS precisa deixar o Paraquedas falar com aparelhos da sua casa. Responda à pergunta dele, ou ligue em Ajustes do Sistema, Privacidade, Rede Local." : e.tvs.count > 1 ? "Achei mais de uma TV na sua rede." : e.tvs.first.map { "Achei \($0.nome). Conectando…" } ?? (e.demora ? "Ela precisa estar ligada e no mesmo Wi-Fi deste Mac. Se o macOS perguntou sobre a rede local, permita." : "Procurando a sua TV no Wi-Fi…")
        case .depuracao: "É o que deixa o Mac apertar os botões por você. Só precisa uma vez."
        case .codigo: e.marca == .google ? "São 6 letras e números, na tela da TV agora. Só precisa uma vez." : "Ele está aparecendo agora na tela da \(e.marca.nome). Só precisa uma vez."
        case .liberar: "Ela só deixa apps mandarem comandos com esta opção ligada."
        case .aceite: e.marca == .fireTV ? "Marque “Sempre permitir” para ela não perguntar de novo." : "A pergunta aparece na tela dela. Só precisa uma vez."
        case .som: "O volume é do televisor, não da Fire TV. Com os dois, eu controlo tudo."
        case .pronta: "" }
    }
    @ViewBuilder private var meio: some View {
        switch e.etapa {
        case .procurando where e.tvs.count > 1: lista(e.tvs, "tv") { e.escolher($0) }
        case .procurando where e.demora && e.tvs.isEmpty && !e.negado: aviso("Controlo Fire TV, Google TV, Android TV, Samsung, LG, Roku, Sony, Philips, Panasonic e Vizio. Apple TV, Hisense com VIDAA e Fire TV com Vega OS não aceitam este controle.")
        case .depuracao:
            VStack(alignment: .leading, spacing: 0) {
                passo(1, "Abra Configurações, Minha Fire TV, Sobre."); risco
                passo(2, "Clique 7 vezes no nome do aparelho, até ela dizer que você é desenvolvedor."); risco
                passo(3, "Volte, abra Opções do desenvolvedor e ligue Depuração ADB.")
            }.background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            aviso("Deixe ligada só na rede da sua casa. Quem você autorizar na TV ganha controle amplo dela.")
        case .codigo:
            TextField("", text: $e.codigo, prompt: Text("código").foregroundStyle(.white.opacity(0.35))).textFieldStyle(.plain).font(.system(size: 24, weight: .semibold, design: .monospaced)).multilineTextAlignment(.center).frame(width: 260, height: 50).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(e.codigoErrado ? Tinta.coral : Tinta.lilas.opacity(0.5))).focused($digitando).onAppear { digitando = true }.onSubmit { e.enviarCodigo() }.accessibilityLabel("Código que aparece na TV")
        case .liberar:
            VStack(alignment: .leading, spacing: 0) {
                passo(1, "Abra Configurações, Sistema, Configurações avançadas do sistema."); risco
                passo(2, "Entre em Controle por apps móveis e escolha Ativado.")
            }.background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        case .som: lista(e.caixas, "hifispeaker") { e.deQuem($0) }
        default: EmptyView() }
    }

    // MARK: o controle
    private var pronta: some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 20) {
                aparelho
                VStack(alignment: .leading, spacing: 5) {
                    Text("Fale, e a TV obedece").font(.system(size: 26, weight: .semibold, design: .serif)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) { Circle().fill(e.erro == nil ? Tinta.lilas : Tinta.coral).frame(width: 7, height: 7); Text(e.erro ?? "\(nomeTV) conectada").font(.system(size: 13)).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true) }
                }.accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) {
                    direcional
                    HStack(spacing: 10) { tecla("voltar", "arrow.uturn.backward", "Voltar"); tecla("home", "house.fill", "Início"); tecla("menu", "line.3.horizontal", "Menu") }
                    HStack(spacing: 10) { tecla("retroceder", "backward.fill", "Retroceder"); tecla("playpause", "playpause.fill", "Tocar ou pausar"); tecla("avancar", "forward.fill", "Avançar") }
                }.padding(18).frame(width: 224).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 26, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.12)))
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        rotulo("Diga assim")
                        ForEach(["“Abre a Netflix na TV”", e.marca == .roku ? "“Aumenta o volume da TV”" : "“Volume da TV em 10”", [.fireTV, .google, .roku].contains(e.marca) ? "“Procura Matrix na TV”" : "“Desliga a TV”", "“Pausa a TV”"], id: \.self) { Text($0).font(.system(size: 14, design: .serif)).italic().foregroundStyle(Tinta.nevoa) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { rotulo("Volume"); Spacer(); Button(e.conexao?.som?.nome ?? (e.marca == .fireTV ? "Escolher aparelho" : "Da própria TV")) { e.trocarSom() }.disabled(e.marca != .fireTV).buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Tinta.lilas).lineLimit(1).accessibilityLabel("De quem é o volume: \(e.conexao?.som?.nome ?? "nenhum"). Trocar") }
                        if e.marca != .fireTV, !e.temVolume { // ela não conta o número: só dá para subir, descer e calar
                            HStack(spacing: 10) { tecla("menos", "speaker.minus.fill", "Abaixar"); tecla("mais", "speaker.plus.fill", "Aumentar"); tecla("mudo", "speaker.slash.fill", "Mudo") }
                        } else { HStack(spacing: 9) {
                            Button { e.calar() } label: { Image(systemName: e.mudo ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 22) }.buttonStyle(.plain).accessibilityLabel(e.mudo ? "Tirar do mudo" : "Pôr no mudo")
                            Slider(value: $e.nivel, in: 0...100) { mexendo in if !mexendo { e.volume(e.nivel) } }.accessibilityLabel("Volume da TV")
                            Text("\(Int(e.nivel))").font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(width: 26, alignment: .trailing)
                        }.disabled(!e.temVolume).opacity(e.temVolume ? 1 : 0.4) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        rotulo("Abrir"); HStack(spacing: 7) { ForEach(["Netflix", "YouTube", "Prime Video"], id: \.self) { a in Button { e.mandar("abrir \(a)") } label: { Text(a).font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).frame(height: 28).background(.white.opacity(0.12), in: Capsule()) }.buttonStyle(.plain).accessibilityLabel("Abrir \(a) na TV") } }
                    }
                    Text("Com esta janela na frente, as setas, Return, Esc e a barra de espaço do teclado também controlam a TV.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
                }.padding(.top, 4).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { botao("Trocar de TV", false) { e.esquecer() }; Spacer(); botao("Fechar", true, fechar) }
        }
    }
    /// A TV desenhada vira a TV de verdade quando a imagem chega. Sem imagem, diz por quê.
    @ViewBuilder private var aparelho: some View {
        if e.tela != nil || e.escondida != nil || e.semTela != nil {
            Button { e.espiar() } label: {
                ZStack {
                    if let t = e.tela { Image(nsImage: t).resizable().scaledToFit() } else {
                        Color.black; VStack(spacing: 5) {
                            Image(systemName: e.escondida != nil ? "eye.slash" : "tv.slash").font(.system(size: 20, weight: .medium)).foregroundStyle(Tinta.lilas)
                            Text(e.escondida.map { "\($0) esconde o vídeo" } ?? "Sem imagem").font(.system(size: 13, weight: .semibold))
                            Text(e.semTela ?? "Os menus aparecem aqui").font(.system(size: 11)).foregroundStyle(.white.opacity(0.66)).multilineTextAlignment(.center).lineLimit(3)
                        }.padding(.horizontal, 16)
                    }
                }.frame(width: 240, height: 135).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.22)))
                    .overlay(alignment: .bottomTrailing) { Group { if e.espiando { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold)) } }.frame(width: 24, height: 24).background(.black.opacity(0.6), in: Circle()).padding(6) }
                    .shadow(color: Tinta.lilas.opacity(0.4), radius: 22, y: 4)
            }.buttonStyle(.plain).help("Atualizar a imagem da TV").accessibilityLabel(e.escondida.map { "\($0) esconde o vídeo. Atualizar" } ?? e.semTela.map { "Sem imagem da TV: \($0). Atualizar" } ?? "Tela da TV agora. Atualizar")
        } else { Televisor(etapa: .pronta).scaleEffect(0.52).frame(width: 178, height: 112).overlay(alignment: .bottom) { if e.espiando { ProgressView().controlSize(.small).padding(.bottom, 14) } } }
    }
    private var nomeTV: String { let n = e.conexao?.tv.nome ?? "TV"; return ["tv", "fire tv"].contains(n.lowercased()) ? e.marca.nome : n }
    private var direcional: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)).overlay(Circle().strokeBorder(.white.opacity(0.16)))
            seta("cima", "chevron.up", 0, -64); seta("baixo", "chevron.down", 0, 64); seta("esquerda", "chevron.left", -64, 0); seta("direita", "chevron.right", 64, 0)
            Button { e.apertar("ok") } label: { Text("OK").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(width: 70, height: 70).background(e.acesa == "ok" ? Tinta.nevoa : Tinta.lilas, in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).scaleEffect(e.acesa == "ok" ? 0.94 : 1).accessibilityLabel("OK")
        }.frame(width: 178, height: 178).animation(.easeOut(duration: 0.12), value: e.acesa)
    }
    private func seta(_ t: String, _ i: String, _ x: CGFloat, _ y: CGFloat) -> some View {
        Button { e.apertar(t) } label: { Image(systemName: i).font(.system(size: 17, weight: .bold)).foregroundStyle(e.acesa == t ? Tinta.lilas : .white).frame(width: 50, height: 50).background(e.acesa == t ? Tinta.lilas.opacity(0.22) : .clear, in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).offset(x: x, y: y).accessibilityLabel(t.capitalized)
    }
    private func tecla(_ t: String, _ i: String, _ nome: String) -> some View {
        Button { e.apertar(t) } label: { Image(systemName: i).font(.system(size: 14, weight: .semibold)).frame(width: 54, height: 38).background(e.acesa == t ? Tinta.lilas.opacity(0.4) : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }.buttonStyle(.plain).help(nome).accessibilityLabel(nome)
    }

    // MARK: peças
    private var risco: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 48) }
    private func rotulo(_ t: String) -> some View { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tinta.lilas).accessibilityAddTraits(.isHeader) }
    private func aviso(_ t: String) -> some View { Text(t).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
    private func passo(_ n: Int, _ t: String) -> some View { HStack(spacing: 14) { Text("\(n)").font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(Tinta.lilas).frame(width: 20); Text(t).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }.padding(.horizontal, 14).padding(.vertical, 10).accessibilityElement(children: .combine) }
    private func lista(_ v: [Aparelho], _ icone: String, _ f: @escaping (Aparelho) -> Void) -> some View {
        VStack(spacing: 8) { ForEach(v.prefix(5)) { a in
            Button { f(a) } label: { HStack(spacing: 12) { Image(systemName: a.imagem ? "tv" : icone).font(.system(size: 17)).foregroundStyle(Tinta.lilas).frame(width: 26); VStack(alignment: .leading, spacing: 1) { Text(a.nome).font(.system(size: 14, weight: .medium)); if let m = [a.marca?.nome ?? "", a.modelo].filter({ !$0.isEmpty && !a.nome.contains($0) }).nilSeVazio { Text(m.joined(separator: ", ")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)) } }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.5)) }.padding(.horizontal, 14).frame(height: 50).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
        } }
    }
    private func botao(_ t: String, _ forte: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(forte ? .black : .white).padding(.horizontal, 18).frame(height: 34).background(forte ? AnyShapeStyle(Tinta.lilas) : AnyShapeStyle(.white.opacity(0.12)), in: Capsule()) }.buttonStyle(.plain)
    }
}

private extension Array { var nilSeVazio: [Element]? { isEmpty ? nil : self } }

@MainActor final class JanelaTV: NSObject, NSWindowDelegate {
    private var janela: NSWindow?, e: EstadoTV?, teclado: Any?, medida: Any?
    func abrir(_ ja: Aparelho? = nil) {
        if ja != nil { janela?.close() }
        if let w = janela, w.isVisible { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        let e = EstadoTV(.uma); self.e = e
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 560), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Controle da TV"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true
        encaixar(VistaTV(e: e, fechar: { [weak self] in self?.janela?.close() }), em: w) // a janela acompanha a altura de cada etapa
        janela = w; e.comecar(ja); w.center(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        teclado = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] x in
            guard let self, let e = self.e, x.window === self.janela, e.etapa == .pronta, x.modifierFlags.intersection([.command, .control, .option]).isEmpty, let t = [126: "cima", 125: "baixo", 123: "esquerda", 124: "direita", 36: "ok", 76: "ok", 53: "voltar", 51: "voltar", 49: "playpause"][Int(x.keyCode)] else { return x }
            if t == "ok", x.isARepeat { return nil }; e.apertar(t); return nil
        }
    }
    func windowWillClose(_ n: Notification) { if let teclado { NSEvent.removeMonitor(teclado) }; teclado = nil; e?.parar(); e = nil; janela?.contentView = nil; janela = nil }
}
