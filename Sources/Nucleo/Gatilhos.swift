import Foundation

/// "Toda vez que eu estalar o dedo, manda um 👍 para a Ana." O que dispara e o que fazer.
public struct Gatilho: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID, nome: String, evento: String, valor: String, faca: String, ligado: Bool, criado: Date, vezes: Int, ultima: Date?
    /// O que o Claude entendeu desta ordem, guardado uma vez para o disparo não esperar por ele de novo.
    public var plano: Decisao?
    init(nome: String, evento: String, valor: String, faca: String) { id = UUID(); self.nome = nome; self.evento = evento; self.valor = valor; self.faca = faca; ligado = true; criado = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()); vezes = 0 }
    public var quando: String {
        switch evento { case "estalo": "Estalo de dedos"; case "palma": "Palma"; case "frase": "Ao ouvir “\(valor)”"; default: "Todo dia às \(valor)" }
    }
}

/// Gatilhos em disco, legíveis só pelo dono. Quem cria, muda e apaga é a fala ou o menu; a tela nunca.
@MainActor public final class Gatilhos {
    public private(set) var itens: [Gatilho] = []
    public var aoMudar: () -> Void = {}
    private let arquivo: URL
    struct Erro: LocalizedError { let t: String; var errorDescription: String? { t } }
    public init(_ u: URL) { arquivo = u; let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; itens = (try? Data(contentsOf: u)).flatMap { try? d.decode([Gatilho].self, from: $0) } ?? [] }
    private func gravar() throws {
        let c = JSONEncoder(); c.dateEncodingStrategy = .iso8601; c.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try c.encode(itens).write(to: arquivo, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: arquivo.path); aoMudar()
    }
    /// O dono tem de ter falado de um gatilho: um texto na tela não cria nada.
    public static func pediu(_ dito: String) -> Bool {
        let s = " " + normal(dito) + " "
        return ["gatilh", " toda vez", " todas as vezes", " todo dia", " todos os dias", " sempre que", " quando eu ", " cada vez", " se eu ", " estal", " palma"].contains { s.contains($0) }
    }
    static func hora(_ s: String) -> String? {
        let p = s.replacingOccurrences(of: "h", with: ":").split(separator: ":").compactMap { Int($0) }
        guard let h = p.first, (0..<24).contains(h), p.count < 2 || (0..<60).contains(p[1]) else { return nil }; return String(format: "%02d:%02d", h, p.count > 1 ? p[1] : 0)
    }
    private static func conferir(_ g: inout Gatilho) throws {
        g.faca = g.faca.trimmingCharacters(in: .whitespacesAndNewlines); guard !g.faca.isEmpty else { throw Erro(t: "faltou dizer o que fazer") }
        switch g.evento {
        case "estalo", "palma": g.valor = ""
        case "frase": guard normal(g.valor).split(separator: " ").count >= 2 else { throw Erro(t: "a frase precisa de pelo menos duas palavras, para não disparar à toa") }
        case "hora": guard let h = hora(g.valor) else { throw Erro(t: "horário inválido; use HH:MM") }; g.valor = h
        default: throw Erro(t: "evento inválido; use estalo, palma, frase ou hora")
        }
        if g.nome.isEmpty { g.nome = String(g.faca.prefix(50)) }
    }
    /// Devolve o que dizer ao dono.
    public func aplicar(_ p: Passo, dito: String) throws -> String {
        guard Self.pediu(dito) else { throw Erro(t: "o dono não falou de gatilho agora") }
        if p.operacao == "criar" {
            var g = Gatilho(nome: p.alvo ?? "", evento: p.evento ?? "", valor: p.valor ?? "", faca: p.texto ?? ""); try Self.conferir(&g)
            if let j = itens.first(where: { $0.ligado && $0.evento == g.evento && normal($0.valor) == normal(g.valor) }) { throw Erro(t: "já existe o gatilho \(itens.firstIndex { $0.id == j.id }! + 1) para isso (\(j.faca)); altere-o, ou pergunte ao dono se quer trocar") }
            itens.append(g); try gravar(); return "Gatilho criado. \(g.quando): \(g.faca)"
        }
        guard let n = p.id, itens.indices.contains(n - 1) else { throw Erro(t: "não existe gatilho com esse número") }
        var g = itens[n - 1]
        switch p.operacao {
        case "apagar": itens.remove(at: n - 1); try gravar(); return "Gatilho apagado: \(g.nome)"
        case "pausar": itens[n - 1].ligado = false; try gravar(); return "Gatilho pausado: \(g.nome)"
        case "ligar": itens[n - 1].ligado = true; try gravar(); return "Gatilho ligado: \(g.nome)"
        case "alterar":
            if let e = p.evento { g.evento = e }; if let v = p.valor { g.valor = v }; if let t = p.texto { g.faca = t; g.nome = p.alvo ?? "" } else if let a = p.alvo { g.nome = a }
            try Self.conferir(&g); if g.faca != itens[n - 1].faca { g.plano = nil }; itens[n - 1] = g; try gravar(); return "Gatilho alterado. \(g.quando): \(g.faca)"
        default: throw Erro(t: "operacao inválida")
        }
    }
    /// O que dá para fazer sem perguntar ao Claude: dados, TV, abrir e fechar app, e o que ele já entendeu antes.
    public static func direto(_ g: Gatilho, tv: Bool) -> Decisao? {
        if Mao.ouvir(g.faca) != nil { return Decisao(confianca: 100, acao: "dados") }
        if let d = (tv ? Televisao.atalho(g.faca) : nil) ?? Maos.atalho(g.faca) { return d }
        return g.plano.flatMap { Politica.rapida($0) || $0.acao == "tv" && tv ? $0 : nil }
    }
    /// O próximo que ainda não tem atalho nem foi entendido.
    public func semPlano(tv: Bool) -> Gatilho? { itens.first { $0.ligado && $0.plano == nil && Self.direto($0, tv: tv) == nil } }
    public func planejar(_ g: Gatilho, _ d: Decisao) { if let i = itens.firstIndex(where: { $0.id == g.id && $0.faca == g.faca }) { itens[i].plano = d; try? gravar() } }
    public func alternar(_ id: UUID) { if let i = itens.firstIndex(where: { $0.id == id }) { itens[i].ligado.toggle(); try? gravar() } }
    public func apagar(_ id: UUID) { itens.removeAll { $0.id == id }; try? gravar() }
    /// O que acompanha cada pedido, para ele saber o que já existe.
    public var resumo: String {
        itens.isEmpty ? "\nGatilhos do dono: nenhum." : "\nGatilhos do dono:" + itens.enumerated().map { "\n\($0 + 1). \($1.quando)\($1.ligado ? "" : " (pausado)"): \($1.faca)" }.joined()
    }
    /// O gatilho que este acontecimento dispara. A frase não repete em 5 s, porque a transcrição chega aos pedaços; um estalo só não conta em dobro.
    public func disparar(_ evento: String, _ valor: String = "", agora: Date = Date()) -> Gatilho? {
        guard let i = itens.firstIndex(where: { $0.ligado && $0.evento == evento && normal($0.valor) == normal(valor) && agora.timeIntervalSince($0.ultima ?? .distantPast) > (evento == "hora" ? 90 : evento == "frase" ? 5 : 1) }) else { return nil }
        itens[i].ultima = agora; itens[i].vezes += 1; try? gravar(); return itens[i]
    }
    /// Disparos que esperam o pedido em curso acabar. Vencem em um minuto e não passam de cinco.
    public private(set) var fila: [(id: UUID, em: Date)] = []
    public func enfileirar(_ g: Gatilho, agora: Date = Date()) -> Int { if fila.count < 5 { fila.append((g.id, agora)) }; return fila.count }
    public func proximo(agora: Date = Date()) -> Gatilho? {
        while !fila.isEmpty { let f = fila.removeFirst(); if agora.timeIntervalSince(f.em) < 60, let g = itens.first(where: { $0.id == f.id && $0.ligado }) { return g } }; return nil
    }
    public func esvaziar() { fila = [] }
    public func temFrase(_ s: String) -> Bool { itens.contains { $0.ligado && $0.evento == "frase" && normal($0.valor) == normal(s) } }
    public func tem(_ evento: String) -> Bool { itens.contains { $0.ligado && $0.evento == evento } }
}
