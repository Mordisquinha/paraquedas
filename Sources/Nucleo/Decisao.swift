import Foundation

public struct Fala: Codable, Sendable {
    public var quem: String, texto: String, ha_s: Int
    public init(quem: String, texto: String, ha_s: Int) { self.quem = quem; self.texto = texto; self.ha_s = ha_s }
}

public struct Contexto: Encodable, Sendable {
    public var reuniao: Bool, app: String, historico: [Fala], fala: String, desde_acao_s: Int?, ultimas_acoes: [Troca]?, em_andamento: String?
    /// O Mac tocava algo e não deu para saber se a frase saiu dele.
    public var som_do_mac: Bool?
    /// Como ele se chama, e se o dono o chamou pelo nome nesta fala.
    public var nome: String?, chamado: Bool?
    /// O dono está ditando para outro app agora (Claude, Wispr Flow).
    public var ditando: Bool?
    /// Serviços do dono que respondem sem mexer na tela.
    public var conectores: [String]?
    /// "conectada" ou "não conectada": a televisão que ele controla pela rede.
    public var tv: String?
    /// O agente pessoal do dono, fora deste Mac, se a ponte estiver ligada.
    public var agente_pessoal: String?
    /// O que ele já sabe do dono e combina com esta fala.
    public var sei: [String]?
    public init(reuniao: Bool, app: String, historico: [Fala], fala: String, desde_acao_s: Int?, ultimas_acoes: [Troca]? = nil, em_andamento: String? = nil) {
        self.reuniao = reuniao; self.app = app; self.historico = historico; self.fala = fala; self.desde_acao_s = desde_acao_s; self.ultimas_acoes = ultimas_acoes; self.em_andamento = em_andamento
    }
}

