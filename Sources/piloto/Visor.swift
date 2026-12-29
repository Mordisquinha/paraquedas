import AppKit
import Carbon.HIToolbox
import SwiftUI
import Nucleo

/// O que o Piloto mostra: parado é uma cápsula na barra de menus; em uso ela abre e diz o que ouviu e o que faz.
@MainActor final class EstadoVisor: ObservableObject {
    enum Fase { case desligado, ouvindo, voz, agindo, pergunta, pronto, erro }
    @Published var fase = Fase.desligado
    @Published var titulo = ""
    @Published var ouvi = ""
    @Published var acao: String?
    @Published var escrevendo = false
    /// A foto que a câmera acabou de tirar: o dono vê o mesmo que ele.
    @Published var foto: NSImage?
    @Published var rascunho = ""
    /// Chegou fala agora: as barras se mexem mesmo com uma resposta na tela.
    @Published var captando = false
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
        VStack(alignment: .leading, spacing: 0) {
            if let f = e.foto {
                Image(nsImage: f).resizable().scaledToFit().frame(maxWidth: 380, maxHeight: 280).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.top, 10).accessibilityLabel("Foto que a câmera tirou")
            }
            linha
        }
    }
    private var linha: some View {
        HStack(alignment: .center, spacing: 12) {
            Barras(fase: e.captando ? .voz : e.fase)
            if e.escrevendo {
                TextField("Peça qualquer coisa neste Mac", text: $e.rascunho).textFieldStyle(.plain).font(.system(size: 15)).foregroundStyle(.white)
                    .focused($foco).onSubmit(enviar).onExitCommand(perform: fechar).onAppear { foco = true }.frame(width: 330)
                redondo("arrow.up", "Enviar pedido", cheio: true, enviar).disabled(e.rascunho.trimmingCharacters(in: .whitespaces).isEmpty)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if !e.ouvi.isEmpty { Text("“\(e.ouvi)”").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)).lineLimit(1).truncationMode(.head) }
                    Text(e.titulo).font(.system(size: 15, weight: .medium)).foregroundStyle(.white).lineLimit(9).fixedSize(horizontal: false, vertical: true)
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
    private var vista: NSHostingView<VistaVisor>!, ajustando = false, quieto: Task<Void, Never>?
    func captou() {
        guard e.aberto, e.fase != .agindo else { return }; if !e.captando { e.captando = true }
        quieto?.cancel(); quieto = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled { e.captando = false } }
    }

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
            guard ProcessInfo.processInfo.environment["PILOTO_MUDO"] == nil, let t = NSScreen.main?.frame else { return } // ensaio sem aparecer na tela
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
    func recolher(ouvindo: Bool) { guard !e.escrevendo else { return }; e.foto = nil; e.titulo = ""; e.ouvi = ""; e.acao = nil; e.fase = ouvindo ? .ouvindo : .desligado; ajustar() }
    func escrever(_ comeco: String = "") {
        if e.escrevendo { fecharTexto(); return }
        if !comeco.isEmpty { e.rascunho = comeco }
        e.foto = nil; e.titulo = ""; e.ouvi = ""; e.acao = nil; e.escrevendo = true; janela.digita = true; ajustar()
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
            ("7-camera", { $0.fase = .pronto; $0.ouvi = "o que é isso aqui?"; $0.titulo = "Um paraquedas roxo e lilás, com um ponto branco na ponta das cordas."; $0.foto = NSImage(contentsOfFile: ProcessInfo.processInfo.environment["PILOTO_CAMERA"] ?? "") }),
        ]
        for (nome, f) in casos {
            let e = EstadoVisor(); f(e); let r = ImageRenderer(content: VistaVisor(e: e).padding(16).background(Color(white: 0.75))); r.scale = 2
            guard let i = r.cgImage, let d = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) else { continue }
            try d.write(to: URL(fileURLWithPath: pasta).appendingPathComponent(nome + ".png"))
        }
    }
}

