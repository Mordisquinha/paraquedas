import AVFoundation
import OSLog

/// Fila de amostras a 16 kHz com hora marcada, para casar o microfone com o som que o Mac tocou no mesmo instante.
final class Fita: @unchecked Sendable {
    private let trava = NSLock(); private var dados = [Float](repeating: 0, count: 1 << 16), fim = 0, inicio = Int.max, ultimoAlto = Int.min
    static func posicao(_ hora: UInt64) -> Int { Int(AVAudioTime.seconds(forHostTime: hora) * Eco.taxa) }
    /// Emenda no fim; só pula se o relógio mostrar um buraco de mais de 20 ms.
    func gravar(_ v: [Float], em p: Int) { trava.withLock {
        if inicio == .max || abs(p - fim) > 320 { fim = p; inicio = p; dados = .init(repeating: 0, count: dados.count) }
        for x in v { dados[fim & 0xFFFF] = x; fim += 1 }
        if v.contains(where: { abs($0) > 0.001 }) { ultimoAlto = fim }
    } }
    func ler(_ p: Int, _ n: Int) -> [Float] { trava.withLock { (p..<(p + n)).map { $0 >= inicio && $0 < fim && $0 >= fim - 60000 ? dados[$0 & 0xFFFF] : 0 } } }
    func chegouAte(_ p: Int) -> Bool { trava.withLock { fim >= p } }
    func tocando(perto p: Int) -> Bool { trava.withLock { ultimoAlto > p - 8000 } }
}

/// O que o Mac está tocando, já em 16 kHz e um canal só.
public final class SomDoMac: @unchecked Sendable {
    public static let um = SomDoMac()
    let fita = Fita(); private let fila = DispatchQueue(label: "som do mac", qos: .userInitiated); private var conv: AVAudioConverter?, de: AVAudioFormat?
    /// Quem mais quer este som, já convertido.
    public var ouvinte: (@Sendable (AVAudioPCMBuffer) -> Void)?
    static let alvo = AVAudioFormat(standardFormatWithSampleRate: Eco.taxa, channels: 1)!
    func receber(_ v: [Float], taxa: Double, hora: UInt64) {
        fila.async { [self] in
            if de?.sampleRate != taxa { de = AVAudioFormat(standardFormatWithSampleRate: taxa, channels: 1); conv = de.flatMap { AVAudioConverter(from: $0, to: Self.alvo) } }
            guard let de, let conv, let b = AVAudioPCMBuffer(pcmFormat: de, frameCapacity: AVAudioFrameCount(v.count)), let o = AVAudioPCMBuffer(pcmFormat: Self.alvo, frameCapacity: AVAudioFrameCount(Double(v.count) * Eco.taxa / taxa) + 32) else { return }
            b.frameLength = AVAudioFrameCount(v.count); v.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: v.count) }
            var dado = false; conv.convert(to: o, error: nil) { _, s in if dado { s.pointee = .noDataNow; return nil }; dado = true; s.pointee = .haveData; return b }
            // Lê antes de entregar: o endereço do som só é preenchido no primeiro uso, e duas filas pedindo juntas podiam achar vazio e derrubar o app.
            if o.frameLength > 0 { let v = Array(UnsafeBufferPointer(start: o.floatChannelData![0], count: Int(o.frameLength))); ouvinte?(o); fita.gravar(v, em: Fita.posicao(hora)) }
        }
    }
}

/// Passa o microfone pelo cancelador só enquanto o Mac toca algo. O que aprendeu da sala vale para a próxima vez.
public final class Limpeza: @unchecked Sendable {
    public static let uma = Limpeza()
    private let eco = Eco(), trava = NSLock(); private var fila: [Float] = [], inicio = 0, soma: (Double, Double) = (0, 0), blocos = 0, _reducao = 0.0, anotado = Date.distantPast
    /// Quantos dB do som do Mac saem do microfone. Perto de zero, o cancelador não está dando conta.
    public var reducao: Double { trava.withLock { _reducao } }
    public init() {}
    private let fitaEnsaio = Fita()
    public func ensaio(_ mic: [Float], _ mac: [Float], hora: UInt64) -> [Float] { fitaEnsaio.gravar(mac, em: Fita.posicao(hora)); return passar(mic, hora: hora, fitaEnsaio) }
    func passar(_ v: [Float], hora: UInt64, _ som: Fita = SomDoMac.um.fita) -> [Float] {
        // Emenda uma amostra na outra: seguir o relógio a cada bloco faria o eco "andar" e o filtro se perder.
        let p = Fita.posicao(hora); if abs(p - (inicio + fila.count)) > 320 { inicio = p; fila = [] }
        fila += v; var r: [Float] = []; let b = Eco.bloco, adianto = 160
        while fila.count >= b {
            let m = Array(fila.prefix(b))
            if som.tocando(perto: inicio) {
                if !som.chegouAte(inicio + b + adianto), fila.count < 1600 { break } // o som do Mac chega um instante depois
                r += eco.limpar(m, som.ler(inicio + adianto, b)); let e = eco.energia
                soma.0 += Double(e.mic); soma.1 += Double(e.limpo); blocos += 1
                if blocos >= 125 { if soma.0 > 1e-4 { let d = 10 * log10(soma.0 / max(soma.1, 1e-9)); trava.withLock { _reducao = d }; if Date().timeIntervalSince(anotado) > 4 { anotado = Date(); Logger(subsystem: "local.piloto.macos", category: "uso").notice("eco reduzido em \(Int(d.rounded()), privacy: .public) dB") } }; soma = (0, 0); blocos = 0 }
            } else { r += m }
            fila.removeFirst(b); inicio += b
        }
        return r
    }
}
