import Accelerate
import Foundation

/// Tira do microfone o que o próprio Mac está tocando, usando a cópia digital desse som.
/// Filtro de Kalman no domínio da frequência, em partições (Enzner e Vary, 2006): aprende o caminho alto-falante → sala → microfone
/// e continua firme quando o dono fala por cima. Ao contrário do recurso do macOS, não mexe no volume dos outros apps.
public final class Eco: @unchecked Sendable {
    public static let taxa = 16000.0
    static let rigor: Float = 0.7, fundo: Float = 0.18 // escolhidos no ensaio com as duas vozes misturadas
    static let bloco = 256, n = 512, partes = 16 // 16 ms por bloco, 256 ms de sala
    private let log2n = vDSP_Length(9)
    private let setup = vDSP_create_fftsetup(9, FFTRadix(kFFTRadix2))!
    struct Esp { var r = [Float](repeating: 0, count: n), i = [Float](repeating: 0, count: n) }
    private var x = [Esp](repeating: Esp(), count: partes), w = [Esp](repeating: Esp(), count: partes)
    private var p = [[Float]](repeating: .init(repeating: 1, count: n), count: partes), ruido = [Float](repeating: 1e-4, count: n)
    private var antes = [Float](repeating: 0, count: bloco)
    private var janelaE = [Float](repeating: 0, count: n), janelaY = [Float](repeating: 0, count: n), cauda = [Float](repeating: 0, count: bloco)
    private var ps2 = [Float](repeating: 0, count: n), py2 = [Float](repeating: 1e-6, count: n), vaza: Float = 0.3
    private let hann: [Float] = (0..<n).map { sin(Float.pi * (Float($0) + 0.5) / Float(n)) }
    /// Energia do microfone e do que sobrou, no último bloco.
    public private(set) var energia: (mic: Float, limpo: Float) = (0, 0)
    public init() {}
    deinit { vDSP_destroy_fftsetup(setup) }

    private func fft(_ e: inout Esp, _ dir: Int) {
        e.r.withUnsafeMutableBufferPointer { a in e.i.withUnsafeMutableBufferPointer { b in
            var s = DSPSplitComplex(realp: a.baseAddress!, imagp: b.baseAddress!); vDSP_fft_zip(setup, &s, 1, log2n, FFTDirection(dir)) } }
    }
    /// `mic` e `ref` com 256 amostras a 16 kHz, alinhadas no tempo.
    public func limpar(_ mic: [Float], _ ref: [Float]) -> [Float] {
        let b = Self.bloco, n = Self.n, k = Self.partes
        var novo = Esp(); for j in 0..<b { novo.r[j] = antes[j]; novo.r[b + j] = ref[j] }; antes = ref
        fft(&novo, kFFTDirection_Forward); x.removeLast(); x.insert(novo, at: 0)
        var y = Esp()
        for q in 0..<k { for f in 0..<n { y.r[f] += w[q].r[f] * x[q].r[f] - w[q].i[f] * x[q].i[f]; y.i[f] += w[q].r[f] * x[q].i[f] + w[q].i[f] * x[q].r[f] } }
        fft(&y, kFFTDirection_Inverse); let esc = 1 / Float(n)
        var e = Esp(), saida = [Float](repeating: 0, count: b), em: Float = 0, el: Float = 0
        for j in 0..<b { let v = mic[j] - y.r[b + j] * esc; saida[j] = v; e.r[b + j] = v; em += mic[j] * mic[j]; el += v * v }
        // Filtro perdido (volume mudou, por exemplo): entrega o microfone como veio e reaprende.
        if el > em * 2, em > 1e-6 { saida = mic; el = em; for q in 0..<k { for f in 0..<n { p[q][f] = max(p[q][f], 0.1) } } }
        fft(&e, kFFTDirection_Forward)
        var soma = [Float](repeating: 0, count: n)
        for q in 0..<k { for f in 0..<n { soma[f] += p[q][f] * (x[q].r[f] * x[q].r[f] + x[q].i[f] * x[q].i[f]) } }
        for f in 0..<n { ruido[f] = 0.8 * ruido[f] + 0.2 * (e.r[f] * e.r[f] + e.i[f] * e.i[f]) }
        let a: Float = 0.9995, a2 = a * a
        for q in 0..<k {
            var g = Esp()
            for f in 0..<n {
                let d = p[q][f] / (0.5 * soma[f] + ruido[f] + 1e-7), kr = d * x[q].r[f], ki = -d * x[q].i[f]
                g.r[f] = kr * e.r[f] - ki * e.i[f]; g.i[f] = kr * e.i[f] + ki * e.r[f]
                let x2 = x[q].r[f] * x[q].r[f] + x[q].i[f] * x[q].i[f], w2 = w[q].r[f] * w[q].r[f] + w[q].i[f] * w[q].i[f]
                p[q][f] = max(1e-9, a2 * (1 - 0.5 * d * x2) * p[q][f] + (1 - a2) * (w2 + 1e-6))
            }
            // Restringe a resposta à primeira metade, como numa sala de verdade.
            fft(&g, kFFTDirection_Inverse); for j in 0..<n { g.r[j] = j < b ? g.r[j] * esc : 0; g.i[j] = 0 }; fft(&g, kFFTDirection_Forward)
            for f in 0..<n { w[q].r[f] = a * (w[q].r[f] + g.r[f]); w[q].i[f] = a * (w[q].i[f] + g.i[f]) }
        }
        energia = (em / Float(b), el / Float(b))
        return abafar(saida, (0..<b).map { y.r[b + $0] * esc })
    }
    /// O que o filtro não alcança (distorção do alto-falante) some por faixa de frequência, na proporção do eco estimado.
    private func abafar(_ e: [Float], _ y: [Float]) -> [Float] {
        let b = Self.bloco, n = Self.n
        janelaE.removeFirst(b); janelaE += e; janelaY.removeFirst(b); janelaY += y
        var s = Esp(), q = Esp(); vDSP_vmul(janelaE, 1, hann, 1, &s.r, 1, vDSP_Length(n)); vDSP_vmul(janelaY, 1, hann, 1, &q.r, 1, vDSP_Length(n))
        fft(&s, kFFTDirection_Forward); fft(&q, kFFTDirection_Forward)
        var pe = [Float](repeating: 0, count: n), py = pe, ty: Float = 0
        for f in 0..<n { pe[f] = s.r[f] * s.r[f] + s.i[f] * s.i[f]; py[f] = q.r[f] * q.r[f] + q.i[f] * q.i[f]; ty += py[f] }
        // Quanto do eco ainda vaza: aprende só quando o que sobrou acompanha o eco.
        if ty > 1e-4 * Float(n) {
            var c: Float = 0, a: Float = 0; for f in 0..<n { c += min(pe[f], py[f]) * py[f]; a += py[f] * py[f] }
            let agora = c / max(a, 1e-12); vaza += (agora < vaza ? 0.1 : 0.01) * (agora - vaza)
        }
        for f in 0..<n {
            ps2[f] = 0.6 * ps2[f] + 0.4 * pe[f]; py2[f] = max(py[f], 0.75 * py2[f]) // a sala segura o som um pouco
            let g = max(Self.fundo, 1 - Self.rigor * vaza * py2[f] / max(ps2[f], 1e-12)); s.r[f] *= g; s.i[f] *= g
        }
        fft(&s, kFFTDirection_Inverse); let esc = 1 / Float(n); var o = [Float](repeating: 0, count: b)
        for j in 0..<b { o[j] = cauda[j] + s.r[j] * hann[j] * esc; cauda[j] = s.r[b + j] * hann[b + j] * esc }
        return o
    }
}
