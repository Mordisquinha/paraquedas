import Accelerate
import AVFoundation
import Speech
import Nucleo

/// Junta em memória a voz da resposta e a do dono, no ritmo real, e mostra o que ele entende. Sem microfone e sem alto-falante.
@MainActor enum Ensaio {
    static func amostras(_ p: String, _ f: AVAudioFormat) throws -> [Float] {
        let a = try AVAudioFile(forReading: URL(fileURLWithPath: p)), de = a.processingFormat, b = AVAudioPCMBuffer(pcmFormat: de, frameCapacity: AVAudioFrameCount(a.length))!; try a.read(into: b)
        let c = AVAudioConverter(from: de, to: f)!, o = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(Double(a.length) * f.sampleRate / de.sampleRate) + 1024)!; var dado = false
        c.convert(to: o, error: nil) { _, s in if dado { s.pointee = .endOfStream; return nil }; dado = true; s.pointee = .haveData; return b }
        return Array(UnsafeBufferPointer(start: o.floatChannelData![0], count: Int(o.frameLength)))
    }
    static func mistura(_ resposta: String, _ dono: String, _ em: Double, _ texto: String, _ volume: Float, _ limpa: Bool) async throws {
        let t = SpeechTranscriber(locale: Locale(identifier: "pt_BR"), transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        let an = SpeechAnalyzer(modules: [t]), fmt = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])!
        let f = AVAudioFormat(standardFormatWithSampleRate: fmt.sampleRate, channels: 1)!, r = try amostras(resposta, f), d = dono == "-" ? [] : try amostras(dono, f)
        let (seq, cont) = AsyncStream<AnalyzerInput>.makeStream(); var m = Mistura(texto), falando = true, calou = Date.distantPast; let t0 = Date(), n = normal(texto).split(separator: " ").count
        var ultimo = "", fim: [String] = []
        let le = Task { for try await x in t.results {
            let s = String(x.text.characters).trimmingCharacters(in: .whitespacesAndNewlines); guard !s.isEmpty else { continue }
            let y = m.doDono(s, final: x.isFinal, falando: falando, calou: calou)
            if y.porCima { falando = false; calou = Date(); print(String(format: "  %.1fs CALOU-SE com “%@”", Date().timeIntervalSince(t0), y.texto)) }
            if !falando, !y.texto.isEmpty { if x.isFinal { fim.append(y.texto); ultimo = "" } else { ultimo = y.texto } }
        } }
        try await an.start(inputSequence: seq)
        // Uma sala de mentira: atraso, reflexos que morrem em 200 ms e um alto-falante que distorce um pouco.
        let eco = Eco(); var sala = [Float](repeating: 0, count: 3600); sala[480] = 1; for i in 481..<3600 { sala[i] = Float.random(in: -1...1) * 0.25 * exp(-Float(i - 480) / 700) }
        let sat = r.map { tanh($0 * 1.5) / 1.5 }; var chega = [Float](repeating: 0, count: r.count + 3600); for (i, v) in sat.enumerated() where v != 0 { vDSP_vsma(sala, 1, [v], chega.withUnsafeBufferPointer { UnsafePointer($0.baseAddress! + i) }, 1, &chega[i], 1, 3600) }
        // A sala não muda entre uma resposta e outra: ele já chega com o que aprendeu na anterior.
        if ProcessInfo.processInfo.environment["FRIO"] == nil { for i in stride(from: 0, to: min(chega.count - 256, 96000), by: 256) { _ = eco.limpar((0..<256).map { chega[i + $0] * volume + Float.random(in: -0.002...0.002) }, (0..<256).map { i + $0 < r.count ? r[i + $0] : 0 }) } }
        for _ in 0..<40 { _ = eco.limpar((0..<256).map { _ in Float.random(in: -0.002...0.002) }, .init(repeating: 0, count: 256)) }
        var antesE: Float = 0, depoisE: Float = 0, parou = Int.max
        let passo = 1024, total = max(r.count, Int(em * f.sampleRate) + d.count) + Int(2 * f.sampleRate); var i = 0
        while i < total {
            let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(passo))!; b.frameLength = AVAudioFrameCount(passo)
            var mic = [Float](repeating: 0, count: passo), ref = mic
            for k in 0..<passo {
                let g = i + k, q = g - Int(em * f.sampleRate); mic[k] = Float.random(in: -0.002...0.002); if !falando, parou == .max { parou = g }
                if g < r.count, g < parou { ref[k] = r[g] }; if g < chega.count, g < (parou == .max ? .max : parou + 2400) { mic[k] += chega[g] * volume }; if q >= 0, q < d.count { mic[k] += d[q] * 0.3 }
            }
            if limpa { var s: [Float] = []; for c in 0..<4 { let v = Array(mic[c * 256..<(c + 1) * 256]); s += eco.limpar(v, Array(ref[c * 256..<(c + 1) * 256])); if i > 32000, falando, i < Int(em * f.sampleRate) || d.isEmpty { antesE += eco.energia.mic; depoisE += eco.energia.limpo } }; mic = s }
            for k in 0..<passo { b.int16ChannelData![0][k] = Int16(max(-1, min(1, mic[k])) * 32000) }
            cont.yield(AnalyzerInput(buffer: b)); i += passo; if falando { m.faladas = min(n, n * i / max(1, r.count)); if i >= r.count { falando = false; calou = Date() } }
            let alvo = t0.addingTimeInterval(Double(i) / f.sampleRate); if alvo > Date() { try await Task.sleep(for: .seconds(alvo.timeIntervalSinceNow)) }
        }
        if depoisE > 0 { print(String(format: "  eco reduzido em %.0f dB", 10 * log10(antesE / depoisE))) }
        cont.finish(); try await an.finalizeAndFinishThroughEndOfInput(); try await le.value
        print("  ENTENDEU: “\((fim + (ultimo.isEmpty ? [] : [ultimo])).joined(separator: " | "))”")
    }
}
