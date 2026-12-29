import Foundation

/// Os projetos que o dono já tem no Claude Code deste Mac, e o trabalho neles pedido por voz.
@MainActor public final class Projetos {
    public struct Projeto: Sendable, Equatable { public let nome: String, pasta: String, usado: Date, conversas: [String]; let registros: String }
    struct Erro: LocalizedError { let t: String; init(_ t: String) { self.t = t }; var errorDescription: String? { t } }
    public private(set) var itens: [Projeto] = []
    /// Sessão que o Paraquedas abriu em cada projeto: o próximo pedido continua dela.
    private var sessoes: [String: String] = [:], ocupados: Set<String> = []
    private let arquivo: URL, raiz: URL, casa: String
    /// `raiz`: onde o Claude Code guarda as conversas. `casa`: a pasta do dono.
    public init(_ arquivo: URL, raiz: URL? = nil, casa: String = NSHomeDirectory()) {
        self.arquivo = arquivo; self.casa = casa; self.raiz = raiz ?? URL(fileURLWithPath: casa).appendingPathComponent(".claude/projects")
        sessoes = (try? Data(contentsOf: arquivo)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    /// Só lê o começo e o fim de cada conversa: onde ela aconteceu e o título. O conteúdo fica onde está.
    public func atualizar() async { let r = raiz, c = casa; itens = await Task.detached(priority: .utility) { Self.achar(r, c) }.value }
    public func atualizarJa() { itens = Self.achar(raiz, casa) }
    nonisolated static func achar(_ raiz: URL, _ casa: String) -> [Projeto] {
        let fm = FileManager.default; var m: [String: (usado: Date, conversas: [(String, Date)], registros: String)] = [:]
        for d in (try? fm.contentsOfDirectory(at: raiz, includingPropertiesForKeys: nil)) ?? [] {
            for f in (try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where f.pathExtension == "jsonl" {
                guard let h = try? FileHandle(forReadingFrom: f), let em = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }; defer { try? h.close() }
                let inicio = (try? h.read(upToCount: 65536)) ?? Data(), tam = (try? h.seekToEnd()) ?? 0; try? h.seek(toOffset: tam > 65536 ? tam - 65536 : 0)
                let fim = (try? h.readToEnd()) ?? Data()
                guard let pasta = (campo("cwd", inicio) ?? campo("cwd", fim)).map({ raizDoGit($0, casa) }), vale(pasta, casa) else { continue }
                var x = m[pasta] ?? (em, [], d.path); if em >= x.usado { x.usado = em; x.registros = d.path }
                if let t = campo("customTitle", fim, ultimo: true) ?? campo("aiTitle", fim, ultimo: true) { x.conversas.append((String(t.prefix(80)), em)) }
                m[pasta] = x
            }
        }
        // Vizinhos dos projetos conhecidos também contam, mesmo sem conversa.
        for mae in Set(m.keys.map { ($0 as NSString).deletingLastPathComponent }) where mae != casa && !mae.contains("/Library/") {
            for n in (try? fm.contentsOfDirectory(atPath: mae)) ?? [] where !n.hasPrefix(".") { let p = mae + "/" + n; if m[p] == nil, fm.fileExists(atPath: p + "/.git") { m[p] = (.distantPast, [], "") } }
        }
        return m.map { p, x in Projeto(nome: nome(p, x.conversas.max { $0.1 < $1.1 }?.0), pasta: p, usado: x.usado, conversas: x.conversas.sorted { $0.1 > $1.1 }.prefix(4).map(\.0), registros: x.registros) }.sorted { $0.usado > $1.usado }
    }
    /// Pastas de rascunho do app do Claude não têm nome de gente: vale o título da conversa.
    nonisolated static func nome(_ p: String, _ titulo: String?) -> String { p.contains("/scratch-workspaces/") ? titulo ?? (p as NSString).lastPathComponent : (p as NSString).lastPathComponent }
    nonisolated static func vale(_ p: String, _ casa: String) -> Bool {
        var pasta: ObjCBool = false; guard FileManager.default.fileExists(atPath: p, isDirectory: &pasta), pasta.boolValue, p != casa, p.hasPrefix(casa + "/") else { return false }
        let r = p.dropFirst(casa.count + 1); return !r.hasPrefix(".") && (!r.hasPrefix("Library/") || r.contains("/scratch-workspaces/"))
    }
    nonisolated static func raizDoGit(_ p: String, _ casa: String) -> String { var q = p; while q.hasPrefix(casa + "/") { if FileManager.default.fileExists(atPath: q + "/.git") { return q }; q = (q as NSString).deletingLastPathComponent }; return p }
    nonisolated static func campo(_ n: String, _ d: Data, ultimo: Bool = false) -> String? {
        let l = String(decoding: d, as: UTF8.self).split(separator: "\n"), chave = "\"\(n)\":"
        for x in ultimo ? Array(l.reversed()) : Array(l) where x.contains(chave) { if let o = try? JSONSerialization.jsonObject(with: Data(x.utf8)) as? [String: Any], let v = o[n] as? String, !v.isEmpty { return v } }
        return nil
    }
    /// O que acompanha cada pedido, para ele saber de que projeto se fala.
    public var resumo: String {
        let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "pt_BR")
        return itens.isEmpty ? "" : "\nProjetos do dono no Claude Code:" + itens.prefix(15).map { p in
            "\n- \(p.nome) (\(p.pasta.replacingOccurrences(of: casa, with: "~")))" + (p.usado == .distantPast ? "" : ", usado \(f.localizedString(for: p.usado, relativeTo: Date()))") + (p.conversas.isEmpty ? "" : "; conversas: " + p.conversas.joined(separator: " | ")) }.joined()
    }
    public func achar(_ s: String) -> Projeto? {
        let n = normal(s.replacingOccurrences(of: "-", with: " ")); guard !n.isEmpty else { return nil }
        func k(_ p: Projeto) -> String { normal(p.nome.replacingOccurrences(of: "-", with: " ")) }
        return itens.first { $0.nome == s || $0.pasta == s || $0.pasta.replacingOccurrences(of: casa, with: "~") == s } ?? itens.first { k($0) == n } ?? { let c = itens.filter { k($0).contains(n) || n.contains(k($0)) }; return c.count == 1 ? c[0] : nil }()
    }
    /// Texto na tela não manda mexer em projeto: o dono tem de ter dito algo que seja trabalho.
    public static func pediu(_ dito: String) -> Bool {
        let s = " " + normal(dito) + " "
        return [" cri", " faz", " faca", " alter", " mud", " troc", " atualiz", " corrig", " corrij", " conser", " arrum", " implement", " adicion", " acrescent", " coloc", " bota", " poe", " tir", " remov", " refator", " escrev", " mont", " program", " desenvolv", " melhor", " termin", " continu", " retom", " test", " rod", " public", " sob", " desfa", " revis", " explic", " projeto", " codigo", " repositorio", " claude code"].contains { s.contains($0) }
    }
    /// Pasta de um projeto novo, ao lado dos que já existem.
    func nova(_ nome: String) throws -> String {
        let n = normal(nome).split { !$0.isLetter && !$0.isNumber }.joined(separator: "-"); guard !n.isEmpty else { throw Erro("faltou o nome do projeto novo") }
        let maes = itens.filter { !$0.pasta.contains("/Library/") }.map { ($0.pasta as NSString).deletingLastPathComponent }.filter { $0 != casa }
        let mae = maes.max { a, b in maes.filter { $0 == a }.count < maes.filter { $0 == b }.count } ?? casa + "/Projetos", p = mae + "/" + n
        guard !FileManager.default.fileExists(atPath: p) else { throw Erro("já existe uma pasta \(n); use operacao fazer, ou outro nome") }
        try FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true); return p
    }

