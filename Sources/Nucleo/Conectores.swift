import Foundation

/// Os serviços que o dono ligou ao Claude por MCP (Asana, agenda, documentos), consultados sem abrir nem ler a tela.
/// Uma sessão fica aberta com tudo conectado: ligar os serviços leva uns 4 segundos, e a pergunta não pode esperar por isso.
@MainActor public final class Conectores {
    /// Uma chamada que o Claude quer fazer num serviço, antes de acontecer.
    public struct Chamada: Sendable { public let servico: String, ferramenta: String, resumo: String }
    private var sessao: Sessao?, abrindo: Task<Void, Never>?, usos = 0, aberta = Date.distantPast, usada = Date.distantPast, ocupada = false, leitura: Set<String> = [], tentou = Date.distantPast
    private let prompt: String, modelo: Modelo
    /// Os que estão conectados agora, com o nome que o dono vê.
    public private(set) var nomes: [String] { didSet { if nomes != oldValue { aoMudar(nomes) } } }
    public var aoMudar: ([String]) -> Void = { _ in }
    public init(prompt: String, modelo: Modelo = .rapido, nomes: [String] = []) { self.prompt = prompt; self.modelo = modelo; self.nomes = nomes }

    /// "claude.ai Google Calendar" → "Google Calendar".
    nonisolated static func nome(_ s: String) -> String { s.hasPrefix("claude.ai ") ? String(s.dropFirst(10)) : s }
    public func tem(_ n: String) -> Bool { !n.isEmpty && nomes.contains { normal($0) == normal(n) } }

    public func aquecer() {
        // De tempos em tempos abre outra: um serviço pode ter sido ligado ou ter caído, e o Mac pode ter dormido.
        if sessao != nil, !ocupada, Date().timeIntervalSince(aberta) > 7200 { sessao?.matar(); sessao = nil }
        guard sessao?.viva != true, abrindo == nil, Date().timeIntervalSince(tentou) > (nomes.isEmpty ? 1800 : 5) else { return }
        tentou = Date()
        abrindo = Task { [weak self] in
            guard let self else { return }; defer { abrindo = nil }
            guard let s = try? Sessao(prompt: prompt, modelo: modelo, conectores: true) else { return }
            var prontos: [String] = [], le: Set<String> = []
            for _ in 0..<30 {
                guard let d = try? await s.controle("mcp_status", limite: 10), let r = try? JSONDecoder().decode(Estado.self, from: d) else { break }
                let ok = r.mcpServers.filter { $0.status == "connected" }; prontos = ok.map { Self.nome($0.name) }
                le = Set(ok.flatMap { v in (v.tools ?? []).filter { $0.annotations?.readOnly == true && $0.annotations?.destructive != true }.map { v.name + "|" + $0.name } })
                if Date().timeIntervalSince(tentou) > 3, !r.mcpServers.contains(where: { $0.status == "pending" }) { break } // no primeiro instante os serviços da conta ainda nem estão na lista
               ; try? await Task.sleep(for: .milliseconds(400))
            }
            nomes = prontos; leitura = le; usos = 0
            if prontos.isEmpty || Task.isCancelled { s.matar() } else { sessao = s; aberta = Date() } // sem serviço ligado, não ocupa memória
        }
    }
    struct Estado: Decodable { struct Servidor: Decodable { var name: String, status: String, tools: [Ferramenta]? }; struct Ferramenta: Decodable { var name: String, annotations: Notas? }; struct Notas: Decodable { var readOnly: Bool?, destructive: Bool? }; var mcpServers: [Servidor] }
    public func encerrar() { abrindo?.cancel(); abrindo = nil; sessao?.matar(); sessao = nil }

