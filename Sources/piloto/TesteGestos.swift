import AirCore
import CoreGraphics
import Foundation

import AppKit

private enum Pose { case aberta, indicador, pinca, rola, punho }
private func mao(_ t: Double, _ p: Pose, x: Double = 0.5, y: Double = 0.5) -> HandFrame {
    let e = 0.25; func j(_ dx: Double, _ dy: Double) -> HandJoint { HandJoint(x: x + dx * e, y: y + dy * e, confidence: 0.95) }
    let fecha = p == .punho, dois = p == .rola, ind = fecha ? 0.1 : p == .indicador ? -0.06 : -0.65
    var v: [HandJointName: HandJoint] = [.wrist: j(0, 1), .indexMCP: j(-0.16, 0), .indexPIP: j(-0.16, -0.34), .indexTip: j(-0.16, ind), .middleMCP: j(0, 0), .middlePIP: j(0, -0.36), .middleTip: j(0, fecha ? 0.05 : -0.8),
        .ringMCP: j(0.16, 0), .ringPIP: j(0.16, -0.32), .ringTip: j(0.16, fecha || dois ? 0.05 : -0.72), .littleMCP: j(0.32, 0.04), .littlePIP: j(0.32, -0.24), .littleTip: j(0.32, fecha || dois ? 0.12 : -0.45), .thumbTip: j(-0.75, 0.2)]
    if p == .pinca { v[.indexTip] = j(-0.4, -0.3); v[.thumbTip] = j(-0.42, -0.27) }
    return HandFrame(timestamp: t, joints: v, inferenceDurationMs: 1)
}

