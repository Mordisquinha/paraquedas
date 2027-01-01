import AirCore
import CoreGraphics
import Foundation

/// O que ele aprendeu com a mão de quem usa: até onde o indicador desce, quão junta é a pinça, quanto a mão treme e quanto ela anda.
struct Calibragem: Codable, Equatable {
    var perfil: CalibrationProfile, velocidade: Double, tremor: Double
    static let padrao = 2.45, faixa = 0.9...5.0, parado = 0.0012...0.0045
    private static let chave = "gestosCalibragem"
    /// Nos ensaios fica só na memória, para não trocar a medida de quem usa.
    nonisolated(unsafe) static var ensaio = false, rascunho: Calibragem?
    static var guardada: Calibragem? {
        get { ensaio ? rascunho : UserDefaults.standard.data(forKey: chave).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } }
        set { if ensaio { rascunho = newValue; return }; if let d = newValue.flatMap({ try? JSONEncoder().encode($0) }) { UserDefaults.standard.set(d, forKey: chave) } else { UserDefaults.standard.removeObject(forKey: chave) } }
    }
    func config(_ c: MouseHandConfig) -> MouseHandConfig {
        var c = c; c.indexDipThreshold = perfil.indexDipThreshold; c.indexReleaseThreshold = perfil.indexDipThreshold + 0.08
        c.radialPinchCloseThreshold = perfil.pinchCloseThreshold; c.radialPinchOpenThreshold = perfil.pinchOpenThreshold; c.sensitivity = velocidade; return c
    }
    /// Quanto a mão parada treme, já na régua do motor. Um desvio lento não é tremor: desconta a média de cada trecho.
    static func tremor(_ fs: [HandFrame]) -> Double {
        let p = fs.compactMap { f in f.knuckleBarCentroid().map { c in let k = min(max(0.20 / max(f.handScale() ?? 0.2, 0.04), 0.55), 1.85); return CGPoint(x: c.x * k, y: c.y * k) } }; guard p.count >= 15 else { return parado.lowerBound }
        func media(_ i: Int, _ r: Int) -> CGPoint { let s = p[max(0, i - r)...min(p.count - 1, i + r)]; return .init(x: s.reduce(0) { $0 + $1.x } / CGFloat(s.count), y: s.reduce(0) { $0 + $1.y } / CGFloat(s.count)) }
        let d = p.indices.map { i in let a = media(i, 1), b = media(i, 7); return Double(hypot(a.x - b.x, a.y - b.y)) }.sorted()
        return min(max(d[Int(Double(d.count - 1) * 0.9)] * 1.6, parado.lowerBound), parado.upperBound)
    }
    /// Onde a mão virou de lado. Menos de 0,04 da imagem não é virada.
    static func viradas(_ x: [Double]) -> [Int] {
        guard var alto = x.indices.first else { return [] }; var baixo = alto, lado = 0, v: [Int] = []
        for i in x.indices {
            if x[i] > x[alto] { alto = i }; if x[i] < x[baixo] { baixo = i }
            if lado >= 0, x[alto] - x[i] > 0.04 { v.append(alto); lado = -1; baixo = i } else if lado <= 0, x[i] - x[baixo] > 0.04 { v.append(baixo); lado = 1; alto = i }
        }
        return v
    }
    /// Só os trechos em que a mão atravessou de verdade.
    static func travessias(_ fs: [HandFrame]) -> [ArraySlice<HandFrame>] {
        let b = fs.filter { $0.knuckleBarCentroid() != nil }, x = b.map { Double($0.knuckleBarCentroid()!.x) }, v = viradas(x)
        return zip(v, v.dropFirst()).filter { abs(x[$1] - x[$0]) >= 0.10 }.map { b[$0...$1] }
    }
    /// A velocidade em que uma travessia confortável da mão atravessa a tela. Repassa o que a mão fez pelo próprio motor, em vez de estimar.
    static func velocidade(_ fs: [HandFrame], _ base: MouseHandConfig) -> Double? {
        let v = travessias(fs).map { t -> Double in
            let direita = t.last!.knuckleBarCentroid()!.x > t.first!.knuckleBarCentroid()!.x
            func chega(_ s: Double) -> Bool {
                var c = base; c.sensitivity = s; var m = MouseHandEngine(config: c); let w = CGRect(x: 0, y: 0, width: 1000, height: 600), p0 = CGPoint(x: direita ? 0 : 999, y: 300); m.seedCursor(p0); var x = p0.x
                for f in t { if let p = m.process(frame: f, displayBounds: w, seedCursor: p0, timestamp: f.timestamp).cursorPosition { x = direita ? max(x, p.x) : min(x, p.x) } }
                return direita ? x > 960 : x < 40
            }
            var a = faixa.lowerBound, b = faixa.upperBound; for _ in 0..<9 { let m = (a + b) / 2; if chega(m) { b = m } else { a = m } }; return b
        }.sorted()
        return v.isEmpty ? nil : v[v.count / 2]
    }
}

