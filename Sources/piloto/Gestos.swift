import AirCore
import AppKit
import Carbon.HIToolbox
import Nucleo
import OSLog
import SwiftUI

private let diario = Logger(subsystem: "local.piloto.macos", category: "uso")

/// Os atalhos da roda, no sentido do relógio a partir do alto.
enum AtalhoMao: Int, CaseIterable {
    case janelas, avancar, proxima, doApp, mesa, trocar, anterior, voltar
    var nome: String { switch self { case .janelas: "Janelas"; case .avancar: "Avançar"; case .proxima: "Próxima mesa"; case .doApp: "Janelas do app"; case .mesa: "Mostrar mesa"; case .trocar: "Trocar de app"; case .anterior: "Mesa anterior"; case .voltar: "Voltar" } }
    var icone: String { switch self { case .janelas: "rectangle.3.group"; case .avancar: "chevron.right"; case .proxima: "arrow.right.to.line"; case .doApp: "macwindow.on.rectangle"; case .mesa: "menubar.dock.rectangle"; case .trocar: "arrow.left.arrow.right"; case .anterior: "arrow.left.to.line"; case .voltar: "chevron.left" } }
    static let meio: CGFloat = 40
    /// Para onde a mão aponta. Perto do centro não escolhe nada.
    static func em(_ p: CGPoint, centro c: CGPoint) -> AtalhoMao? {
        let x = Double(p.x - c.x), y = Double(p.y - c.y); guard hypot(x, y) >= meio else { return nil }
        let n = Double(allCases.count), v = (atan2(x, -y) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        return AtalhoMao(rawValue: Int((v * n).rounded()) % allCases.count)
    }
}

/// A mão no lugar do mouse: câmera, leitura da mão, motor do AirControl e ponteiro.
/// Só funciona depois de ligado, e a câmera fica aberta só enquanto ele está ligado.
@MainActor final class Gestos {
    enum Pausa: String { case tela = "Em pausa: tela bloqueada", camera = "Em pausa: a câmera está em outra função", teclado = "Em pausa enquanto você digita", mouse = "Em pausa: você está no mouse" }
    private(set) var ligado = false
    private(set) var pausa: Pausa?
    private(set) var estado = CursorVisualState.idle
    var travado: Bool { motor.isLocked }
    var aoFalhar: (String) -> Void = { _ in }, aoEscurecer: () -> Void = {}, aoPedirFim: () -> Void = {}
    /// Quanto a mão andou: uma tarefa em curso espera, como quando você pega o mouse.
    var aoMexer: (CGFloat) -> Void = { _ in }
    /// A câmera está com os corvos ou olhando algo para você.
    var ocupada: () -> Bool = { Camera.uma.ligada }
    // Trocados nos testes, que não podem mexer no Mac.
    var mandar: (GestureEvent) -> Void = { CursorController.dispatch($0) }
    var mover: (CGPoint, Bool) -> Void = { p, arrasta in arrasta ? CursorController.leftMouseDragged(to: p) : CursorController.moveCursor(to: p) }
    var rolar: (Double, Double) -> Void = { CursorController.scroll(deltaX: $0, deltaY: $1) }
    var fazer: (AtalhoMao) -> Void = { _ in }
    var onde: () -> CGPoint = { CursorController.currentMouseLocationCG() }
    var ensaio = false
    /// Tudo de verdade (anel, roda, relógio, vigias), menos a câmera e as ações.
    var semCamera = false

    /// Segurar o punho 1,3 s trava: com 0,9 s travava sem querer.
    nonisolated static let config = MouseHandConfig(doubleClickWindow: max(NSEvent.doubleClickInterval, 0.48), enableTripleDipDictation: false, fistLockHoldDuration: 1.3)
    /// O guia olha a mão antes do ponteiro. Devolve true enquanto mede: o ponteiro fica parado.
    var olhar: ((HandFrame?, Double) -> Bool)? { didSet { if olhar != nil { largar() } } }
    var aoClicar: (CGPoint) -> Void = { _ in }
    private(set) var escuro = false
    private var motor = MouseHandEngine(config: Gestos.config)
    func calibrar(_ c: Calibragem?) {
        motor.config = c?.config(Self.config) ?? Self.config; motor.setStillnessRadius(c?.tremor ?? 0.0012); if let c { motor.seedIndexBaseline(c.perfil.restingIndexRatio) }
    }
    private let captura = CameraCaptureService(), fisico = PhysicalInputMonitor()
    private var medindo = false, capturando = false, vez = 0, ronda: Task<Void, Never>?, teclas: Any?, avisos: [(NotificationCenter, NSObjectProtocol)] = [], telaFora = false, avisou = false
    private var alvo: CGPoint?, mostrado: CGPoint?, postado: CGPoint?, arrastando = false, centro: CGPoint?, origem: CGPoint?
    private var desejada = CGVector.zero, veloz = CGVector.zero, restoX = 0.0, restoY = 0.0, ultTique = 0.0, ultMao = -99.0, ultTecla = -99.0, lento = false
    private var relogio: CADisplayLink?, appAgora: NSRunningApplication?, appAntes: NSRunningApplication?
    private let mira = Mira(), roda = Roda()

