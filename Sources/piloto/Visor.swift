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
    /// O que os dados deram. A faixa vai de 0 (falha crítica) a 5 (acerto crítico).
    @Published var lance: (total: Int, conta: String, faixa: Int)?
    /// A câmera ao vivo: o dono vê o mesmo que ele.
    @Published var foto: NSImage?
    /// Imagens antigas que ele foi buscar na memória.
    @Published var album: [NSImage] = []
    /// O que a câmera vê está sendo gravado no Histórico.
    @Published var gravando = false
    /// Chegou fala agora: as barras se mexem mesmo com uma resposta na tela.
    @Published var captando = false
    var aberto: Bool { !titulo.isEmpty }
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
    var agir: () -> Void = {}, parar: () -> Void = {}

    var body: some View {
        Group { if e.aberto { aberta } else { recolhida } }
            .background { Tinta.fundo.overlay { if e.aberto { Image(nsImage: Marca.fundo).resizable().scaledToFill() } }.overlay(Tinta.fundo.opacity(e.aberto ? 0.55 : 0)).clipShape(RoundedRectangle(cornerRadius: e.aberto ? 22 : 10, style: .continuous)) }
            .overlay(RoundedRectangle(cornerRadius: e.aberto ? 22 : 10, style: .continuous).strokeBorder(Tinta.lilas.opacity(0.28), lineWidth: 1))
            .fixedSize()
    }
    private var recolhida: some View {
        Barras(fase: e.fase).padding(.horizontal, 12).frame(height: 20).contentShape(Rectangle())
            .help(e.fase == .desligado ? "Parado" : "Ouvindo").accessibilityElement().accessibilityLabel(e.fase == .desligado ? "Paraquedas parado" : "Paraquedas ouvindo")
    }
    private var aberta: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let f = e.foto {
                Image(nsImage: f).resizable().scaledToFit().frame(maxWidth: 380, maxHeight: 280).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topLeading) { if e.gravando { HStack(spacing: 6) { Circle().fill(Tinta.coral).frame(width: 7, height: 7); Text("Gravando").font(.system(size: 11, weight: .medium)).foregroundStyle(.white) }.padding(.horizontal, 9).frame(height: 22).background(.black.opacity(0.55), in: Capsule()).padding(8) } }
                    .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.top, 10).accessibilityLabel("O que a câmera está vendo")
            }
            if !e.album.isEmpty {
                let uma = e.album.count == 1
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: uma ? 1 : 2), spacing: 8) {
                    ForEach(Array(e.album.enumerated()), id: \.offset) { _, f in Image(nsImage: f).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: uma ? 320 : 150).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                }.frame(width: 440).padding(.horizontal, 10).padding(.top, 10).contentShape(Rectangle()).onTapGesture(perform: agir).help("Abrir").accessibilityLabel("Imagem guardada no Histórico")
            }
            linha
        }
    }
    /// O texto aparece sempre inteiro: a cápsula alarga e cresce com a resposta.
    static var teto: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) * 0.6 }
    private var largura: CGFloat { e.titulo.count > 280 ? 460 : 330 }
    private var altura: CGFloat { (e.titulo as NSString).boundingRect(with: NSSize(width: largura, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .medium)]).height }
    private var texto: some View { Text(e.titulo).font(.system(size: 15, weight: .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true) }
    private var linha: some View {
        HStack(alignment: .center, spacing: 12) {
            Barras(fase: e.captando ? .voz : e.fase)
            VStack(alignment: .leading, spacing: 2) {
                if !e.ouvi.isEmpty { Text("“\(e.ouvi)”").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)).lineLimit(1).truncationMode(.head) }
                if altura > Self.teto { // resposta enorme: rola em vez de cortar
                    ScrollView { texto.frame(maxWidth: .infinity, alignment: .leading) }.frame(height: Self.teto).scrollIndicators(.visible)
                } else { texto }
                if let l = e.lance { Text(l.conta).font(.system(size: 13)).foregroundStyle(.white.opacity(0.72)).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
            }.frame(width: largura, alignment: .leading).accessibilityElement(children: .combine)
            if let l = e.lance { Text("\(l.total)").font(.system(size: 40, weight: .bold, design: .serif)).foregroundStyle(l.faixa == 5 ? Tinta.orquidea : l.faixa == 0 ? Tinta.coral : .white).lineLimit(1).fixedSize().padding(.vertical, -6).accessibilityLabel("Total \(l.total)") }
            if let a = e.acao {
                Button(action: agir) { Text(a).font(.system(size: 13, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 30).background(Tinta.de(e.fase), in: Capsule()) }.buttonStyle(.plain)
            }
            if e.fase == .agindo || e.fase == .pergunta { redondo("stop.fill", "Parar (Esc)", parar) }
        }.padding(.leading, 18).padding(.trailing, e.fase == .agindo || e.fase == .pergunta || e.acao != nil ? 10 : 18).padding(.vertical, 10)
    }
    private func redondo(_ icone: String, _ nome: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: icone).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).frame(width: 30, height: 30).background(.white.opacity(0.10), in: Circle()) }
            .buttonStyle(.plain).help(nome).accessibilityLabel(nome)
    }
}

