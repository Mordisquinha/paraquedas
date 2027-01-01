import AppKit
import CoreImage
import Nucleo
import OSLog
import SwiftUI

private let diario = Logger(subsystem: "local.piloto.macos", category: "uso")

/// A extensão que leva o Paraquedas ao navegador. O primeiro recurso é a câmera "Paraquedas" das ligações; os próximos entram na mesma extensão. O Chrome só deixa a pessoa instalar; daqui sai a pasta pronta e o lugar certo aberto.
enum Extensao {
    static let pasta = pastaDados.deletingLastPathComponent().appendingPathComponent("Paraquedas/Extensão do Chrome")
    static var origem: URL? { [Bundle.main.resourceURL?.appendingPathComponent("extensao"), URL(fileURLWithPath: "extensao")].compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("manifest.json").path) } }
    static var chrome: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") }
    static func versao(_ u: URL?) -> String? { u.flatMap { try? Data(contentsOf: $0.appendingPathComponent("manifest.json")) }.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["version"] as? String }
    /// Copia ou atualiza a pasta. O Chrome lê os arquivos dela, então só troca se a versão mudou.
    @discardableResult static func por(de o: URL? = origem, em d: URL = pasta) -> Bool {
        guard let o, let v = versao(o) else { return false }; if versao(d) == v { return true }; let f = FileManager.default
        do { try f.createDirectory(at: d, withIntermediateDirectories: true)
            for n in try f.contentsOfDirectory(atPath: o.path) where !n.hasPrefix(".") { let x = try Data(contentsOf: o.appendingPathComponent(n)); try x.write(to: d.appendingPathComponent(n), options: .atomic) }; return true } catch { diario.error("extensão: \(error.localizedDescription)"); return false }
    }
    @MainActor static func abrirPagina() { if let chrome { NSWorkspace.shared.open([URL(string: "chrome://extensions")!], withApplicationAt: chrome, configuration: NSWorkspace.OpenConfiguration()) } }
    @MainActor static func instalar() -> Bool {
        guard chrome != nil else { NSWorkspace.shared.open(URL(string: "https://www.google.com/chrome/")!); return false }; guard por() else { return false }
        abrirPagina()
        // A pasta abre depois, para ficar na frente, pronta para arrastar.
        Task { try? await Task.sleep(for: .seconds(1.2)); NSWorkspace.shared.activateFileViewerSelecting([pasta]) }; return true
    }
}

/// Os corvos no dia a dia. A câmera só abre quando uma ligação escolhe a câmera "Paraquedas", ou com a janela de experimentar aberta.
@MainActor final class Bando: ObservableObject {
    /// A extensão já falou com o app alguma vez.
    @Published var extensao = UserDefaults.standard.string(forKey: "extensaoVista") != nil
    /// A pasta e o Chrome já foram abertos: mostra o que fazer lá.
    @Published var instalando = false
    @Published var sumida = false
    /// A lupa está na imagem.
    @Published var lupa = false
    /// O que dá para fazer com a lupa agora, para a janela de experimentar.
    @Published var dica = ""
    @Published var imagem: CGImage?
    @Published var maos = ""
    @Published var erro: String?
    /// A lição do gesto: contagem, quanto já olhou e o que deu.
    enum Aula: Equatable { case nenhuma, conta(Int), olhando(Double), aprendi, falhou(String) }
    @Published var aula = Aula.nenhuma
    @Published var ensinado = MaosJuntas.Modelo.ensinado()
    private var contagem: Task<Void, Never>?
    func ensinar() {
        guard palco != nil, !sumida else { return }; contagem?.cancel()
        contagem = Task { for n in [3, 2, 1] { aula = .conta(n); try? await Task.sleep(for: .seconds(1)); if Task.isCancelled { return } }; aula = .olhando(0); palco?.ensinar() }
    }
    func esquecerGesto() { MaosJuntas.Modelo.esquecer(); palco?.trocar(.padrao); ensinado = false; aula = .nenhuma }
    private func aprendeu(_ q: Double, _ l: MaosJuntas.Licao?) {
        switch l { case nil: aula = .olhando(q)
        case .aprendi: aula = .aprendi; ensinado = true; diario.notice("corvos: gesto ensinado")
        case .semMao: aula = .falhou("Não vi as suas mãos direito. Chegue mais perto da luz e deixe as duas inteiras na imagem.")
        case .aberta: aula = .falhou("Assim parece uma mão comum. Trance os dedos e levante só os dois indicadores.")
        case .tremida: aula = .falhou("Mexeu demais. Segure parado até a barra encher.") }
    }
    /// A imagem dos corvos está indo para uma ligação.
    @Published private(set) var noAr = false
    var ativo: Bool { palco != nil }
    private(set) var abrindo = false
    var experimentando = false { didSet { if experimentando != oldValue { Task { await olhar() } } } }
    /// Some ou volta: quem avisa a pessoa é o painel.
    var aoMudar: (Bool) -> Void = { _ in }, aoFalhar: (String) -> Void = { _ in }, aoInstalar: () -> Void = {}
    private var palco: Palco?, ronda: Task<Void, Never>?, olhando = false, deNovo = false, falhou = Date.distantPast, pedida = false, ultimoPedido = Date.distantPast
    private let ponte = Ponte()

