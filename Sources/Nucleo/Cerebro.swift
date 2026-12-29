import Foundation

/// Qual Claude usar e quanto ele pensa antes de responder.
public struct Modelo: Sendable, Equatable {
    public var nome: String, esforco: String
    public init(_ nome: String, _ esforco: String) { self.nome = nome; self.esforco = esforco }
    public static let rapido = Modelo("sonnet", "low"), forte = Modelo("opus", "medium")
    /// Tarefa complexa. "opus" é sempre o Opus mais novo que o Claude Code oferece.
    public static let maximo = Modelo("opus", "xhigh")
    /// "opus:medium"; sem os dois-pontos, esforço baixo.
    public init(texto t: String) { let p = t.split(separator: ":").map(String.init); self.init(p.first ?? "sonnet", p.count > 1 ? p[1] : "low") }
}

/// Mantém um Claude Code já aberto à espera da próxima fala. Cada fala usa um processo novo,
/// então uma conversa não contamina a outra. Usa o login local; chaves de API são retiradas do ambiente.
public actor Cerebro {
    public enum Erro: Error { case semClaude, tempoEsgotado, respostaInvalida }
    private let prompt: String, modelo: String
    private var pronto: Sessao?

    public init(prompt: String, modelo: String = "sonnet") { self.prompt = prompt; self.modelo = modelo }

    public func aquecer() { if pronto?.viva != true { pronto = try? Sessao(prompt: prompt, modelo: Modelo(modelo, "low")) } }

    public func decidir(_ c: Contexto, limite: Double = 8) async throws -> Decisao {
        aquecer()
        guard let s = pronto else { throw Erro.semClaude }
        pronto = nil
        defer { aquecer() }
        let corpo = String(data: try JSONEncoder().encode(c), encoding: .utf8)!
        aquecer() // o próximo já sobe enquanto este responde
        let r = try await withTaskCancellationHandler { try await s.perguntar(corpo, limite: limite) } onCancel: { s.matar() }
        guard let d = Decisao.ler(r) else { throw Erro.respostaInvalida }
        return d
    }

    public func encerrar() { pronto?.matar(); pronto = nil }
}
extension Cerebro {
    /// O Claude Code instalado pelo dono, com o login dele.
    nonisolated static var claude: String? { ["\(NSHomeDirectory())/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"].first(where: FileManager.default.isExecutableFile) }
    nonisolated public static var instalado: Bool { claude != nil }
    /// Pergunta ao próprio Claude Code se há login. Só lê sim ou não: a conta e o e-mail são descartados.
    nonisolated public static func entrou() async -> Bool {
        guard let bin = claude, let s = await Projetos.rodar(bin, ["auth", "status"], NSHomeDirectory()), let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] else { return false }
        return o["loggedIn"] as? Bool == true
    }
}

final class Sessao: @unchecked Sendable {
    private let p = Process(), entrada = Pipe(), saida = Pipe()
    private var linhas: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator?
    var viva: Bool { p.isRunning }

    init(prompt: String, modelo: Modelo, ferramentas: String = "") throws {
        guard let bin = Cerebro.claude else { throw Cerebro.Erro.semClaude }
        p.executableURL = URL(fileURLWithPath: bin)
        p.arguments = ["-p", "--model", modelo.nome, "--effort", modelo.esforco, "--input-format", "stream-json", "--output-format", "stream-json",
                       "--verbose", "--tools", ferramentas, "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands",
                       "--no-session-persistence", "--system-prompt", prompt] + (ferramentas.isEmpty ? [] : ["--allowedTools", ferramentas])
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") }
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = entrada; p.standardOutput = saida; p.standardError = FileHandle.nullDevice
        try p.run()
    }

    func perguntar(_ texto: String, limite: Double) async throws -> String {
        defer { matar() }
        return try await trocar(texto, limite: limite)
    }

    func perguntarCom(_ blocos: [[String: Any]], limite: Double) async throws -> String { defer { matar() }; return try await trocar(blocos, limite: limite) }

    /// Um turno da conversa. A sessão continua aberta para o próximo.
    func trocar(_ conteudo: Any, limite: Double) async throws -> String {
        var linha = try JSONSerialization.data(withJSONObject: ["type": "user", "message": ["role": "user", "content": conteudo]]); linha.append(10)
        try entrada.fileHandleForWriting.write(contentsOf: linha)
        let vigia = Task { try await Task.sleep(for: .seconds(limite)); self.matar() }
        defer { vigia.cancel() }
        var it = linhas ?? saida.fileHandleForReading.bytes.lines.makeAsyncIterator()
        defer { linhas = it }
        while let l = try await it.next() {
            guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], o["type"] as? String == "result" else { continue }
            guard o["is_error"] as? Bool != true, let r = o["result"] as? String else { throw Cerebro.Erro.respostaInvalida }
            return r
        }
        throw Cerebro.Erro.tempoEsgotado
    }
    func matar() { if p.isRunning { p.terminate() } }
    deinit { matar() }
}
