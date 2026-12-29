import AppKit
import AVFoundation
import CoreImage

/// Escolhe o que vale mostrar de um vídeo: um quadro nítido de cada cena, e não o último instante, que pode ser o objeto já descendo.
public struct Cenas: Sendable {
    public struct Quadro: Sendable { public let s: Double, nitidez: Float, jpeg: Data; let miniatura: [Float]
        public init(s: Double, nitidez: Float, miniatura: [Float], jpeg: Data) { self.s = s; self.nitidez = nitidez; self.miniatura = miniatura; self.jpeg = jpeg } }
    private var cenas: [(ref: [Float], melhor: Quadro, fim: Double, vistos: Int)] = []
    private var mandado = -1.0
    public init() {}
    static func dif(_ a: [Float], _ b: [Float]) -> Float { zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(max(1, a.count)) }
    public mutating func entrar(_ q: Quadro) {
        if let u = cenas.last, Self.dif(u.ref, q.miniatura) < 0.045 { cenas[cenas.count - 1].fim = q.s; cenas[cenas.count - 1].vistos += 1; if q.nitidez > u.melhor.nitidez { cenas[cenas.count - 1].melhor = q } }
        else { cenas.append((q.miniatura, q, q.s, 1)); if cenas.count > 40 { cenas.removeFirst() } }
    }
    /// Até `n` cenas dos últimos segundos, das mais nítidas, na ordem em que aconteceram. Borrão de movimento perde para cena parada.
    public mutating func escolher(_ n: Int = 3, desde: Double = 8, soNovas: Bool = false) -> [Quadro] {
        guard let agora = cenas.last?.fim else { return [] }
        let vale = cenas.filter { agora - $0.fim < desde && (!soNovas || $0.melhor.s > mandado) }, teto = vale.map(\.melhor.nitidez).max() ?? 0
        let boas = vale.filter { $0.melhor.nitidez >= teto * 0.35 }.sorted { ($0.vistos >= 2 ? 1 : 0, $0.melhor.nitidez) > ($1.vistos >= 2 ? 1 : 0, $1.melhor.nitidez) }
        var r: [Quadro] = []; for c in boas where r.count < n && !r.contains(where: { Self.dif($0.miniatura, c.melhor.miniatura) < 0.03 }) { r.append(c.melhor) }
        r.sort { $0.s < $1.s }; if !r.isEmpty { mandado = agora }; return r
    }
}

