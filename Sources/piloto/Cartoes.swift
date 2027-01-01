import AppKit
import Combine
import SwiftUI
import Nucleo

/// Um cartão por trabalho, na lateral da tela. Some sozinho quando dá certo; fica quando falhou ou perguntou.
struct Cartao: Identifiable { var item: Fundo.Item, fim: (texto: String, bem: Bool, em: Date)? = nil, ver = false, miudo = false; var id: UUID { item.id }
    var pergunta: Bool { fim.map { $0.bem && $0.texto.hasSuffix("?") } ?? item.espera } }

@MainActor final class EstadoCartoes: ObservableObject {
    @Published var v: [Cartao] = []
    @Published var aberto: UUID?
    /// Tarefas com chat ao vivo no Claude: o botão "Ver chat" vale durante o trabalho.
    @Published var vivos: Set<String> = []
    /// Minimizado: só os anéis, encostados no canto de baixo. Fica assim até você clicar, mesmo com tarefa nova.
    @Published var noCanto = UserDefaults.standard.bool(forKey: "cartoesNoCanto") { didSet { UserDefaults.standard.set(noCanto, forKey: "cartoesNoCanto") } }
    static let maximo = 5
}

/// Quem gira é o servidor gráfico do macOS, não o app: desenhar cada quadro no SwiftUI custava um núcleo inteiro.
struct Giro: NSViewRepresentable {
    let traco: CGFloat
    final class Vista: NSView {
        let arco = CAShapeLayer(); var traco: CGFloat = 3
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; arco.fillColor = nil; arco.lineCap = .round; arco.strokeColor = NSColor(Tinta.orquidea).cgColor; layer?.addSublayer(arco) }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true)
            arco.bounds = bounds; arco.position = .init(x: bounds.midX, y: bounds.midY); arco.lineWidth = traco
            let p = CGMutablePath(); p.addArc(center: .init(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2, startAngle: 0, endAngle: .pi * 0.4, clockwise: false); arco.path = p; CATransaction.commit() }
        /// Uma camada fora da janela perde a animação: liga de novo quando volta.
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); arco.removeAllAnimations(); guard window != nil else { return }
            let g = CABasicAnimation(keyPath: "transform.rotation.z"); g.fromValue = 0; g.toValue = -2 * Double.pi; g.duration = 1.4; g.repeatCount = .infinity; g.isRemovedOnCompletion = false; g.preferredFrameRateRange = .init(minimum: 20, maximum: 30, preferred: 30); arco.add(g, forKey: "giro") }
    }
    func makeNSView(context: Context) -> Vista { let v = Vista(); v.traco = traco; return v }
    func updateNSView(_ v: Vista, context: Context) {}
}
/// Na foto do desenho o anel fica parado: camadas do sistema não saem nela.
private struct Fotografando: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var fotografando: Bool { get { self[Fotografando.self] } set { self[Fotografando.self] = newValue } } }

