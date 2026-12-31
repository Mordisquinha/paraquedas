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
    /// Quando a conta entra, a janela fecha sozinha. Se não entrar, fica aberta com o motivo. `sair`: o Terminal só abriu para isto.
    nonisolated public static func roteiroDeLogin(sair: Bool) -> URL? {
        guard let bin = claude else { return nil }; let u = FileManager.default.temporaryDirectory.appendingPathComponent("Entrar no Claude.command")
        let t = #"""
        #!/bin/zsh
        # Criado pelo Paraquedas para entrar na conta do Claude. Apaga a si mesmo no fim.
        setopt no_monitor; CLAUDE='BIN'; SAIR=SAIDA; rm -f "$0"
        clear; echo 'Entre na sua conta do Claude no navegador. Esta janela fecha sozinha.'; echo
        # O login pode ficar esperando uma tecla depois de pronto: quem decide que acabou é a conta.
        { while sleep 2; do if "$CLAUDE" auth status >/dev/null 2>&1; then sleep 1; pkill -TERM -P $$ -f 'auth login'; break; fi; kill -0 $$ 2>/dev/null || break; done } &
        "$CLAUDE" auth login
        if ! "$CLAUDE" auth status >/dev/null 2>&1; then kill %1 2>/dev/null; echo; echo 'O login não terminou. Volte ao Paraquedas e clique em Entrar de novo.'; exit 1; fi
        # O número do terminal é reaproveitado por janelas já encerradas: vale a que ainda está ocupada, por este roteiro. Janela com outras abas fica.
        J=$(osascript - "$TTY" 2>/dev/null <<'FIM'
        on run a
          tell application "Terminal"
            repeat with j in (every window)
              try
                if (count of tabs of j) is 1 and tty of tab 1 of j is item 1 of a and busy of tab 1 of j then return id of j
              end try
            end repeat
          end tell
          return ""
        end run
        FIM
        )
        # Espera o shell sair, para o Terminal não perguntar se pode fechar.
        [[ "$J" == <-> ]] && nohup osascript - $J $SAIR >/dev/null 2>&1 <<'FIM' &!
        on run a
          delay 0.7
          tell application "Terminal"
            close (every window whose id is (item 1 of a as integer))
            delay 0.5
            if item 2 of a is "1" and (count of (every window whose visible is true)) is 0 then quit
          end tell
        end run
        FIM
        exit 0
        """#.replacingOccurrences(of: "BIN", with: bin.replacingOccurrences(of: "'", with: "'\\''")).replacingOccurrences(of: "SAIDA", with: sair ? "1" : "0") + "\n"
        do { try t.write(to: u, atomically: true, encoding: .utf8); try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path); return u } catch { return nil }
    }
}

final class Sessao: @unchecked Sendable {
    private let p = Process(), entrada = Pipe(), saida = Pipe()
    private var linhas: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator?
    var viva: Bool { p.isRunning }

    init(prompt: String, modelo: Modelo, ferramentas: String = "", conectores: Bool = false) throws {
        guard let bin = Cerebro.claude else { throw Cerebro.Erro.semClaude }
        p.executableURL = URL(fileURLWithPath: bin)
        p.arguments = ["-p", "--model", modelo.nome, "--effort", modelo.esforco, "--input-format", "stream-json", "--output-format", "stream-json",
                       "--verbose", "--tools", ferramentas, "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands",
                       "--no-session-persistence", "--system-prompt", prompt] + (ferramentas.isEmpty ? [] : ["--allowedTools", ferramentas])
        if conectores { // os serviços ligados à conta vêm sozinhos; os deste Mac, do arquivo do próprio Claude Code. Cada chamada passa por `aoPedir`
            p.arguments!.removeAll { $0 == "--strict-mcp-config" }; p.arguments![p.arguments!.firstIndex(of: "--tools")! + 1] = "ToolSearch"; p.arguments! += ["--permission-prompt-tool", "stdio"]
            let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
            if let d = try? Data(contentsOf: u), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let m = o["mcpServers"] as? [String: Any], !m.isEmpty { p.arguments! += ["--mcp-config", u.path] }
        }
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") && !$0.key.hasPrefix("CLAUDECODE") && !$0.key.hasPrefix("CLAUDE_CODE_") }.merging(["PATH": (bin as NSString).deletingLastPathComponent + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")]) { $1 }
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        p.standardInput = entrada; p.standardOutput = saida; p.standardError = FileHandle.nullDevice
        try p.run()
    }

    func perguntar(_ texto: String, limite: Double) async throws -> String {
        defer { matar() }
        return try await trocar(texto, limite: limite)
    }

    func perguntarCom(_ blocos: [[String: Any]], limite: Double) async throws -> String { defer { matar() }; return try await trocar(blocos, limite: limite) }

    /// Decide cada chamada a um serviço. Sem ninguém para decidir, a resposta é não.
    var aoPedir: (@MainActor (Conectores.Chamada) async -> Bool)?
    private func mandar(_ o: [String: Any]) throws { var d = try JSONSerialization.data(withJSONObject: o); d.append(10); try entrada.fileHandleForWriting.write(contentsOf: d) }
    /// Pergunta ao próprio Claude Code, sem gastar um turno do modelo.
    func controle(_ tipo: String, _ mais: [String: Any] = [:], limite: Double) async throws -> Data {
        let id = UUID().uuidString; try mandar(["type": "control_request", "request_id": id, "request": mais.merging(["subtype": tipo]) { $1 }])
        let vigia = Task { try await Task.sleep(for: .seconds(limite)); self.matar() }; defer { vigia.cancel() }
        var it = linhas ?? saida.fileHandleForReading.bytes.lines.makeAsyncIterator(); defer { linhas = it }
        while let l = try await it.next() {
            guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], o["type"] as? String == "control_response", let r = o["response"] as? [String: Any], r["request_id"] as? String == id else { continue }
            guard r["subtype"] as? String == "success" else { throw Cerebro.Erro.respostaInvalida }; return try JSONSerialization.data(withJSONObject: r["response"] ?? [String: Any]())
        }
        throw Cerebro.Erro.tempoEsgotado
    }
    /// Responde ao pedido de permissão de uma chamada.
    private func julgar(_ o: [String: Any]) async throws {
        guard let id = o["request_id"] as? String, let r = o["request"] as? [String: Any], r["subtype"] as? String == "can_use_tool" else { return }
        let entrada = r["input"] as? [String: Any] ?? [:], inteiro = r["tool_name"] as? String ?? "", servico = (r["mcp_server"] as? [String: Any])?["name"] as? String ?? ""
        func texto(_ v: Any) -> String? {
            if let l = v as? [Any] { return l.first.flatMap(texto) }; guard let d = v as? [String: Any] else { return nil }
            for k in ["name", "title", "subject", "summary", "text", "message", "content"] { if let t = d[k] as? String { return t } }
            for x in d.values where x is [Any] || x is [String: Any] { if let t = texto(x) { return t } }; return nil
        }
        var pode = inteiro == "ToolSearch"
        if inteiro.hasPrefix("mcp__"), let aoPedir { let c = Conectores.Chamada(servico: servico, ferramenta: inteiro.components(separatedBy: "__").dropFirst(2).joined(separator: "__"), resumo: texto(entrada) ?? ""); pode = await aoPedir(c) }
        let resposta: [String: Any] = pode ? ["behavior": "allow", "updatedInput": entrada] : ["behavior": "deny", "message": "O dono não autorizou esta chamada."], corpo: [String: Any] = ["subtype": "success", "request_id": id, "response": resposta]
        try mandar(["type": "control_response", "response": corpo])
    }

    /// Um turno da conversa. A sessão continua aberta para o próximo.
    func trocar(_ conteudo: Any, limite: Double) async throws -> String {
        var linha = try JSONSerialization.data(withJSONObject: ["type": "user", "message": ["role": "user", "content": conteudo]]); linha.append(10)
        try entrada.fileHandleForWriting.write(contentsOf: linha)
        let vigia = Task { try await Task.sleep(for: .seconds(limite)); self.matar() }
        defer { vigia.cancel() }
        var it = linhas ?? saida.fileHandleForReading.bytes.lines.makeAsyncIterator()
        defer { linhas = it }
        while let l = try await it.next() {
            guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any] else { continue }
            if o["type"] as? String == "control_request" { try await julgar(o); continue }; guard o["type"] as? String == "result" else { continue }
            guard o["is_error"] as? Bool != true, let r = o["result"] as? String else { throw Cerebro.Erro.respostaInvalida }
            return r
        }
        throw Cerebro.Erro.tempoEsgotado
    }
    func matar() { if p.isRunning { p.terminate() } }
    deinit { matar() }
}
