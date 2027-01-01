import CoreImage
import Foundation
import Vision

/// O selo do jutsu: dedos trançados, os dois indicadores para cima, parado na frente do peito. Segurar dispara; só vale de novo depois de soltar.
///
/// O macOS vê as duas mãos trançadas como uma só, com médio, anelar e mínimo atravessados de lado, sem subir. Mão aberta,
/// tchau, joinha, punho e dedo apontado não fazem isso. É esse desenho que se compara, e não quantas mãos aparecem.
public struct MaosJuntas {
    public enum Leitura: Equatable, Sendable { case nada, mao, jutsu }
    public static let segurar = 0.6
    private var armado = true, soltas: Double?, leituras: [(s: Double, v: Vista)] = []
    public init() {}
    /// `solto: false`: a mão já está no gesto, e só vale depois de soltar.
    init(solto: Bool) { armado = solto }

    /// O que um quadro mostrou. `onde` e `palma` em alturas da imagem, para saber se a mão está parada.
    public struct Vista: Sendable { public var leitura: Leitura, onde: CGPoint, palma: Double, desenho: Desenho?
        /// Por que uma mão não valeu como jutsu: vai só para o registro.
        public var motivo = ""
        public init(_ l: Leitura, onde: CGPoint = .zero, palma: Double = 0.1, desenho: Desenho? = nil) { leitura = l; self.onde = onde; self.palma = palma; self.desenho = desenho } }

    /// Diz "agora" uma vez por gesto: o desenho certo, quase sem falhas e sem andar, durante todo o tempo de segurar.
    public mutating func entrar(_ v: Vista, _ s: Double) -> Bool {
        leituras.removeAll { s - $0.s > Self.segurar + 0.05 }; leituras.append((s, v))
        if v.leitura == .jutsu { soltas = nil } else { if soltas == nil { soltas = s }; if s - soltas! >= 0.35 { armado = true } }
        guard armado, v.leitura == .jutsu, s - leituras[0].s >= Self.segurar - 0.1 else { return false }
        let b = leituras.filter { $0.v.leitura == .jutsu }.map(\.v); let outra = leituras.count { $0.v.leitura == .mao }
        // Quadro em que o macOS não viu mão nenhuma é falta de notícia. Mão em outra forma é que diz não.
        guard b.count >= 4, b.count * 5 >= leituras.count * 3, outra * 5 <= leituras.count, leituras.prefix(3).contains(where: { $0.v.leitura == .jutsu }) else { return false }
        let x = b.map(\.onde.x), y = b.map(\.onde.y), anda = max(x.max()! - x.min()!, y.max()! - y.min()!); guard anda < 0.6 * b.map(\.palma).reduce(0, +) / Double(b.count) else { return false }
        armado = false; return true
    }

    /// Nove juntas da mão em relação ao nó do dedo médio, em palmas, sempre com os dedos para o mesmo lado. Indicador e polegar ficam fora: com as mãos trançadas o macOS os troca de mão.
    public struct Desenho: Codable, Equatable, Sendable {
        public var pontos: [Double]
        public init?(_ p: [Double]) { guard p.count == 18, p.allSatisfy(\.isFinite) else { return nil }; pontos = p }
        /// Quanto médio, anelar e mínimo sobem e atravessam.
        public var sobe: Double { media(1) }
        public var lado: Double { media(0) }
        /// Da base à ponta de cada dedo, no eixo pedido.
        private func media(_ eixo: Int) -> Double { var t = 0.0; for dedo in 0..<3 { t += pontos[dedo * 6 + 4 + eixo] - pontos[dedo * 6 + eixo] }; return t / 3 }
        public func longe(_ o: Desenho) -> Double { var t = 0.0; for i in stride(from: 0, to: 18, by: 2) { let x = pontos[i] - o.pontos[i], y = pontos[i + 1] - o.pontos[i + 1]; t += hypot(x, y) }; return t / 9 }
        /// Quanto a junta do meio fica acima da linha entre a base e a ponta: dedo dobrado, e não só esticado de lado.
        public var arco: Double { var t = 0.0; for dedo in 0..<3 { let i = dedo * 6; t += pontos[i + 3] - (pontos[i + 1] + pontos[i + 5]) / 2 }; return t / 3 }
        /// Dedos atravessados e dobrados. Fora disso não é jutsu, nem se a pessoa ensinar.
        public var trancado: Bool { sobe > -0.45 && sobe < 0.5 && lado > 0.65 && lado < 1.8 && arco > 0.09 }
        public static func meio(_ d: [Desenho]) -> Desenho? { d.isEmpty ? nil : Desenho((0..<18).map { i in d.map { $0.pontos[i] }.sorted()[d.count / 2] }) }
        /// Medido num vídeo do gesto: vale até a pessoa ensinar o dela.
        public static let padrao = Desenho([0, 0, 0.48, 0.38, 1.23, -0.07, -0.03, -0.14, 0.44, 0.23, 1.21, -0.13, -0.02, -0.31, 0.40, 0, 1.06, -0.21])!
    }
    /// O gesto de quem usa. Guarda só as medidas, nunca imagem.
    public struct Modelo: Codable, Equatable, Sendable {
        public var desenho: Desenho, folga: Double
        public static let padrao = Modelo(desenho: .padrao, folga: 0.42)
        public init(desenho: Desenho, folga: Double) { self.desenho = desenho; self.folga = folga }
        public func serve(_ d: Desenho) -> Bool { d.trancado && desenho.longe(d) < folga }
        public static func guardado(_ d: UserDefaults = .standard) -> Modelo { d.data(forKey: "jutsu").flatMap { try? JSONDecoder().decode(Modelo.self, from: $0) } ?? .padrao }
        public static func ensinado(_ d: UserDefaults = .standard) -> Bool { d.data(forKey: "jutsu") != nil }
        public func guardar(_ d: UserDefaults = .standard) { d.set(try? JSONEncoder().encode(self), forKey: "jutsu") }
        public static func esquecer(_ d: UserDefaults = .standard) { d.removeObject(forKey: "jutsu") }
    }
    public enum Licao: Equatable, Sendable { case aprendi(Modelo), semMao, aberta, tremida }
    /// Aprende com a pessoa segurando o gesto. Mão aberta não serve: seria igual a acenar.
    public static func aprender(_ v: [Vista]) -> Licao {
        let d = v.compactMap(\.desenho); guard d.count >= 10, d.count * 2 >= v.count else { return .semMao }
        let t = d.filter(\.trancado); guard t.count * 10 >= d.count * 6, let m = Desenho.meio(t), m.trancado else { return .aberta }
        let e = t.map(m.longe).sorted(), p = e[e.count * 8 / 10]; guard p < 0.45 else { return .tremida }
        return .aprendi(Modelo(desenho: m, folga: min(0.5, max(0.3, p * 1.6 + 0.08))))
    }