    /// Uma frase para o menu.
    var resumo: String {
        guard ligado else { return "A sua mão move o ponteiro, pela câmera" }; if let p = pausa { return p.rawValue }
        return travado ? "Travado. Segure o punho fechado para voltar" : "Abaixe o indicador para clicar; punho fechado pausa"
    }

    func ligar() {
        guard !ligado else { return }; ligado = true; avisou = false; escuro = false; ultMao = agora; calibrar(ensaio ? nil : Calibragem.guardada); _ = motor.setLocked(false); CursorMapper.setAllowsSecondaryDisplays(true); semear()
        guard !ensaio else { capturando = true; return }
        if !semCamera { fazer = { [weak self] in self?.executar($0) } }; let vigia = fisico.start(); diario.notice("gestos: vigia do mouse=\(vigia, privacy: .public)")
        teclas = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard e.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return } // o que nós digitamos não conta
            let esc = e.keyCode == 53, fim = esc && e.modifierFlags.contains([.control, .option]); MainActor.assumeIsolated { self?.tecla(esc: esc, fim: fim) }
        }
        let d = DistributedNotificationCenter.default(), w = NSWorkspace.shared.notificationCenter
        func ao(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor (Notification) -> Void) { avisos.append((c, c.addObserver(forName: n, object: nil, queue: .main) { x in nonisolated(unsafe) let x = x; MainActor.assumeIsolated { f(x) } })) }
        ao(d, .init("com.apple.screenIsLocked")) { [weak self] _ in self?.tela(fora: true) }; ao(d, .init("com.apple.screenIsUnlocked")) { [weak self] _ in self?.tela(fora: false) }
        ao(w, NSWorkspace.didActivateApplicationNotification) { [weak self] n in
            guard let self, let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, a.processIdentifier != getpid(), a.activationPolicy == .regular, a != self.appAgora else { return }; self.appAntes = self.appAgora; self.appAgora = a
        }
        appAgora = NSWorkspace.shared.frontmostApplication; appAntes = nil
        CameraDividida.soltar = { [captura, weak self] in captura.stopAndWait(); Task { @MainActor in self?.cedeu() } }
        ronda = Task { while !Task.isCancelled { conferir(); try? await Task.sleep(for: .milliseconds(500)) } }
    }
    func desligar() {
        guard ligado else { return }; ligado = false; ronda?.cancel(); ronda = nil; CameraDividida.soltar = nil; fechar(); pausa = nil
        if let t = teclas { NSEvent.removeMonitor(t) }; teclas = nil; avisos.forEach { $0.0.removeObserver($0.1) }; avisos = []; if !ensaio { fisico.stop() }
    }

    private var agora: Double { ProcessInfo.processInfo.systemUptime }
    private func tela(fora: Bool) { telaFora = fora; conferir() }
    private func cedeu() { guard capturando else { return }; fechar(); pausa = .camera }
    /// Abre a câmera quando ela está livre e a solta quando alguém precisa dela.
    private func conferir() {
        guard ligado else { return }
        guard AXIsProcessTrusted() else { aoFalhar("a Acessibilidade foi desligada"); return }
        let motivo: Pausa? = telaFora ? .tela : ocupada() ? .camera : nil
        if let m = motivo { if capturando { fechar() }; pausa = m } else if !capturando { pausa = nil; abrir() }
    }
    private func abrir() {
        capturando = true; vez += 1; let n = vez; lento = false; semear(); diario.notice("gestos: câmera aberta")
        captura.setReducedRate(false)
        if !semCamera { captura.start(deviceID: Self.camera()) { [weak self] e in Task { @MainActor in self?.luz(e) } } onInterruption: { [weak self] m in
            Task { @MainActor in guard let self, self.vez == n, self.capturando else { return }; diario.error("gestos: \(m, privacy: .public)"); self.aoFalhar("a câmera parou") }
        } onFrame: { [weak self] f, _, _ in
            let t = f?.timestamp ?? ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async { MainActor.assumeIsolated { guard let self, self.vez == n else { return }; self.receber(f, t) } }
        } }
        let t = Tique { [weak self] in self?.tique(ProcessInfo.processInfo.systemUptime) }
        relogio = NSScreen.screens.first?.displayLink(target: t, selector: #selector(Tique.bater)); relogio?.preferredFrameRateRange = .init(minimum: 60, maximum: 120, preferred: 120); relogio?.add(to: .main, forMode: .common)
    }
    private static func camera() -> String? { CameraCaptureService.availableCameras().first { !$0.isExternal }?.id ?? CameraCaptureService.availableCameras().first?.id }
    private func fechar() { guard capturando else { return }; capturando = false; vez += 1; relogio?.invalidate(); relogio = nil; if !ensaio { captura.stop() }; largar(); diario.notice("gestos: câmera fechada") }
    private func luz(_ e: Bool) { guard ligado else { return }; escuro = e; if e, !avisou, olhar == nil { avisou = true; aoEscurecer() } }

    /// Termina o que estava no meio: solta o que arrastava, fecha a roda e para de rolar.
    private func largar() {
        for e in motor.reset() { tratar(e) }
        if centro != nil { fecharRoda() }; arrastando = false; parar(); estado = .idle; mira.sumir()
    }
    private func semear() { let p = onde(); alvo = p; mostrado = p; postado = p; motor.seedCursor(p) }
    private func parar() { desejada = .zero; veloz = .zero; restoX = 0; restoY = 0 }
    func tecla(esc: Bool, fim: Bool) {
        if fim { aoPedirFim(); return }; if !CursorController.postedSyntheticKey() { ultTecla = agora }
        if esc, centro != nil { _ = motor.cancelOpenWheel(); fecharRoda() }
    }

    func receber(_ f: HandFrame?, _ t: Double) {
        guard ligado, capturando else { return }; let n = ensaio ? t : agora; if f != nil { ultMao = n }
        // Sem mão à vista, lê menos imagens: gasta um terço.
        let some = n - ultMao > 3, devagar = motor.isLocked || some; if devagar != lento { lento = devagar; captura.setReducedRate(devagar) }; if let r = relogio, r.isPaused != some { r.isPaused = some; ultTique = 0 }
        if olhar?(f, t) == true { if !medindo { medindo = true; largar() }; return }; if medindo { medindo = false; semear() }
        let p: Pausa? = n - ultTecla < 1 ? .teclado : !ensaio && (fisico.secondsSinceLastPhysicalInput().map { $0 < 1 } ?? false) ? .mouse : nil
        if p != pausa { pausa = p; if p != nil { largar() } else { semear() } }
        guard p == nil else { return }
        let u = motor.process(frame: f, displayBounds: ensaio ? CGRect(x: 0, y: 0, width: 1200, height: 800) : CursorMapper.mainDisplayBounds(), seedCursor: mostrado ?? onde(), timestamp: t)
        desejada = motor.targetScrollVelocity; let viva = (f != nil || motor.isBridgingMissingHand) && u.visualState != .idle; estado = u.visualState
        if viva { if let c = u.cursorPosition { alvo = c } }
        u.events.forEach(tratar)
        guard viva else { if centro != nil { fecharRoda() }; arrastando = false; parar(); mira.sumir(); return }
        mira.estado(estado, sobe: desejada.dy, trava: u.progress)
    }
    private func tratar(_ e: GestureEvent) {
        switch e {
        case .leftDragBegan(let p): arrastando = true; mostrado = p; mandar(e); aoMexer(1000)
        case .leftDragMoved: arrastando = true
        case .leftDragEnded(let p): arrastando = false; mostrado = p; mandar(e)
        case .leftClick(let p), .leftDoubleClick(let p), .rightClick(let p): parar(); mostrado = p; postado = p; mandar(e); aoMexer(1000); diario.notice("gestos: clique"); aoClicar(p)
        case .radialMenuOpened(let p):
            parar(); origem = p; let c = roda.abrir(em: p, ensaio: ensaio); centro = c; mostrado = c; alvo = c; if hypot(c.x - p.x, c.y - p.y) > 0.5 { motor.recenterOpenWheel(at: c) }
        case .radialMenuMoved(let p): if let c = centro { roda.escolher(AtalhoMao.em(p, centro: c)) }
        case .radialMenuCommitted(let p): let a = centro.flatMap { AtalhoMao.em(p, centro: $0) }; fecharRoda(); if let a { diario.notice("gestos: \(a.nome, privacy: .public)"); aoMexer(1000); fazer(a) }
        case .radialMenuCancelled: fecharRoda()
        case .lockStateChanged(let v): parar(); if !v { captura.resetHandTracking() }; diario.notice("gestos travado=\(v, privacy: .public)")
        case .scroll, .dictationTrigger: break // a rolagem sai do relógio, mais lisa; ditado não precisa: ele já ouve
        }
    }
    private func fecharRoda() { roda.fechar(); centro = nil; if let o = origem { mostrado = o; alvo = o; postado = o }; origem = nil }

    /// A cada quadro da tela (60 ou 120 por segundo): a câmera dá só 30 pontos, e o ponteiro não pode andar aos saltos.
    func tique(_ t: Double) {
        guard ligado, capturando, pausa == nil, !medindo else { return }; let dt = ultTique > 0 ? min(max(t - ultTique, 1 / 240), 0.05) : 1 / 120; ultTique = t
        if estado == .clutched || estado == .locked {
            parar(); let p = onde(); if !CursorController.recentlyPostedSyntheticEvent(), let m = mostrado, hypot(p.x - m.x, p.y - m.y) > 3 { mostrado = p; alvo = p; postado = p; motor.seedCursor(p) }
            mira.ir(mostrado ?? p); return
        }
        let quer = estado == .scrolling ? desejada : .zero, k: CGFloat = quer == .zero ? 0.28 : 0.22
        veloz.dx += (quer.dx - veloz.dx) * k; veloz.dy += (quer.dy - veloz.dy) * k
        if abs(veloz.dx) < 8, quer.dx == 0 { veloz.dx = 0; restoX = 0 }; if abs(veloz.dy) < 8, quer.dy == 0 { veloz.dy = 0; restoY = 0 }
        if veloz != .zero { restoX += Double(veloz.dx) * dt; restoY += Double(veloz.dy) * dt; let x = restoX.rounded(.towardZero), y = restoY.rounded(.towardZero); if x != 0 || y != 0 { restoX -= x; restoY -= y; rolar(x, y); aoMexer(CGFloat(abs(x) + abs(y))) } }
        guard let a = alvo else { return }; let m = mostrado ?? a, d = hypot(a.x - m.x, a.y - m.y), f = CGFloat(1 - exp(-dt / 0.013))
        let p = d < 0.35 ? a : CGPoint(x: m.x + (a.x - m.x) * f, y: m.y + (a.y - m.y) * f); mostrado = p
        guard ![.idle, .scrolling, .radialMenu].contains(estado) else { if estado == .scrolling { mira.ir(p) }; return }
        mira.ir(p); let andou = postado.map { hypot(p.x - $0.x, p.y - $0.y) } ?? 1
        if andou >= 0.25 { mover(p, arrastando); postado = p; aoMexer(andou) }
    }

    private func executar(_ a: AtalhoMao) {
        switch a {
        case .janelas: CursorController.openMissionControl()
        case .doApp: CursorController.postKeyCombo(keyCode: 125, flags: .maskControl)
        case .anterior: CursorController.postKeyCombo(keyCode: 123, flags: .maskControl)
        case .proxima: CursorController.postKeyCombo(keyCode: 124, flags: .maskControl)
        case .mesa: CursorController.postKeyCombo(keyCode: 103, flags: [])
        case .trocar: if let u = appAntes.flatMap({ $0.isTerminated ? nil : $0.bundleURL }) { NSWorkspace.shared.openApplication(at: u, configuration: .init()) } else { CursorController.postKeyCombo(keyCode: 48, flags: .maskCommand) }
        case .voltar: CursorController.postKeyCombo(keyCode: Self.codigo("[") ?? 33, flags: .maskCommand)
        case .avancar: CursorController.postKeyCombo(keyCode: Self.codigo("]") ?? 30, flags: .maskCommand)
        }
    }
    /// Em que tecla está este sinal no teclado de quem usa: no ABNT2, [ e ] não ficam onde ficam no americano.
    static func codigo(_ sinal: String) -> CGKeyCode? {
        guard let f = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let d = TISGetInputSourceProperty(f, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let dados = Unmanaged<CFData>.fromOpaque(d).takeUnretainedValue() as Data
        return dados.withUnsafeBytes { b in
            guard let l = b.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<128).first { k in
                var mortas: UInt32 = 0, n = 0, c = [UniChar](repeating: 0, count: 4)
                return UCKeyTranslate(l, UInt16(k), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &mortas, 4, &n, &c) == noErr && n == 1 && String(utf16CodeUnits: c, count: 1) == sinal
            }.map(CGKeyCode.init)
        }
    }
}
private final class Tique: NSObject { let f: @MainActor () -> Void; init(_ f: @escaping @MainActor () -> Void) { self.f = f }; @MainActor @objc func bater() { f() } }

