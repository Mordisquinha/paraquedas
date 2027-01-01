import AppKit
import AVFoundation
import CoreImage

/// Escolhe o que vale mostrar de um vídeo: um quadro nítido de cada lado ou detalhe que ficou parado diante da câmera.
/// O último instante pode ser o objeto já descendo, e o quadro mais nítido de todos conta só uma parte.
public struct Cenas: Sendable {
    public struct Quadro: Sendable { public let s: Double, nitidez: Float, jpeg: Data; let miniatura: [Float]
        public init(s: Double, nitidez: Float, miniatura: [Float], jpeg: Data) { self.s = s; self.nitidez = nitidez; self.miniatura = miniatura; self.jpeg = jpeg } }
    private var quadros: [Quadro] = [], mandados: [Quadro] = []
    /// A partir daqui são duas vistas diferentes.
    static let limiar: Float = 0.028, teto = 120
    public init() {}
    /// Diferença que pesa a mudança localizada: um rótulo que virou conta, a luz da sala que oscilou por igual não.
    static func dif(_ a: [Float], _ b: [Float]) -> Float {
        let n = min(a.count, b.count) / 2; guard n > 0 else { return 0 }; var total: Float = 0
        for canal in 0..<2 { var soma: Float = 0, q: Float = 0; for i in canal * n..<(canal + 1) * n { let d = a[i] - b[i]; soma += d; q += d * d }; let m = soma / Float(n); total += max(0, q / Float(n) - m * m) }
        return (total / 2).squareRoot()
    }
    public mutating func entrar(_ q: Quadro) {
        quadros.append(q); guard quadros.count > Self.teto else { return }
        // Vídeo longo: sai o quadro mais parecido com o anterior, e não o mais antigo.
        let i = (1..<quadros.count - 1).min { Self.dif(quadros[$0 - 1].miniatura, quadros[$0].miniatura) < Self.dif(quadros[$1 - 1].miniatura, quadros[$1].miniatura) }!; quadros.remove(at: i)
    }
    /// Até `n` vistas diferentes entre si, na ordem em que aconteceram. `soNovas`: só o que ainda não foi mandado.
    /// `completar`: dois lados brancos com letra miúda são quase iguais em miniatura; o espaço que sobra vai para momentos ainda sem imagem.
    public mutating func escolher(_ n: Int = 8, soNovas: Bool = false, completar: Bool = true) -> [Quadro] {
        guard !quadros.isEmpty else { return [] }
        // Parado: parecido com o vizinho de antes ou de depois. No meio de uma virada não é parecido com nenhum dos dois.
        let mexe = quadros.indices.map { i in min(i > 0 ? Self.dif(quadros[i - 1].miniatura, quadros[i].miniatura) : .infinity, i + 1 < quadros.count ? Self.dif(quadros[i].miniatura, quadros[i + 1].miniatura) : .infinity) }
        let teto = quadros.map(\.nitidez).max()!; var c = quadros.indices.filter { mexe[$0] < Self.limiar && quadros[$0].nitidez >= teto * 0.35 }
        if c.isEmpty { if soNovas { return [] }; c = [quadros.indices.max { quadros[$0].nitidez < quadros[$1].nitidez }!] }
        var perto = c.map { i in soNovas ? mandados.map { Self.dif($0.miniatura, quadros[i].miniatura) }.min() ?? .infinity : Float.infinity }, r: [Quadro] = []
        while r.count < n {
            // A mais diferente do que já entrou; no lugar dela, a mais nítida entre as quase iguais.
            guard let k = c.indices.max(by: { (perto[$0], quadros[c[$0]].nitidez) < (perto[$1], quadros[c[$1]].nitidez) }), perto[k] > Self.limiar else { break }
            let iguais = c.indices.filter { perto[$0] > Self.limiar && Self.dif(quadros[c[$0]].miniatura, quadros[c[k]].miniatura) < Self.limiar / 2 }
            let q = quadros[c[iguais.max { quadros[c[$0]].nitidez < quadros[c[$1]].nitidez } ?? k]]; r.append(q)
            for i in c.indices { perto[i] = min(perto[i], Self.dif(q.miniatura, quadros[c[i]].miniatura)) }
        }
        while completar, r.count < n {
            let ja = (r + (soNovas ? mandados : [])).map(\.s); func longe(_ k: Int) -> Double { ja.map { abs($0 - quadros[c[k]].s) }.min() ?? .infinity }
            guard let k = c.indices.filter({ perto[$0] > 0.008 && longe($0) >= 0.8 }).max(by: { longe($0) < longe($1) }) else { break }
            let q = quadros[c[c.indices.filter { abs(quadros[c[$0]].s - quadros[c[k]].s) <= 0.3 && longe($0) >= 0.8 }.max { quadros[c[$0]].nitidez < quadros[c[$1]].nitidez } ?? k]]; r.append(q)
            for i in c.indices { perto[i] = min(perto[i], Self.dif(q.miniatura, quadros[c[i]].miniatura)) }
        }
        r.sort { $0.s < $1.s }; mandados += r; return r
    }
}

