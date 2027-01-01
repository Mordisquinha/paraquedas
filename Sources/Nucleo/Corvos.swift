import Foundation
import Metal
import CoreVideo
import CoreGraphics
import simd

/// Some em corvos e volta. Recebe o quadro da câmera e a máscara da pessoa; devolve o quadro que os outros veem.
/// Enquanto a pessoa está sumida, a saída é só o fundo congelado: nenhum pixel da câmera passa.
public final class Corvos {
    public enum Estado: Equatable { case visivel, sumindo, sumido, voltando }
    public private(set) var estado = Estado.visivel
    /// A última leitura achou a câmera em outro lugar.
    public private(set) var mexeu = false
    public static let sumir = 4.0, ritmoDaVolta = 1.25, voltar = sumir / ritmoDaVolta
    public let largura: Int, altura: Int
    private static let rl = 320, ra = 180

    private struct U { var tam: SIMD2<Float>; var t, corta, tinta, verm, frio, placa, fim, semente: Float }
    private struct Bicho { var pos: SIMD2<Float>, tam: SIMD2<Float>; var giro, quadro, alfa, borrao: Float }
    private struct Semente { var origem, rumo: SIMD2<Float>; var nasce, vida, tam, giro, gira, bate, perto: Float; var pena: Bool }

    private let gpu: MTLDevice, ordens: MTLCommandQueue, tela: MTLRenderPipelineState, bichos: MTLRenderPipelineState, aprende: MTLComputePipelineState, reduz: MTLComputePipelineState, reduzCam: MTLComputePipelineState
    private let atlas: MTLTexture, fundo: MTLTexture, pequeno: MTLBuffer, agoraP: MTLBuffer, remendo: MTLTexture
    private var mascara: MTLTexture, cache: CVMetalTextureCache, piscina: CVPixelBufferPool
    private var inicio = 0.0, sementes: [Semente] = [], pontos: [SIMD2<Float>] = []