/// Uma mão desenhada por números passa pelo caminho inteiro. Nada chega ao ponteiro de verdade.
@MainActor func testarGestos(_ ver: (Bool, String) -> Void) {
    struct Saiu { var e: [GestureEvent] = [], foi: [CGPoint] = [], rolou = 0.0, feito: [AtalhoMao] = [], mexeu = 0.0 }
    func novo() -> (Gestos, () -> Saiu, (Pose?, Double, (Double) -> (Double, Double)) -> Void) {
        let g = Gestos(); g.ensaio = true; final class Caixa { var s = Saiu(), t = 100.0 }; let c = Caixa()
        g.onde = { CGPoint(x: 600, y: 400) }; g.mandar = { c.s.e.append($0) }; g.mover = { p, _ in c.s.foi.append(p) }; g.rolar = { _, y in c.s.rolou += y }; g.fazer = { c.s.feito.append($0) }; g.aoMexer = { c.s.mexeu += $0 }; g.ligar()
        return (g, { c.s }, { p, dura, onde in let ini = c.t; while c.t - ini < dura { let (x, y) = onde((c.t - ini) / dura); g.receber(p.map { mao(c.t, $0, x: x, y: y) }, c.t); for k in 1...4 { g.tique(c.t + Double(k) / 120) }; c.t += 1 / 30 } })
    }
    let fixa: (Double) -> (Double, Double) = { _ in (0.5, 0.5) }
    var (g, s, faz) = novo()
    faz(.aberta, 0.3, fixa); let parada = s().foi.count; faz(.aberta, 0.5) { (0.5 + 0.08 * $0, 0.5) }
    ver(parada <= 2 && s().foi.last.map { $0.x > 640 } == true && s().e.isEmpty && s().mexeu > 40, "gestos: mão aberta move o ponteiro e não clica")
    let passos = zip(s().foi, s().foi.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }; ver((passos.max() ?? 999) < 90, "gestos: o ponteiro não pula")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.indicador, 0.13, fixa); faz(.aberta, 0.4, fixa)
    ver(s().e.count == 1 && { if case .leftClick(let p)? = s().e.first { hypot(p.x - 600, p.y - 400) < 6 } else { false } }(), "gestos: abaixar o indicador clica onde o ponteiro estava")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.indicador, 0.6, fixa); faz(.indicador, 0.4) { (0.5 + 0.05 * $0, 0.5) }
    let segurou = s().e.contains { if case .leftDragBegan = $0 { true } else { false } }; g.desligar()
    ver(segurou && { if case .leftDragEnded? = s().e.last { true } else { false } }(), "gestos: segurar arrasta, e desligar no meio solta o botão")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.pinca, 0.5, fixa); let abriu = g.estado == .radialMenu; faz(.pinca, 0.5) { (0.5 + 0.1 * $0, 0.5) }; faz(.aberta, 0.4) { _ in (0.6, 0.5) }
    ver(abriu && s().feito == [.proxima] && s().e.isEmpty, "gestos: pinça para a direita escolhe a próxima mesa (\(s().feito), \(s().e.count) cliques)")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.pinca, 0.5, fixa); faz(.aberta, 0.4, fixa); ver(s().feito.isEmpty && s().e.isEmpty, "gestos: soltar no meio da roda não faz nada")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.pinca, 0.4, fixa); g.tecla(esc: true, fim: false); faz(.pinca, 0.4) { (0.5 + 0.1 * $0, 0.5) }; faz(.aberta, 0.3) { _ in (0.6, 0.5) }; ver(s().feito.isEmpty, "gestos: Esc fecha a roda")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); faz(.rola, 0.3, fixa); faz(.rola, 0.6) { (0.5, 0.5 + 0.08 * min(1, $0 * 3)) }; let desce = s().rolou; faz(.aberta, 0.5) { _ in (0.5, 0.58) }; let fim = s().rolou; faz(.aberta, 0.3) { _ in (0.5, 0.58) }
    ver(desce < -50 && s().rolou == fim && s().e.isEmpty, "gestos: dois dedos para baixo descem a página, e param (\(Int(desce)))")
    (g, s, faz) = novo(); faz(.aberta, 0.4, fixa); let antes = s().foi.count; faz(.punho, 0.5) { (0.5 + 0.1 * $0, 0.5) }; let pausou = s().foi.count == antes; faz(.punho, 1.1, fixa); let travou = g.travado; faz(.aberta, 0.6) { (0.5 + 0.1 * $0, 0.5) }; let quieto = s().foi.count == antes; faz(.punho, 1.2, fixa); faz(.aberta, 0.6) { (0.5 + 0.1 * $0, 0.5) }
    ver(pausou && travou && quieto && !g.travado && s().foi.count > antes && s().e.isEmpty, "gestos: punho pausa, segurado trava e destrava")
    (g, s, faz) = novo(); var saiu = false; g.aoPedirFim = { saiu = true }; g.tecla(esc: true, fim: true); ver(saiu, "gestos: Control, Option e Esc pede para desligar")
    (g, s, faz) = novo(); faz(.aberta, 0.3, fixa); g.desligar(); let n = s().foi.count; faz(.aberta, 0.4) { (0.5 + 0.1 * $0, 0.5) }; faz(.indicador, 0.2, fixa); faz(.aberta, 0.2, fixa); ver(s().foi.count == n && s().e.isEmpty, "gestos: desligado, a mão não faz nada")
    let c = CGPoint(x: 100, y: 100); ver(AtalhoMao.em(.init(x: 100, y: 20), centro: c) == .janelas && AtalhoMao.em(.init(x: 20, y: 100), centro: c) == .anterior && AtalhoMao.em(.init(x: 40, y: 40), centro: c) == .voltar && AtalhoMao.em(.init(x: 110, y: 100), centro: c) == nil, "gestos: a roda segue a direção da mão")
}