/// O vídeo do que foi mostrado, gravado no Mac enquanto a câmera está aberta. Sem som: a fala já fica no áudio do Histórico.
final class Filme {
    private let w: AVAssetWriter, i: AVAssetWriterInput, a: AVAssetWriterInputPixelBufferAdaptor, inicio: Double; let url: URL; private(set) var dura = 0.0
    static let maximo = 180.0
    static var pasta: URL { FileManager.default.temporaryDirectory.appendingPathComponent("paraquedas-video-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true) }
    init?(_ p: CVPixelBuffer, _ s: Double) {
        let f = FileManager.default; try? f.createDirectory(at: Self.pasta, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); url = Self.pasta.appendingPathComponent(UUID().uuidString + ".mp4")
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let l = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p)
        i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: l, AVVideoHeightKey: h, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_500_000, AVVideoMaxKeyFrameIntervalDurationKey: 2]])
        i.expectsMediaDataInRealTime = true; a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: nil); guard w.canAdd(i) else { return nil }
        w.add(i); w.shouldOptimizeForNetworkUse = true; guard w.startWriting() else { return nil }; w.startSession(atSourceTime: .zero); self.w = w; inicio = s
    }
    func por(_ p: CVPixelBuffer, _ s: Double) { let t = s - inicio; guard t < Self.maximo, w.status == .writing, i.isReadyForMoreMediaData, t > dura || dura == 0 else { return }; if a.append(p, withPresentationTime: CMTime(seconds: t, preferredTimescale: 600)) { dura = t } }
    func fechar(_ pronto: @escaping @Sendable (URL?) -> Void) {
        let u = url; guard w.status == .writing else { try? FileManager.default.removeItem(at: u); pronto(nil); return }
        nonisolated(unsafe) let w = w; i.markAsFinished(); w.finishWriting { if w.status == .completed { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path); pronto(u) } else { try? FileManager.default.removeItem(at: u); pronto(nil) } }
    }
}