/// O anel gira enquanto há trabalho. O arco só enche quando ele disse em quantas etapas dividiu a tarefa.
struct AnelDeProgresso: View {
    let fracao: Double?, dentro: String?, fim: Bool?, pergunta: Bool, lado: CGFloat
    @Environment(\.accessibilityReduceMotion) private var calmo
    @Environment(\.fotografando) private var parado
    private var cor: Color { fim == nil && !pergunta ? Tinta.lilas : pergunta ? Tinta.orquidea : fim == true ? Tinta.nevoa : Tinta.coral }
    var body: some View {
        let traco = lado / 11
        ZStack {
            Circle().stroke(.white.opacity(0.13), lineWidth: traco)
            if fim != nil || pergunta { Circle().stroke(cor, lineWidth: traco) }
            else {
                if let f = fracao, f > 0 { Circle().trim(from: 0, to: f).stroke(Tinta.lilas, style: .init(lineWidth: traco, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.easeOut(duration: 0.5), value: f) }
                if parado || calmo { Circle().trim(from: 0, to: 0.2).stroke(Tinta.orquidea, style: .init(lineWidth: traco, lineCap: .round)) } else { Giro(traco: traco) }
            }
            if let fim = fim ?? (pergunta ? true : nil) { Image(systemName: pergunta ? "questionmark" : fim ? "checkmark" : "exclamationmark").font(.system(size: lado * 0.36, weight: .bold)).foregroundStyle(cor) }
            else if let dentro { Text(dentro).font(.system(size: lado * 0.29, weight: .semibold)).monospacedDigit().foregroundStyle(.white) }
        }.frame(width: lado, height: lado).padding(traco / 2).accessibilityHidden(true)
    }
}

struct VistaCartoes: View {
    @ObservedObject var e: EstadoCartoes
    var parar: (UUID) -> Void = { _ in }, ver: (UUID) -> Void = { _ in }, chat: (String) -> Void = { _ in }, tirar: (UUID) -> Void = { _ in }
    var body: some View { if e.noCanto { canto } else { coluna } }
    private var coluna: some View {
        VStack(alignment: .trailing, spacing: 8) {
            ForEach(e.v.prefix(EstadoCartoes.maximo)) { c in
                if c.miudo { miudo(c) } else { cartao(c) }
                if c.fim == nil { ForEach(c.item.ramos.suffix(4)) { ramo($0) } }
            }
            if e.v.count > EstadoCartoes.maximo { Text("e mais \(e.v.count - EstadoCartoes.maximo)").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 12).frame(height: 24).background(Tinta.fundo, in: Capsule()) }
        }.fixedSize()
    }
    /// Um anel por trabalho, no máximo três. A cor diz se um deles terminou, perguntou ou falhou.
    private var canto: some View {
        let v = Array(e.v.prefix(3)), fala = e.v.map { "\($0.item.titulo): \(Self.linha($0))" }.joined(separator: "\n")
        return Button { e.noCanto = false } label: {
            VStack(spacing: 7) {
                ForEach(v) { AnelDeProgresso(fracao: $0.item.fracao, dentro: nil, fim: $0.fim?.bem, pergunta: $0.pergunta, lado: 20) }
                if e.v.count > 3 { Text("+\(e.v.count - 3)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.8)) }
            }.padding(.vertical, 8).padding(.leading, 7).padding(.trailing, 6)
                .background { Tinta.fundo.clipShape(UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, style: .continuous)) }
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, style: .continuous).strokeBorder(Tinta.lilas.opacity(0.35), lineWidth: 1)).contentShape(Rectangle())
        }.buttonStyle(.plain).fixedSize().help(fala).accessibilityLabel("Mostrar cartões. \(fala)")
    }
    private func placa<V: View>(_ v: V, raio: CGFloat, _ borda: Color) -> some View {
        v.background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill()).overlay(Tinta.fundo.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: raio, style: .continuous)).allowsHitTesting(false) } // o corte só esconde a sobra da imagem: sem isto, o fundo de um cartão engole os cliques do cartão de cima
            .overlay(RoundedRectangle(cornerRadius: raio, style: .continuous).strokeBorder(borda.opacity(0.3), lineWidth: 1))
    }
    /// Depois de um minuto o que está pronto encolhe e espera, sem ocupar a tela.
    private func miudo(_ c: Cartao) -> some View {
        Button { crescer(c.id) } label: { placa(HStack(spacing: 8) { AnelDeProgresso(fracao: nil, dentro: nil, fim: c.fim?.bem, pergunta: c.pergunta, lado: 18); Text(c.item.titulo).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).lineLimit(1).frame(maxWidth: 170).fixedSize() }
            .padding(.leading, 8).padding(.trailing, 12).frame(height: 32), raio: 16, Tinta.nevoa).contentShape(Rectangle()) }.buttonStyle(.plain).help("Pronto. Clique para ver").accessibilityLabel("\(c.item.titulo), pronto. Mostrar cartão")
    }
    private func crescer(_ id: UUID) { if let k = e.v.firstIndex(where: { $0.id == id }) { e.v[k].miudo = false } }
    private func cartao(_ c: Cartao) -> some View {
        let i = c.item, aberto = e.aberto == c.id, cor = c.fim == nil && !c.pergunta ? Tinta.lilas : c.pergunta ? Tinta.orquidea : c.fim!.bem ? Tinta.nevoa : Tinta.coral
        return placa(VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Button { e.aberto = aberto ? nil : c.id } label: {
                    HStack(spacing: 12) {
                        AnelDeProgresso(fracao: i.fracao, dentro: i.plano.isEmpty ? nil : "\(i.passo)/\(i.plano.count)", fim: c.fim?.bem, pergunta: c.pergunta, lado: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.titulo).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                            Text(Self.linha(c)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.72)).lineLimit(c.pergunta || c.fim?.bem == false || c.fim != nil && i.tipo == "muse" ? 3 : 1).fixedSize(horizontal: false, vertical: true)
                            if c.fim == nil, !i.plano.isEmpty, !i.etapa.isEmpty { Text(i.etapa).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("\(i.titulo). \(Self.linha(c)). \(aberto ? "Recolher" : "Ver detalhes")")
                if c.ver { Button { ver(c.id) } label: { Text("Ver").font(.system(size: 12, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 28).background(Tinta.lilas, in: Capsule()) }.buttonStyle(.plain).accessibilityLabel("Ver \(i.titulo)") }
                if c.fim != nil { Button { tirar(c.id) } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7)).frame(width: 24, height: 24).background(.white.opacity(0.1), in: Circle()) }.buttonStyle(.plain).help("Fechar").accessibilityLabel("Fechar cartão") }
                else {
                    Text(i.inicio, style: .timer).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.trailing).frame(width: 40, alignment: .trailing)
                    Button { e.noCanto = true } label: { Image(systemName: "minus").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7)).frame(width: 24, height: 24).background(.white.opacity(0.1), in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).help("Minimizar para o canto da tela").accessibilityLabel("Minimizar cartões")
                }
            }
            if aberto { detalhes(c).padding(.top, 12) }
        }.padding(12).frame(width: 316), raio: 18, cor)
    }
    private static func linha(_ c: Cartao) -> String {
        if let f = c.fim { let s = Int(f.em.timeIntervalSince(c.item.inicio)), t = s < 60 ? "\(s) s" : "\(s / 60) min"; return c.pergunta || !f.bem || c.item.tipo == "muse" ? f.texto : c.ver ? "Pronto. Quer ver?" : "Pronto em \(t)" }
        if !c.item.plano.isEmpty { return c.item.plano[c.item.passo - 1] }
        return c.item.etapa.isEmpty ? ["pesquisa": "Pesquisando na web", "vigia": "De olho na janela"][c.item.tipo] ?? "Começando" : c.item.etapa
    }
    private func detalhes(_ c: Cartao) -> some View {
        let i = c.item
        return VStack(alignment: .leading, spacing: 7) {
            if let f = c.fim { Text(f.texto).font(.system(size: 12)).foregroundStyle(.white.opacity(0.88)).lineLimit(10).fixedSize(horizontal: false, vertical: true) }
            else if !i.plano.isEmpty {
                ForEach(Array(i.plano.enumerated()), id: \.offset) { n, t in
                    let feito = n + 1 < i.passo, agora = n + 1 == i.passo
                    HStack(spacing: 8) { Image(systemName: feito ? "checkmark.circle.fill" : agora ? "circle.dotted" : "circle").font(.system(size: 12)).foregroundStyle(feito || agora ? Tinta.lilas : .white.opacity(0.35))
                        Text(t).font(.system(size: 12, weight: agora ? .semibold : .regular)).foregroundStyle(.white.opacity(agora ? 1 : 0.65)).lineLimit(1) }
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(t), \(feito ? "feita" : agora ? "em andamento" : "falta")")
                }
            }
            if c.fim == nil, !i.ultimos.isEmpty, i.tipo != "muse" {
                VStack(alignment: .leading, spacing: 3) { ForEach(Array(i.ultimos.enumerated()), id: \.offset) { n, t in Text(t).font(.system(size: 11)).foregroundStyle(.white.opacity(n == i.ultimos.count - 1 ? 0.85 : 0.5)).lineLimit(1) } }
                    .padding(.top, i.plano.isEmpty ? 0 : 4)
            }
            HStack(spacing: 8) {
                if let id = i.chat, c.fim != nil || e.vivos.contains(id) { botao("Ver chat") { chat(id) } }
                if c.fim == nil { botao(i.tipo == "muse" ? "Cancelar pedido" : "Parar") { parar(c.id) } }
            }.padding(.top, 4)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func botao(_ t: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 26).background(.white.opacity(0.13), in: Capsule()) }.buttonStyle(.plain) }
    private func ramo(_ r: Ramo) -> some View {
        placa(HStack(spacing: 10) {
            AnelDeProgresso(fracao: nil, dentro: nil, fim: r.bem, pergunta: false, lado: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.titulo).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                Text(r.bem == nil ? (r.etapa.isEmpty ? "Começando" : r.etapa) : r.bem! ? "Pronto" : "Não deu certo").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 12).padding(.vertical, 8).frame(width: 288), raio: 14, r.bem == false ? Tinta.coral : Tinta.lilas).accessibilityElement(children: .combine)
    }
}

