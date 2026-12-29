import AVFoundation
import Speech

/// Transcreve, no próprio Mac, o que sai do computador: os colegas da chamada ou um vídeo.
/// Só trabalha enquanto há som; depois de 25 s de silêncio, fecha e deixa de gastar. O texto nunca vale como ordem.
public final class SomTranscrito: @unchecked Sendable {
    public var aoOuvir: (@Sendable (Ouvido.Trecho) -> Void)?
    public var aoSom: (@Sendable (AVAudioPCMBuffer) -> Void)?
    /// Perguntado quando um som começa: música não precisa de transcrição.
    public var vale: @Sendable () -> Bool = { true }
    private let fila = DispatchQueue(label: "transcreve o mac", qos: .utility), trava = NSLock()
    private var ligado = false, analisador: SpeechAnalyzer?, fluxo: AsyncStream<AnalyzerInput>.Continuation?, formato: AVAudioFormat?, conv: AVAudioConverter?, relogio: DispatchSourceTimer?
    private var antes: [AVAudioPCMBuffer] = [], som = Date.distantPast, chegou = Date.distantPast, recusado = Date.distantPast, vez = 0, _ativo = false
    /// Está transcrevendo agora: o que o Mac diz é conhecido, então dá para separar da voz do dono.
    public var ativo: Bool { trava.withLock { _ativo } }
    public init() {}
    public func ligar() { fila.async { self.ligado = true } }
    public func desligar() { fila.async { self.ligado = false; self.fechar() } }

    /// Blocos de 16 kHz, um canal.
    public func receber(_ b: AVAudioPCMBuffer) {
        fila.async { [self] in
            guard ligado, let p = b.floatChannelData?[0] else { return }
            let agora = Date(); chegou = agora
            if (0..<Int(b.frameLength)).contains(where: { abs(p[$0]) > 0.003 }) { som = agora }
            if fluxo == nil {
                antes.append(b); while antes.reduce(0, { $0 + Int($1.frameLength) }) > 32000 { antes.removeFirst() }
                guard som == agora, agora.timeIntervalSince(recusado) > 5 else { return }
                guard vale() else { recusado = agora; return }
                abrir(); return
            }
            passar(b)
        }
    }
    private func passar(_ b: AVAudioPCMBuffer) {
        guard let formato, let fluxo else { antes.append(b); return } // ainda abrindo
        if conv == nil || conv!.inputFormat != b.format { conv = AVAudioConverter(from: b.format, to: formato) }
        guard let conv, let o = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * formato.sampleRate / b.format.sampleRate) + 32) else { return }
        var dado = false; conv.convert(to: o, error: nil) { _, s in if dado { s.pointee = .noDataNow; return nil }; dado = true; s.pointee = .haveData; return b }
        if o.frameLength > 0 { aoSom?(b); fluxo.yield(AnalyzerInput(buffer: o)) }
    }
    private func abrir() {
        vez += 1; let minha = vez, (seq, cont) = AsyncStream<AnalyzerInput>.makeStream(); fluxo = cont; formato = nil; conv = nil
        Task { [self] in
            guard await Ouvido.idiomaPronto() else { fila.async { if minha == self.vez { self.fechar() } }; return }
            let t = Ouvido.transcritor(), a = SpeechAnalyzer(modules: [t]), f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
            Task { [weak self] in do { for try await r in t.results { self?.aoOuvir?(.init(texto: String(r.text.characters), final: r.isFinal)) } } catch {} }
            do { try await a.start(inputSequence: seq) } catch { fila.async { if minha == self.vez { self.fechar() } }; return }
            fila.async { [self] in
                guard minha == vez, fluxo != nil, let f else { Task { await a.cancelAndFinishNow() }; return }
                analisador = a; formato = f; trava.withLock { _ativo = true }; let g = antes; antes = []; g.forEach(passar)
                let r = DispatchSource.makeTimerSource(queue: fila); r.schedule(deadline: .now() + 0.5, repeating: 0.5); r.setEventHandler { [weak self] in self?.conferir() }; r.resume(); relogio = r
            }
        }
    }
    private func conferir() {
        if Date().timeIntervalSince(som) > 25 { fechar(); return }
        // Quando nada toca, o macOS para de mandar blocos; sem silêncio, a última frase nunca termina.
        if Date().timeIntervalSince(chegou) > 0.4, let b = AVAudioPCMBuffer(pcmFormat: SomDoMac.alvo, frameCapacity: 8000) { b.frameLength = 8000; memset(b.floatChannelData![0], 0, 32000); passar(b) }
    }
    private func fechar() {
        vez += 1; relogio?.cancel(); relogio = nil; fluxo?.finish(); fluxo = nil; formato = nil; conv = nil; antes = []; trava.withLock { _ativo = false }
        if let a = analisador { analisador = nil; Task { try? await a.finalizeAndFinishThroughEndOfInput() } }
    }
}

/// O que o Mac disse há pouco, para saber se a frase que o microfone pegou é dele ou do dono.
public struct EcoDeTexto: Sendable {
    private var ditos: [(texto: String, em: Date)] = []
    public init() {}
    public mutating func ouviu(_ s: String, final: Bool, em agora: Date = Date()) {
        if let u = ditos.last, normal(s).hasPrefix(String(normal(u.texto).prefix(12))) { ditos.removeLast() } // a mesma frase, maior
        ditos.append((s, agora)); ditos.removeAll { agora.timeIntervalSince($0.em) > 20 }
    }
    /// A maior parte das palavras acabou de sair do Mac.
    public func contem(_ s: String, em agora: Date = Date()) -> Bool {
        let d = ditos.filter { agora.timeIntervalSince($0.em) < 12 }.flatMap { normal($0.texto).split(separator: " ").map(String.init) }, p = normal(s).split(separator: " ").map(String.init)
        guard !p.isEmpty, !d.isEmpty else { return false }
        return Double(p.filter { a in d.contains { Separa.parecidas(a, $0) } }.count) >= 0.65 * Double(p.count)
    }
}