/// A câmera fica aberta do momento em que você mostra algo até a resposta. A imagem aparece no visor o tempo todo.
/// A câmera tem um dono por vez: quem vai abrir pede a quem está com ela que a solte, e só segue quando soltou.
public enum CameraDividida { nonisolated(unsafe) public static var soltar: (@Sendable () -> Void)? }
public final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    public enum Erro: LocalizedError { case semPermissao, semCamera, escura
        public var errorDescription: String? { switch self { case .semPermissao: "falta a permissão da Câmera em Ajustes do Sistema > Privacidade e Segurança > Câmera"; case .semCamera: "não encontrei uma câmera"; case .escura: "a câmera não entregou imagem" } } }
    public static let uma = Camera()
    private let fila = DispatchQueue(label: "camera", qos: .userInitiated), trava = NSLock(), ci = CIContext()
    private var sessao: AVCaptureSession?, cenas = Cenas(), t0: Date?, previa = 0.0, balde: (n: Int, nitidez: Float, mini: [Float], p: CVPixelBuffer, s: Double)?, uteis = 0, querida = false, filme: Filme?, usada: Date?, passando: Task<Void, Never>?
    /// Cada imagem para mostrar ao dono, umas 12 por segundo.
    public var aoVivo: (@Sendable (CGImage) -> Void)?
    /// O vídeo de cada vez que ela foi usada: arquivo, quando ele olhou e duração. Sem ninguém para receber, não grava.
    public var aoGravar: (@Sendable (URL, Date, Double) -> Void)?
    public var ligada: Bool { trava.withLock { querida } }

    /// Já pode abrir enquanto a pessoa ainda fala. Nunca pede permissão por conta própria.
    public func adiantar() { if ProcessInfo.processInfo.environment["PILOTO_CAMERA"] != nil || AVCaptureDevice.authorizationStatus(for: .video) == .authorized { Task { try? await ligar() } } }
    public func ligar() async throws {
        if ProcessInfo.processInfo.environment["PILOTO_CAMERA"] == nil, await !AVCaptureDevice.requestAccess(for: .video) { throw Erro.semPermissao }
        guard trava.withLock({ let nova = !querida; querida = true; if nova { cenas = Cenas(); uteis = 0; t0 = nil; usada = nil }; return nova }) else { return }
        if let p = ProcessInfo.processInfo.environment["PILOTO_CAMERA"] { // ensaio: uma foto ou um vídeo, no ritmo real
            let u = URL(fileURLWithPath: p); if ["mov", "mp4"].contains(u.pathExtension.lowercased()) { passando = Task { [self] in await Self.passar(u, ritmo: true) { q, s in self.fila.sync { self.receber(q, s) }; return self.ligada } }; return }
            let d = try Data(contentsOf: u); trava.withLock { cenas.entrar(.init(s: 1, nitidez: 1, miniatura: [0], jpeg: d)); uteis = 9 }; return
        }
        do { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in fila.async { do { try self.abrir(); k.resume() } catch { k.resume(throwing: error) } } } } catch { desligar(); throw error }
    }
    private func abrir() throws {
        guard trava.withLock({ querida }), sessao == nil else { return }; CameraDividida.soltar?()
        let s = AVCaptureSession(), o = AVCaptureVideoDataOutput(); o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]; o.alwaysDiscardsLateVideoFrames = true; o.setSampleBufferDelegate(self, queue: fila)
        guard let d = AVCaptureDevice.default(for: .video), let e = try? AVCaptureDeviceInput(device: d), s.canAddInput(e), s.canAddOutput(o) else { throw Erro.semCamera }
        s.sessionPreset = s.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high; s.addInput(e); s.addOutput(o); sessao = s; s.startRunning()
    }
    public func desligar() {
        trava.withLock { querida = false }; passando?.cancel()
        fila.async { [self] in
            guard !ligada else { return }; sessao?.stopRunning(); sessao = nil; balde = nil
            guard let f = filme else { return }; filme = nil; let quando = trava.withLock { usada }, dura = f.dura
            // Abriu à toa, porque a frase parecia pedir, ou foi um instante: não guarda.
            f.fechar { [aoGravar] u in guard let u else { return }; if let quando, dura >= 1, let aoGravar { aoGravar(u, quando, dura) } else { try? FileManager.default.removeItem(at: u) } }
        }
    }

    /// As vistas até agora, uma de cada lado ou detalhe. Se acabou de abrir, espera só o bastante para a câmera se ajustar à luz.
    public func quadros(_ n: Int = 8, soNovas: Bool = false) async throws -> [Cenas.Quadro] {
        if !soNovas { for _ in 0..<60 where trava.withLock({ uteis }) < 2 { try await Task.sleep(for: .milliseconds(50)) } }
        let q = trava.withLock { if usada == nil { usada = Date() }; return cenas.escolher(n, soNovas: soNovas) }; if q.isEmpty, !soNovas { throw Erro.escura }; return q
    }
    /// Quantas vistas novas apareceram desde a última vez que ele olhou.
    public var novidades: Int { trava.withLock { var c = cenas; return c.escolher(4, soNovas: true, completar: false).count } }
    public func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard ligada, let p = b.imageBuffer else { return }; if t0 == nil { t0 = Date() }; receber(p, Date().timeIntervalSince(t0!))
    }
    private func receber(_ p: CVPixelBuffer, _ s: Double) {
        guard ligada else { return }
        if let aoVivo, s - previa > 0.08 || s < previa { previa = s; let i = CIImage(cvPixelBuffer: p), k = 480 / i.extent.width; if let g = ci.createCGImage(i.transformed(by: .init(scaleX: k, y: k)), from: CGRect(x: 0, y: 0, width: 480, height: floor(i.extent.height * k))) { aoVivo(g) } }
        if aoGravar != nil { if filme == nil { filme = Filme(p, s) }; filme?.por(p, s) }
        guard let (nitidez, luz, mini) = Self.medir(p), luz > 0.05 else { return }
        // Guarda o mais nítido de cada quarto de segundo; só esse vira JPEG.
        let n = Int(s * 4); if let q = balde, q.n != n { guardar(q); balde = nil }
        if s > 0.2, balde == nil || nitidez > balde!.nitidez { balde = (n, nitidez, mini, p, s) }
    }
    /// Lê os quadros de um vídeo guardado, na ordem. Para quando `cada` devolve falso.
    static func passar(_ u: URL, ritmo: Bool, _ cada: (CVPixelBuffer, Double) -> Bool) async {
        let a = AVURLAsset(url: u); guard let t = try? await a.loadTracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: a) else { return }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]); r.add(o); r.startReading(); let t0 = Date()
        while !Task.isCancelled, let b = o.copyNextSampleBuffer() {
            guard let p = b.imageBuffer else { continue }; let s = b.presentationTimeStamp.seconds, falta = s - Date().timeIntervalSince(t0)
            if ritmo, falta > 0 { try? await Task.sleep(for: .seconds(falta)) }; if !cada(p, s) { break }
        }
        r.cancelReading()
    }
    /// As vistas de um vídeo já guardado.
    public static func vistas(_ u: URL, _ n: Int = 8, ate: Double = .infinity) async -> [Cenas.Quadro] {
        var c = Cenas(), b: (n: Int, nitidez: Float, mini: [Float], p: CVPixelBuffer, s: Double)?; let ci = CIContext()
        func por() { if let q = b, let j = jpeg(q.p, ci) { c.entrar(.init(s: q.s, nitidez: q.nitidez, miniatura: q.mini, jpeg: j)) }; b = nil }
        await passar(u, ritmo: false) { p, s in if let (nit, luz, m) = medir(p), luz > 0.05 { let k = Int(s * 4); if let q = b, q.n != k { por() }; if b == nil || nit > b!.nitidez { b = (k, nit, m, p, s) } }; return s < ate }
        por(); return c.escolher(n)
    }
    private static func jpeg(_ p: CVPixelBuffer, _ ci: CIContext) -> Data? { ci.jpegRepresentation(of: CIImage(cvPixelBuffer: p), colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.82]) }
    private func guardar(_ q: (n: Int, nitidez: Float, mini: [Float], p: CVPixelBuffer, s: Double)) {
        guard let j = Self.jpeg(q.p, ci) else { return }
        trava.withLock { cenas.entrar(.init(s: q.s, nitidez: q.nitidez, miniatura: q.mini, jpeg: j)); uteis += 1 }
    }
    /// Nitidez pelas bordas finas, luz média e uma miniatura de 64×36 para saber se a cena mudou.
    public static func medir(_ p: CVPixelBuffer) -> (Float, Float, [Float])? {
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(p)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p), l = CVPixelBufferGetBytesPerRow(p)
        func v(_ x: Int, _ y: Int) -> Int { Int(base[y * l + x * 4 + 1]) } // o verde já diz a luz; o vermelho, na segunda metade, separa cores de mesmo brilho
        var soma = 0, q = 0, n = 0, mini = [Float](repeating: 0, count: 4608), conta = [Float](repeating: 0, count: 4608)
        for y in stride(from: 2, to: h - 2, by: 5) { for x in stride(from: 2, to: w - 2, by: 5) {
            let c = v(x, y), d = 4 * c - v(x - 2, y) - v(x + 2, y) - v(x, y - 2) - v(x, y + 2); soma += d * d; q += c; n += 1
            let k = min(35, y * 36 / h) * 64 + min(63, x * 64 / w); mini[k] += Float(c); conta[k] += 1; mini[k + 2304] += Float(base[y * l + x * 4 + 2]); conta[k + 2304] += 1
        } }
        guard n > 0 else { return nil }
        return (Float(soma) / Float(n), Float(q) / Float(n) / 255, zip(mini, conta).map { $1 > 0 ? $0 / $1 / 255 : 0 })
    }
}