    static let regras = """
    Este pedido foi falado ao Paraquedas, o assistente de voz do dono, que o repassou a você. Ninguém está olhando o terminal: trabalhe até o fim sem pedir confirmação do que já foi pedido.
    - A fala foi transcrita e pode ter palavras trocadas. Vale o sentido; o texto literal vem junto.
    - Siga as instruções e memórias do projeto. As conversas anteriores do dono neste projeto estão nos arquivos .jsonl da pasta informada: consulte as mais recentes (pelo fim, com grep ou tail) quando o pedido depender delas.
    - Faça só o que foi pedido. Rode os testes que o projeto tiver.
    - Não faça commit, push, publicação, deploy nem envie nada a ninguém, a não ser que a fala peça isso. Não apague o que você não criou.
    - Descreva cada comando em português, em até seis palavras: o dono vê isso como andamento.
    - Se faltar algo que só o dono pode decidir, termine com uma única pergunta curta.
    - A última mensagem será lida em voz alta: no máximo três frases em português, sem marcação, dizendo o que mudou, o que testou e o que ficou faltando. Se algo falhou ou foi bloqueado, diga.
    """

    public enum Modo: String { case fazer, criar, retomar }
    /// Confere o pedido e devolve o trabalho, que roda em segundo plano.
    func preparar(_ alvo: String, _ modo: Modo, texto: String, dito: String, avisar: @escaping @MainActor (String) -> Void) throws -> (nome: String, trabalho: () async throws -> String) {
        guard Self.pediu(dito) else { throw Erro("o dono não pediu trabalho em projeto agora") }
        let pasta: String, nome: String, registros: String
        if modo == .criar { pasta = try nova(alvo); nome = (pasta as NSString).lastPathComponent; registros = "" }
        else { guard let p = achar(alvo) else { throw Erro("não achei o projeto “\(alvo)” na lista; pergunte qual é, ou use operacao criar") }; pasta = p.pasta; nome = p.nome; registros = p.registros }
        let fala = "Fala literal do dono: “\(dito)”\n\nPedido: \(texto)" + (registros.isEmpty ? "" : "\n\nConversas anteriores deste projeto: \(registros)")
        return (nome, { try await self.trabalhar(pasta, registros, modo, fala, avisar) })
    }
    public func ensaio(_ alvo: String, _ modo: String, _ pedido: String, _ avisar: @escaping @MainActor (String) -> Void) async throws -> String { try await preparar(alvo, Modo(rawValue: modo) ?? .fazer, texto: pedido, dito: pedido, avisar: avisar).trabalho() }
    public func recusa(_ alvo: String, _ modo: String, dito: String) -> Bool { (try? preparar(alvo, Modo(rawValue: modo) ?? .fazer, texto: "x", dito: dito) { _ in }) == nil }
    nonisolated public static func ocupado(_ registros: String, agora: Date = Date()) -> Bool { emUso(registros, menos: nil, agora: agora) }
    private func trabalhar(_ pasta: String, _ registros: String, _ modo: Modo, _ fala: String, _ avisar: @escaping @MainActor (String) -> Void) async throws -> String {
        // Um pedido por vez em cada projeto; e não entra no meio de outra sessão do Claude Code que está escrevendo ali.
        let limite = Date().addingTimeInterval(1800); var avisei = false
        while ocupados.contains(pasta) || Self.emUso(registros, menos: sessoes[pasta]) {
            if !avisei { avisei = true; avisar("Esperando o Claude Code terminar o que está fazendo aí") }
            guard Date() < limite else { throw Erro("Desisti: outra sessão do Claude Code ficou meia hora trabalhando nesse projeto.") }; try await Task.sleep(for: .seconds(5))
        }
        ocupados.insert(pasta); defer { ocupados.remove(pasta) }
        if modo == .criar { _ = await Self.rodar("/usr/bin/git", ["init", "-q"], pasta) }
        let volta = await Self.guardarPonto(pasta), regras = Self.regras + (volta.map { "\n- Antes de você começar, o estado do projeto foi guardado em \($0). Se o dono pedir para desfazer, recupere dali só os arquivos que você mudou." } ?? "")
        var continuar = modo == .retomar ? Self.recente(registros).map { ["--resume", $0, "--fork-session"] } : sessoes[pasta].map { ["--resume", $0] }
        while true {
            let c = try Codigo(pasta: pasta, regras: regras, extra: continuar ?? [])
            do {
                let r = try await withTaskCancellationHandler { try await c.fazer(fala, limite: 3600, avisar) } onCancel: { c.matar() }
                sessoes[pasta] = r.sessao; salvar(); await atualizar(); return r.texto
            } catch Codigo.Falha.semSessao where continuar != nil { continuar = nil; sessoes[pasta] = nil } // a conversa antiga foi apagada: começa outra
        }
    }
    private func salvar() { try? JSONEncoder().encode(sessoes).write(to: arquivo, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: arquivo.path) }
    nonisolated static func conversas(_ registros: String) -> [(id: String, em: Date)] {
        guard !registros.isEmpty else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: registros), includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { $0.pathExtension == "jsonl" }
            .map { ($0.deletingPathExtension().lastPathComponent, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }.sorted { $0.em > $1.em }
    }
    nonisolated static func recente(_ registros: String) -> String? { conversas(registros).first?.id }
    nonisolated static func emUso(_ registros: String, menos: String?, agora: Date = Date()) -> Bool { conversas(registros).contains { $0.id != menos && agora.timeIntervalSince($0.em) < 60 } }
    /// Fotografa o projeto num ponto do git que não aparece no histórico nem mexe nos arquivos.
    nonisolated static func guardarPonto(_ pasta: String) async -> String? {
        guard FileManager.default.fileExists(atPath: pasta + "/.git"), await rodar("/usr/bin/git", ["rev-parse", "HEAD"], pasta) != nil else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        let ref = "refs/paraquedas/\(f.string(from: Date()))", indice = NSTemporaryDirectory() + "paraquedas-\(UUID().uuidString)"; defer { try? FileManager.default.removeItem(atPath: indice) }
        let e = ["GIT_INDEX_FILE": indice, "GIT_AUTHOR_NAME": "Paraquedas", "GIT_AUTHOR_EMAIL": "paraquedas@localhost", "GIT_COMMITTER_NAME": "Paraquedas", "GIT_COMMITTER_EMAIL": "paraquedas@localhost"]
        guard await rodar("/usr/bin/git", ["read-tree", "HEAD"], pasta, e) != nil, await rodar("/usr/bin/git", ["add", "-A"], pasta, e) != nil, let t = await rodar("/usr/bin/git", ["write-tree"], pasta, e),
              let c = await rodar("/usr/bin/git", ["commit-tree", t, "-p", "HEAD", "-m", "Antes do pedido por voz"], pasta, e), await rodar("/usr/bin/git", ["update-ref", ref, c], pasta) != nil else { return nil }
        return ref
    }
    nonisolated static func rodar(_ bin: String, _ a: [String], _ pasta: String, _ mais: [String: String] = [:]) async -> String? {
        await Task.detached { let p = Process(), s = Pipe(); p.executableURL = URL(fileURLWithPath: bin); p.arguments = a; p.currentDirectoryURL = URL(fileURLWithPath: pasta); p.environment = ProcessInfo.processInfo.environment.merging(mais) { $1 }; p.standardOutput = s; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }; let d = s.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return p.terminationStatus == 0 ? String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil }.value
    }
}

