import Foundation

/// Os efeitos visuais que se ligam e desligam no menu, ou por voz.
public enum Efeito: String, CaseIterable, Sendable {
    case corvos, lupa, dados, onda
    public var nome: String { switch self { case .corvos: "Sumir em corvos"; case .lupa: "Lupa com as mãos"; case .dados: "Dados 3D na tela"; case .onda: "Onda ao estalar os dedos" } }
    private static func chave(_ e: Efeito) -> String { "efeito.\(e.rawValue)" }
    /// Os corvos começam desligados: eles usam a câmera e precisam da extensão do navegador.
    /// A lupa usa a mesma câmera: até a pessoa escolher, acompanha os corvos.
    public func ligado(_ d: UserDefaults = .standard) -> Bool { d.object(forKey: Self.chave(self)) as? Bool ?? (self == .lupa ? Efeito.corvos.ligado(d) : self != .corvos) }
    /// Algum efeito precisa da câmera Paraquedas.
    public static func naCamera(_ d: UserDefaults = .standard) -> Bool { Efeito.corvos.ligado(d) || Efeito.lupa.ligado(d) }
    public func ligar(_ v: Bool, _ d: UserDefaults = .standard) { d.set(v, forKey: Self.chave(self)) }

    public enum Ordem: Equatable, Sendable { case sumir, voltar, lupa(Bool), ligar(Efeito, Bool), gestos(Bool), guia }
    /// A fala inteira é sobre um efeito. Sobrou uma palavra, não é.
    /// `solta`: palavras curtas como "volta" também valem. Só com a pessoa sumida, e fora de reunião ou chamando pelo nome, porque todo mundo diz "volta".
    public static func ouvir(_ fala: String, sumida: Bool = false, solta: Bool = false, noAr: Bool = false) -> Ordem? {
        guard fala.count < 70 else { return nil }; var t = " " + normal(fala).split(separator: " ").joined(separator: " ") + " "
        for x in [normal(Nome.atual), "paraquedas"] where !x.isEmpty && t.hasPrefix(" \(x) ") { t = String(t.dropFirst(x.count + 1)) }
        for _ in 0..<2 { if let m = t.prefixMatch(of: #/ (?:por favor|agora|entao|ok|ta|ai|pode|vai) /#) { t = " " + t[m.range.upperBound...] } }
        for _ in 0..<2 { if let m = t.firstMatch(of: #/ (?:por favor|ai|agora|entao) $/#) { t = String(t[..<m.range.lowerBound]) + " " } }
        t = t.trimmingCharacters(in: .whitespaces)
        // Só este pedido vale também como pergunta.
        if t.wholeMatch(of: #/(?:quero |preciso )?(?:re)?(?:calibra|calibre|calibrar|ajusta|ajuste|ajustar) (?:de novo )?(?:os |o |meus |a )?(?:controle (?:por|de) )?(?:gestos?|mao)(?: de novo)?/#) != nil || t.wholeMatch(of: #/(?:abre|abra|abrir|mostra|mostre|mostrar|me mostra|quero ver) (?:o |a )?(?:guia|manual|calibragem|calibracao) (?:dos|de|do controle por) gestos/#) != nil
            || t.wholeMatch(of: #/(?:me ensina |me explica )?(?:como (?:eu )?(?:uso|usar|usa|faco|funciona|funcionam|que usa|que eu uso) )?(?:a usar |com )?(?:os|o controle por|o controle de) gestos/#) != nil && t.contains(#/como|ensina|explica/#) { return .guia }
        guard !fala.contains("?") else { return nil }
        if t.wholeMatch(of: #/(?:me )?(?:faz|faca|fazer) (?:eu )?(?:sumir|desaparecer)(?: em corvos| com os corvos| da camera| na camera| do video)?/#) != nil || t.wholeMatch(of: #/(?:me )?(?:some|suma|sumir|desaparece|desapareca|desaparecer)(?: comigo)? (?:em corvos|com os corvos|da camera|na camera|do video)/#) != nil || t == "some comigo" { return .sumir }
        if t.wholeMatch(of: #/(?:me )?(?:faz|faca|traz|traga) (?:eu )?(?:voltar|aparecer|reaparecer|de volta)(?: na camera| para a camera| pra camera| no video)?/#) != nil || t.wholeMatch(of: #/(?:volta|volte|voltar|aparece|apareca|aparecer|reaparece|reaparecer)(?: comigo)? (?:na camera|para a camera|pra camera|no video|pro video|para o video)/#) != nil { return .voltar }
        if sumida, solta, t.wholeMatch(of: #/(?:me )?(?:volta|volte|voltar|aparece|apareca|aparecer|reaparece)(?: comigo)?/#) != nil { return .voltar }
        // "Lupa" também é um app do Mac: sem a câmera no ar, só vale dizendo onde.
        if let m = t.wholeMatch(of: #/(?:eu )?(?:quero )?(exclui|exclua|excluir|apaga|apague|apagar|deleta|delete|deletar|estoura|estoure|estourar|cria|crie|criar|abre|abra|abrir|poe|ponha|por|coloca|coloque|colocar|mostra|mostre|mostrar|usa|use|usar|liga|ligue|ligar|faz|faca|fazer|fecha|feche|fechar|tira|tire|tirar|remove|remova|remover|some com|esconde|esconda|esconder|desliga|desligue|desligar) (?:a |uma |essa |esta )?(?:lupa|bolha)( na camera| da camera| no video| do video| na ligacao| da ligacao| na imagem| da imagem| na reuniao| da reuniao)?/#), noAr || m.2 != nil { return .lupa(m.1.prefixMatch(of: #/fech|tir|remov|some|escond|deslig|exclu|apag|delet|estour/#) == nil) }
        // O controle do Mac pela mão.
        if let m = t.wholeMatch(of: #/(?:eu )?(?:quero )?(liga|ligue|ligar|ativa|ative|ativar|habilita|habilite|habilitar|comeca|comece|comecar|usa|use|usar|desliga|desligue|desligar|desativa|desative|desativar|desabilita|desabilite|desabilitar|para|pare|parar|pausa|pause|pausar) (?:com )?(?:de usar )?(?:o |os )?(?:modo (?:de )?|controle )?(?:por |de |dos |com (?:a |as )?)?(?:gestos?|maos?)(?: da mao| das maos| com a mao| com as maos)?(?: no mac| do mac| no computador| do computador)?/#),
           t.contains("gesto") || t.contains("controle") { return .gestos(!m.1.hasPrefix("des") && !m.1.hasPrefix("pa")) }
        if let m = t.wholeMatch(of: #/(?:eu )?(quero|para de|pare de|parar de|deixa eu|me deixa|vou)? ?(?:controlar|mexer|usar|controla|mexe) (?:o |no )?(?:mac |computador |ponteiro |mouse )?(?:com a mao|com as maos|com gestos|por gestos|com os gestos)/#) { return .gestos(!(m.1 ?? "").hasPrefix("pa")) }
        if let m = t.wholeMatch(of: #/(liga|ligue|ligar|ativa|ative|ativar|desliga|desligue|desligar|desativa|desative|desativar) (?:o |a |os )?(?:efeito )?(?:d[eoa]s? )?(.+)/#) {
            let v = !m.1.hasPrefix("des"); switch String(m.2) {
            case "corvos", "sumir em corvos", "corvos na camera", "corvos da camera": return .ligar(.corvos, v)
            case "lupa", "lupa com as maos", "lupa na camera", "lupa da camera": return m.0.contains("efeito") ? .ligar(.lupa, v) : nil
            case "dados 3d", "dados na tela", "dados 3d na tela", "dados soltos na tela": return .ligar(.dados, v)
            case "onda", "onda do estalo", "onda ao estalar os dedos", "onda de estalar os dedos": return .ligar(.onda, v)
            default: return nil } }
        return nil
    }
}

extension Mao {
    /// Sorteio sem desenho, para quem desligou os dados 3D. Mesma conta: com vantagem vale o maior; com desvantagem, o menor.
    public func sortear() -> (dados: [(lados: Int, n: Int)], soma: Int) {
        let v = Self.lados.flatMap { l in (0..<(qtd[l] ?? 0)).map { _ in (lados: l, n: Int.random(in: 1...l)) } }, n = v.map(\.n)
        return (v, modo == .normal ? n.reduce(0, +) : (modo == .maior ? n.max() : n.min()) ?? 0)
    }
}