/// Marcas sobre a tela: piscam onde ele clica e ficam paradas quando ele explica onde algo está.
@MainActor final class Anel {
    private var janelas: [NSPanel] = [], sumir: Task<Void, Never>?
    private(set) var fixo = false
    private func janela(_ i: Int) -> NSPanel {
        while janelas.count <= i {
            let j = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            j.level = .statusBar; j.isOpaque = false; j.backgroundColor = .clear; j.ignoresMouseEvents = true; j.hidesOnDeactivate = false; j.hasShadow = false
            j.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; janelas.append(j)
        }
        return janelas[i]
    }
    /// Os quadros vêm com a origem no alto da tela principal, como a Acessibilidade informa.
    func marcar(_ ds: [Desenho], fica: Bool) {
        guard let alto = NSScreen.screens.first?.frame.maxY else { return }
        apagar(); fixo = fica
        for (i, d) in ds.enumerated() {
            let r = d.quadro.insetBy(dx: -7, dy: -7), so = d.forma == "texto"
            let faixa: CGFloat = d.texto == nil ? 0 : 46, topo: CGFloat = d.forma == "seta" ? 44 : 0
            let larg: CGFloat = max(r.width, d.texto == nil ? 44 : 300), abaixo: CGFloat = so ? 0 : faixa
            let altura: CGFloat = so ? max(r.height, 38) : r.height + faixa + topo
            let j = janela(i); j.contentView = NSHostingView(rootView: VistaMarca(texto: d.texto, forma: d.forma, tamanho: r.size))
            let quadro = NSRect(x: r.midX - larg / 2 - 4, y: alto - r.maxY - abaixo - 4, width: larg + 8, height: altura + 8)
            j.setFrame(quadro, display: true); j.orderFrontRegardless()
        }
        sumir = Task { try? await Task.sleep(for: .seconds(fica ? 45 : 0.6)); if !Task.isCancelled { apagar() } }
    }
    func apagar() { sumir?.cancel(); fixo = false; janelas.forEach { $0.orderOut(nil) } }
}
struct VistaMarca: View {
    let texto: String?, forma: String, tamanho: CGSize
    var body: some View {
        VStack(spacing: 8) {
            if forma == "seta" { Image(systemName: "arrow.down").font(.system(size: 28, weight: .bold)).foregroundStyle(Tinta.lilas).shadow(color: .black.opacity(0.5), radius: 3).frame(height: 36) }
            if forma != "texto" { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Tinta.lilas, lineWidth: 3).shadow(color: .black.opacity(0.45), radius: 3).frame(width: tamanho.width, height: tamanho.height) }
            if let t = texto { Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 12).frame(height: 30).background(Tinta.fundo, in: Capsule()) }
        }.padding(4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Atalhos que valem em qualquer app. Não exigem permissão nem leem o que se digita: o sistema só avisa quando a combinação é apertada.
/// ⌃Espaço troca o idioma do teclado e ⌥Espaço é do ChatGPT; por isso ⌃⌥.
@MainActor enum Atalho {
    enum Qual: UInt32 { case escrever = 1, ouvir }
    private static var acoes: [UInt32: () -> Void] = [:], refs: [UInt32: EventHotKeyRef] = [:], pronto = false
    static func ligar(_ q: Qual, _ t: Tecla, _ f: @escaping () -> Void) -> Bool {
        if !pronto {
            pronto = true; var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
                var id = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id); let n = id.id
                DispatchQueue.main.async { MainActor.assumeIsolated { Atalho.acoes[n]?() } }; return noErr
            }, 1, &tipo, nil, nil)
        }
        desligar(q); var r: EventHotKeyRef?
        guard RegisterEventHotKey(t.codigo, t.modos, EventHotKeyID(signature: 0x50494C4F, id: q.rawValue), GetApplicationEventTarget(), 0, &r) == noErr, let r else { return false }
        refs[q.rawValue] = r; acoes[q.rawValue] = f; return true
    }
    static func desligar(_ q: Qual) { if let r = refs.removeValue(forKey: q.rawValue) { UnregisterEventHotKey(r) }; acoes[q.rawValue] = nil }
    /// O próprio macOS usa esta combinação? De outros apps não dá para saber: o sistema deixa os dois registrarem.
    static func doSistema(_ t: Tecla) -> Bool {
        var l: Unmanaged<CFArray>?; guard CopySymbolicHotKeys(&l) == noErr, let v = l?.takeRetainedValue() as? [[String: Any]] else { return false }
        return v.contains { ($0[kHISymbolicHotKeyEnabled] as? Bool) == true && ($0[kHISymbolicHotKeyCode] as? Int) == Int(t.codigo) && (($0[kHISymbolicHotKeyModifiers] as? Int) ?? 0) & 0x1B00 == Int(t.modos) }
    }
}
