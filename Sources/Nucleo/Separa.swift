import Foundation

/// Enquanto ele responde em voz alta, o microfone ouve as duas vozes no mesmo texto.
/// Aqui se separa o que é a resposta dele do que o dono disse por cima ou logo depois.
public enum Separa {
    static func parecidas(_ a: String, _ b: String) -> Bool {
        if a == b { return true }; let n = min(a.count, b.count); guard n >= 4, abs(a.count - b.count) <= 2 else { return false }
        let x = Array(a), y = Array(b); var l = Array(0...y.count)
        for i in 1...x.count { var d = l[0]; l[0] = i; for j in 1...y.count { let t = l[j]; l[j] = min(t + 1, l[j - 1] + 1, d + (x[i - 1] == y[j - 1] ? 0 : 1)); d = t } }
        return l[y.count] <= max(1, n / 4)
    }
    /// Quantas palavras do começo de `ouvido` são a própria resposta. Só vale trecho com pelo menos duas palavras seguidas
    /// na ordem em que ele falou: um "de" ou um "para" soltos podem ser do dono.
    public static func daResposta(_ ouvido: [String], _ dito: [String]) -> Int {
        let h = ouvido.map(normal), n = h.count, m = dito.count; guard n > 0, m > 0 else { return 0 }
        let casa = h.map { a in dito.map { parecidas(a, $0) } }
        func vizinha(_ i: Int, _ j: Int) -> Bool {
            guard casa[i][j] else { return false }
            for (di, dj) in [(-1, -1), (1, 1), (-2, -2), (2, 2), (-2, -1), (2, 1), (-1, -2), (1, 2)] { let a = i + di, b = j + dj; if a >= 0, a < n, b >= 0, b < m, casa[a][b] { return true } }
            return false
        }
        // Melhor alinhamento em ordem; no empate, termina o mais cedo possível, para não engolir a fala do dono.
        var t = [[(pontos: Int, fim: Int)]](repeating: .init(repeating: (0, 0), count: m + 1), count: n + 1)
        func melhor(_ a: (pontos: Int, fim: Int), _ b: (pontos: Int, fim: Int)) -> (pontos: Int, fim: Int) { a.pontos != b.pontos ? (a.pontos > b.pontos ? a : b) : (a.fim <= b.fim ? a : b) }
        for i in 1...n { for j in 1...m { t[i][j] = melhor(t[i - 1][j], t[i][j - 1]); if vizinha(i - 1, j - 1) { t[i][j] = melhor(t[i][j], (t[i - 1][j - 1].pontos + 1, i)) } } }
        return t[n][m].pontos >= 2 || n == 1 && dito.suffix(8).contains { parecidas(h[0], $0) } ? max(t[n][m].fim, n == 1 ? 1 : 0) : 0
    }
    /// O dono está falando por cima? Uma ou duas palavras a mais podem ser só a transcrição errando a voz dele.
    public static func porCima(_ dono: [String], final: Bool) -> Bool { dono.count >= (final ? 2 : 3) || Politica.ordemDeParar(dono.joined(separator: " ")) }
}

/// Acompanha uma resposta falada, do começo até o fim da frase em que as duas vozes apareceram juntas.
public struct Mistura: Sendable {
    private var dito: [String] = [], corte = 0, junto = false, cortou = false
    /// Quantas palavras da resposta já saíram: o dono pode repetir uma que ele ainda não disse.
    public var faladas = 0
    public init() {}
    public init(_ resposta: String) { dito = normal(resposta).split(separator: " ").map(String.init); junto = true }
    public mutating func doDono(_ ouvido: String, final: Bool, falando: Bool, calou: Date, agora: Date = Date()) -> (texto: String, porCima: Bool) {
        let p = ouvido.split(separator: " ").map(String.init), depois = agora.timeIntervalSince(calou)
        guard junto else { return (ouvido, false) }
        if !cortou, falando || depois < 1 { corte = Separa.daResposta(p, Array(dito.prefix(faladas + 2))) }
        let r = Array(p.dropFirst(corte)), cima = falando && Separa.porCima(r, final: final)
        if cima { cortou = true }
        if final { corte = 0 }
        if !falando, final && depois > 1 || depois > 15 { junto = false }
        return (r.joined(separator: " "), cima)
    }
}
