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
    public enum Situacao: Sendable { case pronto, semLogin, semCodigo, ausente }
    nonisolated private static let trava = NSLock()
    nonisolated(unsafe) private static var escolhido: String?
    /// O Claude Code deste Mac, com o login do dono: o que respondeu em `situacao`, ou o primeiro que existir.
    nonisolated static var claude: String? {
        if let e = trava.withLock({ escolhido }), FileManager.default.isExecutableFile(atPath: e) { return e }
        return candidatos(NSHomeDirectory()).first
    }
    /// Instalado à parte, por npm ou nvm, ou embutido no app do Claude, que guarda uma pasta por versão.
    nonisolated public static func candidatos(_ casa: String) -> [String] {
        if let p = ProcessInfo.processInfo.environment["PILOTO_CLAUDE"] { return [p].filter(FileManager.default.isExecutableFile) }
        func dentro(_ d: String) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).filter { !$0.hasPrefix(".") }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(d)/\($0)" } }
        let fim = "/claude.app/Contents/MacOS/claude"
        let embutidos = dentro("\(casa)/Library/Application Support/Claude/claude-code").flatMap { v in [v + fim] + dentro(v).map { $0 + fim } }
        return ([".local/bin", ".claude/local", ".bun/bin", ".volta/bin", ".npm-global/bin"].map { "\(casa)/\($0)/claude" } + ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            + dentro("\(casa)/.nvm/versions/node").map { $0 + "/bin/claude" } + embutidos).filter(FileManager.default.isExecutableFile)
    }
    /// Pergunta a cada Claude Code se há login e fica com o primeiro que tiver. Só lê sim ou não: a conta e o e-mail são descartados.
    nonisolated public static func situacao(casa: String = NSHomeDirectory(), app: Bool) async -> Situacao {
        var responde: String?
        for c in candidatos(casa) {
            guard let s = await Projetos.rodar(c, ["auth", "status"], casa, ["PATH": (c as NSString).deletingLastPathComponent + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin", "ANTHROPIC_API_KEY": "", "ANTHROPIC_AUTH_TOKEN": ""], mesmoComErro: true),
                  let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any], let entrou = o["loggedIn"] as? Bool else { continue } // atalho quebrado: tenta o próximo
            if entrou { trava.withLock { escolhido = c }; return .pronto }; responde = responde ?? c
        }
        trava.withLock { escolhido = responde }; return responde != nil ? .semLogin : app ? .semCodigo : .ausente
    }
    /// O login é do próprio Claude, numa janela do Terminal: ele abre o navegador, e lá dá para colar o código se for preciso.
    nonisolated public static func roteiroDeLogin() -> URL? {
        guard let bin = claude else { return nil }; let u = FileManager.default.temporaryDirectory.appendingPathComponent("Entrar no Claude.command")
        let t = "#!/bin/zsh\nclear; echo 'Entre na sua conta do Claude no navegador. Depois, volte ao Paraquedas.'; echo\nexec '\(bin.replacingOccurrences(of: "'", with: "'\\''"))' auth login\n"
        do { try t.write(to: u, atomically: true, encoding: .utf8); try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path); return u } catch { return nil }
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
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") }.merging(["PATH": (bin as NSString).deletingLastPathComponent + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")]) { $1 }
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