    public static func rosto(_ q: CVPixelBuffer) -> CGRect? { let f = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cvPixelBuffer: q).perform([f]); return f.results?.map(\.boundingBox).max { $0.height < $1.height } }

    private static let juntas: [VNHumanHandPoseObservation.JointName] = [.middleMCP, .middlePIP, .middleTip, .ringMCP, .ringPIP, .ringTip, .littleMCP, .littlePIP, .littleTip]
    /// Uma mão em pé: o nó acima do pulso. Medidas em alturas do recorte.
    static func medir(_ o: VNHumanHandPoseObservation, proporcao p: Double) -> (no: CGPoint, palma: Double, desenho: Desenho, empe: Bool, firme: Bool)? {
        guard let t = try? o.recognizedPoints(.all), let w = t[.wrist], let b = t[.middleMCP], w.confidence > 0.1, b.confidence > 0.3 else { return nil }
        let palma = hypot((b.x - w.x) * p, b.y - w.y); guard palma > 0.05, b.y - w.y > 0.6 * palma else { return nil }
        let v = juntas.compactMap { t[$0] }; guard v.count == 9, v.filter({ $0.confidence > 0.25 }).count >= 7 else { return nil }
        let x = v.map { ($0.x - b.x) * p / palma }, y = v.map { ($0.y - b.y) / palma }, k: Double = x[2] + x[5] + x[8] < x[0] + x[3] + x[6] ? -1 : 1
        // No jutsu os indicadores sobem e os polegares ficam perto deles. Coração com as mãos e "ok" também dobram os dedos de lado, mas com o polegar lá embaixo.
        func alto(_ n: VNHumanHandPoseObservation.JointName) -> Double? { t[n].flatMap { $0.confidence > 0.1 ? ($0.y - b.y) / palma : nil } }
        let empe = (alto(.thumbTip) ?? 0) > -0.5 && (alto(.indexPIP) ?? 1) > 0.1
        let firme = empe && (alto(.thumbTip) ?? -1) > -0.5 && (alto(.indexPIP) ?? 0) > 0.25
        return Desenho((0..<9).flatMap { [x[$0] * k, y[$0]] }).map { (CGPoint(x: b.x * p, y: b.y), palma, $0, empe, firme) }
    }
    /// `queixo` e `centro` em alturas e larguras do recorte. Mão encostada no queixo também dobra os dedos de lado, mas sem indicador em pé.
    public static func ler(_ c: CGImage, modelo m: Modelo = .padrao, queixo: Double = 1, centro: Double = 0.5, folga: Double = 0.22) -> Vista {
        let h = VNDetectHumanHandPoseRequest(), p = Double(c.width) / Double(c.height); h.maximumHandCount = 2; try? VNImageRequestHandler(cgImage: c).perform([h])
        let v = (h.results ?? []).compactMap { medir($0, proporcao: p) }.filter { abs($0.no.x / p - centro) < folga }; guard !v.isEmpty else { return Vista(.nada) }
        let e = v.min { m.desenho.longe($0.desenho) < m.desenho.longe($1.desenho) }!, baixa = queixo - e.no.y > 0.5 * e.palma
        // Abaixo do queixo basta o gesto. Na altura do rosto, comum com a pessoa perto da câmera, os indicadores têm de ser vistos em pé.
        let motivo = !e.desenho.trancado ? "dedos" : !m.serve(e.desenho) ? "forma" : !e.empe ? "indicador" : !baixa && !e.firme ? "rosto" : ""
        var v2 = Vista(motivo.isEmpty ? .jutsu : .mao, onde: e.no, palma: e.palma, desenho: e.desenho); v2.motivo = motivo; return v2
    }
    /// Onde procurar, em alturas do rosto: quanto desce do queixo, altura da janela e largura em pontos.
    /// O macOS só enxerga mãos trançadas quando elas enchem boa parte da imagem, e longe da câmera são pequenas: uma janela só não basta.
    private static let janelas: [(desce: Double, alta: Double, lado: Double)] = [(1.35, 1.5, 420), (1.73, 2.3, 420), (1.9, 1.5, 420), (1.15, 1.15, 300), (1.73, 2.3, 300), (1.7, 1.15, 300), (0.7, 1.5, 420), (0.5, 1.15, 300)]
    /// Procura o gesto em até três janelas por quadro e começa pela que funcionou no quadro anterior.
    public struct Busca {
        private var boa = 0, vez = 0
        public init() {}
        public mutating func ler(_ q: CVPixelBuffer, rosto: CGRect, luz: Double = 1, modelo: Modelo = .padrao, _ ci: CIContext) -> Vista {
            // Perto da câmera as mãos sobem até o rosto, e o peito sai do quadro.
            let uteis = rosto.height > 0.36 ? [0, 6, 1, 7, 3] : [0, 1, 2, 3, 4, 5], n = uteis.count; if !uteis.contains(boa) { boa = uteis[0] }
            var melhor = Vista(.nada), ordem = [boa], k = 0; while ordem.count < 3 { let j = uteis[(vez + k) % n]; k += 1; if j != boa { ordem.append(j) } }; vez = (vez + k) % n
            for j in ordem { let v = MaosJuntas.ler(q, rosto: rosto, janela: j, luz: luz, modelo: modelo, ci)
                if v.leitura == .jutsu { boa = j; return v }
                if let d = v.desenho, melhor.desenho.map({ modelo.desenho.longe(d) < modelo.desenho.longe($0) }) ?? true { melhor = v } }
            // Perto da câmera, o peito sai do quadro: aí vale olhar a imagem toda.
            return melhor.leitura == .nada && rosto.height > 0.4 ? MaosJuntas.ler(q, rosto: rosto, janela: nil, luz: luz, modelo: modelo, ci) : melhor
        }
    }
    static func ler(_ q: CVPixelBuffer, rosto: CGRect, janela: Int?, luz: Double, modelo: Modelo, _ ci: CIContext) -> Vista {
        let l = CGFloat(CVPixelBufferGetWidth(q)), a = CGFloat(CVPixelBufferGetHeight(q)), p = l / a; var r = CGRect(x: 0, y: 0, width: 1, height: 1), lado = 640.0
        if let janela { let j = janelas[janela], h = rosto.height * j.alta, w = h * 1.6 / p; lado = j.lado; r = CGRect(x: rosto.midX - w / 2, y: rosto.minY - rosto.height * j.desce, width: w, height: h).intersection(r) }
        guard r.width > 0.05, r.height > 0.05 else { return Vista(.nada) }
        let z = CGRect(x: r.minX * l, y: r.minY * a, width: r.width * l, height: r.height * a).integral, k = min(1.5, lado / z.width); var i = CIImage(cvPixelBuffer: q).cropped(to: z).transformed(by: .init(scaleX: k, y: k)); let onde = i.extent.integral
        // Sala escura: clareia só para o reconhecedor; a imagem da ligação não muda.
        if luz < 0.3 { i = i.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.05, "inputSharpness": 0.2]).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: min(3, log2(0.4 / max(0.03, luz)))]) }
        guard let g = ci.createCGImage(i, from: onde) else { return Vista(.nada) }
        var v = ler(g, modelo: modelo, queixo: (rosto.minY - r.minY) / r.height, centro: (rosto.midX - r.minX) / r.width, folga: janela == nil ? 0.22 : 0.9 * rosto.height / p / r.width)
        v.onde = CGPoint(x: r.minX * l / a + v.onde.x * r.height, y: r.minY + v.onde.y * r.height); v.palma *= r.height; return v
    }
}
