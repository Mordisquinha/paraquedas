import AppKit
import Carbon.HIToolbox
import SwiftUI

/// O que o Piloto mostra: parado é uma cápsula na barra de menus; em uso ela abre e diz o que ouviu e o que faz.
@MainActor final class EstadoVisor: ObservableObject {
    enum Fase { case desligado, ouvindo, voz, agindo, pergunta, pronto, erro }
    @Published var fase = Fase.desligado
    @Published var titulo = ""
    @Published var ouvi = ""
    @Published var acao: String?
    @Published var escrevendo = false
    @Published var rascunho = ""
    var aberto: Bool { escrevendo || !titulo.isEmpty }
}

enum Tinta {
    static let fundo = Color(red: 0.035, green: 0.02, blue: 0.065), lilas = Color(red: 0.74, green: 0.58, blue: 1.0)
    static let orquidea = Color(red: 0.93, green: 0.62, blue: 1.0), nevoa = Color(red: 0.90, green: 0.85, blue: 1.0), coral = Color(red: 1.0, green: 0.56, blue: 0.60)
    static func de(_ f: EstadoVisor.Fase) -> Color {
        switch f { case .desligado: .white.opacity(0.35); case .ouvindo, .voz, .agindo: lilas; case .pergunta: orquidea; case .pronto: nevoa; case .erro: coral }
    }
}

/// Quatro barras. Só se mexem quando há voz ou trabalho, para não gastar bateria à toa.
struct Barras: View {
    let fase: EstadoVisor.Fase
    @Environment(\.accessibilityReduceMotion) private var calmo
    private var viva: Bool { !calmo && (fase == .voz || fase == .agindo) }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !viva)) { t in
            HStack(spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    let s = t.date.timeIntervalSinceReferenceDate, h = viva ? 4 + 9 * abs(sin(s * (fase == .voz ? 7 : 3.2) + Double(i) * 0.9)) : [5, 10, 7, 4][i]
                    Capsule().fill(Tinta.de(fase)).frame(width: 2.5, height: h)
                }
            }.frame(width: 18, height: 14)
        }.accessibilityHidden(true)
    }
}

struct VistaVisor: View {
    @ObservedObject var e: EstadoVisor
    var agir: () -> Void = {}, parar: () -> Void = {}, escrever: () -> Void = {}, enviar: () -> Void = {}, fechar: () -> Void = {}
    @FocusState private var foco: Bool

    var body: some View {
        Group { if e.aberto { aberta } else { recolhida } }
            .background { Tinta.fundo.overlay { if e.aberto { Image(nsImage: Marca.fundo).resizable().scaledToFill() } }.overlay(Tinta.fundo.opacity(e.aberto ? 0.55 : 0)).clipShape(RoundedRectangle(cornerRadius: e.aberto ? 22 : 10, style: .continuous)) }
            .overlay(RoundedRectangle(cornerRadius: e.aberto ? 22 : 10, style: .continuous).strokeBorder(Tinta.lilas.opacity(0.28), lineWidth: 1))
            .fixedSize()
    }
    private var recolhida: some View {
        Button(action: escrever) { Barras(fase: e.fase).padding(.horizontal, 12).frame(height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain).help("Escrever um pedido (⌃⌥Espaço)").accessibilityLabel(e.fase == .desligado ? "Paraquedas parado. Escrever um pedido" : "Paraquedas ouvindo. Escrever um pedido")
    }
    private var aberta: some View {
        HStack(alignment: .center, spacing: 12) {
            Barras(fase: e.fase)
            if e.escrevendo {
                TextField("Peça qualquer coisa neste Mac", text: $e.rascunho).textFieldStyle(.plain).font(.system(size: 15)).foregroundStyle(.white)
                    .focused($foco).onSubmit(enviar).onExitCommand(perform: fechar).onAppear { foco = true }.frame(width: 330)
                redondo("arrow.up", "Enviar pedido", cheio: true, enviar).disabled(e.rascunho.trimmingCharacters(in: .whitespaces).isEmpty)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if !e.ouvi.isEmpty { Text("“\(e.ouvi)”").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)).lineLimit(1).truncationMode(.head) }
                    Text(e.titulo).font(.system(size: 15, weight: .medium)).foregroundStyle(.white).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                }.frame(width: 330, alignment: .leading).accessibilityElement(children: .combine)
                if let a = e.acao {
                    Button(action: agir) { Text(a).font(.system(size: 13, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 30).background(Tinta.de(e.fase), in: Capsule()) }.buttonStyle(.plain)
                }
                if e.fase == .agindo || e.fase == .pergunta { redondo("stop.fill", "Parar (Esc)", parar) } else { redondo("keyboard", "Escrever um pedido (⌃⌥Espaço)", escrever) }
            }
        }.padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
    }
    private func redondo(_ icone: String, _ nome: String, cheio: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: icone).font(.system(size: 12, weight: .semibold)).foregroundStyle(cheio ? .black : .white.opacity(0.85)).frame(width: 30, height: 30).background(cheio ? Tinta.lilas : .white.opacity(0.10), in: Circle()) }
            .buttonStyle(.plain).help(nome).accessibilityLabel(nome)
    }
}

