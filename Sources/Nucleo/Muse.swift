import Foundation

/// O que é texto na conversa com o Muse: reconhecer que é com ele e montar o histórico do dia. Quem escreve na página é `MuseAqui`.
public enum Muse {
    public static func citado(_ fala: String, _ nome: String) -> Bool {
        let t = " " + normal(fala) + " "
        return Set([normal(nome), "muse"]).filter { !$0.isEmpty }.contains { n in
            let q = NSRegularExpression.escapedPattern(for: n)
            return t.range(of: " (ped\\w+|pec\\w+|fal\\w+|diz|diga|dizer|mand\\w+|pergunt\\w+|avis\\w+|repass\\w+|encaminh\\w+|deleg\\w+|deix\\w+|pass\\w+|envi\\w+) (\\w+ ){0,6}?(pra|pro|para|ao|a|com) (o |a |meu |minha )?\(q) ", options: .regularExpression) != nil
        }
    }
    /// "Manda o histórico de hoje pro Muse": hoje, ou ontem se a pessoa disser.
    public static func historicoPedido(_ fala: String, agora: Date = Date()) -> Date? {
        let t = " " + normal(fala) + " "; guard t.contains(" historico ") else { return nil }; return t.contains(" ontem ") ? Calendar.current.date(byAdding: .day, value: -1, to: agora) : agora
    }
    /// "Abre o Muse", "mostra o painel do Muse". Com o app do Muse instalado, só quem diz "painel" quer o daqui.
    public static func querPainel(_ fala: String, _ nome: String, temApp: Bool) -> Bool {
        let n = NSRegularExpression.escapedPattern(for: normal(nome)); guard let r = normal(fala).range(of: "^(por favor )?(abr\\w+|mostr\\w+|volt\\w+) (com )?(o |a )?(painel (do |da |de )?)?(o |a |meu |minha )*(\(n)|muse)( por favor)?$", options: .regularExpression) else { return false }
        return !temApp || normal(fala)[r].contains("painel")
    }
    /// Só o que é pedido de verdade. O que tem senha, documento ou cartão fica fora, e o que já foi dito ao próprio Muse não volta para ele.
    private static func serve(_ r: Registro) -> Bool { !r.pedido.isEmpty && !r.pedido.hasPrefix("(") && !r.resultado.hasPrefix("Passei para o ") && !Fatos.segredo(r.pedido) && !Fatos.segredo(r.resultado) }
    private static let pt = Locale(identifier: "pt_BR")
    private static func linha(_ x: Registro) -> String {
        func curto(_ s: String, _ n: Int) -> String { let x = s.split(whereSeparator: \.isWhitespace).joined(separator: " "); return x.count > n ? x.prefix(n) + "…" : x }
        return "- \((x.inicio ?? x.em).formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: pt))) Pedi: \(curto(x.pedido, 200)). \(x.feito ? "Resultado" : "Não deu certo"): \(curto(x.resultado, 240))"
    }
    private static func data(_ d: Date) -> String { d.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: pt)) }
    private static let guarde = "Guarde como contexto sobre mim. Não execute nada daqui; responda só “anotado”.\n\n"
    /// Os pedidos e os resultados de um dia, só em texto. Se não couber, ficam os últimos.
    public static func historico(_ r: [Registro], dia: Date = Date()) -> (texto: String, quantos: Int)? {
        let v = r.filter { Calendar.current.isDate($0.inicio ?? $0.em, inSameDayAs: dia) && serve($0) }; guard !v.isEmpty else { return nil }; var l: [String] = [], t = 0
        for x in v.reversed() { let s = linha(x); if t + s.count > 9000 { break }; t += s.count; l.insert(s, at: 0) }
        return ("Histórico do Paraquedas, o assistente do meu Mac, de \(data(dia)). " + guarde + l.joined(separator: "\n"), l.count)
    }
    public static let semTexto = "Mais do histórico do Paraquedas, o assistente do meu Mac. " + guarde.trimmingCharacters(in: .newlines)
    /// O que entrou depois de `desde`, do mais antigo ao mais novo. O que não couber (`resta`) vai na próxima vez, a partir de `ate`.
    public static func novidades(_ r: [Registro], desde: Date, limite: Int = 9000) -> (texto: String, quantos: Int, ate: Date, resta: Bool)? {
        let v = r.filter { $0.em > desde && serve($0) }.sorted { $0.em < $1.em }; guard let p = v.first else { return nil }; var l: [String] = [], t = 0, n = 0, dia = "", ate = p.em
        for x in v { let d = data(x.inicio ?? x.em), s = (d == dia ? "" : "\(d):\n") + linha(x); if n > 0, t + s.count > limite { break }; dia = d; t += s.count; n += 1; l.append(s); ate = x.em }
        return ("Histórico do Paraquedas, o assistente do meu Mac. " + guarde + l.joined(separator: "\n"), n, ate, n < v.count)
    }
}