/// O guia mede uma mão simulada, e o que ele aprendeu tem de servir àquela mão.
@MainActor func testarCalibragem(_ ver: (Bool, String) -> Void) {
    /// descanso: indicador parado; fundo: indicador no clique; anda: quanto a mão atravessa; treme: ruído por ponto.
    struct Mao { var descanso = 0.92, fundo = 0.66, anda = 0.22, treme = 0.0, pinca = 0.10 }
    var semente: UInt64 = 7
    func ruido() -> Double { semente = semente &* 6364136223846793005 &+ 1442695040888963407; return Double(semente >> 33) / Double(1 << 31) * 2 - 1 }
    func quadro(_ t: Double, _ m: Mao, x: Double = 0.5, indicador: Double? = nil, pinca: Bool = false) -> HandFrame {
        let dx = ruido() * m.treme, dy = ruido() * m.treme, b = mao(t, pinca ? .pinca : .aberta, x: x + dx, y: 0.5 + dy); guard !pinca else { return b }
        var j = b.joints; let w = j[.wrist]!, md = j[.middleTip]!, d = hypot(md.x - w.x, md.y - w.y) * (indicador ?? m.descanso), lado = -0.16 * 0.25
        j[.indexTip] = HandJoint(x: w.x + lado, y: w.y - sqrt(max(d * d - lado * lado, 0)), confidence: 0.95); return HandFrame(timestamp: t, joints: j, inferenceDurationMs: 1)
    }
    func calibrar(_ m: Mao) -> (Medidor, [HandFrame]) {
        var g = Medidor(), t = 10.0, curso: [HandFrame] = []; func passa(_ s: Double, _ f: (Double) -> HandFrame?) { let i = t; while t - i < s { g.ver(f((t - i) / s), t); t += 1 / 30 } }
        passa(1.7) { _ in quadro(t, m) }; for _ in 0..<3 { passa(0.25) { _ in quadro(t, m, indicador: m.fundo) }; passa(0.4) { _ in quadro(t, m) } }; passa(1.1) { _ in quadro(t, m, pinca: true) }
        passa(0.4) { _ in quadro(t, m, x: 0.5 - m.anda / 2) }; passa(4) { k in let f = quadro(t, m, x: 0.5 - m.anda / 2 * cos(k * 4 * .pi)); curso.append(f); return f }; return (g, curso)
    }
    func clica(_ c: Calibragem, _ m: Mao, _ fundo: Double) -> Int {
        let g = Gestos(); g.ensaio = true; var n = 0; g.onde = { .init(x: 600, y: 400) }; g.mandar = { if case .leftClick = $0 { n += 1 } }; g.mover = { _, _ in }; g.ligar(); g.calibrar(c); var t = 50.0
        func passa(_ s: Double, _ i: Double?) { let f = t + s; while t < f { g.receber(quadro(t, m, indicador: i), t); t += 1 / 30 } }; passa(0.6, nil); passa(0.14, fundo); passa(0.5, nil); return n
    }
    let comum = Mao(), (g, _) = calibrar(comum)
    ver(g.passo == .treino && g.resultado != nil, "calibragem: o guia chega ao treino (\(g.passo), \(g.feitas))"); guard let a = g.resultado else { return }
    ver(abs(a.perfil.restingIndexRatio - 0.92) < 0.02 && abs(a.perfil.dippedIndexRatio - 0.66) < 0.03, "calibragem: mede o indicador parado e abaixado")
    ver(clica(a, comum, 0.66) == 1 && clica(a, comum, 0.89) == 0, "calibragem: o clique medido clica, e um tremor do dedo não")
    let raso = Mao(fundo: 0.755), (h, _) = calibrar(raso)
    ver(h.resultado.map { clica($0, raso, 0.755) == 1 } == true, "calibragem: quem abaixa pouco o dedo também clica")
    let (curta, _) = calibrar(Mao(anda: 0.16)), (longa, _) = calibrar(Mao(anda: 0.36))
    ver((curta.resultado?.velocidade ?? 0) > (longa.resultado?.velocidade ?? 9) * 1.3, "calibragem: mão que anda pouco ganha ponteiro mais rápido (\(String(format: "%.2f e %.2f", curta.resultado?.velocidade ?? 0, longa.resultado?.velocidade ?? 0)))")
    for (nome, m) in [("curta", Mao(anda: 0.16)), ("comum", comum), ("longa", Mao(anda: 0.36))] {
        let (k, cs) = calibrar(m); guard let c = k.resultado, let tr = Calibragem.travessias(cs).last, let p = tr.first, let u = tr.last else { ver(false, "calibragem: travessia \(nome)"); continue }
        let dir = u.knuckleBarCentroid()!.x > p.knuckleBarCentroid()!.x; var e = MouseHandEngine(config: c.config(Gestos.config)); e.setStillnessRadius(c.tremor); let x0: CGFloat = dir ? 0 : 1439; e.seedCursor(.init(x: x0, y: 450)); var x = x0
        for f in tr { x = e.process(frame: f, displayBounds: .init(x: 0, y: 0, width: 1440, height: 900), seedCursor: .init(x: x0, y: 450), timestamp: f.timestamp).cursorPosition?.x ?? x }
        let foi = abs(x - x0) / 1440; ver(foi > 0.9 || c.velocidade >= Calibragem.faixa.upperBound - 0.05, "calibragem: uma travessia \(nome) cruza \(Int(foi * 100))% da tela, velocidade \(String(format: "%.2f", c.velocidade))")
    }
    let tremula = Mao(treme: 0.003), (q, _) = calibrar(tremula)
    func deriva(_ c: Calibragem?) -> Double { var e = MouseHandEngine(config: c?.config(Gestos.config) ?? Gestos.config); if let c { e.setStillnessRadius(c.tremor) }; var t = 90.0, u: CGPoint?, soma = 0.0; e.seedCursor(.init(x: 600, y: 400))
        for k in 0..<150 { if let p = e.process(frame: quadro(t, tremula), displayBounds: .init(x: 0, y: 0, width: 1440, height: 900), seedCursor: .init(x: 600, y: 400), timestamp: t).cursorPosition { if k > 30, let u { soma += hypot(p.x - u.x, p.y - u.y) }; u = p }; t += 1 / 30 }; return soma }
    var igual = q.resultado; igual?.tremor = Calibragem.parado.lowerBound; let sem = deriva(igual), com = deriva(q.resultado); ver(com < sem * 0.7 || sem < 2, "calibragem: mão trêmula parada mexe menos o ponteiro (\(Int(sem)) → \(Int(com)) px em 4 s)")
    var vazio = Medidor(); for k in 0..<90 { vazio.ver(nil, Double(k) / 30) }; ver(vazio.passo == .parada && vazio.recado == "Não vejo a sua mão", "calibragem: sem mão, espera e avisa")
    if let d = try? JSONEncoder().encode(a) { ver((try? JSONDecoder().decode(Calibragem.self, from: d)) == a, "calibragem: guarda e lê igual") }
    // Apontar com o indicador não pode travar; o punho inteiro, sim.
    func segurar(_ aponta: Bool) -> Bool { let g = Gestos(); g.ensaio = true; g.onde = { .zero }; g.mover = { _, _ in }; g.mandar = { _ in }; g.ligar(); var t = 20.0
        while t < 23 { var f = mao(t, t < 20.4 ? .aberta : .punho); if aponta, t >= 20.4 { var j = f.joints; j[.indexTip] = mao(t, .aberta).joints[.indexTip]; f = HandFrame(timestamp: t, joints: j, inferenceDurationMs: 1) }; g.receber(f, t); t += 1 / 30 }; return g.travado }
    ver(!segurar(true) && segurar(false), "gestos: apontar com o indicador não trava; o punho inteiro trava")
}