@MainActor private func painelSolto(_ lado: CGFloat) -> NSPanel {
    let j = NSPanel(contentRect: .init(x: 0, y: 0, width: lado, height: lado), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    j.level = .popUpMenu; j.isOpaque = false; j.backgroundColor = .clear; j.ignoresMouseEvents = true; j.hidesOnDeactivate = false; j.hasShadow = false; j.sharingType = .readOnly
    j.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; j.setAccessibilityElement(false); return j
}
/// Do alto da tela principal (como o ponteiro) para o canto de baixo (como as janelas).
@MainActor private func origemDaJanela(_ p: CGPoint, _ lado: CGFloat) -> NSPoint { .init(x: p.x - lado / 2, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y - lado / 2) }

/// O anel em volta do ponteiro: mostra que a mão está no comando e o que ela está fazendo.
@MainActor private final class Mira {
    final class Modelo: ObservableObject { @Published var estado = CursorVisualState.tracking; @Published var sobe = 0; @Published var trava = 0.0 }
    private let m = Modelo(); private var j: NSPanel?
    func estado(_ e: CursorVisualState, sobe v: CGFloat, trava: Double) { let k = e == .clutched || e == .locked ? trava : 0; if m.trava != k { m.trava = k };  if m.estado != e { m.estado = e }; let s = v > 25 ? 1 : v < -25 ? -1 : 0; if m.sobe != s { m.sobe = s }; if e == .radialMenu { sumir() } }
    func ir(_ p: CGPoint) {
        let j = self.j ?? { let j = painelSolto(72); j.contentView = NSHostingView(rootView: ViaMira(m: m)); return j }(); self.j = j
        j.setFrameOrigin(origemDaJanela(p, 72)); if !j.isVisible { j.orderFrontRegardless() }
    }
    func sumir() { if j?.isVisible == true { j?.orderOut(nil) } }
    struct ViaMira: View { @ObservedObject var m: Modelo; var body: some View { VistaMira(estado: m.estado, sobe: m.sobe, trava: m.trava) } }
}
struct VistaMira: View {
    let estado: CursorVisualState; var sobe = 0, trava = 0.0
    @Environment(\.accessibilityReduceMotion) private var calmo
    private var clicou: Bool { [.leftPinched, .leftClicked, .doubleClicked, .dragging].contains(estado) }
    var body: some View {
        let parado = estado == .clutched || estado == .locked
        ZStack {
            // Parado ou rolando, o miolo escurece: precisa aparecer também sobre uma página branca.
            Circle().fill(parado || estado == .scrolling ? Tinta.fundo.opacity(0.62) : Tinta.lilas.opacity(clicou ? 0.45 : 0.10))
            Circle().inset(by: -1).strokeBorder(Tinta.fundo.opacity(0.5), lineWidth: 1)
            Circle().strokeBorder(parado ? AnyShapeStyle(Tinta.nevoa.opacity(0.7)) : AnyShapeStyle(LinearGradient(colors: [Tinta.orquidea, Tinta.lilas], startPoint: .topLeading, endPoint: .bottomTrailing)), style: .init(lineWidth: clicou ? 4 : 2.5, dash: estado == .clutched ? [4, 4] : []))
            if parado, trava > 0 { Circle().inset(by: 2).trim(from: 0, to: trava).stroke(Tinta.orquidea, style: .init(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)) }
            if estado == .scrolling { VStack(spacing: 14) { Image(systemName: "chevron.up").opacity(sobe > 0 ? 1 : 0.35); Image(systemName: "chevron.down").opacity(sobe < 0 ? 1 : 0.35) }.font(.system(size: 11, weight: .bold)).foregroundStyle(.white) }
        }
        .frame(width: clicou ? 30 : 42, height: clicou ? 30 : 42).shadow(color: .black.opacity(0.55), radius: 3)
        .overlay(alignment: .bottomTrailing) { if estado == .locked { Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).padding(5).background(Tinta.fundo, in: Circle()).offset(x: 8, y: 8) } }
        .frame(width: 72, height: 72).animation(calmo ? nil : .easeOut(duration: 0.1), value: clicou)
    }
}

