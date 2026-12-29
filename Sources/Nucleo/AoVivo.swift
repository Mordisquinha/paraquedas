import AppKit
import CoreImage
import ScreenCaptureKit

/// Tela capturada sem parar enquanto há uma tarefa. Fica na memória do Mac; ao Claude vão só os quadros que ele pede.
public final class AoVivo: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let trava = NSLock(), fila = DispatchQueue(label: "aovivo", qos: .userInitiated), ci = CIContext()
    private var stream: SCStream?, ultimo: CVPixelBuffer?, monitor = CGRect.zero, k = 1.0, foco: CGRect?
    private var mudou = Date.distantPast, _quadros = 0
    public var quadros: Int { trava.withLock { _quadros } }
    public var ligado: Bool { trava.withLock { stream != nil && ultimo != nil } }
    public override init() {}

    /// Filma o monitor em que está `ponto` (origem no alto). Não inclui o próprio Paraquedas.
    public func ligar(em ponto: CGPoint? = nil) async {
        guard CGPreflightScreenCaptureAccess(), trava.withLock({ stream == nil }) else { return }
        guard let c = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let d = c.displays.first(where: { ponto.map($0.frame.contains) ?? false }) ?? c.displays.first else { return }
        let conf = SCStreamConfiguration(), k = min(1, 1568 / CGFloat(max(d.width, d.height)))
        conf.width = Int(CGFloat(d.width) * k); conf.height = Int(CGFloat(d.height) * k); conf.minimumFrameInterval = CMTime(value: 1, timescale: 10); conf.queueDepth = 4; conf.showsCursor = true
        let s = SCStream(filter: SCContentFilter(display: d, excludingApplications: c.applications.filter { $0.processID == getpid() }, exceptingWindows: []), configuration: conf, delegate: self)
        guard (try? s.addStreamOutput(self, type: .screen, sampleHandlerQueue: fila)) != nil else { return }
        trava.withLock { stream = s; ultimo = nil; _quadros = 0; monitor = d.frame; self.k = Double(k) }
        do { try await s.startCapture() } catch { trava.withLock { stream = nil } }
    }
    /// Só mudanças nesta janela contam para saber se a tela assentou.
    public func olharPara(_ q: CGRect) { trava.withLock { foco = CGRect(x: (q.minX - monitor.minX) * k, y: (q.minY - monitor.minY) * k, width: q.width * k, height: q.height * k) } }
    public func desligar() { let s = trava.withLock { let s = stream; stream = nil; ultimo = nil; return s }; if let s { Task { try? await s.stopCapture() } } }
    public func stream(_ s: SCStream, didStopWithError e: Error) { trava.withLock { stream = nil; ultimo = nil } }

    public func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
        guard t == .screen, let px = b.imageBuffer, let a = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              (a[.status] as? Int).flatMap(SCFrameStatus.init) == .complete else { return }
        let sujos = (a[.dirtyRects] as? [NSDictionary] ?? []).compactMap { CGRect(dictionaryRepresentation: $0) }, tudo = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(px), height: CVPixelBufferGetHeight(px))
        trava.withLock {
            ultimo = px; _quadros += 1; let f = foco?.intersection(tudo) ?? tudo
            let area = sujos.map { $0.intersection(f) }.filter { !$0.isNull }.reduce(0.0) { $0 + Double($1.width * $1.height) }
            if area > Double(f.width * f.height) * 0.0015 { mudou = Date() }
        } // cursor piscando e relógio não contam
    }
    /// Espera a tela reagir e parar de mudar. Vídeo tocando nunca para: o teto evita ficar preso.
    public func assentar(minimo: Double = 0.12, calmo: Double = 0.2, teto: Double = 0.8) async throws {
        guard ligado else { try await Task.sleep(for: .milliseconds(250)); return }
        let t0 = Date()
        while Date().timeIntervalSince(t0) < teto {
            try await Task.sleep(for: .milliseconds(30)); let m = trava.withLock { mudou }
            if Date().timeIntervalSince(t0) >= minimo + (m > t0 ? 0 : 0.1), Date().timeIntervalSince(max(m, t0)) >= (m > t0 ? calmo : minimo) { return }
        }
    }
    /// O quadro de agora, já em JPEG.
    public func quadro(_ qualidade: Double = 0.7) -> Data? {
        guard let p = trava.withLock({ ultimo }) else { return nil }
        let i = CIImage(cvPixelBuffer: p)
        return ci.jpegRepresentation(of: i, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: qualidade])
    }
    /// Assiste por alguns segundos e devolve até `n` quadros, só quando a tela mudou entre eles.
    public func assistir(_ segundos: Double, _ n: Int = 4) async throws -> [(s: Double, jpeg: Data)] {
        let t0 = Date(); var r: [(Double, Data)] = [], visto = Date.distantPast
        for i in 0..<n {
            let alvo = segundos * Double(i) / Double(max(1, n - 1)); let falta = alvo - Date().timeIntervalSince(t0)
            if falta > 0 { try await Task.sleep(for: .seconds(falta)) }
            let m = trava.withLock { mudou }; if i > 0, i < n - 1, m <= visto { continue }
            if let q = quadro(0.6) { r.append((alvo, q)); visto = Date() }
        }
        return r
    }
}
