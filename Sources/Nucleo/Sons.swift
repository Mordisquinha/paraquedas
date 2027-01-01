import Accelerate
import AVFoundation
import SoundAnalysis

/// Barulho súbito: bem acima do som de fundo recente. Fala contínua e silêncio não acordam o classificador.
public struct Estouro: Sendable {
    var fundo: Float = 0.01
    public init() {}
    public mutating func passou(_ pico: Float) -> Bool { let r = pico > 0.04 && pico > fundo * 5; fundo += (pico - fundo) * (pico > fundo ? 0.25 : 0.06); return r }
}

/// Reconhece estalo de dedos e palma com o classificador de sons do macOS. Nada sai do Mac nem é gravado.
public final class Sons: NSObject, SNResultsObserving, @unchecked Sendable {
    public static let minimos = ["finger_snapping": 0.5, "clapping": 0.75]
    private let motor = AVAudioEngine(), fila = DispatchQueue(label: "sons", qos: .utility)
    private var analise: SNAudioStreamAnalyzer?, ultimo = Date.distantPast, aoChamar: @Sendable (String, Double) -> Void = { _, _ in }
    public private(set) var blocos = 0
    private var estouro = Estouro(), anteriores: [AVAudioPCMBuffer] = [], restam = 0, posicao: AVAudioFramePosition = 0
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
        mic.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] b, _ in
            guard let self, b.format == formato, let de = b.floatChannelData, let c = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength), let para = c.floatChannelData else { return }
            c.frameLength = b.frameLength; for i in 0..<Int(b.format.channelCount) { memcpy(para[i], de[i], Int(b.frameLength) * MemoryLayout<Float>.size) } // o original é reaproveitado pelo sistema
            var pico: Float = 0; vDSP_maxmgv(de[0], 1, &pico, vDSP_Length(b.frameLength)); self.blocos += 1
            self.fila.async { self.receber(c, pico) }
        }
        motor.prepare(); try motor.start()
    }
    /// Guarda meio segundo; num barulho súbito, analisa o antes e o depois dele.
    private func receber(_ b: AVAudioPCMBuffer, _ pico: Float) {
        let n = max(2, Int(0.5 * b.format.sampleRate / Double(b.frameLength)))
        if estouro.passou(pico) { restam = n + 1 }
        anteriores.append(b)
        if restam > 0 { restam -= 1; for x in anteriores { analise?.analyze(x, atAudioFramePosition: posicao); posicao += AVAudioFramePosition(x.frameLength) }; anteriores = [] }
        else if anteriores.count > n { anteriores.removeFirst() }
    }
    /// Há um estalo (ou palma) na cópia do que o Mac tocou há pouco? Então não foi o dono. Sem isso, qualquer vídeo aberto calava os gatilhos.
    public static func noMac() -> Double {
        let n = Int(1.3 * Eco.taxa), fita = SomDoMac.um.fita, ate = Fita.posicao(mach_absolute_time())
        return forca(fita.ler(ate - n, n))
    }
    static func forca(_ v: [Float]) -> Double {
        final class O: NSObject, SNResultsObserving { var k = 0.0; func request(_ r: SNRequest, didProduce res: SNResult) { if let c = res as? SNClassificationResult { for n in Sons.minimos.keys { k = max(k, c.classification(forIdentifier: n)?.confidence ?? 0) } } } }
        guard let b = AVAudioPCMBuffer(pcmFormat: SomDoMac.alvo, frameCapacity: AVAudioFrameCount(v.count)), let r = try? pedido() else { return 1 }
        b.frameLength = AVAudioFrameCount(v.count); v.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: v.count) }
        let o = O(), a = SNAudioStreamAnalyzer(format: b.format); guard (try? a.add(r, withObserver: o)) != nil else { return 1 }
        a.analyze(b, atAudioFramePosition: 0); a.completeAnalysis(); return o.k
    }
    public var vivo: Bool { motor.isRunning }
    /// O mesmo motor de volta, sem fechar o microfone.
    public func religar() -> Bool { motor.prepare(); return (try? motor.start()) != nil }
    public func parar() { motor.inputNode.removeTap(onBus: 0); motor.stop(); fila.async { self.analise = nil } }
    public func request(_ r: SNRequest, didProduce res: SNResult) {
        guard let c = res as? SNClassificationResult, Date().timeIntervalSince(ultimo) > 1.5 else { return }
        for (nome, minimo) in Self.minimos { if let k = c.classification(forIdentifier: nome), k.confidence >= minimo { ultimo = Date(); aoChamar(nome, k.confidence); return } }
    }
    /// Maior confiança de cada som num arquivo, para medir sem microfone.
    public static func medir(_ u: URL) throws -> [String: Double] {
        final class O: NSObject, SNResultsObserving { var m: [String: Double] = [:]
            func request(_ r: SNRequest, didProduce res: SNResult) { guard let c = res as? SNClassificationResult else { return }; for k in c.classifications where k.confidence > 0.05 { m[k.identifier] = max(m[k.identifier] ?? 0, k.confidence) } } }
        let o = O(), a = try SNAudioFileAnalyzer(url: u); try a.add(pedido(), withObserver: o); a.analyze(); return o.m
    }
}