final class PainelFlutuante: NSPanel { var digita = false; override var canBecomeKey: Bool { digita } }

/// Janela do visor. Não ativa o Piloto: o app em que você está continua na frente.
@MainActor final class Visor: NSObject, NSWindowDelegate {
    let e = EstadoVisor()
    var aoAgir: () -> Void = {}, aoParar: () -> Void = {}, aoEnviar: (String) -> Void = { _ in }
    private let janela = PainelFlutuante(contentRect: .init(x: 0, y: 0, width: 42, height: 20), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private var vista: NSHostingView<VistaVisor>!, ajustando = false

    override init() {
        super.init()
        vista = NSHostingView(rootView: VistaVisor(e: e, agir: { [weak self] in self?.aoAgir() }, parar: { [weak self] in self?.aoParar() }, escrever: { [weak self] in self?.escrever() }, enviar: { [weak self] in self?.enviar() }, fechar: { [weak self] in self?.fecharTexto() }))
        janela.level = .statusBar; janela.isOpaque = false; janela.backgroundColor = .clear; janela.hasShadow = true; janela.hidesOnDeactivate = false
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; janela.isMovableByWindowBackground = true
        // Não aparece quando a tela é compartilhada. No ensaio aparece, para dar para fotografar.
        janela.sharingType = ProcessInfo.processInfo.environment["PILOTO_TESTE"] == nil ? .none : .readOnly
        janela.contentView = vista; janela.delegate = self
    }
    /// Durante um clique do Piloto o visor deixa o clique passar, para não ficar na frente do alvo.
    func atravessar(_ v: Bool) { janela.ignoresMouseEvents = v }
    /// Guarda onde você deixou: centro na horizontal e topo na vertical, em fração da tela.
    func windowDidMove(_ n: Notification) {
        guard !ajustando, NSEvent.pressedMouseButtons != 0, let t = janela.screen?.frame else { return }
        UserDefaults.standard.set([(janela.frame.midX - t.minX) / t.width, (t.maxY - janela.frame.maxY) / t.height], forKey: "lugarVisor")
    }
    func ajustar() {
        DispatchQueue.main.async { [self] in
            guard let t = NSScreen.main?.frame else { return }
            let s = vista.fittingSize, l = UserDefaults.standard.array(forKey: "lugarVisor") as? [Double] ?? [0.5, 2 / t.height]
            let x = min(max(t.minX + l[0] * t.width - s.width / 2, t.minX + 6), t.maxX - s.width - 6), y = max(t.maxY - l[1] * t.height - s.height, t.minY + 6)
            ajustando = true; janela.setFrame(.init(x: x, y: y, width: s.width, height: s.height), display: true); janela.invalidateShadow(); ajustando = false
            janela.orderFrontRegardless()
        }
    }
    func mostrar(_ s: String, fase: EstadoVisor.Fase, acao: String? = nil) {
        guard !e.escrevendo else { return } // não apaga o que você está escrevendo
        e.titulo = s; e.fase = fase; e.acao = acao; ajustar()
    }
    func recolher(ouvindo: Bool) { guard !e.escrevendo else { return }; e.titulo = ""; e.ouvi = ""; e.acao = nil; e.fase = ouvindo ? .ouvindo : .desligado; ajustar() }
    func escrever() {
        if e.escrevendo { fecharTexto(); return }
        e.titulo = ""; e.ouvi = ""; e.acao = nil; e.escrevendo = true; janela.digita = true; ajustar()
        DispatchQueue.main.async { self.janela.makeKeyAndOrderFront(nil) }
    }
    private func soltar() { e.escrevendo = false; janela.digita = false; janela.orderOut(nil) } // devolve o teclado ao app da frente
    private func fecharTexto() { soltar(); e.rascunho = ""; recolher(ouvindo: e.fase != .desligado) }
    private func enviar() {
        let t = e.rascunho.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        soltar(); e.rascunho = ""; aoEnviar(t)
    }

    /// Imagens de cada estado, para conferir o desenho sem abrir o app.
    static func retratos(_ pasta: String) throws {
        let casos: [(String, (EstadoVisor) -> Void)] = [
            ("1-ouvindo", { $0.fase = .ouvindo }), ("2-parado", { $0.fase = .desligado }),
            ("3-agindo", { $0.fase = .agindo; $0.ouvi = "em uma nova aba abra o youtube"; $0.titulo = "Digitando youtube.com…" }),
            ("4-pergunta", { $0.fase = .pergunta; $0.ouvi = "clica ali do lado"; $0.titulo = "Posso clicar em “Apagar conversa”?"; $0.acao = "Fazer" }),
            ("5-pronto", { $0.fase = .pronto; $0.ouvi = "abre um aplicativo de desenho"; $0.titulo = "Abri Freeform, o mais parecido com “aplicativo de desenho”" }),
            ("6-erro", { $0.fase = .erro; $0.titulo = "Entendi, mas falta permitir Gravação de Tela"; $0.acao = "Permitir" }),
        ]
        for (nome, f) in casos {
            let e = EstadoVisor(); f(e); let r = ImageRenderer(content: VistaVisor(e: e).padding(16).background(Color(white: 0.75))); r.scale = 2
            guard let i = r.cgImage, let d = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) else { continue }
            try d.write(to: URL(fileURLWithPath: pasta).appendingPathComponent(nome + ".png"))
        }
    }
}