/// A coluna de cartões. Não ativa o app nem aparece quando a tela é compartilhada.
@MainActor final class Cartoes: NSObject, NSWindowDelegate {
    let e = EstadoCartoes()
    var aoParar: (UUID) -> Void = { _ in }, aoVer: (UUID) -> Void = { _ in }, aoChat: (String) -> Void = { _ in }
    private let janela = PainelFlutuante(contentRect: .init(x: 0, y: 0, width: 316, height: 60), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private var vista: NSHostingView<VistaCartoes>!, ajustando = false, mudancas: AnyCancellable?
    override init() {
        super.init()
        vista = NSHostingView(rootView: VistaCartoes(e: e, parar: { [weak self] in self?.aoParar($0) }, ver: { [weak self] in self?.aoVer($0) }, chat: { [weak self] in self?.aoChat($0) }, tirar: { [weak self] in self?.tirar($0) }))
        janela.level = .statusBar; janela.isOpaque = false; janela.backgroundColor = .clear; janela.hasShadow = true; janela.hidesOnDeactivate = false
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; janela.isMovableByWindowBackground = true
        janela.sharingType = .readOnly // aparece em prints e quando a tela é compartilhada
        janela.contentView = vista; janela.delegate = self
        mudancas = e.objectWillChange.sink { [weak self] in self?.ajustar() }
    }
    /// Só a janela dos cartões, como ela está na tela.
    func fotografar(_ arquivo: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l", "\(janela.windowNumber)", arquivo]; try? p.run(); p.waitUntilExit(); print("janela", janela.frame) }
    func atravessar(_ v: Bool) { janela.ignoresMouseEvents = v }
    func atualizar(_ itens: [Fundo.Item]) {
        var v = e.v.compactMap { c -> Cartao? in if c.fim != nil { return c }; return itens.first { $0.id == c.id }.map { Cartao(item: $0) } } // sumiu sem terminar: foi parado
        for i in itens where !v.contains(where: { $0.id == i.id }) {
            if let c = i.chat { v.removeAll { $0.fim != nil && $0.item.chat == c } } // voltou à mesma tarefa
            v.insert(Cartao(item: i), at: 0)
        }
        e.v = v
    }
    func terminou(_ i: Fundo.Item, _ t: String, _ bem: Bool, ver: Bool = false) {
        let c = Cartao(item: i, fim: (t, bem, Date()), ver: ver)
        if let k = e.v.firstIndex(where: { $0.id == i.id }) { e.v[k] = c } else { e.v.insert(c, at: 0) }
        guard bem, !c.pergunta else { return }
        // Com algo para ver, encolhe e espera você; sem nada para ver, sai.
        Task { try? await Task.sleep(for: .seconds(60)); while e.aberto == i.id { try? await Task.sleep(for: .seconds(5)) }
            if ver, let k = e.v.firstIndex(where: { $0.id == i.id }) { e.v[k].miudo = true } else { tirar(i.id) } }
    }
    func tirar(_ id: UUID) { e.v.removeAll { $0.id == id }; if e.aberto == id { e.aberto = nil } }
    func vista(chat: String) { e.v.removeAll { $0.fim != nil && $0.item.chat == chat } }
    func abrir(chat: String) { if let c = e.v.first(where: { $0.item.chat == chat }) { e.noCanto = false; e.aberto = c.id } }
    func windowDidMove(_ n: Notification) {
        guard !e.noCanto, !ajustando, NSEvent.pressedMouseButtons != 0, let t = janela.screen?.frame else { return }
        UserDefaults.standard.set([(janela.frame.maxX - t.minX) / t.width, (t.maxY - janela.frame.maxY) / t.height], forKey: "lugarCartoes")
    }
    private func ajustar() {
        DispatchQueue.main.async { [self] in
            guard ProcessInfo.processInfo.environment["PILOTO_MUDO"] == nil else { return }
            guard !e.v.isEmpty else { janela.orderOut(nil); return }
            guard let tela = (janela.isVisible ? janela.screen : nil) ?? NSScreen.main else { return }
            let t = tela.frame, u = tela.visibleFrame, s = vista.fittingSize, novo = !janela.isVisible
            // No meio da lateral direita: as notificações do macOS ficam com o canto de cima.
            var x = u.maxX - s.width - 12, y = u.midY - s.height / 2
            if e.noCanto { let q = NSRect(x: t.maxX - s.width, y: u.minY + 16, width: s.width, height: s.height); ajustando = true; janela.alphaValue = 1; janela.setFrame(q, display: true); janela.invalidateShadow(); ajustando = false; janela.orderFrontRegardless(); return }
            if let l = UserDefaults.standard.array(forKey: "lugarCartoes") as? [Double], l.count == 2 { x = t.minX + l[0] * t.width - s.width; y = t.maxY - l[1] * t.height - s.height }
            x = min(max(x, u.minX + 6), u.maxX - s.width - 6); y = min(max(y, u.minY + 6), u.maxY - s.height - 6)
            let q = NSRect(x: x.rounded(), y: y.rounded(), width: s.width, height: s.height); ajustando = true
            if novo, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { // entra deslizando da borda
                janela.alphaValue = 0; janela.setFrame(q.offsetBy(dx: 40, dy: 0), display: true); janela.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { $0.duration = 0.28; $0.timingFunction = .init(name: .easeOut); janela.animator().alphaValue = 1; janela.animator().setFrame(q, display: true) }
            } else if q != janela.frame { janela.setFrame(q, display: true) }
            janela.invalidateShadow(); ajustando = false; janela.orderFrontRegardless()
        }
    }
    /// Três trabalhos de mentira em estados diferentes, para conferir o desenho.
    static func exemplosMuse() -> [Cartao] {
        func f(_ t: String, _ l: String, _ min: Double, espera: Bool = false) -> Fundo.Item { let x = Fundo(prompt: { "" }, modelo: { .rapido }); x.muse(UUID(), t, desde: Date().addingTimeInterval(-min * 60), l, espera: espera); return x.itens[0] }
        return [Cartao(item: f("Ingressos de sábado", "Pista ou arquibancada?", 2, espera: true)), Cartao(item: f("Avisar a Bia", "Aurora está cuidando", 0.4)), Cartao(item: f("Conta de luz", "", 3), fim: ("Venceu ontem. Deixei o pagamento para você aprovar no Muse.", true, Date()))]
    }
    static func exemplos() -> [Cartao] {
        func f(_ t: String, _ tipo: String, _ min: Double, _ a: [Andamento]) -> Fundo.Item { var i = Fundo.Item(titulo: t, tipo: tipo, inicio: Date().addingTimeInterval(-min * 60)); a.forEach { i.andar($0) }; return i }
        let a = f("Página do biscoito", "projeto", 3.2, [.plano(["Entender o pedido", "Montar a página", "Testar no navegador", "Abrir para você ver"]), .etapa("Lendo index.html"), .passo(2), .etapa("Mudando index.html"), .passo(3), .etapa("Comando: Abrir a página em seis telas"),
            .ramo("1", "Testar no celular"), .ramoEtapa("1", "Comando: Fotografar em 375 px"), .ramo("2", "Testar no computador"), .ramoFim("2", true), .ramo("3", "Conferir as calorias")])
        return [Cartao(item: a), Cartao(item: f("Preço do dólar hoje", "pesquisa", 0.3, [])), Cartao(item: f("Resumo de ontem", "projeto", 6, []), fim: ("O resumo está pronto em texto e em página. Abri a página no navegador.", true, Date()), ver: true), Cartao(item: f("Página da padaria", "projeto", 9, []), fim: ("Pronta.", true, Date()), ver: true, miudo: true), Cartao(item: f("Trocar a cor do ícone", "projeto", 2, []), fim: ("Não consegui: outra sessão do Claude Code está usando esse projeto.", false, Date()))]
    }
}