    func vigiar() {
        guard ronda == nil else { return }
        if UserDefaults.standard.string(forKey: "extensaoVista") != nil { Extensao.por() }
        ponte.versao = Extensao.versao(Extensao.origem) ?? ""; ponte.ligado = { Efeito.naCamera() }
        ponte.aoVer = { [weak self] v in Task { @MainActor in self?.vista(v) } }
        ponte.aoPedir = { [weak self] p in Task { @MainActor in guard let self else { return }; if !p { self.ultimoPedido = Date() }; self.pedida = p; diario.notice("corvos: ligação pedindo=\(p, privacy: .public)"); await self.olhar() } }
        ponte.abrir(); ronda = Task { while !Task.isCancelled { await olhar(); try? await Task.sleep(for: .seconds(ativo ? 1.5 : 5)) } }
    }
    func encerrar() { ronda?.cancel(); ronda = nil; ponte.fechar(); palco?.desligar(); palco = nil }
    func pedir(sumir: Bool) { palco?.pedir(sumir: sumir) }
    func pedir(lupa v: Bool) { palco?.porLupa(v) }
    /// Na primeira vez, liga os corvos: sem um efeito ligado, a câmera Paraquedas não teria o que mostrar.
    private func vista(_ v: String) {
        let d = UserDefaults.standard, nova = d.string(forKey: "extensaoVista") == nil; d.set(v, forKey: "extensaoVista"); extensao = true; instalando = false
        if nova { diario.notice("extensão do Chrome \(v, privacy: .public)"); aoInstalar() }
    }
    func instalar() { instalando = Extensao.instalar() }