    public enum Fim: Sendable, Equatable { case resposta(String), naTela }
    /// Pergunta ou faz algo num serviço. `naTela`: nenhum serviço resolve, e nada foi alterado. `dito` é o que autoriza alterar algo sem perguntar.
    public func perguntar(_ pedido: String, dito: String, dificil: Bool = false, aviso: @escaping (String) -> Void = { _ in }, confirmar: @escaping (Confirmacao) async -> Bool) async throws -> Fim {
        if sessao?.viva != true { sessao = nil; tentou = .distantPast; aquecer(); await abrindo?.value }
        guard let s = sessao else { return .naTela }
        if dificil { _ = try? await s.controle("set_model", ["model": Modelo.forte.nome], limite: 5) }
        ocupada = true; defer { ocupada = false; usada = Date() }
        let min = Int(Date().timeIntervalSince(usada) / 60), pedido = usos > 0 && min >= 3 ? "(Passaram \(min) minutos desde a última pergunta: os dados podem ter mudado, consulte de novo.)\n" + pedido : pedido
        var mexeu = false; let leem = leitura
        s.aoPedir = { c in
            let alvo = Self.nome(c.servico); aviso("Consultando \(alvo)")
            let so = leem.contains(c.servico + "|" + c.ferramenta)
            if let q = Politica.perguntaDoConector(c.ferramenta, soLe: so, dito: dito, servico: alvo, resumo: c.resumo) { guard await confirmar(q) else { return false } }
            if !so { mexeu = true }; return true
        }
        do {
            let r = try await withTaskCancellationHandler { try await s.trocar(pedido, limite: dificil ? 150 : 90) } onCancel: { s.matar() }
            try Task.checkCancellation(); s.aoPedir = nil; usos += 1
            // Conversa comprida deixa a próxima lenta: abre outra enquanto ninguém espera.
            if usos >= 8 || dificil { s.matar(); sessao = nil; tentou = .distantPast; aquecer() }
            let t = r.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty || t.hasPrefix("TELA") { return mexeu ? .resposta("Comecei, mas não terminei. Confira antes de pedir de novo") : .naTela }
            return .resposta(t)
        } catch {
            s.matar(); sessao = nil; tentou = .distantPast; aquecer(); if Task.isCancelled || error is CancellationError { throw CancellationError() }
            // Se algo já foi alterado, tentar de novo pela tela faria duas vezes.
            return mexeu ? .resposta("O serviço parou de responder no meio. Confira antes de pedir de novo") : .naTela
        }
    }
}
extension Politica {
    private static let verbosDeConector: [(nome: String, api: Set<String>, fala: [String])] = [
        ("apagar", ["delete", "remove", "trash", "purge", "archive", "cancel", "clear", "revoke", "unshare"], ["apag", "exclu", "delet", "remov", "cancel", "tir", "limp", "arquiv", "desmarc"]),
        ("enviar", ["send", "reply", "post", "comment", "share", "invite", "forward", "publish", "respond", "notify", "message"], ["envi", "mand", "respond", "compartilh", "coment", "convid", "encaminh", "public", "post", "avis", "escrev", "chama"]),
        ("criar", ["create", "add", "new", "insert", "save", "copy", "duplicate", "generate", "upload", "book", "schedule", "start", "make"], ["cria", "crie", "adicion", "novo", "nova", "faz", "faca", "agend", "marca", "marque", "anot", "registr", "coloc", "bot", "poe", "poem", "ponh", "gerar", "copi", "duplic", "salv", "escrev", "inclu", "toc"]),
        ("alterar", ["update", "edit", "move", "rename", "patch", "set", "complete", "mark", "change", "assign", "batch"], ["mud", "alter", "atualiz", "renom", "conclu", "termin", "marca", "marque", "mov", "troc", "edit", "corrig", "fech", "complet", "adia", "adie", "passa", "passe", "coloc", "bot", "atribu", "remarc", "finaliz"])
    ]
    /// Ler passa direto. Alterar passa se a fala pediu isso; se não pediu, ou se envolve dinheiro, pergunta antes. `nil` = pode.
    public static func perguntaDoConector(_ ferramenta: String, soLe: Bool, dito: String, servico: String, resumo: String = "") -> Confirmacao? {
        if soLe { return nil }
        let ps = Set(ferramenta.lowercased().split { !$0.isLetter }.map(String.init)), g = verbosDeConector.first { !$0.api.isDisjoint(with: ps) }
        let paga = !ps.isDisjoint(with: ["pay", "payment", "purchase", "buy", "checkout", "order", "transfer", "redeem", "invoice"])
        if !paga, let g, disse(dito, g.fala) { return nil }
        let oque = resumo.isEmpty ? "" : " “\(resumo.prefix(60))”"
        return Confirmacao(texto: "Posso \(g?.nome ?? "mexer em algo")\(oque) no \(servico)?", envio: false, pagamento: paga)
    }
}