/// Os passos do guia. Recebe a mão quadro a quadro e diz o que falta; não desenha nem mexe no ponteiro.
struct Medidor {
    enum Passo: Int, CaseIterable { case parada, clique, pinca, alcance, treino, pronto }
    private(set) var passo = Passo.parada, progresso = 0.0, feitas = 0, falhou = false, recado: String?, resultado: Calibragem?
    private var sessao = CalibrationSession(), quietos: [HandFrame] = [], curso: [HandFrame] = [], perfil: CalibrationProfile?, tremor = Calibragem.parado.lowerBound, desde: Double?
    var medindo: Bool { passo.rawValue < Passo.treino.rawValue }
    static let travessias = 3
    init() { sessao.start() }
    /// Só para fotografar o guia num passo.
    init(foto p: Passo) { passo = p; feitas = 2; progresso = 0.66 }
    /// Recomeça do primeiro passo: as medidas dependem umas das outras.
    mutating func refazer() { self = Medidor() }
    /// Vai direto ao resumo, sem medir o que falta.
    mutating func resumir() { passo = .pronto; falhou = false }
    mutating func treinou() { if passo == .treino { passo = .pronto } }

    mutating func ver(_ f: HandFrame?, _ t: Double) {
        guard medindo, !falhou else { return }
        let tam = f?.handScale() ?? 0.2; recado = f == nil ? "Não vejo a sua mão" : tam > 0.42 ? "Afaste um pouco a mão" : tam < 0.07 ? "Chegue mais perto" : nil
        if passo == .alcance { medirAlcance(f, t); return }
        switch sessao.ingest(frame: f, timestamp: t) {
        case .relaxedHand(let p, let v):
            progresso = p; if v, let f { if p == 0 { quietos = [] }; quietos.append(f) } else if f != nil, recado == nil { recado = "Abra a mão, com os dedos soltos" }
        case .indexDips(let n, _): if passo == .parada { tremor = Calibragem.tremor(quietos); passo = .clique }; feitas = n; progresso = Double(n) / 3
        case .pinch(_, let p): passo = .pinca; progresso = p
        case .completed(let p): perfil = p; passo = .alcance; feitas = 0; progresso = 0; desde = t
        case .failed: falhou = true
        case .idle: break
        }
    }
    private mutating func medirAlcance(_ f: HandFrame?, _ t: Double) {
        if let d = desde, t - d > 25 { falhou = true; return }
        // A mão sumiu: o que veio antes não emenda com o que vem depois.
        guard let f else { if let u = curso.last, t - u.timestamp > 0.3 { curso = []; feitas = 0; progresso = 0 }; return }
        curso.append(f); feitas = min(Calibragem.travessias(curso).count, Self.travessias); progresso = Double(feitas) / Double(Self.travessias)
        guard feitas >= Self.travessias, let perfil else { return }
        var c = Calibragem(perfil: perfil, velocidade: Calibragem.padrao, tremor: tremor); c.velocidade = Calibragem.velocidade(curso, c.config(Gestos.config)) ?? Calibragem.padrao
        resultado = c; passo = .treino; progresso = 0; feitas = 0; recado = nil
    }
}