    func olhar() async {
        guard !olhando else { deNovo = true; return }; olhando = true; defer { olhando = false }
        repeat { deNovo = false
            // Trocar de sala faz a página soltar e pegar a câmera: por uns segundos, quem sumiu continua sumido.
            let usada = Efeito.naCamera() && (pedida || ativo && Date().timeIntervalSince(ultimoPedido) < 6)
            guard usada || experimentando else { if ativo { fechar() }; continue }
            if palco == nil { guard Date().timeIntervalSince(falhou) > 20 else { ponte.falhou(); continue }; await abrir() }
            // Na janela de experimentar os dois funcionam; na ligação, só o que está ligado.
            let teste = experimentando && !usada; palco?.usar(corvos: teste || Efeito.corvos.ligado(), lupa: teste || Efeito.lupa.ligado())
            let n = pedida && usada && palco != nil; if n != noAr { noAr = n; diario.notice("corvos no ar=\(n, privacy: .public)") }
        } while deNovo
    }
    private func abrir() async {
        abrindo = true; defer { abrindo = false }
        guard let p = await Task.detached(priority: .userInitiated, operation: { Palco.novo() }).value else { falha("Este Mac não desenha os efeitos da câmera"); return }
        let ci = CIContext()
        let fora = OSAllocatedUnfairLock(initialState: false), ponte = ponte
        p.aoMudar = { [weak self] v in fora.withLock { $0 = v }; Task { @MainActor in guard let self, self.palco != nil else { return }; self.sumida = v; diario.notice("corvos sumida=\(v, privacy: .public)"); self.aoMudar(v) } }
        p.aoLupa = { [weak self] v in Task { @MainActor in self?.lupa = v } }
        p.aoContar = { [weak self] s in
            if s.hasPrefix("lupa: ") { let o = s.dropFirst(6), d = ["criada", "trazida", "segurada"].contains(o) ? "Afaste ou junte as mãos. Feche as duas para excluir" : o == "pega" ? "Arraste. Feche a outra mão para excluir" : ""; Task { @MainActor in self?.dica = d } }
            guard s.hasPrefix("mãos") else { if !s.contains("quadros, mediana") { diario.notice("corvos: \(s, privacy: .public)") }; return }; Task { @MainActor in self?.maos = s == "mãos: jutsu" ? "Jutsu! Segure" : s == "mãos: mao" ? "Vejo a sua mão" : "" } }
        p.aoEnsinar = { [weak self] q, l in Task { @MainActor in self?.aprendeu(q, l) } }
        p.aoVer = { [weak self] q in
            ponte.mandar(q, sumida: fora.withLock { $0 })
            guard let self, Self.mostra.withLock({ $0 }) else { return }; let i = CIImage(cvPixelBuffer: q), l = i.extent.width // como no espelho
            guard let g = ci.createCGImage(i.transformed(by: CGAffineTransform(a: -0.5, b: 0, c: 0, d: 0.5, tx: l / 2, ty: 0)), from: CGRect(x: 0, y: 0, width: l / 2, height: i.extent.height / 2)) else { return }
            Task { @MainActor in if self.experimentando { self.imagem = g } }
        }
        do { try await Task.detached { try await p.ligar() }.value; palco = p; sumida = false; lupa = false; erro = nil; diario.notice("corvos: câmera aberta") } catch { falha(error.localizedDescription) }
    }
    nonisolated static let mostra = OSAllocatedUnfairLock(initialState: false)
    private func falha(_ s: String) { falhou = Date(); ponte.falhou(); if erro != s { erro = s; if !experimentando { aoFalhar(s) } } }
    private func fechar() { palco?.desligar(); palco = nil; noAr = false; sumida = false; lupa = false; dica = ""; imagem = nil; maos = ""; contagem?.cancel(); aula = .nenhuma; diario.notice("corvos: câmera fechada") }
}