/// A janela do guia de verdade, invisível, com uma mão simulada: do primeiro passo ao último círculo. Não grava nada nem toca no ponteiro.
@MainActor func provarGuia(_ pasta: String) async throws {
    Calibragem.ensaio = true; let g = Gestos(), j = JanelaGestos(); g.ensaio = true; j.ensaio = true; var acoes = 0, t = 10.0; func conta() { if j.e?.m.medindo == true { acoes += 1 } }; g.onde = { .init(x: 600, y: 400) }; g.mover = { _, _ in conta() }; g.mandar = { _ in conta() }; g.rolar = { _, _ in conta() }; g.fazer = { _ in conta() }
    g.ligar(); j.abrir(g); guard let e = j.e, let w = j.janela, let v = w.contentView else { print("FALHA sem janela"); return }; let p0 = CGEvent(source: nil)?.location ?? .zero, mouse0 = CGEventSource.counterForEventType(.hidSystemState, eventType: .mouseMoved)
    func passa(_ s: Double, _ f: (Double) -> (Pose, Double)) { let i = t; while t - i < s { let (p, x) = f((t - i) / s); g.receber(mao(t, p, x: x), t); for k in 1...4 { g.tique(t + Double(k) / 120) }; t += 1 / 30 } }
    func foto(_ n: String) async throws { try await Task.sleep(for: .milliseconds(250)); v.layoutSubtreeIfNeeded(); if let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); try r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: pasta + "/" + n + ".png")) } }
    passa(1.7) { _ in (.aberta, 0.5) }; passa(0.2) { _ in (.indicador, 0.5) }; try await foto("real1"); print("depois da mão parada: \(e.m.passo)")
    passa(0.4) { _ in (.aberta, 0.5) }; for _ in 0..<3 { passa(0.25) { _ in (.indicador, 0.5) }; passa(0.4) { _ in (.aberta, 0.5) } }; print("depois dos cliques: \(e.m.passo)")
    passa(1.1) { _ in (.pinca, 0.5) }; print("depois da pinça: \(e.m.passo)"); passa(0.5) { _ in (.aberta, 0.39) }; passa(4) { k in (.aberta, 0.5 - 0.11 * cos(k * 4 * .pi)) }
    print("depois do vaivém: \(e.m.passo), velocidade \(String(format: "%.2f", e.velocidade)), ações durante a medida \(acoes)"); try await foto("real4")
    // O centro de cada círculo, achado na própria imagem da janela, e não nas contas do guia.
    let alto = NSScreen.screens.first?.frame.height ?? 0
    for i in 0..<EstadoGuia.quantos {
        try await Task.sleep(for: .milliseconds(150)); v.layoutSubtreeIfNeeded(); guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }; v.cacheDisplay(in: v.bounds, to: r); let k = Double(r.pixelsWide) / v.bounds.width; var a = CGPoint(x: 1e9, y: 1e9), b = CGPoint.zero
        for y in stride(from: 0, to: r.pixelsHigh, by: 2) { for x in stride(from: 0, to: r.pixelsWide, by: 2) { if let c = r.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.redComponent > 0.82, c.greenComponent > 0.5, c.greenComponent < 0.72, c.blueComponent > 0.92 { a.x = min(a.x, Double(x)); a.y = min(a.y, Double(y)); b.x = max(b.x, Double(x)); b.y = max(b.y, Double(y)) } } }
        let m = CGPoint(x: (a.x + b.x) / 2 / k, y: (a.y + b.y) / 2 / k); func clica(_ q: CGPoint) { g.aoClicar(.init(x: w.frame.minX + q.x, y: alto - w.frame.maxY + q.y)) }
        clica(.init(x: m.x + 50, y: m.y)); let errou = e.alvo == i; clica(m); print("círculo \(i + 1) em \(Int(m.x)),\(Int(m.y)), \(Int((b.x - a.x) / k)) pt: fora não conta \(errou), dentro conta \(e.alvo == i + 1)")
    }
    try await Task.sleep(for: .seconds(1)); print("fim: \(e.m.passo), ajuste guardado \(Calibragem.guardada != nil)"); try await foto("real5"); print("janela \(Int(w.frame.width))x\(Int(w.frame.height))")
    j.fechar(); let p1 = CGEvent(source: nil)?.location ?? .zero; print("fechou: \(j.janela == nil && g.olhar == nil), ponteiro real andou \(Int(hypot(p1.x - p0.x, p1.y - p0.y))) px, com \(CGEventSource.counterForEventType(.hidSystemState, eventType: .mouseMoved) &- mouse0) movimentos do mouse físico"); g.desligar()
}

