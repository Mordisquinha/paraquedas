import AVFoundation
import Speech

/// Transcrição no próprio Mac (SpeechAnalyzer). O áudio não é gravado nem sai daqui.
public final class Ouvido: @unchecked Sendable {
    public struct Trecho: Sendable { public let texto: String; public let final: Bool }
    private let motor = AVAudioEngine()
    private var analisador: SpeechAnalyzer?
    private var fluxo: AsyncStream<AnalyzerInput>.Continuation?
    public init() {}

    static func transcritor() -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: "pt_BR"), transcriptionOptions: [],
                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    }

    public static func transcrever(arquivo: URL) async throws -> String {
        let t = transcritor()
        let f = try AVAudioFile(forReading: arquivo)
        async let texto: String = { var s = ""; for try await r in t.results where r.isFinal { s += String(r.text.characters) }; return s }()
        let a = SpeechAnalyzer(modules: [t])
        if let ultimo = try await a.analyzeSequence(from: f) { try await a.finalizeAndFinish(through: ultimo) } else { await a.cancelAndFinishNow() }
        return try await texto.trimmingCharacters(in: .whitespaces)
    }

    public func ouvir(_ aoOuvir: @escaping @Sendable (Trecho) -> Void) async throws {
        let t = Self.transcritor(), a = SpeechAnalyzer(modules: [t])
        guard let formato = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw CocoaError(.featureUnsupported) }
        let (seq, cont) = AsyncStream<AnalyzerInput>.makeStream()
        analisador = a; fluxo = cont
        Task { do { for try await r in t.results { aoOuvir(Trecho(texto: String(r.text.characters), final: r.isFinal)) } } catch { NSLog("Transcrição parou: \(error)") } }
        try await a.start(inputSequence: seq)
        let mic = motor.inputNode
        // Tira do microfone o som que sai do próprio Mac: colegas da chamada, vídeos e música.
        try mic.setVoiceProcessingEnabled(true)
        mic.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        let origem = mic.outputFormat(forBus: 0)
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: origem.sampleRate, channels: 1),
              let conv = AVAudioConverter(from: mono, to: formato) else { throw CocoaError(.featureUnsupported) }
        mic.installTap(onBus: 0, bufferSize: 2048, format: origem) { b, _ in
            guard let m = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: b.frameLength), let de = b.floatChannelData, let para = m.floatChannelData else { return }
            m.frameLength = b.frameLength
            memcpy(para[0], de[0], Int(b.frameLength) * MemoryLayout<Float>.size)
            let n = AVAudioFrameCount(Double(b.frameLength) * formato.sampleRate / origem.sampleRate) + 32
            guard let o = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: n) else { return }
            var dado = false
            conv.convert(to: o, error: nil) { _, s in if dado { s.pointee = .noDataNow; return nil }; dado = true; s.pointee = .haveData; return m }
            if o.frameLength > 0 { cont.yield(AnalyzerInput(buffer: o)) }
        }
        motor.prepare(); try motor.start()
    }

    public func parar() async {
        motor.inputNode.removeTap(onBus: 0); motor.stop(); fluxo?.finish(); await analisador?.cancelAndFinishNow(); analisador = nil
    }
}