public struct Decisao: Codable, Sendable, Equatable {
    public var confianca: Int, acao: String, alvo: String, texto: String, simples: Bool?
    /// Quantas falas anteriores do dono são começo deste mesmo pedido, partido por pausas.
    public var junta: Int?
    /// `completa` = false: a fala anuncia algo que ainda vem ("envie pro Bruno o seguinte texto"). `dificil`: pede o Opus desde o começo.
    public var completa: Bool?, dificil: Bool?
    /// O serviço que resolve o pedido sem a tela: "Asana".
    public var conector: String?
    /// O pedido é para o agente pessoal; `texto` já vem inteiro, e a tela nem é lida.
    public var muse: Bool?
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
    /// "Crie uma página moderna e…": a frase ficou pendurada, então vale esperar o resto.
    public static func pendurada(_ s: String) -> Bool {
        guard !s.hasSuffix("."), !s.hasSuffix("?"), !s.hasSuffix("!") else { return false }
        return ["e", "ou", "com", "de", "do", "da", "que", "para", "pra", "no", "na", "em", "um", "uma", "o", "a", "por", "mas", "depois", "entao", "tipo", "sobre"].contains(normal(s).split(separator: " ").last.map(String.init) ?? "")
    }
    /// Pergunta direta: a resposta também é falada.
    public static func pergunta(_ s: String) -> Bool {
        if s.trimmingCharacters(in: .whitespaces).hasSuffix("?") { return true }
        let p = normal(s).split(separator: " ").map(String.init); guard let a = p.first else { return false }
        return ["qual", "quais", "quem", "quando", "quanto", "quanta", "quantos", "quantas", "onde", "como", "cade", "sera"].contains(a) || a == "por" && p.dropFirst().first == "que" || ["o", "que"].contains(a) && p.prefix(3).contains("que") || ["me", "voce"].contains(a) && ["diz", "fala", "explica", "conta", "sabe", "acha"].contains(p.dropFirst().first ?? "")
    }
    public static let limiarAgir = 70, limiarSugerir = 50
    static let perigosas = ["envi", "manda", "apag", "exclu", "delet", "remov", "public", "posta", "compra", "pagar", "pague", "pagamento", "assinar", "confirm", "transfer",
                            "send", "remove", "publish", "buy", "pay", "submit", "purchase", "finaliz", "lixeira", "trash", "erase", "limpar", "sair", "encerrar", "esvazi", "reinici", "deslig", "restart", "redefin"]
    /// Só estas podem enviar, apagar, fechar ou encerrar a sessão. O resto é navegação ou edição que se desfaz.
    static let teclasDeRisco: Set<String> = ["return", "enter", "delete", "backspace", "forwarddelete", "cmd+q", "cmd+w", "cmd+shift+w", "cmd+shift+q", "cmd+alt+esc", "cmd+option+esc", "cmd+alt+w", "cmd+option+w"]
    public static func textoPerigoso(_ s: String) -> Bool { normal(s).split(separator: " ").contains { p in perigosas.contains { p.hasPrefix($0) } } }
    public static func teclaLivre(_ t: String) -> Bool {
        let k = t.lowercased().replacingOccurrences(of: " ", with: "")
        return !teclasDeRisco.contains(k) && !["return", "enter", "delete", "backspace"].contains(k.split(separator: "+").last.map(String.init) ?? k)
    }
    public static func perigosa(_ d: Decisao) -> Bool {
        if d.acao == "fechar_app" { return normal(d.alvo).split(separator: " ").contains { ["todos", "tudo", "todas"].contains($0) } }
        if d.acao == "tecla" { return !teclaLivre(d.alvo) }
        return d.acao == "clicar" && textoPerigoso(d.alvo + " " + d.texto)
    }
    /// O caminho rápido não usa a tela nem mais uma ida ao Claude.
    public static func rapida(_ d: Decisao) -> Bool { d.simples == true && ["abrir_app", "fechar_app", "volume"].contains(d.acao) }
    /// O dono vê o resultado acontecer (abrir, fechar, voltar, rolar): contar o que foi feito só atrapalha. Vale para a fala inteira, sem nada além disso.
    public static func navegacao(_ s: String) -> Bool {
        let p = normal(s).split(separator: " ").map(String.init).drop { ["ta", "ai", "agora", "entao", "ok", "paraquedas", normal(Nome.atual), "por", "favor", "pode", "me"].contains($0) }
        guard let v = p.first, p.count <= 14, !pergunta(s), !disse(s, ["envi", "mand", "escrev", "cri", "apag", "exclu", "remov", "delet", "salv", "respond", "digit", "compr", "pag"]) else { return false }
        return ["abr", "fech", "volt", "avanc", "sob", "desc", "rol", "maximiz", "minimiz", "paus", "despaus", "play", "toc", "aument", "diminu", "abaix", "mut", "silenci", "vai", "va", "ir", "pul", "recarreg", "proxim", "troc", "mostr"].contains { v.hasPrefix($0) } || p.starts(with: ["da", "play"]) || p.starts(with: ["de", "play"]) || p.starts(with: ["em", "uma", "nova", "aba"])
    }
    public static func pedePrint(_ s: String) -> Bool { let p = normal(s).split(separator: " "); return p.count <= 20 && disse(s, ["tir", "faz", "faca", "da", "de", "quer", "captur"]) && p.contains { ["print", "prints", "printscreen", "screenshot", "captura", "capture"].contains($0) } && !disse(s, ["envi", "mand"]) }
    static let afirma: Set<String> = ["fazer", "faca", "sim", "pode", "faz", "faca", "ok", "okay", "beleza", "claro", "confirmo", "confirma", "confirmado", "aham", "uhum", "isso", "certo", "perfeito", "positivo", "manda", "envia", "vai", "bora"]
    static let acompanha: Set<String> = ["fazer", "enviar", "mandar", "apagar", "excluir", "fechar", "publicar", "clicar", "abrir", "escolher", "apertar", "digitar", "continuar", "seguir", "ir", "mesmo", "ver", "com", "certeza", "por", "favor", "tudo", "bem", "ta", "bom", "e", "ai", "la", "paraquedas"]
    /// A resposta inteira tem de ser um "sim". "Pode enviar o relatório amanhã" fala de outra coisa e não confirma nada.
    /// Pagamento pede a frase completa ("pode fazer", "pode pagar"): um "sim" solto pode ser para outra pessoa.
    public static func confirma(_ s: String, pagamento: Bool = false) -> Bool {
        var p = normal(s).split(separator: " ").map(String.init); if p.count > 1, p.last == "paraquedas" { p.removeLast() }
        if pagamento { return ["pode fazer", "sim pode fazer", "pode pagar", "sim pode pagar", "pode comprar", "sim pode comprar", "confirmo o pagamento"].contains(p.joined(separator: " ")) }
        return (1...6).contains(p.count) && p.contains(where: afirma.contains) && p.allSatisfy { afirma.contains($0) || acompanha.contains($0) }
    }
    public static func recusa(_ s: String) -> Bool {
        ordemDeParar(s) || ["nao", "nao nao", "nao envia", "nao enviar", "nao manda", "nao pode", "nao pode enviar", "nao pode fazer", "nao faz", "nao faca", "nao precisa", "nao quero", "nao obrigado", "melhor nao", "agora nao", "deixa", "nao deixa", "deixa pra la", "nao deixa pra la", "esquece"].contains(normal(s))
    }
    /// O que foi dito depois da pergunta. A transcrição pode ainda trazer, colada, a fala que veio antes dela.
    public static func soResposta(_ s: String, antes: String) -> String {
        let a = normal(antes), t = normal(s); return a.isEmpty || !t.hasPrefix(a) ? t : String(t.dropFirst(a.count)).trimmingCharacters(in: .whitespaces)
    }
    static let deEnvio = ["envi", "send", "manda"], dePagamento = ["pagar", "pague", "pagamento", "compra", "finaliz", "pay", "buy", "purchase", "checkout", "transfer", "pix"]
    /// Envio puro: tem palavra de envio e nenhuma outra palavra perigosa.
    public static func soEnvio(_ s: String) -> Bool {
        let ps = normal(s).split(separator: " ").filter { p in perigosas.contains { p.hasPrefix($0) } }
        return !ps.isEmpty && ps.allSatisfy { p in deEnvio.contains { p.hasPrefix($0) } }
    }
    /// Verbo do pedido e palavras de tela que ele já autoriza. Pagamento fica fora: o valor só aparece na tela.
    static let autoriza: [(pedido: [String], tela: [String])] = [
        (["envi", "mand", "send"], ["envi", "manda", "send", "submit"]),
        (["apag", "exclu", "delet", "remov", "limp", "lixeira", "tira", "tire"], ["apag", "exclu", "delet", "remov", "limpar", "lixeira", "trash", "erase"]),
        (["public", "posta", "poste"], ["public", "posta", "publish"]),
        (["sair", "saia", "sai", "encerr"], ["sair", "encerrar"]), (["confirm"], ["confirm"]), (["assin"], ["assinar"]), (["fech"], ["encerrar"]),
        (["esvazi", "limp"], ["esvazi", "lixeira"]), (["reinici"], ["reinici", "restart"]), (["deslig", "desativ"], ["deslig"]), (["redefin"], ["redefin"]),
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
    /// "sem enviar", "não envia", "só escreve", "deixa em rascunho".
    public static func negouEnvio(_ pedido: String, ditado: [String] = []) -> Bool {
        var s = " " + normal(pedido) + " "
        for d in ditado.map(normal) where !d.isEmpty { s = s.replacingOccurrences(of: " \(d) ", with: " | ") }
        let ps = s.split(separator: " ").map(String.init)
        return ps.indices.contains { i in
            let antes = ps[max(0, i - 3)..<i]
            return ps[i].hasPrefix("rascunh") || (["envi", "mand"].contains { ps[i].hasPrefix($0) } && antes.contains { ["nao", "sem", "nem", "nunca"].contains($0) })
                || (["escrev", "digit"].contains { ps[i].hasPrefix($0) } && antes.suffix(1).contains { ["so", "apenas", "somente"].contains($0) })
        }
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
    static let ordens = ["abr", "fech", "clic", "clique", "escrev", "digit", "mostr", "vai", "va", "volt", "rol", "sob", "desc", "busc", "procur", "pesquis", "toc", "paus", "mand", "envi", "respond", "apag", "exclu", "remov", "tir", "coloc", "bot", "pon", "cri", "mud", "troc", "lig", "deslig", "esquec", "deix"]
    /// Ele perguntou algo ("Ana ou Bruno?") e o dono respondeu: a resposta completa o pedido. Uma ordem nova vale sozinha e não herda autorização.
    public static func completa(_ resposta: String) -> Bool {
        let ps = normal(resposta).split(separator: " "); guard let p = ps.first, ps.count <= 8, !recusa(resposta), p != "nao" else { return false }
        return !ordens.contains { p.hasPrefix($0) }
    }
    /// "Não, a da Carla": corrige o pedido em curso, então ele continua valendo.
    public static func corrige(_ s: String) -> Bool {
        let ps = normal(s).split(separator: " ").map(String.init); guard ps.count > 1, ps.count <= 8, !recusa(s) else { return false }
        let r = ps[0] == "nao" ? Array(ps.dropFirst()) : ps.starts(with: ["na", "verdade"]) || ps.starts(with: ["quer", "dizer"]) ? Array(ps.dropFirst(2)) : []
        guard let p = r.first, ["a", "o", "as", "os", "na", "no", "pra", "para", "era", "e", "esse", "essa"].contains(p) else { return false }
        return r.count > 1 && !r.contains { ["precisa", "deixa", "esquece", "cancela", "nada"].contains($0) }
    }
    static let verbos = ["abr", "fech", "clic", "cliqu", "escrev", "digit", "mostr", "volt", "rol", "suba", "sobe", "desc", "busc", "busq", "procur", "pesquis", "toc", "toqu", "paus", "mand", "envi", "respond", "apag", "remov", "tir", "coloc", "coloq", "bota", "crie", "cria", "mude", "muda", "troc", "troq", "lig", "deslig", "maximi", "minimi", "aument", "diminu", "abaix", "copi", "cola", "cole", "colh", "salv", "desenvolv", "faca", "faz", "agend", "marqu", "anot", "arrast", "traduz", "resum", "atualiz", "baix", "instal", "corrig", "arrum", "ajust", "particip", "confir", "calcul", "compar", "organiz", "lembr", "avis", "cancel", "leia", "veja", "olhe", "olha", "reproduz", "repit", "test", "verific", "public", "mov"]
    static func verbo(_ p: String) -> Bool { p == "de" ? false : verbos.contains { p.hasPrefix($0) } }
    /// Tem forma de ordem: o verbo vem logo no começo, sem contar "tá", "agora", "alô".
    public static func pareceOrdem(_ s: String) -> Bool {
        let p = normal(s).split(separator: " ").map(String.init).drop { ["ta", "ai", "agora", "alo", "pera", "perai", "entao", "e", "ok", "paraquedas", "por", "favor", "pode", "voce", "me", "nao", "de"].contains($0) && $0 != "nao" }
        guard let v = p.first, p.count <= 40 else { return false }; return verbo(v) || v == "play" || v == "quero" || p.starts(with: ["eu", "quero"])
    }
    /// Filtro barato, no próprio Mac, para ligações: sem nenhum sinal de pedido, a fala nem vai ao Claude.
    public static func podeSerComigo(_ s: String) -> Bool {
        let p = normal(s).split(separator: " ").map(String.init), t = p.joined(separator: " ")
        return p.contains { verbo($0) || ["play", "quero", "paraquedas", "preciso"].contains($0) } || ["qual", "quais", "quanto", "quantos", "quantas", "quem", "onde", "quando", "que", "como"].contains(p.first ?? "") || t.hasPrefix("de que") || t.hasPrefix("de qual") || t.hasPrefix("o que") || mostrando(s)
    }
    /// Está mostrando algo para a câmera. Vale já no meio da frase, para a câmera abrir enquanto a pessoa fala. Em ligação, só frases que não servem para um colega.
    public static func mostrando(_ s: String, reuniao: Bool = false) -> Bool {
        let t = " " + normal(s) + " "; if ["na tela", "nessa tela", "nessa aba", "nesse site", "nessa pagina", "nesse arquivo", "nessa janela", "desse video", "esse email", "esse e mail", "mostrei", "ontem", "anteontem", "voce viu"].contains(where: { t.contains(" \($0) ") }) { return false }
        let certas = ["que eu to te mostrando", "que eu estou te mostrando", "que estou te mostrando", "que to te mostrando", "que eu to mostrando", "que eu estou mostrando", "que eu tenho na mao", "aqui na minha mao", "na minha mao", "pela camera", "na camera", "abre a camera e"]
        if certas.contains(where: { t.contains(" \($0) ") }) { return true }; if reuniao { return false }
        return ["olha isso", "olhe isso", "olha esse", "olha essa", "ve isso", "veja isso", "o que e isso", "o que que e isso", "que que e isso", "o que esta na sua frente", "o que ta na sua frente", "o que voce esta vendo", "o que voce ta vendo", "le esse papel", "leia esse papel", "como eu estou", "como eu to"].contains { t.contains(" \($0) ") }
    }
    /// Uma palavra só quase nunca é pedido. Estas são: ordem de vídeo ou janela, ou a continuação do que ele acabou de fazer ("leia", "mande").
    public static func umaPalavra(_ s: String, logoDepois: Bool) -> Bool {
        let p = normal(s); guard !p.isEmpty, !p.contains(" "), !ordemDeParar(s), !recusa(s) else { return false }
        return ["maximize", "maximiza", "minimize", "minimiza", "pause", "pausa", "pausar", "silencia", "silencie", "play"].contains(p) || logoDepois && p.count > 3 && (verbo(p) || ["continua", "continue", "envie", "leia"].contains(p))
    }
    /// Só há ruído ou pontuação na transcrição.
    public static func vazia(_ s: String) -> Bool { normal(s).isEmpty }
    /// O dono está insistindo ou reclamando do resultado anterior.
    public static func reclamou(_ s: String) -> Bool {
        let t = " " + normal(s) + " "; return ["nao funcionou", "nao deu certo", "nao funciona", "ainda esta", "ainda ta", "continua errado", "continua dando", "ta errado", "esta errado", "de novo o erro", "nao era isso", "nao ficou bom", "ficou ruim", "ficou errado", "deu erro", "dando erro", "ta bugado", "esta bugado", "nao resolveu"].contains { t.contains(" \($0) ") }
    }
    /// Pedido de projeto que é só um retoque. Todo o resto vai ao Opus.
    public static func retoque(_ s: String) -> Bool {
        let p = normal(s).split(separator: " ").map(String.init); guard p.count <= 22, !reclamou(s) else { return false }
        return !p.contains { x in ["fisic", "banco", "login", "integr", "api", "refator", "arquitet", "erro", "bug", "jogo", "animac", "analis", "autentic", "pagamento", "test", "desempenho", "perform", "refaz", "refac", "relatorio", "sistema"].contains { x.hasPrefix($0) } }
    }
    public static func arriscada(_ fala: String) -> Bool { textoPerigoso(fala) }
    public static func falaDePagamento(_ s: String) -> Bool { normal(s).split(separator: " ").contains { p in dePagamento.contains { p.hasPrefix($0) } } }
    public static func ordemDeParar(_ s: String) -> Bool { ["para", "pare", "para tudo", "cancela", "cancelar", "para ai", "pode parar", "stop", "parar", "pare de falar", "para de falar", "pode parar de falar", "chega", "silencio", "quieto", "cala a boca"].contains(normal(s)) }
    /// "Fecha o pop-up": tira a resposta da tela. Só vale citando o pop-up; "fecha a janela" é do app que está na frente.
    public static func fecharAviso(_ s: String) -> Bool {
        (" " + normal(s) + " ").wholeMatch(of: #/ (?:por favor |agora |ja |ta bom |ok |pode |entao )*(?:fech\w+|tir\w+|escond\w+|remov\w+|some|sumir|sai|dispens\w+)(?: com)?(?: o| a| os| as| esse| essa| este| esta| isso| do| da)* (?:pop ?ups?|pop ?ap|popape|aviso|balao|baloes|caixinha|capsula|notificacao)(?: ai| dai| agora| por favor| da tela| pra mim| ja)* /#) != nil
    }
    /// Com a resposta na tela e ele calado, estas também fecham.
    public static func dispensar(_ s: String) -> Bool { ordemDeParar(s) || fecharAviso(s) || ["pode fechar", "fecha", "feche", "fechar", "pode tirar", "some", "ta bom pode fechar", "ok pode fechar", "ja li", "ja li pode fechar"].contains(normal(s)) }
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
