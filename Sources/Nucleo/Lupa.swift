import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import Metal
import Vision
import simd

/// A lupa da ligação. As duas mãos em moldura, pontas encostadas, criam; afastar ou juntar as mãos em volta dela muda o tamanho;
/// fechar a mão em cima dela pega, e abrir solta. Fechar as duas mãos exclui.
///
/// Medidas em alturas da imagem: x de 0 à proporção, y de 0 a 1 para cima, como a Vision conta.
public struct Lupa {
    public enum Modo: Equatable, Sendable { case fora, solta, medindo, pega }
    public private(set) var modo = Modo.fora
    /// Onde ela deve estar. O desenho chega lá suave, em `andar`.
    public private(set) var centro = CGPoint.zero, raio = 0.0
    /// Sem máximo para quem usa: isto já cobre a imagem inteira, de qualquer lugar. Passar daqui não mudaria nada e daria trabalho para diminuir.
    public static let cheia = 2.1, menor = 0.07
    private let p: Double
    public init(proporcao: Double = 16.0 / 9) { p = proporcao }

    /// Uma mão vista num quadro.
    public struct Mao: Sendable {
        public var pulso, polegar, indicador, meioIndicador, no, centro: CGPoint, palma: Double
        /// Quanto as pontas dos três últimos dedos se afastam do pulso, em nós: perto de 1 é mão fechada, perto de 2 é aberta.
        public var abre: Double
        /// De ponta a ponta, em alturas da imagem. Ao fechar, encolhe de qualquer ângulo, mesmo quando os dedos são mal lidos.
        public var tam: Double
        public init(pulso: CGPoint, polegar: CGPoint, indicador: CGPoint, meioIndicador: CGPoint, no: CGPoint, centro: CGPoint, palma: Double, abre: Double, tam: Double? = nil) { self.tam = tam ?? palma * max(1, abre); self.pulso = pulso; self.polegar = polegar; self.indicador = indicador; self.meioIndicador = meioIndicador; self.no = no; self.centro = centro; self.palma = palma; self.abre = abre }
        var fechada: Bool { abre < 1.25 }
        var aberta: Bool { abre > 1.45 }
        /// Indicador esticado: apontar dobra os outros dedos, mas não é punho.
        var aponta: Bool { indicador.x > -5 && Lupa.longe(indicador, pulso) > 1.5 * Lupa.longe(no, pulso) }
        /// Mão em "C" com a boca para o lado: polegar embaixo, dedos em cima. `lado`: 1 se a boca aponta para a direita da imagem.
        /// Dedos em pirâmide apontam para cima, e no coração as pontas descem: nenhum dos dois é moldura.
        func emC(_ lado: Double) -> Bool {
            let boca = (polegar.x + indicador.x) / 2 - pulso.x, sobe = (polegar.y + indicador.y) / 2 - pulso.y, vao = indicador.y - polegar.y
            return abre > 1.3 && boca * lado > 0.5 * palma && boca * lado > 0.8 * abs(sobe) && vao > 0.45 * palma && vao < 2.1 * palma && indicador.y > meioIndicador.y - 0.15 * palma
        }
    }
    private static func longe(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    /// As duas mãos em "C", uma de frente para a outra.
    struct Par { var meia: Double, meio: CGPoint, palma: Double, encosta: Bool }
    static func par(_ m: [Mao]) -> Par? {
        guard m.count == 2 else { return nil }; let e = m[0].pulso.x < m[1].pulso.x ? m[0] : m[1], d = m[0].pulso.x < m[1].pulso.x ? m[1] : m[0], palma = (e.palma + d.palma) / 2
        guard e.emC(1), d.emC(-1), max(e.palma, d.palma) < 1.8 * min(e.palma, d.palma), abs(e.no.y - d.no.y) < 1.2 * palma, d.no.x > e.no.x else { return nil }
        return Par(meia: (d.no.x - e.no.x) / 2, meio: CGPoint(x: (e.no.x + d.no.x) / 2, y: (e.polegar.y + d.polegar.y + e.indicador.y + d.indicador.y) / 4), palma: palma, encosta: longe(e.polegar, d.polegar) < 0.5 * palma && longe(e.indicador, d.indicador) < 0.55 * palma)
    }

    private var moldura: (desde: Double, ult: Double, meio: CGPoint)?, volta: (desde: Double, ult: Double)?, punho: (desde: Double, ult: Double)?
    /// Cada mão, acompanhada de um quadro ao outro. `fechou`: foi vista aberta e depois fechada. Punho que já chega fechado não vale.
    private struct Rastro { var onde: CGPoint, palma, s, abre: Double, tams: [(s: Double, v: Double)] = [], aberta = -9.0, fechou = false, parte = 1.0 }
    private var rastros: [Rastro] = [], fechando: [(s: Double, fim: Bool)] = []
    private mutating func seguir(_ m: [Mao], _ s: Double) {
        rastros.removeAll { s - $0.s > 0.8 }; var livres = Array(rastros.indices)
        for h in m {
            let k = livres.min { Self.longe(rastros[$0].onde, h.centro) < Self.longe(rastros[$1].onde, h.centro) }.flatMap { Self.longe(rastros[$0].onde, h.centro) < max(0.3, 2 * h.palma) ? $0 : nil }
            var r = k.map { rastros[$0] } ?? Rastro(onde: h.centro, palma: h.palma, s: s, abre: h.abre)
            r.tams.removeAll { s - $0.s > 1.5 }; r.parte = h.tam / max(0.01, r.tams.map(\.v).max() ?? h.tam)
            // Dedos dobrados, ou a mão encolheu: de frente para a câmera, o punho é lido como mão aberta, só que pequena.
            if h.fechada && !h.aponta || r.parte < 0.68 { if s - r.aberta < 1.5 { r.fechou = true } } else if h.abre > 1.3 { r.aberta = s; r.tams.append((s, h.tam)); if h.aberta || h.aponta { r.fechou = false } }
            r.onde = h.centro; r.palma = h.palma; r.s = s; r.abre = h.abre
            if let k { rastros[k] = r; livres.removeAll { $0 == k } } else { rastros.append(r) }
        }
    }
    /// O que se leu das mãos perto dela, só em números, para o registro.
    public private(set) var leitura: String?
    private var abertaPerto = -9.0, abriu: Double?, ultPar = 0.0, ultPunho = 0.0, fator = 0.95, mao = CGPoint.zero, pegada = CGVector.zero, medidas: [(s: Double, r: Double)] = [], feita = 0.0

    /// Cria no meio da imagem, sem gesto.
    public mutating func criar(_ c: CGPoint? = nil, raio r: Double = 0.24) { centro = c ?? CGPoint(x: p / 2, y: 0.5); raio = min(Self.cheia, max(Self.menor, r)); if modo == .fora { vista = nil }; modo = .solta; limpar() }
    public mutating func fechar() { modo = .fora; fechando = []; limpar() }
    private mutating func limpar() { moldura = nil; volta = nil; punho = nil; abriu = nil; medidas = [] }
    private mutating func medir(_ x: Par, _ s: Double, _ f: Double) { modo = .medindo; fator = f; ultPar = s; medidas = [(s, raio)]; moldura = nil; volta = nil; punho = nil }

    /// As mãos de um quadro. Devolve o que mudou, para o registro.
    @discardableResult public mutating func entrar(_ m: [Mao], _ s: Double) -> String? {
        let x = Self.par(m), alvo = modo == .pega ? mao : centro
        if modo == .solta || modo == .pega, let h = m.min(by: { Self.longe($0.centro, alvo) < Self.longe($1.centro, alvo) }), Self.longe(h.centro, alvo) < max(raio, h.palma) + h.palma { vista1 = (h.centro, h.palma, s) }
        seguir(m, s)
        // As duas mãos fechadas excluem. Cada uma foi vista fechando, mas não precisa ser junto: a primeira pode já estar arrastando.
        if modo != .fora {
            let duas = rastros.filter { s - $0.s < 0.3 && (modo == .pega || Self.longe($0.onde, centro) < max(raio, 0.8 * $0.palma) + 2.5 * $0.palma) }.sorted { Self.longe($0.onde, alvo) < Self.longe($1.onde, alvo) }.prefix(2)
            fechando.append((s, duas.count == 2 && duas.allSatisfy(\.fechou))); fechando.removeAll { s - $0.s > 0.6 }
            leitura = duas.isEmpty ? nil : duas.map { String(format: "abre %.2f, tamanho %.2f%@", $0.abre, $0.parte, $0.fechou ? ", fechou" : "") }.joined(separator: " | ")
            // A maioria das leituras manda: uma falha no meio não recomeça a conta, e fechar de relance não basta.
            if let q = fechando.first(where: \.fim), s - q.s >= 0.2, fechando.last?.fim == true {
                let n = fechando.filter { $0.s >= q.s }, sim = n.filter(\.fim).count
                if sim >= 3, sim * 3 >= n.count * 2 { fechar(); return "excluída" }
            }
        } else { leitura = nil; fechando = [] }
        switch modo {
        case .medindo:
            // Só o tamanho muda. O centro fica: baixar os braços não leva a lupa junto.
            if let x, Self.longe(x.meio, centro) < 0.5 * raio + 0.9 * x.palma { ultPar = s; raio = min(Self.cheia, max(Self.menor, fator * x.meia)); medidas.append((s, raio)); medidas.removeAll { s - $0.s > 1 }; return nil }
            guard s - ultPar > 0.3 else { return nil }
            // As mãos já estavam saindo quando a última medida foi tirada.
            if let v = medidas.last(where: { ultPar - $0.s >= 0.15 }) { raio = v.r }; modo = .solta; limpar(); return "tamanho \(Int(raio * 200))%"
        case .pega:
            let perto = m.filter { Self.longe($0.centro, mao) < max(0.3, 2 * $0.palma) }.min { Self.longe($0.centro, mao) < Self.longe($1.centro, mao) }
            if let h = perto { ultPunho = s; if h.aberta { if abriu == nil { abriu = s } } else { abriu = nil; mao = h.centro; centro = CGPoint(x: min(p - 0.05, max(0.05, h.centro.x + pegada.dx)), y: min(0.95, max(0.05, h.centro.y + pegada.dy))) } }
            guard abriu.map({ s - $0 >= 0.08 }) ?? false || s - ultPunho > 0.5 else { return nil }
            limpar(); modo = .solta; return "soltou"
        case .fora, .solta: break
        }
        // Moldura encostada, parada um instante: cria, ou traz a lupa para cá.
        let emVolta = modo == .solta && x.map { Self.longe($0.meio, centro) < 0.5 * raio + 0.4 * $0.palma && $0.meia < raio + 1.3 * $0.palma } ?? false // moldura em cima dela continua do tamanho atual
        if let x, x.encosta, !emVolta {
            if let a = moldura, s - a.ult < 0.25, Self.longe(a.meio, x.meio) < 0.8 * x.palma { moldura = (a.desde, s, a.meio) } else { moldura = (s, s, x.meio) }
            if s - moldura!.desde >= 0.35 { let nova = modo == .fora; criar(x.meio, raio: 0.95 * x.meia); medir(x, s, 0.95); feita = s; return nova ? "criada" : "trazida" }
            return nil
        } else if let a = moldura, s - a.ult >= 0.25 { moldura = nil }
        guard modo == .solta else { return nil }
        // Mãos em volta da borda: volta a medir, sem pular de tamanho.
        if let x, emVolta {
            if let a = volta, s - a.ult < 0.2 { volta = (a.desde, s) } else { volta = (s, s) }
            if s - volta!.desde >= 0.25 { medir(x, s, raio / x.meia); return "segurada" }; return nil
        }
        // Fechar a mão em cima: precisa ter sido vista aberta ali. Punho que já chega fechado, ou apoiado no rosto, não leva a lupa.
        let perto = m.filter { Self.longe($0.centro, centro) < max(raio, 0.8 * $0.palma) + 0.3 * $0.palma }
        if perto.contains(where: \.aberta) { abertaPerto = s }
        if let h = perto.first(where: \.fechada), s - abertaPerto < 1.2 || punho != nil {
            if let a = punho, s - a.ult < 0.25 { punho = (a.desde, s) } else { punho = (s, s) }
            if s - punho!.desde >= 0.15 { modo = .pega; mao = h.centro; pegada = CGVector(dx: centro.x - h.centro.x, dy: centro.y - h.centro.y); ultPunho = s; abriu = nil; punho = nil; return "pega" }
        } else if let a = punho, s - a.ult >= 0.25 { punho = nil }
        return nil
    }
    private var vista1: (onde: CGPoint, palma: Double, s: Double)?
    /// Uma mão estava aqui há um instante e sumiu destas: ao fechar, ela fica pequena demais para o quadro inteiro. Vale olhar só este pedaço.
    public func sumiu(_ m: [Mao], _ s: Double) -> [(onde: CGPoint, lado: Double)] {
        guard modo != .fora, m.count < 2 else { return [] }; var v: [(onde: CGPoint, palma: Double)] = []
        let r = rastros.filter { s - $0.s < 0.5 }.sorted { Self.longe($0.onde, centro) < Self.longe($1.onde, centro) }.prefix(2)
        if r.count == 2 { v = r.map { ($0.onde, $0.palma) } } else if modo != .medindo, let u = vista1, s - u.s < 0.5 { v = [(u.onde, u.palma)] }
        return v.filter { x in !m.contains { Self.longe($0.centro, x.onde) < max(0.2, 1.2 * x.palma) } }.map { ($0.onde, min(1, max(0.25, 3.2 * $0.palma))) }
    }
    /// As mãos estão mexendo nela, ou quase: vale olhar mais vezes por segundo.
    public var ocupada: Bool { modo == .medindo || modo == .pega || moldura != nil || volta != nil || punho != nil || modo != .fora && rastros.filter { ultimo - $0.s < 0.4 }.count > 1 }

    // MARK: o que aparece
    public struct Vista: Sendable { public var centro: CGPoint, raio, forca, brilho: Double }
    private var vista: Vista?, ultimo = 0.0
    /// A lupa deste quadro: cresce ao nascer, acompanha a mão sem tremer e encolhe ao sair.
    public mutating func andar(_ s: Double) -> Vista? {
        let dt = min(0.1, max(0, s - ultimo)); ultimo = s
        if vista == nil { guard modo != .fora else { return nil }; vista = Vista(centro: centro, raio: raio * 0.3, forca: 0, brilho: 1) }
        var v = vista!; func rumo(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * (1 - exp(-dt / t)) }; let vivo = modo != .fora
        let t = modo == .pega ? 0.05 : 0.08; v.centro = CGPoint(x: rumo(v.centro.x, centro.x, t), y: rumo(v.centro.y, centro.y, t)); v.raio = rumo(v.raio, vivo ? raio : raio * 0.3, 0.09); v.forca = rumo(v.forca, vivo ? 1 : 0, 0.07); v.brilho = rumo(v.brilho, modo == .pega || modo == .medindo ? 1 : 0, 0.12)
        if !vivo, v.forca < 0.03 { vista = nil; return nil }; vista = v; return v
    }

    // MARK: ver as mãos
    /// Uma mão da Vision nas medidas daqui. Sem os pontos que importam, nil.
    static func ler(_ o: VNHumanHandPoseObservation, proporcao p: Double) -> Mao? {
        guard let t = try? o.recognizedPoints(.all), let w = t[.wrist], let b = t[.middleMCP], w.confidence > 0.2, b.confidence > 0.2 else { return nil }
        func pt(_ n: VNHumanHandPoseObservation.JointName) -> CGPoint? { t[n].flatMap { $0.confidence > 0.1 ? CGPoint(x: $0.x * p, y: $0.y) : nil } }
        let pulso = CGPoint(x: w.x * p, y: w.y), meio = CGPoint(x: b.x * p, y: b.y), palma = longe(pulso, meio); guard palma > 0.03 else { return nil }
        let nos = [VNHumanHandPoseObservation.JointName.indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap(pt), c = CGPoint(x: nos.map(\.x).reduce(0, +) / Double(max(1, nos.count)), y: nos.map(\.y).reduce(0, +) / Double(max(1, nos.count)))
        let dedos = [(VNHumanHandPoseObservation.JointName.middleTip, VNHumanHandPoseObservation.JointName.middleMCP), (.ringTip, .ringMCP), (.littleTip, .littleMCP)].compactMap { a, b in pt(a).flatMap { x in pt(b).map { longe(x, pulso) / max(0.01, longe($0, pulso)) } } }
        guard dedos.count >= 2, nos.count >= 2 else { return nil }; let vistos = t.values.filter { $0.confidence > 0.2 }, xs: [Double] = vistos.map { Double($0.x) * p }, ys: [Double] = vistos.map { Double($0.y) }
            let larg: Double = (xs.max() ?? 0) - (xs.min() ?? 0), alt: Double = (ys.max() ?? 0) - (ys.min() ?? 0), tam: Double = hypot(larg, alt)
            let fora = CGPoint(x: -9, y: -9)
        return Mao(pulso: pulso, polegar: pt(.thumbTip) ?? fora, indicador: pt(.indexTip) ?? pt(.middleTip) ?? fora, meioIndicador: pt(.indexPIP) ?? fora, no: pt(.indexMCP) ?? meio, centro: c, palma: palma, abre: dedos.sorted()[dedos.count / 2], tam: tam)
    }
    public static func ler(_ q: CVPixelBuffer) -> [Mao] { let p = Double(CVPixelBufferGetWidth(q)) / Double(CVPixelBufferGetHeight(q)); return ler(VNImageRequestHandler(cvPixelBuffer: q), p) }
    public static func ler(_ c: CGImage) -> [Mao] { ler(VNImageRequestHandler(cgImage: c), Double(c.width) / Double(c.height)) }
    /// O pedaço pode mostrar de novo uma mão já vista: a mesma mão não conta duas vezes.
    public static func juntar(_ a: [Mao], _ b: [Mao]) -> [Mao] { b.reduce(into: a) { r, x in if !r.contains(where: { longe($0.centro, x.centro) < 0.6 * max($0.palma, x.palma) }) { r.append(x) } } }
    /// Só um quadrado da imagem, devolvido nas medidas da imagem inteira.
    public static func ler(_ q: CVPixelBuffer, em c: CGPoint, lado: Double) -> [Mao] {
        let a = Double(CVPixelBufferGetHeight(q)), p = Double(CVPixelBufferGetWidth(q)) / a, x0 = min(max(0, c.x - lado / 2), p - lado), y0 = min(max(0, c.y - lado / 2), 1 - lado)
        let i = CIImage(cvPixelBuffer: q).cropped(to: CGRect(x: x0 * a, y: y0 * a, width: lado * a, height: lado * a).integral).transformed(by: .init(translationX: -(x0 * a).rounded(.down), y: -(y0 * a).rounded(.down)))
        func f(_ k: CGPoint) -> CGPoint { k.x < -1 ? k : CGPoint(x: k.x * lado + x0, y: k.y * lado + y0) }
        return ler(VNImageRequestHandler(ciImage: i), 1).map { Mao(pulso: f($0.pulso), polegar: f($0.polegar), indicador: f($0.indicador), meioIndicador: f($0.meioIndicador), no: f($0.no), centro: f($0.centro), palma: $0.palma * lado, abre: $0.abre, tam: $0.tam * lado) }
    }
    private static func ler(_ v: VNImageRequestHandler, _ p: Double) -> [Mao] { let h = VNDetectHumanHandPoseRequest(); h.maximumHandCount = 2; try? v.perform([h]); return (h.results ?? []).compactMap { ler($0, proporcao: p) } }
}

/// O vidro da lupa, por cima do quadro que já ia para a ligação: com a pessoa sumida, não tem de onde tirar a imagem dela.
final class Vidro {
    private struct U { var centro: SIMD2<Float>, tam: SIMD2<Float>; var raio, forca, brilho, aumento: Float }
    private let ordens: MTLCommandQueue, cano: MTLComputePipelineState; private var cache: CVMetalTextureCache, piscina: CVPixelBufferPool?, lado = (0, 0)
    static let aumento = 2.0
    init?() {
        guard let g = MTLCreateSystemDefaultDevice(), let o = g.makeCommandQueue(), let b = try? g.makeLibrary(source: Self.sombras, options: nil), let f = b.makeFunction(name: "vidro"), let c = try? g.makeComputePipelineState(function: f) else { return nil }
        var k: CVMetalTextureCache?; CVMetalTextureCacheCreate(nil, nil, g, nil, &k); guard let k else { return nil }; ordens = o; cano = c; cache = k
    }
    private func textura(_ p: CVPixelBuffer, _ usar: MTLTextureUsage) -> MTLTexture? { var t: CVMetalTexture?; CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, [kCVMetalTextureUsage: usar.rawValue] as CFDictionary, .bgra8Unorm, CVPixelBufferGetWidth(p), CVPixelBufferGetHeight(p), 0, &t); return t.flatMap(CVMetalTextureGetTexture) }
    /// Sem placa de vídeo na hora, devolve o quadro como veio.
    func por(_ q: CVPixelBuffer, _ v: Lupa.Vista) -> CVPixelBuffer {
        let l = CVPixelBufferGetWidth(q), a = CVPixelBufferGetHeight(q)
        if piscina == nil || lado != (l, a) { lado = (l, a); piscina = nil; CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferWidthKey: l, kCVPixelBufferHeightKey: a, kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &piscina) }
        var s: CVPixelBuffer?; guard let piscina, CVPixelBufferPoolCreatePixelBuffer(nil, piscina, &s) == 0, let s, let de = textura(q, .shaderRead), let para = textura(s, .shaderWrite), let o = ordens.makeCommandBuffer(), let e = o.makeComputeCommandEncoder() else { return q }
        var u = U(centro: .init(Float(v.centro.x), Float(1 - v.centro.y)), tam: .init(Float(l), Float(a)), raio: Float(max(0.01, v.raio)), forca: Float(v.forca), brilho: Float(v.brilho), aumento: Float(Self.aumento))
        e.setComputePipelineState(cano); e.setTexture(de, index: 0); e.setTexture(para, index: 1); e.setBytes(&u, length: MemoryLayout<U>.stride, index: 0); e.dispatchThreads(MTLSize(width: l, height: a, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding(); o.commit(); o.waitUntilCompleted(); return o.status == .completed ? s : q
    }
    private static let sombras = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 centro, tam; float raio, forca, brilho, aumento; };
    constexpr sampler S(filter::linear, address::clamp_to_edge);
    // Catmull-Rom em nove leituras: ampliado duas vezes, o linear ficaria borrado.
    float3 nitido(texture2d<float> t, float2 uv, float2 tam) {
        float2 p = uv * tam, c = floor(p - .5) + .5, f = p - c; float2 a = f * (-.5 + f * (1 - .5 * f)), b = 1 + f * f * (-2.5 + 1.5 * f), d = f * (.5 + f * (2 - 1.5 * f)), e = f * f * (-.5 + .5 * f), m = b + d;
        float2 x0 = (c - 1) / tam, x1 = (c + d / m) / tam, x2 = (c + 2) / tam; float3 s = 0;
        s += t.sample(S, float2(x0.x, x0.y)).rgb * a.x * a.y + t.sample(S, float2(x1.x, x0.y)).rgb * m.x * a.y + t.sample(S, float2(x2.x, x0.y)).rgb * e.x * a.y;
        s += t.sample(S, float2(x0.x, x1.y)).rgb * a.x * m.y + t.sample(S, float2(x1.x, x1.y)).rgb * m.x * m.y + t.sample(S, float2(x2.x, x1.y)).rgb * e.x * m.y;
        s += t.sample(S, float2(x0.x, x2.y)).rgb * a.x * e.y + t.sample(S, float2(x1.x, x2.y)).rgb * m.x * e.y + t.sample(S, float2(x2.x, x2.y)).rgb * e.x * e.y; return saturate(s);
    }
    kernel void vidro(texture2d<float> de [[texture(0)]], texture2d<float, access::write> para [[texture(1)]], constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        float2 px = float2(g) + .5, uv = px / u.tam, q = float2(uv.x * u.tam.x / u.tam.y, uv.y), v = q - u.centro; float d = length(v) / u.raio, fio = 1 / (u.raio * u.tam.y); float3 c = de.sample(S, uv).rgb;
        if (d > max(1.5, 1 + .09 / u.raio)) { para.write(float4(c, 1), g); return; }
        // Sombra embaixo, para a lupa descolar da imagem.
        float som = (length(v - float2(0, .012)) - u.raio) / .07; float3 fora = c * (1 - .34 * u.forca * smoothstep(1., 0., som));
        // Zoom reto: a mesma ampliação do centro até o aro, sem curva nem reflexo.
        float borda = 1 - 5.5 * fio; float3 dentro = nitido(de, (u.centro + v / u.aumento) * float2(u.tam.y / u.tam.x, 1), u.tam);
        // Aro fino, da mesma grossura em qualquer tamanho: claro em cima, violeta embaixo; acende quando a mão pega.
        float2 n = d > .001 ? v / (d * u.raio) : float2(0); float3 aro = mix(float3(.42, .25, .72), float3(.93, .89, 1.), smoothstep(.15, .95, .5 - .45 * n.y - .25 * n.x)); aro = mix(aro, float3(.80, .62, 1.), u.brilho * .65);
        float3 x = mix(dentro, aro, smoothstep(borda - fio, borda + fio, d)); x = mix(x, fora, smoothstep(1 - fio, 1 + fio, d));
        x += float3(.55, .32, 1.) * u.brilho * .42 * exp(-(d - 1) * u.raio * 70) * step(1, d);
        para.write(float4(saturate(mix(c, x, u.forca)), 1), g);
    }
    """
}