/// Anel sobre o alvo: pisca onde o Piloto clica e fica parado quando você pergunta onde algo está.
@MainActor final class Anel {
    private let janela = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false), estado = EstadoAnel()
    private var sumir: Task<Void, Never>?
    init() {
        janela.level = .statusBar; janela.isOpaque = false; janela.backgroundColor = .clear; janela.ignoresMouseEvents = true; janela.hidesOnDeactivate = false; janela.hasShadow = false
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; janela.contentView = NSHostingView(rootView: VistaAnel(e: estado))
    }
    /// `q` vem com a origem no alto da tela principal, como a Acessibilidade informa.
    func marcar(_ q: CGRect, _ texto: String?, dura: Double) {
        guard let alto = NSScreen.screens.first?.frame.maxY else { return }
        let r = q.insetBy(dx: -7, dy: -7), faixa: CGFloat = texto == nil ? 0 : 46, larg = max(r.width, texto == nil ? 0 : 300)
        estado.texto = texto; estado.tamanho = r.size
        janela.setFrame(.init(x: r.midX - larg / 2 - 4, y: alto - r.maxY - faixa - 4, width: larg + 8, height: r.height + faixa + 8), display: true); janela.orderFrontRegardless()
        sumir?.cancel(); sumir = Task { try? await Task.sleep(for: .seconds(dura)); if !Task.isCancelled { janela.orderOut(nil) } }
    }
    func apagar() { sumir?.cancel(); janela.orderOut(nil) }
}
@MainActor final class EstadoAnel: ObservableObject {
    @Published var texto: String?
    @Published var tamanho = CGSize.zero
}
struct VistaAnel: View {
    @ObservedObject var e: EstadoAnel
    var body: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Tinta.lilas, lineWidth: 3).shadow(color: .black.opacity(0.45), radius: 3).frame(width: e.tamanho.width, height: e.tamanho.height)
            if let t = e.texto { Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 12).frame(height: 30).background(Tinta.fundo, in: Capsule()) }
        }.padding(4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// ⌃⌥Espaço em qualquer app. Não exige permissão. ⌃Espaço troca o idioma do teclado e ⌥Espaço é do ChatGPT.
@MainActor enum Atalho {
    static var acao: () -> Void = {}
    static func ligar(_ f: @escaping () -> Void) -> Bool {
        acao = f; var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), ref: EventHotKeyRef?
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in DispatchQueue.main.async { MainActor.assumeIsolated { Atalho.acao() } }; return noErr }, 1, &tipo, nil, nil)
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x50494C4F, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
    }
}