struct VistaCorvos: View {
    @ObservedObject var e: Bando
    @State var ligados: Set<Efeito>
    var trocar: (Efeito, Bool) -> Void = { _, _ in }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(e.extensao ? "Comande a câmera com as mãos" : "Falta um passo para usar na ligação").font(.system(size: 26, weight: .semibold, design: .serif)).accessibilityAddTraits(.isHeader)
                Text(e.extensao ? "Experimente aqui. Na ligação, escolha a câmera Paraquedas em Vídeo." : "Aqui embaixo é só um teste: o Meet ainda não enxerga os efeitos.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
            }
            if !e.extensao {
                PassoExtensao(instalando: e.instalando) { e.instalar() }
                    .padding(14).background(Tinta.lilas.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Tinta.orquidea.opacity(0.7)))
            }
            ZStack {
                Color.black
                if let i = e.imagem { Image(decorative: i, scale: 1).resizable().scaledToFill() } else { Text(e.erro ?? "Abrindo a câmera…").font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)) }
                if let t = licao { VStack(spacing: 10) { Text(t.texto).font(.system(size: 20, weight: .semibold)).multilineTextAlignment(.center)
                    if let q = t.quanto { ProgressView(value: q).tint(Tinta.orquidea).frame(width: 220) } }.padding(.horizontal, 22).padding(.vertical, 16).background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).frame(maxHeight: .infinity, alignment: .top).padding(.top, 14) }
                VStack { Spacer(); HStack(alignment: .bottom) {
                    if !aviso.isEmpty { Text(aviso).font(.system(size: 13)).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.65), in: Capsule()) }
                    Spacer(); Button(e.lupa ? "Excluir a lupa" : "Pôr a lupa") { e.pedir(lupa: !e.lupa) }.disabled(e.imagem == nil || e.sumida || licao != nil); Button(e.sumida ? "Voltar" : "Sumir agora") { e.pedir(sumir: !e.sumida) }.disabled(e.imagem == nil || licao != nil).keyboardShortcut(.space, modifiers: [])
                } }.padding(12)
            }.frame(width: 504, height: 283.5).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(spacing: 0) {
                chave(.corvos, "Trance os dedos, levante só os dois indicadores e segure. Repita para voltar.")
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14)
                chave(.lupa, "Encoste as pontas dos dedos das duas mãos e segure. Afaste ou junte as mãos para mudar o tamanho. Feche uma mão em cima dela para arrastar. Feche as duas para excluir.")
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14)
                HStack(spacing: 8) { textos("O seu jutsu", gesto); if e.ensinado, licao == nil { Button("Usar o padrão") { e.esquecerGesto() } }; Button(e.ensinado ? "Ensinar de novo" : "Ensinar") { e.ensinar() }.disabled(e.imagem == nil || e.sumida || licao != nil) }.padding(.horizontal, 14).padding(.vertical, 9)
                if e.extensao { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14)
                HStack { textos("Câmera pronta", "No Meet, escolha Paraquedas em Vídeo. Não apareceu? Recarregue a página."); Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Tinta.lilas).accessibilityLabel("Pronto") }.padding(.horizontal, 14).padding(.vertical, 9)
                }
            }.background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Label("Seu microfone continua ligado enquanto você está fora da imagem.", systemImage: "mic.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 28).padding(.top, 38).padding(.bottom, 24).frame(width: 560).foregroundStyle(.white)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }.tint(Tinta.lilas)
    }
    private var aviso: String { e.dica.isEmpty ? e.lupa ? "" : e.maos : e.dica }
    private func chave(_ f: Efeito, _ s: String) -> some View { Toggle(isOn: Binding(get: { ligados.contains(f) }, set: { if $0 { ligados.insert(f) } else { ligados.remove(f) }; trocar(f, $0) })) { textos(f.nome, s) }.toggleStyle(.switch).padding(.horizontal, 14).padding(.vertical, 9) }
    private var licao: (texto: String, quanto: Double?)? { switch e.aula { case .conta(let n): ("Faça o jutsu e segure\n\(n)", nil); case .olhando(let q): ("Segure…", q); default: nil } }
    private var gesto: String { switch e.aula { case .falhou(let s): s; case .aprendi: "Aprendi. Agora ele só dispara com o seu jutsu."; default: e.ensinado ? "Ajustado à sua mão. Ficam só as medidas, nenhuma imagem." : "Leva 6 segundos e ajusta à sua mão e à sua luz." } }
    private func textos(_ t: String, _ s: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.system(size: 14)); Text(s).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// O convite e, depois do clique, o que fazer no Chrome. Serve à janela dos corvos e ao setup.
struct PassoExtensao: View {
    var instalando = false, temChrome = Extensao.chrome != nil, agir: () -> Void = {}
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "puzzlepiece.extension").font(.system(size: 18)).foregroundStyle(Tinta.fundo).frame(width: 40, height: 40).background(LinearGradient(colors: [Tinta.orquidea, Tinta.lilas], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: instalando ? 4 : 2) {
                Text(instalando ? "Faça estas duas coisas no Chrome" : "Cadastre a extensão do Chrome").font(.system(size: 14, weight: .semibold))
                if instalando { Text("1. Ligue **Modo do desenvolvedor**, no canto superior direito, e deixe ligado."); Text("2. Arraste a pasta **Extensão do Chrome** para a página.") }
                else { Text(temChrome ? "Ela leva o Paraquedas ao navegador e cria a câmera dele nas ligações." : "Precisa do Chrome, que não achei neste Mac.") }
            }.font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button(instalando ? "Abrir de novo" : temChrome ? "Cadastrar" : "Baixar o Chrome") { agir() }.accessibilityLabel(instalando ? "Abrir de novo o Chrome e a pasta" : "Cadastrar a extensão do Chrome")
        }
    }
}

@MainActor final class JanelaCorvos: NSObject, NSWindowDelegate {
    private var janela: NSWindow?, bando: Bando?
    func abrir(_ b: Bando, trocar: @escaping (Efeito, Bool) -> Void) {
        if let w = janela { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 560), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Efeitos na câmera"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true
        encaixar(VistaCorvos(e: b, ligados: Set([.corvos, .lupa].filter { $0.ligado() }), trocar: trocar), em: w)
        janela = w; bando = b; Bando.mostra.withLock { $0 = true }; b.experimentando = true; w.center(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ n: Notification) { Bando.mostra.withLock { $0 = false }; bando?.experimentando = false; bando?.imagem = nil; janela?.contentView = nil; janela = nil }
}
