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
    public var confianca: Int, acao: String, alvo: String, texto: String, simples: Bool?
    public init(confianca: Int, acao: String, alvo: String = "", texto: String = "", simples: Bool? = nil) {
        self.simples = simples; self.confianca = confianca; self.acao = acao; self.alvo = alvo; self.texto = texto
    }
    /// Lê o primeiro objeto JSON da resposta; qualquer outra coisa é erro, nunca uma ação.
    public static func ler(_ s: String) -> Decisao? {
        guard let a = s.firstIndex(of: "{"), let b = s.lastIndex(of: "}"), a < b else { return nil }
        return try? JSONDecoder().decode(Decisao.self, from: Data(s[a...b].utf8))
    }
}

public enum Veredito: Equatable, Sendable { case agir, sugerir, ignorar }

public enum Politica {
    public static let limiarAgir = 70, limiarSugerir = 50
    static let perigosas = ["envi", "manda", "apag", "exclu", "delet", "remov", "public", "posta", "compra", "pagar", "pague", "pagamento", "assinar", "confirm", "transfer",
                            "send", "remove", "publish", "buy", "pay", "submit", "purchase", "finaliz", "lixeira", "trash", "erase", "limpar", "sair", "encerrar"]
    /// Teclas que não enviam, não apagam e não fecham nada sem volta. O resto pede clique do dono.
    static let teclasLivres: Set<String> = ["cmd+t", "cmd+l", "cmd+n", "cmd+f", "cmd+c", "cmd+z", "cmd+r", "cmd+a", "cmd+s", "cmd+plus", "cmd+minus", "cmd+0", "cmd+1", "cmd+2", "cmd+3", "cmd+4", "cmd+5",
        "cmd+6", "cmd+7", "cmd+8", "cmd+9", "esc", "tab", "shift+tab", "up", "down", "left", "right", "pageup", "pagedown", "home", "end", "ctrl+tab", "ctrl+shift+tab", "cmd+shift+t"]
    public static func textoPerigoso(_ s: String) -> Bool { normal(s).split(separator: " ").contains { p in perigosas.contains { p.hasPrefix($0) } } }
    public static func teclaLivre(_ t: String) -> Bool { teclasLivres.contains(t.lowercased().replacingOccurrences(of: " ", with: "")) }
    public static func perigosa(_ d: Decisao) -> Bool {
        if d.acao == "fechar_app" { return normal(d.alvo).split(separator: " ").contains { ["todos", "tudo", "todas"].contains($0) } }
        if d.acao == "tecla" { return !teclaLivre(d.alvo) }
        return d.acao == "clicar" && textoPerigoso(d.alvo + " " + d.texto)
    }
    /// O caminho rápido não usa a tela nem mais uma ida ao Claude.
    public static func rapida(_ d: Decisao) -> Bool { d.simples == true && ["abrir_app", "fechar_app", "volume"].contains(d.acao) }
    /// Só estas frases inteiras confirmam por voz, e só envio. "Pode enviar o relatório amanhã" não confirma nada.
    public static func confirmaEnvio(_ s: String) -> Bool { ["pode enviar", "sim pode enviar", "pode enviar sim"].contains(normal(s)) }
    public static func recusa(_ s: String) -> Bool { ordemDeParar(s) || ["nao", "nao envia", "nao enviar", "nao pode", "nao pode enviar"].contains(normal(s)) }
    static let deEnvio = ["envi", "send", "manda"], dePagamento = ["pagar", "pague", "pagamento", "compra", "finaliz", "pay", "buy", "purchase", "checkout", "transfer", "pix"]
    /// Envio puro: tem palavra de envio e nenhuma outra palavra perigosa.
    public static func soEnvio(_ s: String) -> Bool {
        let ps = normal(s).split(separator: " ").filter { p in perigosas.contains { p.hasPrefix($0) } }
        return !ps.isEmpty && ps.allSatisfy { p in deEnvio.contains { p.hasPrefix($0) } }
    }
    /// Verbo do pedido e palavras de tela que ele já autoriza. Pagamento fica fora: o valor só aparece na tela.
    static let autoriza: [(pedido: [String], tela: [String])] = [
        (["envi", "mand", "send"], ["envi", "manda", "send", "submit"]),
        (["apag", "exclu", "delet", "remov", "limp", "lixeira"], ["apag", "exclu", "delet", "remov", "limpar", "lixeira", "trash", "erase"]),
        (["public", "posta", "poste"], ["public", "posta", "publish"]),
        (["sair", "saia", "sai", "encerr"], ["sair", "encerrar"]), (["confirm"], ["confirm"]), (["assin"], ["assinar"]),
    ]
    /// O dono disse isto com as próprias palavras? O texto ditado não conta ("escreve me envia o relatório") nem o negado ("sem enviar").
    public static func disse(_ pedido: String, _ verbos: [String], ditado: [String] = []) -> Bool {
        func tem(_ w: Substring) -> Bool { verbos.contains { w.hasPrefix($0) } }
        var s = " " + normal(pedido) + " "
        for d in ditado.map(normal) where !d.isEmpty {
            if s.contains(" \(d) ") { s = s.replacingOccurrences(of: " \(d) ", with: " | ") }
            else if d.split(separator: " ").contains(where: tem) { return false }
        }
        let ps = s.split(separator: " "), onde = ps.indices.filter { tem(ps[$0]) }
        return !onde.isEmpty && onde.allSatisfy { i in !ps[max(0, i - 3)..<i].contains { ["nao", "sem", "nem", "nunca"].contains($0) } }
    }
    /// Todas as palavras perigosas do botão já estavam no pedido.
    public static func jaPediu(_ pedido: String, botao: String, ditado: [String] = []) -> Bool {
        if falaDePagamento(botao) { return false }
        let ps = normal(botao).split(separator: " ").filter { p in perigosas.contains { p.hasPrefix($0) } }
        return ps.allSatisfy { p in autoriza.contains { a in a.tela.contains { p.hasPrefix($0) } && disse(pedido, a.pedido, ditado: ditado) } }
    }
    static let teclaPedida: [String: [String]] = ["cmd+w": ["fech"], "cmd+q": ["fech", "sair", "saia", "encerr"], "delete": ["apag", "delet", "remov", "limp"], "cmd+delete": ["apag", "exclu", "delet", "remov", "lixeira"],
        "space": ["paus", "toca", "toque", "play", "continu", "espaco"], "cmd+v": ["cola", "cole"], "cmd+x": ["recort"]]
    public static func jaPediu(_ pedido: String, tecla: String, ditado: [String] = []) -> Bool { teclaPedida[tecla].map { disse(pedido, $0, ditado: ditado) } ?? false }
    public static func arriscada(_ fala: String) -> Bool { textoPerigoso(fala) }
    public static func falaDePagamento(_ s: String) -> Bool { normal(s).split(separator: " ").contains { p in dePagamento.contains { p.hasPrefix($0) } } }
    public static func ordemDeParar(_ s: String) -> Bool { ["para", "pare", "para tudo", "cancela", "cancelar", "para ai", "pode parar", "stop"].contains(normal(s)) }
    public static func julgar(_ d: Decisao) -> Veredito {
        if d.acao == "nenhuma" || d.confianca < limiarSugerir { return .ignorar }
        if d.confianca < limiarAgir { return .sugerir }
        return .agir
    }
}

public func normal(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ")
}
