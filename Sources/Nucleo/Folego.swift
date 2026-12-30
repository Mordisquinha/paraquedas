import AVFoundation
import Speech

/// Percebe pelo volume quando a voz começa e quando para. A transcrição chega em pedaços de cerca de 1 s:
/// esperar o texto parar cortava frases no meio e, no fim delas, atrasava a resposta.
public struct Folego: Sendable {
    /// Silêncio que encerra um trecho de voz, e o que ainda emenda dois trechos no mesmo pedido ("envie pro Bruno… o seguinte texto…").
    public static let pausa = 0.4, emenda = 2.5, maximo = 28.0
    private var chao = 0.004, silencio = 0.0, seguido = 0.0
    public private(set) var aberta = false
    public enum Sinal: Sendable { case comecou, parou }
    public init() {}
    /// `volume`: média do bloco, de 0 a 1. `dura`: segundos do bloco.
    public mutating func passar(_ volume: Double, _ dura: Double) -> Sinal? {
        // O ruído da sala: desce logo, sobe devagar, para uma frase longa não virar ruído.
        chao = volume < chao ? chao * 0.7 + volume * 0.3 : chao * pow(1.127, dura)
        chao = max(chao, 0.0005)
        if volume > max(0.0025, chao * 3.2) {
            silencio = 0; seguido += dura; if seguido >= 0.12, !aberta { aberta = true; return .comecou }
        } else {
            silencio += dura; if silencio > 0.25 { seguido = 0 }
            if aberta, silencio >= Self.pausa { aberta = false; return .parou }
        }
        return nil
    }
}

/// O que o dono disse de um fôlego só, com as pausas curtas do meio, e o som para transcrever tudo de uma vez.
public struct Frase: Sendable {
    /// `numero` é o mesmo enquanto a frase cresce; `id` muda a cada pausa.
    public let numero: Int, id: Int, inicio: Date, fim: Date, som: [Int16]
    /// Relê a frase inteira no modo preciso: com o contexto todo ele erra menos que a transcrição ao vivo. Leva cerca de 0,2 s.
    public func transcrever() async throws -> String {
        let t = SpeechTranscriber(locale: Locale(identifier: "pt_BR"), transcriptionOptions: [], reportingOptions: [], attributeOptions: []), a = SpeechAnalyzer(modules: [t])
        guard let f = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Eco.taxa, channels: 1, interleaved: false), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(som.count)) else { return "" }
        b.frameLength = AVAudioFrameCount(som.count); som.withUnsafeBufferPointer { b.int16ChannelData![0].update(from: $0.baseAddress!, count: som.count) }
        let (seq, c) = AsyncStream<AnalyzerInput>.makeStream(); c.yield(AnalyzerInput(buffer: b)); c.finish()
        async let texto: String = { var s = ""; for try await r in t.results where r.isFinal { s += String(r.text.characters) }; return s }()
        if let u = try await a.analyzeSequence(seq) { try await a.finalizeAndFinish(through: u) } else { await a.cancelAndFinishNow() }
        return try await texto.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Guarda os últimos segundos do microfone e avisa quando uma frase começa e quando ela parou.
final class Escuta: @unchecked Sendable {
    enum Aviso: Sendable { case comecou(Int), parou(Frase) }
    private let trava = NSLock()
    private var folego = Folego(), som: [Int16] = [], base = 0, numero = 0, id = 0, comeco = 0, ultimaVoz = Int.min / 2, trechos: [Int] = [], cortar = false
    func virar() { trava.withLock { cortar = true } }
    func zerar() { trava.withLock { folego = Folego(); som = []; base = 0; ultimaVoz = Int.min / 2; trechos = [] } }
    func passar(_ p: UnsafePointer<Int16>, _ n: Int) -> Aviso? {
        trava.withLock {
            guard n > 0 else { return nil }
            var e = 0.0; for i in 0..<n { let v = Double(p[i]) / 32768; e += v * v }
            som.append(contentsOf: UnsafeBufferPointer(start: p, count: n)); let s = Eco.taxa, agora = base + som.count
            let teto = Int((Folego.maximo + 4) * s); if som.count > teto + Int(5 * s) { let fora = som.count - teto; som.removeFirst(fora); base += fora }
            switch folego.passar((e / Double(n)).squareRoot(), Double(n) / s) {
            case .comecou?:
                let i = max(base, agora - Int(0.5 * s)) // o que veio um instante antes de a voz passar do ruído também é dela
                if cortar || Double(agora - ultimaVoz) / s > Folego.emenda + Folego.pausa { numero += 1; comeco = i; trechos = []; cortar = false }
                trechos.append(i); return .comecou(numero)
            case .parou?:
                ultimaVoz = agora; id += 1
                // Fala muito longa: ficam os últimos trechos inteiros.
                while Double(agora - comeco) / s > Folego.maximo, trechos.count > 1 { trechos.removeFirst(); comeco = trechos[0] }
                comeco = max(comeco, base, agora - Int(Folego.maximo * s))
                let fim = Date().addingTimeInterval(-Folego.pausa)
                return .parou(Frase(numero: numero, id: id, inicio: Date().addingTimeInterval(-Double(agora - comeco) / s), fim: fim, som: Array(som[(comeco - base)...])))
            case nil: return nil
            }
        }
    }
}
