import CoreImage
import Foundation
import Vision

/// Mãos unidas na frente do peito, dedos para cima. Segurar meio segundo dispara; só vale de novo depois de separar as mãos.
///
/// O macOS costuma ver mãos unidas como uma mão só. Uma mão sozinha não basta, porque seria igual a apoiar o queixo:
/// por isso a mão vista é tapada e a outra precisa aparecer em parte das leituras.
public struct MaosJuntas {
    public enum Leitura: Equatable { case nada, uma, duas }
    public static let segurar = 0.5
    private var desde: Double?, soltas: Double?, armado = true, provas: [Double] = [], leituras: [(s: Double, viu: Bool)] = []
    public init() {}

    /// Diz "agora" uma vez por gesto. Na volta basta ver uma mão em pé: voltar sem querer é bem menos grave que sumir sem querer.
    public mutating func entrar(_ l: Leitura, _ s: Double, volta: Bool = false) -> Bool {
        provas.removeAll { s - $0 > 1 }; leituras.removeAll { s - $0.s > 0.75 }; leituras.append((s, l != .nada))
        if l != .nada {
            soltas = nil; if desde == nil { desde = s }; if l == .duas { provas.append(s) }
            if armado, s - desde! >= Self.segurar, volta ? firme : provas.count >= 2 { armado = false; return true }; return false
        }
        if soltas == nil { soltas = s }
        // Uma ou duas falhas de leitura não zeram a contagem; 0,25 s sem mãos, sim. Um pouco mais libera o próximo gesto.
        if s - soltas! >= 0.25 { desde = nil; provas = [] }; if s - soltas! >= 0.35 { armado = true }; return false
    }

    /// Uma mão que aparece e some na leitura não é gesto: três em cada quatro leituras recentes precisam vê-la.
    private var firme: Bool { let v = leituras.filter(\.viu).count; return v >= 4 && v * 4 >= leituras.count * 3 }

    public struct Mao { public var pulso, base, ponta: CGPoint, clareza: Float
        public init(pulso: CGPoint, base: CGPoint, ponta: CGPoint, clareza: Float = 1) { self.pulso = pulso; self.base = base; self.ponta = ponta; self.clareza = clareza }
        var palma: Double { hypot(base.x - pulso.x, base.y - pulso.y) } }
    /// Pontos em alturas do recorte, y para cima. `largura` é a do recorte na mesma medida.
    static func emPe(_ m: Mao, largura: Double, centro: Double = 0.5) -> Bool { m.base.y - m.pulso.y > 0.6 * m.palma && m.palma > 0.07 && abs(m.base.x / largura - centro) < 0.2 }
    public static func juntas(_ a: Mao, _ b: Mao, largura: Double, centro: Double = 0.5) -> Bool { let t = max(a.palma, b.palma); return emPe(a, largura: largura, centro: centro) && emPe(b, largura: largura, centro: centro) && hypot(a.base.x - b.base.x, a.base.y - b.base.y) < 0.9 * t && min(a.palma, b.palma) > 0.45 * t }

    /// O peito, a partir do rosto: é onde as mãos se juntam.
    public static func peito(_ rosto: CGRect, proporcao p: Double) -> CGRect {
        let l = rosto.height * 2.3; return CGRect(x: rosto.midX - l * 0.8 / p, y: rosto.minY - l * 0.75, width: l * 1.6 / p, height: l).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    public static func rosto(_ q: CVPixelBuffer) -> CGRect? { let f = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cvPixelBuffer: q).perform([f]); return f.results?.map(\.boundingBox).max { $0.height < $1.height } }

    private static func maos(_ c: CGImage) -> [Mao] {
        let h = VNDetectHumanHandPoseRequest(), p = Double(c.width) / Double(c.height); h.maximumHandCount = 2; try? VNImageRequestHandler(cgImage: c).perform([h])
        return (h.results ?? []).compactMap { o in
            guard let t = try? o.recognizedPoints(.all), let w = t[.wrist], let b = t[.middleMCP], w.confidence > 0.1, b.confidence > 0.3 else { return nil }
            func q(_ v: VNRecognizedPoint) -> CGPoint { CGPoint(x: v.x * p, y: v.y) }
            let alta = [t[.middleTip], t[.indexTip]].compactMap { $0 }.max { $0.y < $1.y } ?? b; return Mao(pulso: q(w), base: q(b), ponta: q(alta), clareza: t.values.map(\.confidence).reduce(0, +) / Float(max(1, t.count)))
        }
    }
    public static func ler(_ c: CGImage, centro: Double = 0.5) -> Leitura {
        let l = Double(c.width) / Double(c.height), v = maos(c).filter { emPe($0, largura: l, centro: centro) }; guard let m = v.first else { return .nada }
        if v.count > 1, juntas(v[0], v[1], largura: l, centro: centro) { return .duas }
        // Tapa a mão vista, do nó do dedo médio para o lado do pulso dela, e procura a outra no que sobrou.
        let w = Double(c.width), a = Double(c.height), dir = m.pulso.x > m.base.x
        guard let x = CGContext(data: nil, width: c.width, height: c.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .uma }
        x.draw(c, in: CGRect(x: 0, y: 0, width: w, height: a)); x.setFillColor(CGColor(gray: 0.1, alpha: 1))
        for folga in [0.0, 0.25] { let k = (m.base.x + (dir ? -folga : folga) * m.palma) * a; x.fill(dir ? CGRect(x: k, y: 0, width: w, height: a) : CGRect(x: 0, y: 0, width: k, height: a)); if let i = x.makeImage(), maos(i).contains(where: { $0.clareza > 0.42 }) { return .duas } }
        return .uma
    }
    public static func ler(_ q: CVPixelBuffer, rosto: CGRect, luz: Double = 1, _ ci: CIContext) -> Leitura {
        let l = CGFloat(CVPixelBufferGetWidth(q)), a = CGFloat(CVPixelBufferGetHeight(q)), r = peito(rosto, proporcao: l / a)
        func olhar(_ r: CGRect, _ lado: CGFloat) -> Leitura {
            guard r.width > 0.05, r.height > 0.05 else { return .nada }
            let z = CGRect(x: r.minX * l, y: r.minY * a, width: r.width * l, height: r.height * a).integral, k = min(1, lado / z.width); var i = CIImage(cvPixelBuffer: q).cropped(to: z).transformed(by: .init(scaleX: k, y: k)); let onde = i.extent.integral
            // Sala escura: clareia só para o reconhecedor; a imagem da ligação não muda.
            if luz < 0.3 { i = i.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.05, "inputSharpness": 0.2]).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: min(3, log2(0.4 / max(0.03, luz)))]) }
            return ci.createCGImage(i, from: onde).map { ler($0, centro: (rosto.midX - r.minX) / r.width) } ?? .nada
        }
        // Perto da câmera, o peito sai do quadro: aí vale olhar a imagem toda.
        let p = olhar(r, 420); return p == .nada ? olhar(CGRect(x: 0, y: 0, width: 1, height: 1), 640) : p
    }
}