/// A câmera fica aberta do momento em que você mostra algo até a resposta. A imagem aparece no visor o tempo todo.
public final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    public enum Erro: LocalizedError { case semPermissao, semCamera, escura
        public var errorDescription: String? { switch self { case .semPermissao: "falta a permissão da Câmera em Ajustes do Sistema > Privacidade e Segurança > Câmera"; case .semCamera: "não encontrei uma câmera"; case .escura: "a câmera não entregou imagem" } } }
    public static let uma = Camera()
    private let fila = DispatchQueue(label: "camera", qos: .userInitiated), trava = NSLock(), ci = CIContext()
    private var sessao: AVCaptureSession?, cenas = Cenas(), t0: Date?, previa = 0.0, balde: (n: Int, nitidez: Float, mini: [Float], p: CVPixelBuffer, s: Double)?, uteis = 0, querida = false
    /// Cada imagem para mostrar ao dono, umas 12 por segundo.
    public var aoVivo: (@Sendable (CGImage) -> Void)?
    public var ligada: Bool { trava.withLock { querida } }

    /// Já pode abrir enquanto a pessoa ainda fala. Nunca pede permissão por conta própria.
    public func adiantar() { if ProcessInfo.processInfo.environment["PILOTO_CAMERA"] != nil || AVCaptureDevice.authorizationStatus(for: .video) == .authorized { Task { try? await ligar() } } }
    public func ligar() async throws {
        if ProcessInfo.processInfo.environment["PILOTO_CAMERA"] == nil, await !AVCaptureDevice.requestAccess(for: .video) { throw Erro.semPermissao }
        guard trava.withLock({ let nova = !querida; querida = true; if nova { cenas = Cenas(); uteis = 0; t0 = nil }; return nova }) else { return }
        if let p = ProcessInfo.processInfo.environment["PILOTO_CAMERA"] { let d = try Data(contentsOf: URL(fileURLWithPath: p)); trava.withLock { cenas.entrar(.init(s: 1, nitidez: 1, miniatura: [0], jpeg: d)); uteis = 9 }; return } // ensaio
        do { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in fila.async { do { try self.abrir(); k.resume() } catch { k.resume(throwing: error) } } } } catch { desligar(); throw error }
    }
    private func abrir() throws {
        guard trava.withLock({ querida }), sessao == nil else { return }
        let s = AVCaptureSession(), o = AVCaptureVideoDataOutput(); o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]; o.alwaysDiscardsLateVideoFrames = true; o.setSampleBufferDelegate(self, queue: fila)
        guard let d = AVCaptureDevice.default(for: .video), let e = try? AVCaptureDeviceInput(device: d), s.canAddInput(e), s.canAddOutput(o) else { throw Erro.semCamera }
        s.sessionPreset = s.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high; s.addInput(e); s.addOutput(o); sessao = s; s.startRunning()
    }
    public func desligar() { trava.withLock { querida = false }; fila.async { [self] in guard !ligada else { return }; sessao?.stopRunning(); sessao = nil; balde = nil } }

    /// As melhores imagens até agora. Se acabou de abrir, espera só o bastante para a câmera se ajustar à luz.
    public func quadros(_ n: Int = 3, soNovas: Bool = false) async throws -> [Data] {
        if !soNovas { for _ in 0..<60 where trava.withLock({ uteis }) < 2 { try await Task.sleep(for: .milliseconds(50)) } }
        let q = trava.withLock { cenas.escolher(n, soNovas: soNovas) }; if q.isEmpty, !soNovas { throw Erro.escura }; return q.map(\.jpeg)
    }
    public func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard ligada, let p = b.imageBuffer else { return }; if t0 == nil { t0 = Date() }; let s = Date().timeIntervalSince(t0!)
        if let aoVivo, s - previa > 0.08 || s < previa { previa = s; let i = CIImage(cvPixelBuffer: p), k = 480 / i.extent.width; if let g = ci.createCGImage(i.transformed(by: .init(scaleX: k, y: k)), from: CGRect(x: 0, y: 0, width: 480, height: floor(i.extent.height * k))) { aoVivo(g) } }
        guard let (nitidez, luz, mini) = Self.medir(p), luz > 0.05 else { return }
        // Guarda o mais nítido de cada quarto de segundo; só esse vira JPEG.
        let n = Int(s * 4); if let q = balde, q.n != n { guardar(q); balde = nil }
        if s > 0.2, balde == nil || nitidez > balde!.nitidez { balde = (n, nitidez, mini, p, s) }
    }
    private func guardar(_ q: (n: Int, nitidez: Float, mini: [Float], p: CVPixelBuffer, s: Double)) {
        guard let j = ci.jpegRepresentation(of: CIImage(cvPixelBuffer: q.p), colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.82]) else { return }
        trava.withLock { cenas.entrar(.init(s: q.s, nitidez: q.nitidez, miniatura: q.mini, jpeg: j)); uteis += 1 }
    }
    /// Nitidez pelas bordas finas, luz média e uma miniatura de 32×18 para saber se a cena mudou.
    public static func medir(_ p: CVPixelBuffer) -> (Float, Float, [Float])? {
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(p)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p), l = CVPixelBufferGetBytesPerRow(p)
        func v(_ x: Int, _ y: Int) -> Int { Int(base[y * l + x * 4 + 1]) } // o verde já diz a luz
        var soma = 0, q = 0, n = 0, mini = [Float](repeating: 0, count: 576), conta = [Float](repeating: 0, count: 576)
        for y in stride(from: 2, to: h - 2, by: 5) { for x in stride(from: 2, to: w - 2, by: 5) {
            let c = v(x, y), d = 4 * c - v(x - 2, y) - v(x + 2, y) - v(x, y - 2) - v(x, y + 2); soma += d * d; q += c; n += 1
            let k = min(17, y * 18 / h) * 32 + min(31, x * 32 / w); mini[k] += Float(c); conta[k] += 1
        } }
        guard n > 0 else { return nil }
        return (Float(soma) / Float(n), Float(q) / Float(n) / 255, zip(mini, conta).map { $1 > 0 ? $0 / $1 / 255 : 0 })
    }
}
