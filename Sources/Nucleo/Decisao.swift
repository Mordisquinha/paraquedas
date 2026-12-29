import Foundation

public struct Fala: Codable, Sendable {
    public var quem: String, texto: String, ha_s: Int
    public init(quem: String, texto: String, ha_s: Int) { self.quem = quem; self.texto = texto; self.ha_s = ha_s }
}

public struct Contexto: Encodable, Sendable {
    public var reuniao: Bool, app: String, historico: [Fala], fala: String, desde_acao_s: Int?
    public init(reuniao: Bool, app: String, historico: [Fala], fala: String, desde_acao_s: Int?) {
        self.reuniao = reuniao; self.app = app; self.historico = historico; self.fala = fala; self.desde_acao_s = desde_acao_s
    }
}

public struct Decisao: Codable, Sendable, Equatable {
    public var confianca: Int, acao: String, alvo: String, texto: String
    public init(confianca: Int, acao: String, alvo: String = "", texto: String = "") {
        self.confianca = confianca; self.acao = acao; self.alvo = alvo; self.texto = texto
    }
    /// Lê o primeiro objeto JSON da resposta; qualquer outra coisa é erro, nunca uma ação.
    public static func ler(_ s: String) -> Decisao? {
        guard let a = s.firstIndex(of: "{"), let b = s.lastIndex(of: "}"), a < b else { return nil }
        return try? JSONDecoder().decode(Decisao.self, from: Data(s[a...b].utf8))
    }
}

public enum Veredito: Equatable, Sendable { case agir, confirmar(String), sugerir, ignorar }

public enum Politica {
    public static let limiarAgir = 70, limiarSugerir = 50
    static let perigosas = ["envi", "mand", "apag", "exclu", "delet", "remov", "public", "post", "compr", "pag", "assin", "confirm", "transfer",
                            "send", "delete", "remove", "publish", "buy", "pay", "submit", "finaliz", "lixeira", "trash", "todos", "tudo"]
    public static func perigosa(_ d: Decisao) -> Bool {
        let t = normal(d.alvo + " " + (d.acao == "digitar" ? "" : d.texto))
        return t.split(separator: " ").contains { p in perigosas.contains { p.hasPrefix($0) } }
    }
    public static func julgar(_ d: Decisao) -> Veredito {
        if d.acao == "nenhuma" || d.confianca < limiarSugerir { return .ignorar }
        if d.confianca < limiarAgir { return .sugerir }
        if perigosa(d) { return .confirmar("Ação difícil de desfazer") }
        return .agir
    }
}

public func normal(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ")
}
