import AirCore
import AppKit
import Nucleo
import SwiftUI

/// Uma mão desenhada com traços grossos. Serve ao exemplo, à sua mão ao vivo e às figuras do resumo.
struct DesenhoMao: View {
    enum Pose { case aberta, indicador, pinca, dois, punho }
    var pontos: [HandJointName: CGPoint], viva = false
    static let dedos: [[HandJointName]] = [[.thumbCMC, .thumbMP, .thumbIP, .thumbTip], [.littleMCP, .littlePIP, .littleDIP, .littleTip], [.ringMCP, .ringPIP, .ringDIP, .ringTip], [.middleMCP, .middlePIP, .middleDIP, .middleTip], [.indexMCP, .indexPIP, .indexDIP, .indexTip]]
    private static let aberta: [HandJointName: CGPoint] = [.wrist: p(0, 1), .thumbCMC: p(-0.26, 0.78), .thumbMP: p(-0.50, 0.48), .thumbIP: p(-0.67, 0.25), .thumbTip: p(-0.78, 0.05),
        .indexMCP: p(-0.27, 0.02), .indexPIP: p(-0.33, -0.36), .indexDIP: p(-0.36, -0.58), .indexTip: p(-0.38, -0.78), .middleMCP: p(-0.05, -0.04), .middlePIP: p(-0.06, -0.46), .middleDIP: p(-0.06, -0.72), .middleTip: p(-0.06, -0.94),
        .ringMCP: p(0.15, 0.03), .ringPIP: p(0.20, -0.37), .ringDIP: p(0.22, -0.61), .ringTip: p(0.24, -0.81), .littleMCP: p(0.33, 0.15), .littlePIP: p(0.42, -0.14), .littleDIP: p(0.46, -0.31), .littleTip: p(0.50, -0.47)]
    private static func p(_ x: Double, _ y: Double) -> CGPoint { .init(x: x, y: y) }
    private static func alvo(_ q: Pose) -> [HandJointName: CGPoint] {
        var v = aberta
        func dobra(_ n: [HandJointName]) { for d in n { let c = d.rawValue.replacingOccurrences(of: "MCP", with: ""), b = aberta[d]!; v[HandJointName(rawValue: c + "PIP")!] = p(b.x * 1.05, b.y - 0.20); v[HandJointName(rawValue: c + "DIP")!] = p(b.x * 1.0, b.y + 0.02); v[HandJointName(rawValue: c + "Tip")!] = p(b.x * 0.9, b.y + 0.20) } }
        switch q {
        case .aberta: break
        case .indicador: v[.indexPIP] = p(-0.33, -0.27); v[.indexDIP] = p(-0.34, -0.20); v[.indexTip] = p(-0.33, -0.04)
        case .pinca: v[.indexPIP] = p(-0.44, -0.28); v[.indexDIP] = p(-0.60, -0.26); v[.indexTip] = p(-0.68, -0.10); v[.thumbIP] = p(-0.66, 0.20); v[.thumbTip] = p(-0.70, 0.00)
        case .dois: dobra([.ringMCP, .littleMCP]); v[.indexPIP] = p(-0.37, -0.35); v[.indexDIP] = p(-0.43, -0.57); v[.indexTip] = p(-0.48, -0.77); v[.middleTip] = p(0.02, -0.94); v[.thumbMP] = p(-0.40, 0.50); v[.thumbIP] = p(-0.25, 0.32); v[.thumbTip] = p(-0.05, 0.25)
        case .punho: dobra([.indexMCP, .middleMCP, .ringMCP, .littleMCP]); v[.thumbMP] = p(-0.42, 0.48); v[.thumbIP] = p(-0.28, 0.30); v[.thumbTip] = p(-0.04, 0.24)
        }
        return v
    }
    /// A mão entre aberta (0) e na pose (1).
    static func pose(_ q: Pose, _ k: Double = 1) -> [HandJointName: CGPoint] { let b = alvo(q); return aberta.reduce(into: [:]) { r, a in let z = b[a.key]!; r[a.key] = .init(x: a.value.x + (z.x - a.value.x) * k, y: a.value.y + (z.y - a.value.y) * k) } }
    var body: some View {
        Canvas { c, t in
            // O exemplo fica no centro; a mão ao vivo fica onde a câmera a vê.
            let e = t.height / 2.6; func em(_ n: HandJointName) -> CGPoint? { pontos[n].map { viva ? .init(x: $0.x * t.width, y: $0.y * t.height) : .init(x: t.width / 2 + $0.x * e + 0.1 * e, y: t.height * 0.47 + $0.y * e) } }
            guard let w = em(.wrist), let m = em(.middleMCP) else { return }; let g = hypot(w.x - m.x, w.y - m.y) * 0.235
            let cor = GraphicsContext.Shading.linearGradient(.init(colors: viva ? [Tinta.orquidea, Tinta.lilas] : [Tinta.nevoa, Color(red: 0.60, green: 0.47, blue: 0.84)]), startPoint: .zero, endPoint: .init(x: 0, y: t.height)), borda = GraphicsContext.Shading.color(Tinta.fundo)
            func traco(_ q: Path, _ l: CGFloat) { c.stroke(q, with: borda, style: .init(lineWidth: l + g * 0.35, lineCap: .round, lineJoin: .round)); c.stroke(q, with: cor, style: .init(lineWidth: l, lineCap: .round, lineJoin: .round)) }
            var palma = [HandJointName.thumbCMC, .indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap(em)
            // A base da palma é larga: o pulso é um ponto só, então abre para os dois lados.
            if let a = em(.indexMCP), let b = em(.littleMCP) { let l = max(hypot(b.x - a.x, b.y - a.y), 1), u = CGPoint(x: (b.x - a.x) / l, y: (b.y - a.y) / l), r = hypot(w.x - m.x, w.y - m.y) * 0.2; palma += [.init(x: w.x + u.x * r, y: w.y + u.y * r), .init(x: w.x - u.x * r * 0.8, y: w.y - u.y * r * 0.8)] } else { palma.append(w) }
            var q = Path(); q.addLines(palma); q.closeSubpath(); traco(q, g); c.fill(q, with: cor)
            for (i, d) in Self.dedos.enumerated() { let v = d.compactMap(em); guard v.count > 2 else { continue }; var q = Path(); q.addLines(v); traco(q, i == 0 ? g * 1.1 : i == 1 ? g * 0.85 : g) }
        }.accessibilityHidden(true)
    }
}

@MainActor final class EstadoGuia: ObservableObject {
    @Published var m = Medidor()
    @Published var mao: [HandJointName: CGPoint] = [:]
    @Published var escuro = false
    @Published var pausa: String?
    @Published var velocidade = Calibragem.guardada?.velocidade ?? Calibragem.padrao
    @Published var alvo = 0
    @Published var erros = 0
    @Published var acertou = false
    var aoMudar: (Double) -> Void = { _ in }, aoRefazer: () -> Void = {}, aoPular: () -> Void = {}, aoFechar: () -> Void = {}
    /// Onde está cada círculo do treino, na janela.
    var alvos: [Int: CGRect] = [:]
    static let quantos = 3
}

struct VistaGuia: View {
    @ObservedObject var e: EstadoGuia
    var parada: Double? // para fotografar
    private var textos: (String, String) {
        switch e.m.passo {
        case .parada: ("Deixe a mão aberta e parada", "De frente para a câmera, com os dedos soltos. É assim que o ponteiro se move.")
        case .clique: ("Abaixe o indicador três vezes", "Só ele, como quem clica num mouse. É assim que se clica. Se segurar embaixo, arrasta.")
        case .pinca: ("Junte o polegar e o indicador e segure", "É assim que se abre a roda de atalhos: depois você aponta para um deles e solta.")
        case .alcance: ("Leve a mão aberta de um lado ao outro", "Vá e volte duas vezes, num tamanho confortável. Essa distância vai atravessar a sua tela.")
        case .treino: ("Agora clique nos três círculos", "Mova com a mão aberta e abaixe o indicador em cima de cada um.")
        case .pronto: ("Sua mão está no comando", e.m.resultado == nil ? "Os gestos estão na medida padrão. Calibre quando quiser." : "Os gestos foram ajustados para você. Este é o resumo.")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(textos.0).font(.system(size: 26, weight: .semibold, design: .serif)).accessibilityAddTraits(.isHeader)
                Text(textos.1).font(.system(size: 14)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }
            Group { switch e.m.passo { case .treino: treino; case .pronto: resumo; default: medir } }.frame(height: 300)
            HStack(spacing: 12) {
                if e.m.passo != .pronto { HStack(spacing: 6) { ForEach(0..<5, id: \.self) { i in Capsule().fill(i < e.m.passo.rawValue ? Tinta.lilas : i == e.m.passo.rawValue ? Tinta.nevoa : .white.opacity(0.2)).frame(width: i == e.m.passo.rawValue ? 22 : 8, height: 8) } }.accessibilityElement().accessibilityLabel("Passo \(e.m.passo.rawValue + 1) de 5") }
                else { Button("Calibrar de novo") { e.aoRefazer() } }
                Spacer()
                if e.m.falhou { Button("Tentar de novo") { e.aoRefazer() }.keyboardShortcut(.defaultAction) }
                else if e.m.passo == .pronto { Button("Concluir") { e.aoFechar() }.keyboardShortcut(.defaultAction) }
                else { Button(e.m.passo == .treino ? "Pular treino" : "Ver só o resumo") { e.aoPular() } }
            }
        }
        .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 22).frame(width: 640).foregroundStyle(.white)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }.tint(Tinta.lilas)
    }

    private var medir: some View {
        HStack(spacing: 14) {
            quadro("Assim") { TimelineView(.animation(paused: parada != nil)) { q in exemplo(parada ?? q.date.timeIntervalSinceReferenceDate) } }
            quadro("Você") {
                ZStack(alignment: .bottom) {
                    if e.mao.isEmpty { Text("Mostre a mão para a câmera").font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).frame(maxWidth: .infinity, maxHeight: .infinity) } else { DesenhoMao(pontos: e.mao, viva: true) }
                    if let r = aviso { Text(r).font(.system(size: 13)).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.7), in: Capsule()).padding(.bottom, 12) }
                }
            }.overlay(alignment: .topTrailing) { conta.padding(12) }
        }
    }
    private var aviso: String? { e.m.falhou ? "Não consegui ver bem. Vamos de novo?" : e.pausa ?? (e.escuro ? "Está escuro. Acenda uma luz" : e.mao.isEmpty ? nil : e.m.recado) }
    @ViewBuilder private var conta: some View {
        if e.m.passo == .clique || e.m.passo == .alcance {
            Text("\(e.m.feitas) de 3").font(.system(size: 13, weight: .medium)).monospacedDigit().padding(.horizontal, 10).padding(.vertical, 5).background(Tinta.lilas.opacity(0.28), in: Capsule())
        } else { ZStack { Circle().stroke(.white.opacity(0.18), lineWidth: 4); Circle().trim(from: 0, to: e.m.progresso).stroke(Tinta.lilas, style: .init(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)) }.frame(width: 24, height: 24).accessibilityLabel("\(Int(e.m.progresso * 100)) por cento") }
    }
    private func exemplo(_ s: Double) -> some View {
        let onda = (1 - cos(s * 2.6)) / 2, k = min(1, max(0, onda * 1.6 - 0.3))
        let pontos: [HandJointName: CGPoint] = switch e.m.passo { case .clique: DesenhoMao.pose(.indicador, k); case .pinca: DesenhoMao.pose(.pinca, min(1, k * 1.5)); default: DesenhoMao.pose(.aberta) }
        return DesenhoMao(pontos: pontos).padding(.vertical, 18).scaleEffect(e.m.passo == .alcance ? 0.72 : 1).offset(x: e.m.passo == .alcance ? 70 * sin(s * 2) : 0)
    }
    private func quadro<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.28)).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topLeading) { Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75)).padding(14) }
    }

    private var treino: some View {
        VStack(spacing: 14) {
            GeometryReader { g in
                let lugares = [CGPoint(x: 0.18, y: 0.30), CGPoint(x: 0.82, y: 0.62), CGPoint(x: 0.48, y: 0.26)]
                ForEach(0..<EstadoGuia.quantos, id: \.self) { i in
                    let feito = i < e.alvo, vez = i == e.alvo
                    Circle().fill(feito ? Tinta.lilas : vez ? Tinta.lilas.opacity(0.28) : .white.opacity(0.06)).overlay(Circle().strokeBorder(vez ? Tinta.orquidea : .white.opacity(0.2), lineWidth: vez ? 3 : 1))
                        .overlay { if feito { Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Tinta.fundo) } else { Text("\(i + 1)").font(.system(size: 18, weight: .semibold)) } }
                        .frame(width: 60, height: 60).background(GeometryReader { q in Color.clear.onAppear { e.alvos[i] = q.frame(in: .global) }.onChange(of: q.frame(in: .global)) { _, n in e.alvos[i] = n } })
                        .position(x: g.size.width * lugares[i].x, y: g.size.height * lugares[i].y)
                }
                if let r = e.pausa ?? (e.erros > 1 ? "Passou do alvo? Diminua a velocidade aqui embaixo" : nil) { Text(r).font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)).position(x: g.size.width / 2, y: g.size.height - 20) }
            }.background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(spacing: 12) {
                Text("Velocidade do ponteiro").font(.system(size: 13)); Image(systemName: "tortoise").accessibilityHidden(true)
                Slider(value: Binding(get: { e.velocidade }, set: { e.velocidade = $0; e.aoMudar($0) }), in: Calibragem.faixa).accessibilityLabel("Velocidade do ponteiro"); Image(systemName: "hare").accessibilityHidden(true)
            }
        }
    }
    private static let linhas: [(DesenhoMao.Pose, String, String)] = [(.aberta, "Mão aberta", "Move o ponteiro"), (.indicador, "Abaixar o indicador", "Clica; segurando, arrasta"), (.dois, "Dois dedos, inclinando", "Rola a página"), (.pinca, "Juntar polegar e indicador", "Abre os atalhos: aponte e solte"), (.punho, "Punho fechado", "Pausa; segurando, trava e destrava")]
    private var resumo: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach(Self.linhas, id: \.1) { l in cartao(l.1, l.2) { DesenhoMao(pontos: DesenhoMao.pose(l.0)) } }
            cartao("Control + Option + Esc", "Desliga, ou diga “desliga os gestos”") { Image(systemName: "escape").font(.system(size: 28)).foregroundStyle(Tinta.nevoa) }
        }
    }
    private func cartao<V: View>(_ t: String, _ s: String, @ViewBuilder _ f: () -> V) -> some View {
        HStack(spacing: 8) { f().frame(width: 76, height: 78); VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 14, weight: .medium)); Text(s).font(.system(size: 13)).foregroundStyle(.white.opacity(0.72)) }.fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }
            .padding(.leading, 6).padding(.trailing, 10).frame(maxWidth: .infinity, minHeight: 92).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).accessibilityElement(children: .combine)
    }
}