    public init?(largura: Int = 1280, altura: Int = 720) {
        guard let g = MTLCreateSystemDefaultDevice(), let o = g.makeCommandQueue(), let b = try? g.makeLibrary(source: Self.sombras, options: nil) else { return nil }
        gpu = g; ordens = o; self.largura = largura; self.altura = altura
        func textura(_ f: MTLPixelFormat, _ l: Int, _ a: Int, mip: Bool) -> MTLTexture { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: l, height: a, mipmapped: mip); d.usage = [.shaderRead, .shaderWrite]; return g.makeTexture(descriptor: d)! }
        func cano(_ v: String, _ f: String, mistura: Bool) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor(); d.vertexFunction = b.makeFunction(name: v); d.fragmentFunction = b.makeFunction(name: f); let c = d.colorAttachments[0]!; c.pixelFormat = .bgra8Unorm
            if mistura { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
            return try? g.makeRenderPipelineState(descriptor: d)
        }
        guard let t = cano("telaV", "telaF", mistura: false), let c = cano("bichoV", "bichoF", mistura: true), let a = b.makeFunction(name: "aprende"), let ap = try? g.makeComputePipelineState(function: a), let p = b.makeFunction(name: "reduz"), let pp = try? g.makeComputePipelineState(function: p), let pc = b.makeFunction(name: "reduzCam"), let ppc = try? g.makeComputePipelineState(function: pc), let at = Self.desenhar(g, o) else { return nil }
        tela = t; bichos = c; aprende = ap; reduz = pp; reduzCam = ppc; atlas = at
        fundo = textura(.rgba16Float, largura, altura, mip: false); remendo = textura(.rgba32Float, Self.rl, Self.ra, mip: false); pequeno = g.makeBuffer(length: Self.rl * Self.ra * 16, options: .storageModeShared)!; agoraP = g.makeBuffer(length: Self.rl * Self.ra * 16, options: .storageModeShared)!; mascara = textura(.r8Unorm, 8, 8, mip: false)
        mascara.replace(region: MTLRegionMake2D(0, 0, 8, 8), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 64), bytesPerRow: 8)
        var k: CVMetalTextureCache?; CVMetalTextureCacheCreate(nil, nil, g, nil, &k); var z: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferWidthKey: largura, kCVPixelBufferHeightKey: altura, kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &z)
        guard let k, let z else { return nil }; cache = k; piscina = z
    }

    /// Começa a sumir ou a voltar. No meio do efeito, não faz nada.
    @discardableResult public func alternar(_ agora: Double) -> Bool {
        guard estado == .visivel || estado == .sumido else { return false }
        estado = estado == .visivel ? .sumindo : .voltando; inicio = agora; if estado == .sumindo { remendar() }; semear(); return true
    }
    /// Precisa da máscara a cada quadro só enquanto o efeito acontece.
    public var emTransicao: Bool { estado == .sumindo || estado == .voltando }

    /// A máscara vem da Vision em 8 bits: 255 é pessoa.
    public func por(mascara m: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddress(m) else { return }; let l = CVPixelBufferGetWidth(m), a = CVPixelBufferGetHeight(m), r = CVPixelBufferGetBytesPerRow(m)
        // Uma textura nova por máscara: a placa de vídeo ainda pode estar lendo a anterior.
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: l, height: a, mipmapped: true); d.usage = .shaderRead; guard let t = gpu.makeTexture(descriptor: d) else { return }
        t.replace(region: MTLRegionMake2D(0, 0, l, a), mipmapLevel: 0, withBytes: p, bytesPerRow: r)
        if let c = ordens.makeCommandBuffer(), let e = c.makeBlitCommandEncoder() { e.generateMipmaps(for: t); e.endEncoding(); c.commit() }; mascara = t
        let b = p.assumingMemoryBound(to: UInt8.self); var q: [SIMD2<Float>] = []
        for y in stride(from: 2, to: a, by: max(1, a / 64)) { for x in stride(from: 2, to: l, by: max(1, l / 96)) where b[y * r + x] > 150 { q.append(.init(Float(x) / Float(l), Float(y) / Float(a))) } }
        if q.count > 20 { pontos = q }
    }

    /// Guarda o que aparece em volta da pessoa. Nunca aprende com ela sumida, para não gravar a pessoa no fundo.
    /// Se a luz mudou, o pedaço tapado acompanha o que está à vista; sem isso sobraria um vulto.
    public func aprender(_ quadro: CVPixelBuffer) {
        guard estado == .visivel, let c = textura(quadro), let o = ordens.makeCommandBuffer(), let e = o.makeComputeCommandEncoder() else { return }
        let l = Self.rl, a = Self.ra, g = MTLSize(width: l, height: a, depth: 1), w = MTLSize(width: 8, height: 8, depth: 1)
        e.setComputePipelineState(reduz); e.setTexture(fundo, index: 0); e.setBuffer(pequeno, offset: 0, index: 0); e.dispatchThreads(g, threadsPerThreadgroup: w)
        e.setComputePipelineState(reduzCam); e.setTexture(c, index: 0); e.setTexture(mascara, index: 1); e.setBuffer(agoraP, offset: 0, index: 0); e.dispatchThreads(g, threadsPerThreadgroup: w); e.endEncoding(); o.commit(); o.waitUntilCompleted()
        let v = pequeno.contents().assumingMemoryBound(to: SIMD4<Float>.self), n = agoraP.contents().assumingMemoryBound(to: SIMD4<Float>.self); var s0 = SIMD4<Float>.zero, s1 = SIMD4<Float>.zero
        for i in 0..<l * a where v[i].w > 0.5 && n[i].w > 0.5 { s0 += v[i]; s1 += n[i] }
        var ganho = SIMD4<Float>(1, 1, 1, 1); if s0.w > Float(l * a) * 0.05 { for k in 0..<3 { ganho[k] = min(4, max(0.25, (s1[k] + 0.5) / (s0[k] + 0.5))) } }
        // O que estava à vista não bate mais com o que se vê: a câmera mudou de lugar. O pedaço tapado deixou de valer.
        if s0.w > Float(l * a) * 0.05 { var erro: Float = 0; for i in 0..<l * a where v[i].w > 0.5 && n[i].w > 0.5 { var z = v[i] * ganho - n[i]; z.w = 0; erro += simd_reduce_add(simd_abs(z)) }; mexeu = erro > 0.14 * (s1.x + s1.y + s1.z) + 0.01 * s1.w; if mexeu { ganho.w = 0 } }
        guard let o = ordens.makeCommandBuffer(), let e = o.makeComputeCommandEncoder() else { return }
        e.setComputePipelineState(aprende); e.setTexture(c, index: 0); e.setTexture(mascara, index: 1); e.setTexture(fundo, index: 2); e.setBytes(&ganho, length: 16, index: 0); e.dispatchThreads(MTLSize(width: largura, height: altura, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding(); o.commit()
    }
    /// Quanto do quadro a máscara considera pessoa, e se ela cobre um ponto (o rosto).
    public static func cobre(_ m: CVPixelBuffer, rosto r: CGRect?) -> (area: Double, rosto: Bool) {
        CVPixelBufferLockBaseAddress(m, .readOnly); defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }; guard let b = CVPixelBufferGetBaseAddress(m)?.assumingMemoryBound(to: UInt8.self) else { return (0, false) }
        let l = CVPixelBufferGetWidth(m), a = CVPixelBufferGetHeight(m), f = CVPixelBufferGetBytesPerRow(m); var n = 0, t = 0, d = 0, dt = 0
        for y in stride(from: 1, to: a, by: 4) { for x in stride(from: 1, to: l, by: 4) { let p = b[y * f + x] > 127; t += 1; if p { n += 1 }; if let r, r.contains(CGPoint(x: Double(x) / Double(l), y: 1 - Double(y) / Double(a))) { dt += 1; if p { d += 1 } } } }
        return (Double(n) / Double(max(1, t)), dt > 0 && Double(d) > 0.7 * Double(dt))
    }

    /// O pedaço da parede que a pessoa sempre tapou.
    private func remendar() {
        let l = Self.rl, a = Self.ra; guard let o = ordens.makeCommandBuffer(), let e = o.makeComputeCommandEncoder() else { return }
        e.setComputePipelineState(reduz); e.setTexture(fundo, index: 0); e.setBuffer(pequeno, offset: 0, index: 0); e.dispatchThreads(MTLSize(width: l, height: a, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)); e.endEncoding(); o.commit(); o.waitUntilCompleted()
        let m = pequeno.contents().assumingMemoryBound(to: SIMD4<Float>.self); var v = Array(UnsafeBufferPointer(start: m, count: l * a)); Remendo.completar(&v, l, a)
        remendo.replace(region: MTLRegionMake2D(0, 0, l, a), mipmapLevel: 0, withBytes: v, bytesPerRow: l * 16)
    }

    /// Autoteste: parede clara, móvel escuro com a borda inclinada, corpo na frente. Devolve a parte dos pontos tapados com erro visível.
    public static func ensaiarRemendo() -> Double {
        let l = rl, a = ra; func cena(_ x: Int, _ y: Int) -> SIMD4<Float> { Double(y) < 70 - Double(x) * 0.08 ? .init(0.3, 0.2, 0.17, 1) : .init(0.04, 0.045, 0.03, 1) }
        func corpo(_ x: Int, _ y: Int) -> Bool { abs(x - 160) < 32 && y > 30 || abs(x - 160) < 90 && y > 115 }
        var v = (0..<l * a).map { corpo($0 % l, $0 / l) ? SIMD4<Float>.zero : cena($0 % l, $0 / l) }; Remendo.completar(&v, l, a)
        let t = (0..<l * a).filter { corpo($0 % l, $0 / l) }; return Double(t.filter { abs(v[$0].x - cena($0 % l, $0 / l).x) > 0.04 }.count) / Double(t.count)
    }

    /// Devolve o quadro para a ligação.
    public func quadro(_ q: CVPixelBuffer, _ agora: Double) -> CVPixelBuffer? {
        var t = agora - inicio
        if estado == .sumindo, t >= Self.sumir { estado = .sumido }; if estado == .voltando, t >= Self.voltar { estado = .visivel }
        if estado == .visivel { return q }
        let volta = estado == .voltando; if estado == .sumido { t = Self.sumir } else if volta { t = Self.sumir - t * Self.ritmoDaVolta }
        guard let cam = textura(q), let saida = novo(), let alvo = textura(saida), let o = ordens.makeCommandBuffer() else { return nil } // sem quadro é melhor que mostrar a pessoa
        func s(_ a: Double, _ b: Double) -> Float { let x = min(1, max(0, (t - a) / (b - a))); return Float(x * x * (3 - 2 * x)) }
        let verm = volta ? 0 : s(0, 0.06) * (1 - s(0.34, 0.46))
        var u = U(tam: .init(Float(largura), Float(altura)), t: Float(agora.truncatingRemainder(dividingBy: 1000)), corta: s(0.45, 1.75), tinta: s(0.3, 0.85), verm: verm, frio: s(0.3, 0.55) * (1 - s(2.4, 3.7)), placa: s(0.35, 1.5), fim: volta ? 1 - s(0, 0.35) : 0, semente: Float(inicio.truncatingRemainder(dividingBy: 97)))
        let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = alvo; d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
        guard let e = o.makeRenderCommandEncoder(descriptor: d) else { return nil }
        // Sumida, a câmera nem chega à placa de vídeo: no lugar dela vai o próprio fundo.
        e.setRenderPipelineState(tela); e.setFragmentTexture(estado == .sumido ? remendo : cam, index: 0); e.setFragmentTexture(mascara, index: 1); e.setFragmentTexture(fundo, index: 2); e.setFragmentTexture(remendo, index: 3); e.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        let v = estado == .sumido ? [] : voando(t, agora); if !v.isEmpty, let m = gpu.makeBuffer(bytes: v, length: MemoryLayout<Bicho>.stride * v.count) { e.setRenderPipelineState(bichos); e.setVertexBuffer(m, offset: 0, index: 0); e.setVertexBytes(&u, length: MemoryLayout<U>.stride, index: 1); e.setFragmentTexture(atlas, index: 0); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: v.count) }
        e.endEncoding(); o.commit(); o.waitUntilCompleted(); return saida
    }

    private func textura(_ p: CVPixelBuffer) -> MTLTexture? { var t: CVMetalTexture?; CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, .bgra8Unorm, CVPixelBufferGetWidth(p), CVPixelBufferGetHeight(p), 0, &t); return t.flatMap(CVMetalTextureGetTexture) }
    private func novo() -> CVPixelBuffer? { var p: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, piscina, &p); return p }

    // MARK: revoada
    private func semear() {
        func a(_ x: Float, _ y: Float) -> Float { .random(in: x...y) }
        let corpo = pontos.isEmpty ? [SIMD2<Float>(0.5, 0.6)] : pontos, meio = corpo.reduce(.zero, +) / Float(corpo.count)
        sementes = (0..<330).map { i in
            let pena = i >= 120, o = corpo.randomElement()!, fora = o - meio, ang = atan2(fora.y - 0.12, fora.x) + a(-0.8, 0.8), perto: Float = !pena && i % 9 == 0 ? 1 : 0
            let v = pena ? a(0.15, 0.75) : a(0.25, 0.7)
            return Semente(origem: o, rumo: .init(cos(ang) * v, sin(ang) * v - (pena ? 0.12 : 0.18)), nasce: a(0.45, 1.6), vida: pena ? a(1.1, 2.4) : a(0.9, 1.7), tam: pena ? a(0.018, 0.05) : perto == 1 ? a(0.26, 0.42) : a(0.07, 0.19), giro: a(-.pi, .pi), gira: a(-3, 3), bate: a(9, 15), perto: perto, pena: pena)
        }
    }
    private func voando(_ t: Double, _ agora: Double) -> [Bicho] {
        let asp = Float(largura) / Float(altura)
        return sementes.compactMap { s in
            let i = Float(t) - s.nasce; guard i > 0, i < s.vida else { return nil }; let f = i / s.vida
            var p = s.origem, giro: Float, quadro: Float, tam = s.tam
            if s.pena { let d = (1 - exp(-2.6 * i)) / 2.6; p += s.rumo * d * 1.9; p.y += 0.16 * i * i * 0.6; p.x += sin(i * 3 + s.giro) * 0.018 * i; giro = s.giro + s.gira * i; quadro = 4 }
            else { p += s.rumo * (i * 0.65 + i * i * 0.5); p.x += sin(i * 4 + s.giro) * 0.03; giro = atan2(s.rumo.x, -s.rumo.y) * 0.55 + sin(i * 5 + s.giro) * 0.15; quadro = Float(Int((agora * Double(s.bate)) + Double(s.giro * 3)).quotientAndRemainder(dividingBy: 6).remainder); quadro = [0, 1, 2, 3, 2, 1][Int(abs(quadro))]; tam *= 0.45 + 0.9 * f }
            let alfa = min(1, i / 0.12) * min(1, (1 - f) / 0.3) * (s.perto == 1 ? 0.8 : 1)
            return Bicho(pos: p, tam: .init(tam / asp * (s.pena ? 1 : 1.5), tam * (s.pena ? 1 : 1.5)), giro: giro, quadro: quadro, alfa: alfa, borrao: s.perto == 1 ? 2.2 : 0)
        }
    }

    /// Quatro batidas de asa e uma pena, desenhadas aqui mesmo: nenhuma imagem de terceiros.
    private static func desenhar(_ g: MTLDevice, _ o: MTLCommandQueue) -> MTLTexture? {
        let c = 256, l = c * 5; var dados = [UInt8](repeating: 0, count: l * c * 4)
        guard let x = CGContext(data: &dados, width: l, height: c, bitsPerComponent: 8, bytesPerRow: l * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let preto = CGColor(red: 0.035, green: 0.03, blue: 0.05, alpha: 1), brilho = CGColor(red: 0.17, green: 0.15, blue: 0.23, alpha: 1)
        for (i, asa) in [0.85, 0.3, -0.25, -0.75].enumerated() { // ângulo da asa
            x.saveGState(); x.translateBy(x: CGFloat(i * c + c / 2), y: CGFloat(c / 2)); x.setFillColor(preto); x.setStrokeColor(brilho); x.setLineWidth(1.2)
            for lado in [-1.0, 1.0] {
                func p(_ r: Double, _ a: Double) -> CGPoint { CGPoint(x: lado * (7 + r * cos(a)), y: 14 + r * sin(a)) }
                let m = CGMutablePath(); m.move(to: CGPoint(x: lado * 4, y: 26)); m.addQuadCurve(to: p(56, asa + 0.28), control: p(28, asa + 0.55))
                // Penas longas na ponta, mais curtas perto do corpo.
                let n = 9; for k in 0..<n { let f = Double(k) / Double(n - 1), a = asa + 0.16 - f * 1.25, r = 112 - 62 * pow(f, 1.15); m.addQuadCurve(to: p(r, a), control: p(r * 0.82, a + 0.11)); m.addLine(to: p(r * 0.74, a - 0.05)) }
                m.addLine(to: CGPoint(x: lado * 3, y: -18)); m.closeSubpath(); x.addPath(m); x.fillPath()
                for k in 1..<8 { let f = Double(k) / 8, a = asa + 0.14 - f * 1.2, r = 100 - 58 * f; x.move(to: p(r * 0.45, a + 0.05)); x.addLine(to: p(r * 0.9, a)) }; x.strokePath()
            }
            x.fillEllipse(in: CGRect(x: -11, y: -34, width: 22, height: 70)); x.fillEllipse(in: CGRect(x: -9, y: 26, width: 18, height: 22))
            x.move(to: CGPoint(x: -5, y: 44)); x.addLine(to: CGPoint(x: 1, y: 64)); x.addLine(to: CGPoint(x: 6, y: 44)); x.fillPath()
            x.move(to: CGPoint(x: -7, y: -26)); for k in 0...6 { let a = Double(k) / 6 * 2 - 1; x.addLine(to: CGPoint(x: a * 21, y: -74 + abs(a) * 9 + (k % 2 == 0 ? 0 : 7))) }; x.addLine(to: CGPoint(x: 7, y: -26)); x.fillPath(); x.restoreGState()
        }
        x.saveGState(); x.translateBy(x: CGFloat(4 * c + c / 2), y: CGFloat(c / 2)); x.setFillColor(preto); let m = CGMutablePath(); m.move(to: CGPoint(x: -6, y: -116)); m.addCurve(to: CGPoint(x: 14, y: 116), control1: CGPoint(x: -46, y: -40), control2: CGPoint(x: -34, y: 70)); m.addCurve(to: CGPoint(x: -6, y: -116), control1: CGPoint(x: 44, y: 50), control2: CGPoint(x: 30, y: -50)); x.addPath(m); x.fillPath()
        x.setStrokeColor(brilho); x.setLineWidth(3); x.move(to: CGPoint(x: -8, y: -124)); x.addQuadCurve(to: CGPoint(x: 12, y: 108), control: CGPoint(x: -8, y: 10)); x.strokePath(); x.restoreGState()
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: l, height: c, mipmapped: true); guard let t = g.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, l, c), mipmapLevel: 0, withBytes: dados, bytesPerRow: l * 4)
        if let b = o.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() { e.generateMipmaps(for: t); e.endEncoding(); b.commit() }; return t
    }

    private static let sombras = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 tam; float t, corta, tinta, verm, frio, placa, fim, semente; };
    struct Bicho { float2 pos, tam; float giro, quadro, alfa, borrao; };
    struct V { float4 p [[position]]; float2 uv; float alfa; float borrao; };
    constexpr sampler S(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float acaso(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    float ruido(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(acaso(i), acaso(i + float2(1, 0)), f.x), mix(acaso(i + float2(0, 1)), acaso(i + 1), f.x), f.y); }
    float nuvem(float2 p) { float s = 0, a = .5; for (int i = 0; i < 5; i++) { s += a * ruido(p); p = p * 2.03 + 17; a *= .5; } return s; }
    // Fundo: cor em rgb, confiança em a. Só aprende longe da pessoa.
    float gente(texture2d<float> masc, float2 uv) { float m = masc.sample(S, uv).r; for (int i = 0; i < 20; i++) { float a = i * .628, r = i < 10 ? .5 : 1.; m = max(m, masc.sample(S, uv + float2(cos(a) * .03, sin(a) * .053) * r, level(1)).r); } return m; }
    kernel void aprende(texture2d<float> cam [[texture(0)]], texture2d<float> masc [[texture(1)]], texture2d<float, access::read_write> f [[texture(2)]], constant float4 &ganho [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        float2 uv = (float2(g) + .5) / float2(f.get_width(), f.get_height()); float4 v = f.read(g);
        if (gente(masc, uv) > .04) { f.write(float4(v.rgb * ganho.rgb, v.a * ganho.a), g); return; }
        if (ganho.a < .5) v.a = 0;
        float3 c = cam.sample(S, uv).rgb; f.write(float4(v.a < .01 ? c : mix(v.rgb * ganho.rgb, c, .3), min(1., v.a + .34)), g);
    }
    kernel void reduzCam(texture2d<float> cam [[texture(0)]], texture2d<float> masc [[texture(1)]], device float4 *o [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        float2 uv = (float2(g) + .5) / float2(320, 180); float3 s = 0; for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) s += cam.sample(S, uv + (float2(x, y) - 1.5) / float2(1280, 720)).rgb;
        o[g.y * 320 + g.x] = float4(s / 16, gente(masc, uv) > .04 ? 0 : 1);
    }
    kernel void reduz(texture2d<float> f [[texture(0)]], device float4 *o [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        uint2 k = uint2(f.get_width() / 320, f.get_height() / 180); float4 s = 0; for (uint y = 0; y < k.y; y++) for (uint x = 0; x < k.x; x++) { float4 v = f.read(g * k + uint2(x, y)); if (v.a > .6) s += float4(v.rgb, 1); }
        o[g.y * 320 + g.x] = s.a >= float(k.x * k.y) * .9 ? float4(s.rgb / s.a, 1) : float4(0);
    }
    float3 placa(texture2d<float> f, texture2d<float> r, float2 uv) { float4 v = f.sample(S, uv); return mix(r.sample(S, uv).rgb, v.rgb, smoothstep(.6, .95, v.a)); }
    vertex V telaV(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return { float4(p * 2 - 1, 0, 1), float2(p.x, 1 - p.y), 1, 0 }; }
    fragment float4 telaF(V v [[stage_in]], texture2d<float> cam [[texture(0)]], texture2d<float> masc [[texture(1)]], texture2d<float> chao [[texture(2)]], texture2d<float> rem [[texture(3)]], constant U &u [[buffer(0)]]) {
        float2 uv = v.uv; float3 chapa = placa(chao, rem, uv); float m = smoothstep(.35, .65, masc.sample(S, uv).r);
        float perto = 0; for (int i = 0; i < 8; i++) { float a = i * .785; perto = max(perto, masc.sample(S, uv + float2(cos(a) * .02, sin(a) * .035), level(1)).r); }
        float3 c = cam.sample(S, uv, level(0)).rgb; if (u.corta >= 1) c = chapa;
        float3 fundo = mix(c, chapa, max(u.placa, smoothstep(.02, .3, perto)));
        // Rasga em penas: tiras inclinadas para fora do corpo, com as pontas desfiadas, das bordas para o rosto.
        float2 q = float2(uv.x * u.tam.x / u.tam.y, uv.y); float lado = (uv.x - .5) * 1.6, torto = (nuvem(q * 3.5 + u.semente) - .5) * .5; float2 r = float2(q.x - lado * q.y * .55 + torto, q.y + abs(lado) * q.x * .3);
        float risco = nuvem(float2(r.x * 30, r.y * 6) + u.semente), dentro = masc.sample(S, uv, level(5)).r, val = .5 * risco + .34 * nuvem(q * 8 - u.semente) + .3 * dentro * (1.15 - uv.y * .5);
        float k = u.corta * 1.12 - .06, vivo = m * smoothstep(k - .05, k + .03, val) * step(u.corta, .999), beira = 1 - smoothstep(k, k + .2, val);
        float l = dot(c, float3(.299, .587, .114)); float3 pessoa = mix(c, float3(l * .16) + float3(.01, .008, .018), max(u.tinta * .93, beira * step(.001, u.corta)));
        float3 x = mix(fundo, pessoa, vivo);
        float lx = dot(x, float3(.299, .587, .114)); float2 d = uv - .5; float vin = smoothstep(.95, .25, length(d * float2(1.1, 1.3)));
        x = mix(x, (mix(float3(lx), x, .3) * 1.1 + .03) * float3(1.05, .99, 1.01) * mix(.62, 1.04, vin), u.frio);
        float3 rubro = float3(.86, .09, .05) * mix(l * l * .8 * vin, .18 + .95 * (1 - l), m); x = mix(x, rubro, u.verm);
        x += (acaso(floor(uv * u.tam) + fract(u.t) * 91) - .5) * .018; x = mix(x, c, u.fim);
        return float4(saturate(x), 1);
    }
    vertex V bichoV(uint i [[vertex_id]], uint n [[instance_id]], const device Bicho *b [[buffer(0)]], constant U &u [[buffer(1)]]) {
        Bicho s = b[n]; float2 c = float2(i & 1, i >> 1) - .5; float co = cos(s.giro), se = sin(s.giro); float asp = u.tam.x / u.tam.y; float2 q = c * float2(s.tam.x * asp, s.tam.y); q = float2(q.x * co - q.y * se, q.x * se + q.y * co); q.x /= asp;
        float2 p = s.pos + q; return { float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1), float2((c.x + .5 + s.quadro) / 5, c.y + .5), s.alfa, s.borrao };
    }
    fragment float4 bichoF(V v [[stage_in]], texture2d<float> a [[texture(0)]]) { return a.sample(S, v.uv, bias(v.borrao)) * v.alfa; }
    """
}
