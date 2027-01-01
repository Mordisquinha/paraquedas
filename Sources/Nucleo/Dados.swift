import Foundation

/// Uma mão de dados: "3D6 + D20 + 5". O número sorteado vem da página; aqui só se entende o pedido e se faz a conta.
public struct Mao: Equatable, Sendable {
    public enum Modo: String, Sendable { case normal = "", maior, menor }
    public enum Pedido: Equatable, Sendable { case rolar(Mao), deNovo, recusa(String) }
    public static let lados = [4, 6, 8, 10, 12, 20], limite = 12
    public var qtd: [Int: Int], soma = 0, modo = Modo.normal
    public init(_ qtd: [Int: Int], soma: Int = 0, modo: Modo = .normal) { self.qtd = qtd; self.soma = soma; self.modo = modo }
    public var total: Int { qtd.values.reduce(0, +) }

    private var extra: String { soma == 0 ? "" : soma > 0 ? " + \(soma)" : " - \(-soma)" }
    /// "2D6 + D20 + 5". Também serve de ordem: `ler(nome)` devolve a mesma mão.
    public var nome: String {
        if modo != .normal, let l = qtd.keys.first { return "D\(l)\(extra) com \(modo == .maior ? "vantagem" : "desvantagem")" }
        return Self.lados.compactMap { l in qtd[l].map { ($0 > 1 ? "\($0)" : "") + "D\(l)" } }.joined(separator: " + ") + extra
    }
    /// O que saiu, na ordem dos dados: "D6: 3 + 4 · D20: 11 · + 5".
    public func conta(_ dados: [(lados: Int, n: Int)]) -> String {
        let g = Self.lados.compactMap { l -> String? in let v = dados.filter { $0.lados == l }.map { "\($0.n)" }; return v.isEmpty ? nil : "D\(l): " + v.joined(separator: modo == .normal ? " + " : " e ") }
        return (g + (modo == .normal ? [] : [modo == .maior ? "vale o maior" : "vale o menor"]) + (soma == 0 ? [] : [soma > 0 ? "+ \(soma)" : "- \(-soma)"])).joined(separator: " · ")
    }

    // MARK: entender
    private static let numeros = ["um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "onze": 11, "doze": 12, "quinze": 15, "vinte": 20, "trinta": 30, "cem": 100]
    private static func limpa(_ s: String) -> String {
        let t = normal(s.replacingOccurrences(of: "+", with: " mais ").replacing(#/[-−–] ?(\d+)(?!\d* ?lados)/#) { m in " menos \(m.1)" }.replacing(#/(?i)\b(d[eê]?) menos (\d+)/#) { m in "\(m.1) \(m.2)" })
        return t.split(separator: " ").map { numeros[String($0)].map(String.init) ?? String($0) }.joined(separator: " ")
    }
    /// A fala inteira é um pedido de dados: "rola dois D6", "joga um D20 mais 5", "lança os dados". Sobrou uma palavra, não é.
    /// `recente`: ele acabou de rolar, então "de novo" e "rola de novo" são com os dados, e não com a página.
    public static func ouvir(_ fala: String, recente: Bool = false) -> Pedido? {
        guard fala.count < 120, !fala.contains("?") || fala.count < 60 else { return nil }
        var t = " " + limpa(fala) + " "
        for x in [normal(Nome.atual), "paraquedas"] where !x.isEmpty && t.hasPrefix(" \(x) ") { t = String(t.dropFirst(x.count + 1)) }
        for _ in 0..<3 { if let m = t.prefixMatch(of: #/ (?:por favor|agora|entao|ok|ta|ai|pode|me|vai|beleza) /#) { t = " " + t[m.range.upperBound...] } }
        for _ in 0..<3 { if let m = t.firstMatch(of: #/ (?:por favor|pra mim|para mim|pra gente|ai|agora|entao) $/#) { t = String(t[..<m.range.lowerBound]) + " " } }
        if let m = t.firstMatch(of: #/ (?:soltos? )?(?:aqui )?(?:n[ao]|(?:em|por) cima d[ao]) (?:minha |meu )?(?:tela|mesa|mac|computador)(?: tod[ao]| inteir[ao])? $/#) { t = String(t[..<m.range.lowerBound]) + " " } // "na tela" é onde eles já caem
        t = t.trimmingCharacters(in: .whitespaces)
        if recente, t.wholeMatch(of: #/(?:(?:rol|jog|lanc)\w+ )?(?:de novo|outra vez|novamente|mais 1 vez)/#) != nil { return .deNovo }
        guard let m = t.prefixMatch(of: #/(?:rol(?:a|e|ar)|jog(?:a|ue|ar)|lan(?:ca|ce|car)|arremess(?:a|e|ar)|sortei(?:a|e)) /#) else { return nil }
        let r = String(t[m.range.upperBound...])
        if r.wholeMatch(of: #/(?:o|os|meu|meus|esse|esses) dados?(?: de novo| outra vez)?/#) != nil { return .deNovo }
        return montar(r)
    }
    /// A ordem que o Claude escreve no alvo: "2d6+d20+3", "d20 com vantagem", "de novo" ou vazio.
    public static func ler(_ s: String) -> Pedido? {
        let t = limpa(s); if t.isEmpty || t == "de novo" { return .deNovo }
        return montar(t)
    }
    private static func montar(_ s: String) -> Pedido? {
        var r = s, q = [Int: Int](), soma = 0, modo = Modo.normal, estranho = false, achou = false
        if let m = r.firstMatch(of: #/ ?(?:com|na|em)? ?(des)?vantagem/#) { modo = m.1 == nil ? .maior : .menor; r.replaceSubrange(m.range, with: "") }
        r = r.trimmingCharacters(in: .whitespaces); var primeiro = true
        while !r.isEmpty {
            var menos = false
            if !primeiro { if let m = r.prefixMatch(of: #/(e mais|e|mais|menos|com) /#) { menos = m.1 == "menos"; r = String(r[m.range.upperBound...]) } }
            if let m = r.prefixMatch(of: #/(?:(\d+) ?)?(?:dados? )?d[ea]? ?(\d+)(?: lados| faces)?(?: |$)/#) {
                let n = m.1.map { Int($0) ?? 0 } ?? 1; guard !menos, let l = Int(m.2), n > 0 else { return nil }
                if lados.contains(l) { q[l, default: 0] += n } else { estranho = true }
                achou = true; r = String(r[m.range.upperBound...])
            } else if let m = r.prefixMatch(of: #/(\d+) dados?(?: |$)/#) { // "um dado", sem dizer qual, é o de seis
                guard !menos, let n = Int(m.1), n > 0 else { return nil }; q[6, default: 0] += n; achou = true; r = String(r[m.range.upperBound...])
            } else if achou, let m = r.prefixMatch(of: #/(\d+)(?: |$)/#), let n = Int(m.1), n <= 999 { soma += menos ? -n : n; r = String(r[m.range.upperBound...]) } else { return nil }
            primeiro = false
        }
        guard achou else { return nil }
        if estranho { return .recusa("Tenho D4, D6, D8, D10, D12 e D20") }
        if modo != .normal { guard q.count == 1, let (l, n) = q.first, n <= 2 else { return .recusa("Vantagem e desvantagem valem para um dado só") }; q = [l: 2] }
        if q.values.reduce(0, +) > limite { return .recusa("Rolo até \(limite) dados por vez") }
        return .rolar(Mao(q, soma: soma, modo: modo))
    }
}