@MainActor final class JanelaGestos: NSObject, NSWindowDelegate {
    private(set) var janela: NSWindow?, e: EstadoGuia?
    private var gestos: Gestos?, sumiu = 0.0
    /// No ensaio a janela existe, mas não aparece nem rouba o foco.
    var ensaio = false
    func abrir(_ g: Gestos) {
        if let w = janela { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        let e = EstadoGuia(); self.e = e; gestos = g
        e.aoMudar = { [weak self] v in guard let self, let g = self.gestos else { return }; var c = Calibragem.guardada ?? self.e?.m.resultado; c?.velocidade = v; if let c { Calibragem.guardada = c; g.calibrar(c) } }
        e.aoRefazer = { [weak e] in guard let e else { return }; e.m.refazer(); e.alvo = 0; e.erros = 0 }
        e.aoPular = { [weak e] in e?.m.resumir() }; e.aoFechar = { [weak self] in self?.fechar() }
        g.olhar = { [weak self] f, t in self?.ver(f, t) ?? false }; g.aoClicar = { [weak self] p in self?.clicou(p) }
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 640, height: 520), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Guia dos gestos"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self
        encaixar(VistaGuia(e: e), em: w)
        janela = w; w.center(); if ensaio { w.alphaValue = 0; w.ignoresMouseEvents = true; w.orderBack(nil) } else { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil) }
    }
    func fechar() { janela?.close() }
    func windowWillClose(_ n: Notification) { gestos?.olhar = nil; gestos?.aoClicar = { _ in }; gestos = nil; janela?.contentView = nil; janela = nil; e = nil }

    private func ver(_ f: HandFrame?, _ t: Double) -> Bool {
        guard let e, let g = gestos else { return false }; if e.escuro != g.escuro { e.escuro = g.escuro }
        guard e.m.medindo else { let p = e.m.passo == .treino ? g.pausa.map { _ in "Solte o mouse e o teclado" } : nil; if e.pausa != p { e.pausa = p }; return false }
        let antes = e.m.passo; e.m.ver(f, t)
        if let f { sumiu = t; e.mao = f.joints.filter { $0.value.confidence >= 0.3 }.mapValues(\.cgPoint) } else if t - sumiu > 0.25, !e.mao.isEmpty { e.mao = [:] }
        if antes != e.m.passo { NSSound(named: "Tink")?.play() }
        if antes != .treino, e.m.passo == .treino, let c = e.m.resultado { Calibragem.guardada = c; e.velocidade = c.velocidade; e.alvo = 0; e.erros = 0; g.calibrar(c) }
        return true
    }
    private func clicou(_ p: CGPoint) {
        guard let e, let w = janela, e.m.passo == .treino, let alvo = e.alvos[e.alvo] else { return }
        let alto = NSScreen.screens.first?.frame.height ?? 0, q = CGPoint(x: p.x - w.frame.minX, y: p.y - (alto - w.frame.maxY))
        if hypot(q.x - alvo.midX, q.y - alvo.midY) <= alvo.width / 2 + 6 { e.alvo += 1; if e.alvo == EstadoGuia.quantos { let v = e; Task { try? await Task.sleep(for: .milliseconds(700)); v.m.treinou() } } } else if q.x > 0, q.y > 40, q.x < w.frame.width, q.y < w.frame.height - 110 { e.erros += 1 }
    }
}
