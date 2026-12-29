import AVFoundation
import SoundAnalysis

/// Reconhece estalo de dedos e palma com o classificador de sons do macOS. Nada sai do Mac nem é gravado.
public final class Sons: NSObject, SNResultsObserving, @unchecked Sendable {
    public static let chamados = ["finger_snapping": 0.5, "clapping": 0.75]
    private let motor = AVAudioEngine(), fila = DispatchQueue(label: "sons", qos: .utility)
    private var analise: SNAudioStreamAnalyzer?, ultimo = Date.distantPast, aoChamar: @Sendable (String, Double) -> Void = { _, _ in }
    public private(set) var blocos = 0
    public override init() {}
    static func pedido() throws -> SNClassifySoundRequest {
        let r = try SNClassifySoundRequest(classifierIdentifier: .version1); r.overlapFactor = 0.75
        r.windowDuration = CMTime(seconds: 0.5, preferredTimescale: 48000); return r
    }
    /// Microfone cru, à parte do da fala: o cancelamento de eco apaga estalos por achar que são ruído.
    public func ouvir(_ f: @escaping @Sendable (String, Double) -> Void) throws {
        aoChamar = f; let mic = motor.inputNode, formato = mic.outputFormat(forBus: 0)
        guard formato.sampleRate > 0, formato.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
        let a = SNAudioStreamAnalyzer(format: formato); try a.add(Self.pedido(), withObserver: self); analise = a
        mic.installTap(onBus: 0, bufferSize: 4096, format: formato) { [weak self] b, t in self?.blocos += 1; self?.fila.async { self?.analise?.analyze(b, atAudioFramePosition: t.sampleTime) } }
        motor.prepare(); try motor.start()
    }
    public func parar() { motor.inputNode.removeTap(onBus: 0); motor.stop(); fila.async { self.analise = nil } }
    public func request(_ r: SNRequest, didProduce res: SNResult) {
        guard let c = res as? SNClassificationResult, Date().timeIntervalSince(ultimo) > 1.5 else { return }
        for (nome, minimo) in Self.chamados { if let k = c.classification(forIdentifier: nome), k.confidence >= minimo { ultimo = Date(); aoChamar(nome, k.confidence); return } }
    }
    /// Maior confiança de cada som num arquivo, para medir sem microfone.
    public static func medir(_ u: URL) throws -> [String: Double] {
        final class O: NSObject, SNResultsObserving { var m: [String: Double] = [:]
            func request(_ r: SNRequest, didProduce res: SNResult) { guard let c = res as? SNClassificationResult else { return }; for k in c.classifications where k.confidence > 0.05 { m[k.identifier] = max(m[k.identifier] ?? 0, k.confidence) } } }
        let o = O(), a = try SNAudioFileAnalyzer(url: u); try a.add(pedido(), withObserver: o); a.analyze(); return o.m
    }
}
