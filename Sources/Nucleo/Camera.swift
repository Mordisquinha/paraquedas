import AppKit
import AVFoundation
import CoreImage

/// Abre a câmera, tira uma foto e fecha. A luz verde fica acesa só nesse instante, e a foto não é gravada em disco.
public final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    public enum Erro: LocalizedError { case semPermissao, semCamera, escura
        public var errorDescription: String? { switch self { case .semPermissao: "falta a permissão da Câmera em Ajustes do Sistema > Privacidade e Segurança > Câmera"; case .semCamera: "não encontrei uma câmera"; case .escura: "a câmera não entregou imagem" } } }
    private let sessao = AVCaptureSession(), fila = DispatchQueue(label: "camera"), trava = NSLock(), ci = CIContext()
    private var ultimo: CVPixelBuffer?, primeiro: Date?

    public static func foto() async throws -> Data {
        if let p = ProcessInfo.processInfo.environment["PILOTO_CAMERA"] { return try Data(contentsOf: URL(fileURLWithPath: p)) } // ensaio, sem ligar a câmera
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw Erro.semPermissao }
        return try await Camera().tirar()
    }
    private func tirar() async throws -> Data {
        guard let d = AVCaptureDevice.default(for: .video), let e = try? AVCaptureDeviceInput(device: d), sessao.canAddInput(e) else { throw Erro.semCamera }
        let s = AVCaptureVideoDataOutput(); s.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]; s.alwaysDiscardsLateVideoFrames = true; s.setSampleBufferDelegate(self, queue: fila)
        guard sessao.canAddOutput(s) else { throw Erro.semCamera }
        sessao.sessionPreset = .high; sessao.addInput(e); sessao.addOutput(s)
        fila.async { self.sessao.startRunning() }; defer { fila.async { self.sessao.stopRunning() } }
        // Os primeiros quadros saem escuros e sem foco: espera a câmera se ajustar.
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(50))
            if let t = trava.withLock({ primeiro }), Date().timeIntervalSince(t) > 0.9 { break }
        }
        guard let p = trava.withLock({ ultimo }) else { throw Erro.escura }
        let i = CIImage(cvPixelBuffer: p), k = min(1, 1400 / max(i.extent.width, i.extent.height))
        guard let j = ci.jpegRepresentation(of: i.transformed(by: .init(scaleX: k, y: k)), colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.8]) else { throw Erro.escura }
        return j
    }
    public func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard let p = b.imageBuffer else { return }; trava.withLock { ultimo = p; if primeiro == nil { primeiro = Date() } }
    }
}