/// A roda de atalhos: junte polegar e indicador, aponte, solte.
@MainActor private final class Roda {
    final class Modelo: ObservableObject { @Published var atalho: AtalhoMao? }
    private let m = Modelo(); private var j: NSPanel?
    /// Devolve o centro de verdade: perto da borda ela entra na tela.
    func abrir(em p: CGPoint, ensaio: Bool) -> CGPoint {
        m.atalho = nil; guard !ensaio else { return p }; let l = VistaRoda.lado, j = self.j ?? { let j = painelSolto(l); j.contentView = NSHostingView(rootView: ViaRoda(m: m)); return j }(); self.j = j
        let t = NSScreen.screens.map { s in CGRect(x: s.frame.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - s.frame.maxY, width: s.frame.width, height: s.frame.height) }.first { $0.contains(p) } ?? CursorMapper.mainDisplayBounds()
        let c = CGPoint(x: min(max(p.x, t.minX + l / 2), t.maxX - l / 2), y: min(max(p.y, t.minY + l / 2), t.maxY - l / 2)); j.setFrameOrigin(origemDaJanela(c, l)); j.orderFrontRegardless(); return c
    }
    func escolher(_ a: AtalhoMao?) { if m.atalho != a { m.atalho = a } }
    func fechar() { j?.orderOut(nil); m.atalho = nil }
    struct ViaRoda: View { @ObservedObject var m: Modelo; var body: some View { VistaRoda(atalho: m.atalho) } }
}
private struct Fatia: Shape {
    let meio: Double, abre: Double
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), a = Angle(degrees: meio - abre / 2 - 90), b = Angle(degrees: meio + abre / 2 - 90); var p = Path()
        p.addArc(center: c, radius: r.width / 2 - 5, startAngle: a, endAngle: b, clockwise: false); p.addArc(center: c, radius: 58, startAngle: b, endAngle: a, clockwise: true); p.closeSubpath(); return p
    }
}
struct VistaRoda: View {
    static let lado: CGFloat = 380
    let atalho: AtalhoMao?
    var body: some View {
        ZStack {
            Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.45)).clipShape(Circle())
            if let a = atalho { Fatia(meio: Double(a.rawValue) * 45, abre: 43).fill(Tinta.lilas.opacity(0.42)) }
            ForEach(AtalhoMao.allCases, id: \.rawValue) { a in
                let g = Double(a.rawValue) * .pi / 4, sim = a == atalho
                VStack(spacing: 5) { Image(systemName: a.icone).font(.system(size: 21, weight: .medium)).frame(height: 24); Text(a.nome).font(.system(size: 12, weight: sim ? .semibold : .regular)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                    .frame(width: 74).foregroundStyle(.white.opacity(sim || atalho == nil ? 1 : 0.72)).offset(x: 122 * sin(g), y: -122 * cos(g))
            }
            Text(atalho == nil ? "Aponte" : "Solte").font(.system(size: 14, weight: .medium)).foregroundStyle(Tinta.nevoa).frame(width: 92, height: 92).background(Tinta.fundo.opacity(0.85), in: Circle()).overlay(Circle().strokeBorder(Tinta.lilas.opacity(0.4), lineWidth: 1))
            Circle().strokeBorder(Tinta.lilas.opacity(0.45), lineWidth: 1)
        }.padding(10).frame(width: Self.lado, height: Self.lado)
    }
}