/// O anel e a roda de verdade por uns segundos, sem câmera: o ponteiro não se mexe e nada é clicado.
@MainActor func provarGestos(_ foto: String?) async throws {
    let g = Gestos(); g.semCamera = true; g.ocupada = { false }; var foi = 0, outros = 0, feito: [AtalhoMao] = [], caminho = 0.0, ult: CGPoint?
    g.mandar = { _ in outros += 1 }; g.rolar = { _, _ in outros += 1 }; g.fazer = { feito.append($0) }; g.mover = { p, _ in foi += 1; if let u = ult { caminho += hypot(p.x - u.x, p.y - u.y) }; ult = p }
    let p0 = CGEvent(source: nil)?.location ?? .zero; g.ligar(); let ini = ProcessInfo.processInfo.systemUptime; var r0 = rusage(); getrusage(RUSAGE_SELF, &r0); var pausas: Set<String> = []
    while true {
        let t = ProcessInfo.processInfo.systemUptime, d = t - ini; if d > 4 { break }
        let p: Pose = d < 2 ? .aberta : d < 3.3 ? .pinca : .aberta, x = d < 2 ? 0.5 + 0.04 * sin(d * 3) : d < 2.5 ? 0.5 : 0.5 + 0.1 * min(1, (d - 2.5) / 0.4)
        g.receber(mao(t, p, x: x), t); if let m = g.pausa { pausas.insert(m.rawValue) }
        if let foto, d > 3, d < 3.05, g.estado == .radialMenu { let q = Process(); q.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); q.arguments = ["-x", "-R", "\(Int(p0.x) - 200),\(Int(p0.y) - 200),400,400", foto]; try? q.run() }
        try await Task.sleep(for: .milliseconds(33))
    }
    var r1 = rusage(); getrusage(RUSAGE_SELF, &r1); let cpu = Double(r1.ru_utime.tv_sec - r0.ru_utime.tv_sec + r1.ru_stime.tv_sec - r0.ru_stime.tv_sec) + Double(r1.ru_utime.tv_usec - r0.ru_utime.tv_usec + r1.ru_stime.tv_usec - r0.ru_stime.tv_usec) / 1e6
    let p1 = CGEvent(source: nil)?.location ?? .zero; g.desligar()
    print("movimentos \(foi) em 2 s, \(Int(caminho)) px | roda escolheu \(feito.map(\.nome)) | outras ações \(outros) | pausas \(pausas) | processador \(Int(cpu / 4 * 100))% | ponteiro real andou \(Int(hypot(p1.x - p0.x, p1.y - p0.y))) px")
}
