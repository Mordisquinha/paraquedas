import AVFoundation
import CoreML

/// A voz Santa: o modelo Kokoro rodando neste Mac, só no processador. Nada do que ele fala sai daqui.
public final class Santa: @unchecked Sendable {
    public static let taxa = 24000.0
    private let modelo: MLModel, simbolos: [String: Int], timbre: [Double], fila = DispatchQueue(label: "santa", qos: .userInitiated)
    public init(_ pasta: URL) throws {
        func json(_ n: String) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: pasta.appendingPathComponent(n))) as? [String: Any] ?? [:] }
        let v = try json("vocab_index.json"); simbolos = (v["vocab"] as? [String: Any] ?? v).compactMapValues { $0 as? Int }
        timbre = try json("pm_santa.json")["embedding"] as? [Double] ?? []; guard timbre.count >= 256, !simbolos.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        // No processador ele começa a falar tão rápido quanto no chip neural, sem segurar 700 MB.
        let c = MLModelConfiguration(); c.computeUnits = .cpuOnly
        modelo = try MLModel(contentsOf: pasta.appendingPathComponent("kokoro_5s.mlmodelc"), configuration: c)
        _ = try gerar("ˈola")
    }
    private func tabela(_ s: [Int], _ t: MLMultiArrayDataType, _ v: [Double]) throws -> MLMultiArray { let m = try MLMultiArray(shape: s.map { $0 as NSNumber }, dataType: t); for i in v.indices { m[i] = NSNumber(value: v[i]) }; return m }
    private func gerar(_ fonemas: String) throws -> [Float] {
        let k = [0] + fonemas.decomposedStringWithCanonicalMapping.unicodeScalars.compactMap { simbolos[String($0)] }.prefix(126) + [0]
        let r = try modelo.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "input_ids": tabela([1, 128], .int32, k.map(Double.init) + .init(repeating: 0, count: 128 - k.count)), "attention_mask": tabela([1, 128], .int32, (0..<128).map { $0 < k.count ? 1 : 0 }),
            "ref_s": tabela([1, 256], .float32, Array(timbre.prefix(256))), "random_phases": tabela([1, 9], .float32, (0..<9).map { _ in Double.random(in: 0..<1) }), "speed": tabela([1], .float32, [1])]))
        guard let s = r.featureValue(for: "audio")?.multiArrayValue, let q = r.featureValue(for: "audio_length_samples")?.multiArrayValue else { throw CocoaError(.featureUnsupported) }
        return (0..<min(s.count, q[0].intValue)).map { max(-1, min(1, s[$0].floatValue)) }
    }
    public func som(_ fonemas: String) async throws -> [Float] { try await withCheckedThrowingContinuation { c in fila.async { c.resume(with: Result { try self.gerar(fonemas) }) } } }

    /// O modelo só fala 5 s por vez: junta frases curtas e divide as compridas perto do meio, de preferência antes de "e".
    public static func trechos(_ t: String) -> [String] {
        let frases = t.replacingOccurrences(of: #"([.!?;,:…]) +"#, with: "$1\n", options: .regularExpression).split(separator: "\n").map { Pronuncia.fonemas(String($0)) }.filter { f in f.contains { $0.isLetter } }
        var r: [String] = []
        for p in frases.flatMap(dividir) { if let u = r.last, u.unicodeScalars.count + p.unicodeScalars.count < limite, !".!?…".contains(u.last!) { r[r.count - 1] = u + " " + p } else { r.append(p) } }
        return r
    }
    static let limite = 62
    static func dividir(_ p: String) -> [String] {
        let w = p.split(separator: " ").map(String.init); guard p.unicodeScalars.count > limite, w.count > 1 else { return [p] }
        var n = 0, melhor = (1, Int.max)
        for (i, x) in w.enumerated() { if i > 0 { let c = abs(n - p.count / 2) - (x == "i" ? 12 : 0); if c < melhor.1 { melhor = (i, c) } }; n += x.count + 1 }
        return dividir(w[..<melhor.0].joined(separator: " ")) + dividir(w[melhor.0...].joined(separator: " "))
    }
}

/// Toca os trechos em ordem enquanto os próximos ainda estão sendo gerados.
@MainActor final class Alto {
    private var motor = AVAudioEngine(), no = AVAudioPlayerNode(), rodada = 0, sons: [AVAudioPCMBuffer] = []; private let volume: Float, formato = AVAudioFormat(standardFormatWithSampleRate: Santa.taxa, channels: 1)!
    private var fila: [(letras: Int, dura: Double)] = [], tocados = 0, desde: Date?, total = 1, letrasTocadas = 0
    init(volume: Float) throws { self.volume = volume; try abrir() }
    private func abrir() throws { motor.attach(no); no.volume = volume; motor.connect(no, to: motor.mainMixerNode, format: formato); try motor.start(); no.play() }
    /// Outra saída de som: repete o trecho que ficou pela metade e segue.
    func reabrir() throws { rodada += 1; no.stop(); motor.stop(); motor = AVAudioEngine(); no = AVAudioPlayerNode(); try abrir(); desde = Date(); for b in sons[tocados...] { tocar(b) } }
    func prever(_ letras: Int) { total = max(1, letras) }
    func juntar(_ v: [Float], letras: Int) {
        guard !v.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(v.count)) else { return }
        b.frameLength = b.frameCapacity; let n = v.count, rampa = min(120, n / 2), p = b.floatChannelData![0]
        for i in 0..<n { p[i] = v[i] * Float(min(1, Double(min(i, n - 1 - i)) / Double(max(1, rampa)))) } // sem estalo na emenda
        if fila.count == tocados { desde = Date() }
        fila.append((letras, Double(n) / Santa.taxa))
        sons.append(b); tocar(b)
    }
    private func tocar(_ b: AVAudioPCMBuffer) { let r = rodada; no.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { [weak self] _ in Task { @MainActor in self?.acabou(r) } } }
    private func acabou(_ r: Int) { guard r == rodada else { return }; guard tocados < fila.count else { return }; letrasTocadas += fila[tocados].letras; tocados += 1; desde = Date() }
    var vazio: Bool { tocados == fila.count }
    /// O som parou sozinho: trocaram o fone, ou a saída sumiu.
    var travou: Bool { !motor.isRunning || !vazio && Date().timeIntervalSince(desde ?? Date()) > fila[tocados].dura + 3 }
    /// Quanto da resposta já saiu, de 0 a 1.
    var andamento: Double { let a = vazio ? 0 : min(1, Date().timeIntervalSince(desde ?? Date()) / fila[tocados].dura) * Double(fila[tocados].letras); return min(1, (Double(letrasTocadas) + a) / Double(total)) }
    func parar() { no.stop(); motor.stop() }
}