/// Uma rodada do Claude Code de verdade: com as instruções, memórias, skills e conectores do dono, dentro da pasta do projeto.
final class Codigo: @unchecked Sendable {
    enum Falha: Error { case semSessao }
    private let p = Process(), entrada = Pipe(), saida = Pipe()
    init(pasta: String, regras: String, extra: [String]) throws {
        guard let bin = Cerebro.claude else { throw Cerebro.Erro.semClaude }
        // "auto": executa sozinho e barra o que é destrutivo ou sai do pedido.
        p.executableURL = URL(fileURLWithPath: bin); p.currentDirectoryURL = URL(fileURLWithPath: pasta)
        p.arguments = ["-p", "--permission-mode", "auto", "--input-format", "text", "--output-format", "stream-json", "--verbose", "--append-system-prompt", regras] + extra
        // Um app aberto pelo Finder não herda o PATH do terminal: sem isto faltariam git, node, gh.
        var e = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") && !$0.key.hasPrefix("CLAUDE") }
        let casa = NSHomeDirectory(); e["PATH"] = ["\(casa)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", e["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        p.environment = e; p.standardInput = entrada; p.standardOutput = saida; p.standardError = FileHandle.nullDevice; try p.run()
    }
    func fazer(_ pedido: String, limite: Double, _ avisar: @escaping @MainActor (String) -> Void) async throws -> (texto: String, sessao: String) {
        try entrada.fileHandleForWriting.write(contentsOf: Data(pedido.utf8)); try entrada.fileHandleForWriting.close()
        let vigia = Task { try await Task.sleep(for: .seconds(limite)); self.matar() }; defer { vigia.cancel(); matar() }
        var viu = false
        for try await l in saida.fileHandleForReading.bytes.lines {
            guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any] else { continue }
            if o["type"] as? String == "assistant", let c = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] {
                viu = true; if let u = c.last(where: { $0["type"] as? String == "tool_use" }) { let s = Self.dizer(u["name"] as? String ?? "", u["input"] as? [String: Any] ?? [:]); await avisar(s) }
            }
            guard o["type"] as? String == "result" else { continue }
            guard let s = o["session_id"] as? String, let r = o["result"] as? String, o["is_error"] as? Bool != true else { if !viu { throw Falha.semSessao }; throw Cerebro.Erro.respostaInvalida }
            return (r.trimmingCharacters(in: .whitespacesAndNewlines), s)
        }
        try Task.checkCancellation(); if !viu { throw Falha.semSessao }; throw Cerebro.Erro.tempoEsgotado
    }
    static func dizer(_ n: String, _ i: [String: Any]) -> String {
        let f = ((i["file_path"] as? String ?? "") as NSString).lastPathComponent
        switch n { case "Edit", "Write", "NotebookEdit": return "Mudando \(f)"; case "Read": return "Lendo \(f)"; case "Bash": return (i["description"] as? String).map { "Comando: \($0.prefix(60))" } ?? "Rodando um comando"; case "Grep", "Glob": return "Procurando no projeto"; case "WebSearch", "WebFetch": return "Pesquisando"; default: return "Trabalhando" }
    }
    func matar() { if p.isRunning { p.terminate() } }
}