final class PainelFlutuante: NSPanel { override var canBecomeKey: Bool { false } }

/// Janela do visor. Não ativa o Piloto: o app em que você está continua na frente.
@MainActor final class Visor: NSObject, NSWindowDelegate {
    let e = EstadoVisor()
    var aoAgir: () -> Void = {}, aoParar: () -> Void = {}
    private let janela = PainelFlutuante(contentRect: .init(x: 0, y: 0, width: 42, height: 20), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private var vista: NSHostingView<VistaVisor>!, ajustando = false, quieto: Task<Void, Never>?
    func captou() {
        guard e.aberto, e.fase != .agindo else { return }; if !e.captando { e.captando = true }
        quieto?.cancel(); quieto = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled { e.captando = false } }
    }

    override init() {
        super.init()
        vista = NSHostingView(rootView: VistaVisor(e: e, agir: { [weak self] in self?.aoAgir() }, parar: { [weak self] in self?.aoParar() }))
        janela.level = .statusBar; janela.isOpaque = false; janela.backgroundColor = .clear; janela.hasShadow = true; janela.hidesOnDeactivate = false
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; janela.isMovableByWindowBackground = true
        janela.sharingType = .readOnly // aparece em prints e quando a tela é compartilhada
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
    func mostrar(_ s: String, fase: EstadoVisor.Fase, acao: String? = nil, lance: (total: Int, conta: String, faixa: Int)? = nil) {
        e.lance = lance; e.titulo = s; e.fase = fase; e.acao = acao; ajustar()
    }
    var quadro: NSRect { janela.frame }
    /// O ponteiro está em cima: alguém está lendo.
    var lendo: Bool { e.aberto && janela.isVisible && janela.frame.contains(NSEvent.mouseLocation) }
    /// Trabalhando sem dizer nada: só as barras se mexem.
    func calado() { e.lance = nil; e.titulo = ""; e.ouvi = ""; e.acao = nil; e.fase = .agindo; ajustar() }
    func recolher(ouvindo: Bool) { e.lance = nil; e.foto = nil; e.album = []; e.titulo = ""; e.ouvi = ""; e.acao = nil; e.fase = ouvindo ? .ouvindo : .desligado; ajustar() }

    /// Imagens de cada estado, para conferir o desenho sem abrir o app.
    static func retratos(_ pasta: String) throws {
        let longa = "Um paraquedas troca velocidade por arrasto. " + (1...9).map { "Na etapa \($0), o tecido se abre mais um pouco, segura mais ar e a queda fica mais lenta, sem tranco para quem está pendurado." }.joined(separator: " ") + " Fim da resposta."
        let casos: [(String, (EstadoVisor) -> Void)] = [
            ("1-ouvindo", { $0.fase = .ouvindo }), ("2-parado", { $0.fase = .desligado }),
            ("3-agindo", { $0.fase = .agindo; $0.ouvi = "em uma nova aba abra o youtube"; $0.titulo = "Digitando youtube.com…" }),
            ("4-pergunta", { $0.fase = .pergunta; $0.ouvi = "clica ali do lado"; $0.titulo = "Posso clicar em “Apagar conversa”?"; $0.acao = "Fazer" }),
            ("5-pronto", { $0.fase = .pronto; $0.ouvi = "abre um aplicativo de desenho"; $0.titulo = "Abri Freeform, o mais parecido com “aplicativo de desenho”" }),
            ("6-erro", { $0.fase = .erro; $0.titulo = "Entendi, mas falta permitir Gravação de Tela"; $0.acao = "Permitir" }),
            ("7-camera", { $0.gravando = true; $0.fase = .pronto; $0.ouvi = "o que é isso aqui?"; $0.titulo = "Um paraquedas roxo e lilás, com um ponto branco na ponta das cordas."; $0.foto = NSImage(contentsOfFile: ProcessInfo.processInfo.environment["PILOTO_CAMERA"] ?? "") }),
            ("8-memoria", { $0.fase = .pronto; $0.ouvi = "me mostra a foto que eu te mostrei ontem"; $0.titulo = "Este é o paraquedas que você me mostrou ontem, às 17:46."; $0.acao = "Abrir"; $0.album = [NSImage(contentsOfFile: ProcessInfo.processInfo.environment["PILOTO_CAMERA"] ?? "")].compactMap { $0 } }),
            ("11-resposta-longa", { $0.fase = .pronto; $0.ouvi = "me explica como funciona um paraquedas"; $0.titulo = longa }),
            ("9-dados", { $0.fase = .pronto; $0.ouvi = "rola um D20, três D6 e um D4"; $0.titulo = "O aço encontra a brecha"; $0.lance = (21, "D4: 2 · D6: 1 + 2 + 6 · D20: 10", 3); $0.acao = "De novo" }),
            ("10-dado-critico", { $0.fase = .pronto; $0.ouvi = "rola um D20"; $0.titulo = "Acerto crítico"; $0.lance = (20, "O dragão cai. Os bardos já afinam o alaúde.", 5); $0.acao = "De novo" }),
        ]
        for (nome, f) in casos {
            let e = EstadoVisor(); f(e); let r = ImageRenderer(content: VistaVisor(e: e).padding(16).background(Color(white: 0.75))); r.scale = 2
            guard let i = r.cgImage, let d = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) else { continue }
            try d.write(to: URL(fileURLWithPath: pasta).appendingPathComponent(nome + ".png"))
        }
        let quadros = HStack(spacing: 0) { ForEach([0.08, 0.3, 0.55, 0.8], id: \.self) { t in let e = EstadoVisor(); let _ = (e.fase = .ouvindo)
            ZStack { VistaOnda(base: CGSize(width: 42, height: 20), parada: t); VistaVisor(e: e) }.frame(width: 390, height: 370) } }
        let r = ImageRenderer(content: quadros.background(Color(white: 0.92))); r.scale = 1
        if let i = r.cgImage { try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: pasta).appendingPathComponent("12-estalo.png")) }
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
/// Dois anéis que saem da cápsula: "ouvi o seu estalo". Deixa o clique passar e some em meio segundo.
@MainActor final class Onda {
    static let lado: CGFloat = 340, dura = 0.6
    private var janela: NSPanel?, sumir: Task<Void, Never>?
    func soltar(em q: NSRect) {
        let j = janela ?? { let j = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            j.level = .statusBar; j.isOpaque = false; j.backgroundColor = .clear; j.ignoresMouseEvents = true; j.hidesOnDeactivate = false; j.hasShadow = false; j.sharingType = .readOnly
            j.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; j.setAccessibilityElement(false); return j }(); janela = j
        let w = q.width + Self.lado, h = q.height + Self.lado
        j.contentView = NSHostingView(rootView: VistaOnda(base: q.size)); j.setFrame(.init(x: q.midX - w / 2, y: q.midY - h / 2, width: w, height: h), display: true); j.orderFrontRegardless()
        sumir?.cancel(); sumir = Task { try? await Task.sleep(for: .seconds(Self.dura + 0.1)); if !Task.isCancelled { j.orderOut(nil); j.contentView = nil } }
    }
}
struct VistaOnda: View {
    let base: CGSize; var parada: Double?
    @Environment(\.accessibilityReduceMotion) private var calmo
    @State private var inicio = Date()
    private func anel(_ atraso: Double, _ t: Double) -> some View {
        let p = max(0, min(1, (t - atraso) / (1 - atraso))), abre = calmo ? 10 : 10 + (Onda.lado - 30) * (1 - pow(1 - p, 3))
        return RoundedRectangle(cornerRadius: (base.height + abre) / 2, style: .continuous).strokeBorder(LinearGradient(colors: [Tinta.orquidea, Tinta.lilas], startPoint: .leading, endPoint: .trailing), lineWidth: 5 - 3.5 * p)
            .shadow(color: Tinta.lilas.opacity(0.9), radius: 10).frame(width: base.width + abre, height: base.height + abre).opacity(p <= 0 ? 0 : (1 - p) * 1.4)
    }
    var body: some View {
        TimelineView(.animation(paused: parada != nil)) { q in
            let t = parada ?? max(0.01, q.date.timeIntervalSince(inicio) / Onda.dura)
            ZStack { anel(0, t); anel(0.22, t) }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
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
    enum Qual: UInt32 { case ouvir = 2 }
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
