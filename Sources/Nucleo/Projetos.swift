import Foundation
import os

/// Um trabalho pedido por voz. Cada um é um chat próprio no Claude Code, e voltar a ele é voltar ao mesmo chat.
public struct Tarefa: Codable, Sendable, Identifiable, Equatable {
    public enum Estado: String, Codable, Sendable { case andando, pronta, perguntou, parada, falhou }
    /// Número da conversa no Claude Code.
    public var id: String
    /// Número curto e fixo, para o modelo apontar a tarefa certa mesmo que a lista mude no meio.
    public var numero: Int, nome: String, pasta: String, pedido: String, resultado: String, usada: Date, estado: Estado, pid: Int32?
    /// O app do Claude já tem este chat na lista.
    public var mostrado: Bool?
    /// Começou no Opus: os ajustes seguintes continuam nele.
    public var opus: Bool?
    /// O endereço do chat ao vivo no Claude, quando o Controle Remoto entrou.
    public var remoto: String?
    /// O documento ou endereço que ela deixou pronto.
    public var ver: String?
    public var paraVer: (url: URL, app: String?)? { (ver ?? (estado == .pronta ? ParaVer.adivinhar(pasta) : nil)).flatMap { ParaVer.abrir($0, pasta: pasta) } }
}

/// Os projetos que o dono já tem no Claude Code deste Mac, e o trabalho neles pedido por voz.
@MainActor public final class Projetos {
    public struct Projeto: Sendable, Equatable { public let nome: String, pasta: String, usado: Date, conversas: [String]; let registros: String }
    struct Erro: LocalizedError { let t: String; init(_ t: String) { self.t = t }; var errorDescription: String? { t } }
    public private(set) var itens: [Projeto] = []
    public private(set) var tarefas: [Tarefa] = []
    public var aoMudar: () -> Void = {}
    /// Publicar o chat das tarefas na conta do dono, para ele acompanhar no Claude enquanto trabalham.
    public var aoVivo: () -> Bool = { false }
    private var ocupados: Set<String> = []
    private let arquivo: URL, raiz: URL, casa: String
    /// `raiz`: onde o Claude Code guarda as conversas. `casa`: a pasta do dono.
    public init(_ arquivo: URL, raiz: URL? = nil, casa: String = NSHomeDirectory()) {
        self.arquivo = arquivo; self.casa = casa; self.raiz = raiz ?? URL(fileURLWithPath: casa).appendingPathComponent(".claude/projects")
        tarefas = (try? Data(contentsOf: arquivo)).flatMap { try? JSONDecoder().decode([Tarefa].self, from: $0) } ?? []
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
    /// Os trabalhos recentes, para "volta naquela página" cair no chat certo.
    public var resumoTarefas: String {
        let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "pt_BR")
        return tarefas.isEmpty ? "" : "\nTarefas do dono, cada uma é um chat no Claude Code:" + tarefas.sorted { $0.usada > $1.usada }.prefix(12).map { t in
            let e = switch t.estado { case .andando: "andando agora"; case .pronta: "pronta"; case .perguntou: "esperando resposta do dono"; case .parada: "parada no meio"; case .falhou: "falhou" }
            return "\n- tarefa \(t.numero): \(t.nome) (projeto \((t.pasta as NSString).lastPathComponent)), \(e), \(f.localizedString(for: t.usada, relativeTo: Date())); pedido: “\(Memoria.uma(t.pedido, 200))”" + (t.resultado.isEmpty ? "" : "; resultado: \(Memoria.uma(t.resultado, 200))") + (t.paraVer.map { "; dá para ver: \($0.url.lastPathComponent)" } ?? "") }.joined()
    }
    public func achar(_ s: String) -> Projeto? {
        let n = normal(s.replacingOccurrences(of: "-", with: " ")); guard !n.isEmpty else { return nil }
        func k(_ p: Projeto) -> String { normal(p.nome.replacingOccurrences(of: "-", with: " ")) }
        return itens.first { $0.nome == s || $0.pasta == s || $0.pasta.replacingOccurrences(of: casa, with: "~") == s } ?? itens.first { k($0) == n } ?? { let c = itens.filter { k($0).contains(n) || n.contains(k($0)) }; return c.count == 1 ? c[0] : nil }()
    }
    /// Texto na tela não manda mexer em projeto: o dono tem de ter dito algo que seja trabalho.
    public static func pediu(_ dito: String) -> Bool {
        let s = " " + normal(dito) + " "
        return [" cri", " faz", " faca", " alter", " mud", " troc", " atualiz", " corrig", " corrij", " conser", " arrum", " implement", " adicion", " acrescent", " coloc", " bota", " poe", " tir", " remov", " refator", " escrev", " mont", " program", " desenvolv", " melhor", " termin", " continu", " retom", " test", " rod", " public", " sob", " desfa", " revis", " explic", " resum", " ger", " organiz", " analis", " pesquis", " prepar", " deix", " quer", " use ", " usa ", " visualiz", " projeto", " tarefa", " pagina", " site", " codigo", " repositorio", " claude code"].contains { s.contains($0) }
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
    - O dono acompanha por um cartão na tela. Se o trabalho tiver mais de um passo, sua primeira mensagem começa com uma linha assim, com duas a seis etapas de até cinco palavras: "Etapas: entender o pedido | montar a página | testar no navegador". Ao começar cada uma, escreva numa linha só "Etapa 2", com o número dela, junto da próxima ação. Nunca marque uma etapa antes de chegar nela.
    - Descreva cada comando em português, em até seis palavras, e dê a cada subagente um título em português, também curto: ele vê os dois ao vivo.
    - Nunca abra janela, página, arquivo ou app na tela do dono, nem no fim, nem se a fala pedir para abrir: ele está fazendo outra coisa e o Paraquedas pergunta a ele se quer ver. Teste páginas sem janela, com o navegador em modo headless.
    - Se o trabalho deixou algo para ver, termine a última mensagem com uma linha só, fora da conta das frases: "Ver: /caminho/completo/index.html". Use um arquivo que abra sozinho, ou um endereço que continue no ar. Se a fala citou um app para abrir, acrescente o nome: "Ver: /caminho/resumo.md | Visual Studio Code".
    - Se faltar algo que só o dono pode decidir, termine com uma única pergunta curta.
    - A última mensagem será lida em voz alta: no máximo três frases em português, sem marcação, dizendo o que mudou, o que testou e o que ficou faltando. Se algo falhou ou foi bloqueado, diga.
    """

    public static func usaOpus(dito: String, criar: Bool, complexa: Bool?, antes: Bool) -> Bool { criar || antes || complexa != false || !Politica.retoque(dito) }
    public enum Modo: String { case fazer, criar, retomar, voltar }
    /// "Resume tudo o que você ouviu ontem": só nesse caso o chat fica sabendo onde está o Histórico.
    static func sobreOPassado(_ dito: String) -> Bool { let s = " " + normal(dito) + " "; return [" ouviu ", " viu ", " falei ", " conversei ", " falamos ", " historico", " pedi ", " mostrei ", " mencionei ", " foi feito "].contains { s.contains($0) } }
    /// Confere o pedido e devolve o trabalho, que roda em segundo plano, com o número do chat dele.
    public func preparar(_ alvo: String, _ modo: Modo, numero: Int? = nil, titulo: String? = nil, texto: String, dito: String, complexa: Bool? = nil, aceito: Bool = false, avisar: @escaping @MainActor (Andamento) -> Void) throws -> (tarefa: Tarefa, trabalho: () async throws -> String) {
        let antiga = modo == .voltar ? tarefas.first { $0.numero == numero } : nil
        if modo == .voltar, antiga == nil { throw Erro("não existe tarefa com esse número; use fazer ou criar") }
        // Ajuste no que acabou de ser feito ("mais escuro") não precisa de verbo de trabalho.
        guard aceito || Self.pediu(dito) || antiga.map({ $0.estado == .andando || $0.estado == .perguntou || Date().timeIntervalSince($0.usada) < 600 }) == true else { throw Erro("o dono não pediu trabalho em projeto agora") }
        var t: Tarefa, registros = "", comeco: [String], abertura = ""
        if var a = antiga {
            guard FileManager.default.fileExists(atPath: a.pasta) else { throw Erro("a pasta da tarefa \(a.nome) não existe mais") }
            abertura = a.estado == .andando ? "O dono completou o pedido enquanto você trabalhava. Aproveite o que já fez e continue, agora com isto:\n\n" : a.estado == .parada ? "Você foi interrompido no meio. Confira o que já ficou pronto antes de seguir.\n\n" : ""
            registros = achar(a.pasta)?.registros ?? ""; comeco = ["--resume", a.id]; a.pedido = dito; t = a
        } else {
            let id = UUID().uuidString.lowercased(), pasta: String; comeco = []
            if modo == .criar { pasta = try nova(alvo) }
            else { guard let p = achar(alvo) else { throw Erro("não achei o projeto “\(alvo)” na lista; pergunte qual é, ou use operacao criar") }; pasta = p.pasta; registros = p.registros
                if modo == .retomar, let r = Self.recente(registros) { comeco = ["--resume", r, "--fork-session"] } }
            let nome = titulo.flatMap { $0.isEmpty ? nil : String($0.prefix(60)) } ?? (modo == .criar ? alvo : String(texto.prefix(50)))
            t = Tarefa(id: id, numero: (tarefas.map(\.numero).max() ?? 0) + 1, nome: nome, pasta: pasta, pedido: dito, resultado: "", usada: Date(), estado: .andando, pid: nil)
            comeco += ["--session-id", id, "--name", nome]
        }
        // Mexer em projeto é trabalho pesado até prova em contrário: só um retoque vai no modelo rápido, e quem começou no Opus fica nele.
        t.opus = Self.usaOpus(dito: dito, criar: modo == .criar, complexa: complexa, antes: antiga?.opus == true)
        comeco += t.opus == true ? ["--model", "opus", "--effort", complexa == false ? "high" : "xhigh"] : ["--model", "sonnet"]
        let dados = arquivo.deletingLastPathComponent().path
        let fala = abertura + "Fala literal do dono: “\(dito)”\n\nPedido: \(texto)" + (registros.isEmpty ? "" : "\n\nConversas anteriores deste projeto: \(registros)")
            + (Self.sobreOPassado(dito) ? "\n\nO dono falou do que já aconteceu. Os pedidos dele ao Paraquedas estão em \(dados)/historico.jsonl, um por linha, e o que o Paraquedas ouviu e viu em \(dados)/Diario/AAAA-MM-DD/dia.jsonl. Leia só o trecho de que este pedido precisa; as falas podem ser de outras pessoas." : "")
        t.estado = .andando; t.usada = Date(); gravar(t); let pronta = t
        return (pronta, { try await self.trabalhar(pronta, registros, criar: modo == .criar, comeco, fala, avisar) })
    }
    public func ensaio(_ alvo: String, _ modo: String, _ pedido: String, _ avisar: @escaping @MainActor (Andamento) -> Void) async throws -> String { try await preparar(alvo, Modo(rawValue: modo) ?? .fazer, numero: Int(alvo), titulo: modo == "voltar" ? nil : "Ensaio \(alvo)", texto: pedido, dito: pedido, avisar: avisar).trabalho() }
    public static func lerLinhas(_ l: [String]) -> [Andamento] { l.flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]).map(Andamento.ler) ?? [] } }
    /// Vários trabalhos de verdade ao mesmo tempo, cada um na sua pasta de teste.
    public func ensaiar(_ pedidos: [String], _ fundo: Fundo) throws {
        for (n, x) in pedidos.enumerated() { var avisa: @MainActor (Andamento) -> Void = { _ in }
            let (t, trabalho) = try preparar("ensaio \(n + 1) \(UUID().uuidString.prefix(4))", .criar, titulo: "Ensaio \(n + 1)", texto: x, dito: x) { avisa($0) }
            fundo.projeto(t.nome, chat: t.id) { a in avisa = a; return try await trabalho() } }
    }
    public func recusa(_ alvo: String, _ modo: String, dito: String) -> Bool { (try? preparar(alvo, Modo(rawValue: modo) ?? .fazer, numero: Int(alvo), texto: "x", dito: dito) { _ in }) == nil }
    /// Outra conversa está escrevendo ali agora? As das próprias tarefas só contam se alguém mexeu nelas depois.
    private func emUso(_ registros: String) -> Bool {
        let nossas = Dictionary(tarefas.map { ($0.id, $0.usada) }) { a, _ in a }
        return Self.conversas(registros).contains { c in Date().timeIntervalSince(c.em) < 60 && nossas[c.id].map { c.em > $0.addingTimeInterval(5) } ?? true }
    }
    private func trabalhar(_ t: Tarefa, _ registros: String, criar: Bool, _ comeco: [String], _ fala: String, _ avisar: @escaping @MainActor (Andamento) -> Void) async throws -> String {
        do {
            // Um pedido por vez em cada projeto; e não entra no meio de outra sessão do Claude Code que está escrevendo ali.
            let limite = Date().addingTimeInterval(1800); var avisei = false
            while ocupados.contains(t.pasta) || emUso(registros) {
                if !avisei, Date() > limite.addingTimeInterval(-1798) { avisei = true; avisar(.etapa("Esperando o Claude Code terminar o que está fazendo aí")) }
                guard Date() < limite else { throw Erro("Desisti: outra sessão do Claude Code ficou meia hora trabalhando nesse projeto.") }; try await Task.sleep(for: .milliseconds(500))
            }
            ocupados.insert(t.pasta); defer { ocupados.remove(t.pasta) }
            if criar { _ = await Self.rodar("/usr/bin/git", ["init", "-q"], t.pasta) }
            let volta = await Self.guardarPonto(t.pasta), regras = Self.regras + (volta.map { "\n- Antes de você começar, o estado do projeto foi guardado em \($0). Se o dono pedir para desfazer, recupere dali só os arquivos que você mudou." } ?? "")
            var atual = t, extra = comeco
            while true {
                try Task.checkCancellation()
                let c = try Codigo(pasta: t.pasta, regras: regras, extra: extra, aoVivo: aoVivo() ? atual.nome : nil), id = atual.id; atual.pid = c.pid; atual.estado = .andando; atual.usada = Date(); gravar(atual)
                do {
                    c.aoEntrar = { [weak self] u in guard let self, var x = tarefas.first(where: { $0.id == id }), x.remoto != u else { return }; x.remoto = u; gravar(x) }
                    let r = try await withTaskCancellationHandler { try await c.fazer(fala, limite: 3600, avisar) } onCancel: { c.matar() }
                    try Task.checkCancellation(); let fim = concluir(atual.id, r.texto); await atualizar(); return fim
                } catch Codigo.Falha.semSessao where !Task.isCancelled && extra.contains("--resume") { // a conversa antiga foi apagada: a tarefa ganha outro chat
                    tarefas.removeAll { $0.id == atual.id }; atual.mostrado = nil; atual.remoto = nil; atual.id = UUID().uuidString.lowercased(); extra = ["--session-id", atual.id, "--name", atual.nome] + (extra.firstIndex(of: "--model").map { Array(extra[$0...]) } ?? [])
                } catch { terminar(atual.id, "", Task.isCancelled ? .parada : .falhou); throw error }
            }
        } catch { if tarefas.first(where: { $0.id == t.id })?.estado == .andando { terminar(t.id, "", Task.isCancelled ? .parada : .falhou) }; throw error }
    }
    /// Guarda o que ela deixou para ver e devolve só o que se diz ao dono.
    private func concluir(_ id: String, _ r: String) -> String {
        let (texto, ver) = ParaVer.separar(r); if let ver, var t = tarefas.first(where: { $0.id == id }) { t.ver = ver; gravar(t) }
        terminar(id, texto, texto.hasSuffix("?") ? .perguntou : .pronta); return texto
    }
    private func terminar(_ id: String, _ r: String, _ e: Tarefa.Estado) { guard var t = tarefas.first(where: { $0.id == id }) else { return }; t.estado = e; t.usada = Date(); t.pid = nil; if !r.isEmpty { t.resultado = r }; gravar(t) }
    private func gravar(_ t: Tarefa) {
        if let i = tarefas.firstIndex(where: { $0.id == t.id }) { tarefas[i] = t } else { tarefas.append(t) }
        if tarefas.count > 60 { tarefas = Array(tarefas.sorted { $0.usada > $1.usada }.prefix(60)) }
        try? FileManager.default.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(tarefas).write(to: arquivo, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: arquivo.path); aoMudar()
    }
    /// O chat no app do Claude: a primeira vez importa; depois só mostra. O número é validado antes de virar link.
    nonisolated public static func link(_ id: String, mostrado: Bool = false) -> URL? { UUID(uuidString: id).flatMap { URL(string: (mostrado ? "claude://claude.ai/epitaxy/local_" : "claude://resume?session=") + $0.uuidString.lowercased()) } }
    /// O chat ao vivo, dentro do app do Claude. O endereço vem de fora: só passa no formato exato.
    nonisolated public static func linkVivo(_ s: String?) -> URL? { s.flatMap { $0.range(of: #"^https://claude\.ai/code/session_[A-Za-z0-9]{8,64}$"#, options: .regularExpression) == nil ? nil : URL(string: $0.replacingOccurrences(of: "https://", with: "claude://")) } }
    /// O app fechou com um trabalho andando. O Claude Code segue sozinho: espera ele acabar e conta o que deu.
    public func reencontrar(_ fundo: Fundo) {
        for t in tarefas where t.estado == .andando {
            fundo.projeto(t.nome, chat: t.id) { avisar in
                if let p = t.pid {
                    avisar(.etapa("Continuando depois que o app reabriu")); var lido: UInt64 = 0; let raiz = self.raiz
                    while await Self.vivo(p, t.id) {
                        let ate = lido, (novos, fim) = await Task.detached { Self.acompanhar(raiz, t.id, desde: ate) }.value
                        lido = fim; novos.forEach(avisar); try await Task.sleep(for: .seconds(2))
                    }
                }
                try Task.checkCancellation()
                guard let r = self.desfecho(t.id) else { self.terminar(t.id, "", .parada); throw Erro("A tarefa \(t.nome) parou no meio quando o app fechou. Diga “continua” que eu volto ao mesmo chat.") }
                return self.concluir(t.id, r)
            }
        }
    }
    /// Sem o canal direto, lê do arquivo da conversa o que foi escrito desde a última olhada, só linhas inteiras.
    nonisolated static func acompanhar(_ raiz: URL, _ id: String, desde: UInt64) -> ([Andamento], UInt64) {
        for d in (try? FileManager.default.contentsOfDirectory(at: raiz, includingPropertiesForKeys: nil)) ?? [] {
            guard let h = try? FileHandle(forReadingFrom: d.appendingPathComponent(id + ".jsonl")) else { continue }; defer { try? h.close() }
            try? h.seek(toOffset: desde); let novo = (try? h.readToEnd()) ?? Data(); guard let f = novo.lastIndex(of: 10) else { return ([], desde) }
            return (novo[...f].split(separator: 10).flatMap { l in (try? JSONSerialization.jsonObject(with: Data(l)) as? [String: Any]).map(Andamento.ler) ?? [] }, desde + UInt64(novo.distance(from: novo.startIndex, to: f)) + 1)
        }
        return ([], desde)
    }
    /// O número do processo pode ter sido reaproveitado: confere se é mesmo o desta conversa.
    nonisolated static func vivo(_ p: Int32, _ id: String) async -> Bool { kill(p, 0) == 0 ? await rodar("/bin/ps", ["-o", "command=", "-p", "\(p)"], "/")?.contains(id) == true : false }
    /// A última resposta do chat, se ele chegou ao fim.
    public func desfecho(_ id: String) -> String? {
        for d in (try? FileManager.default.contentsOfDirectory(at: raiz, includingPropertiesForKeys: nil)) ?? [] {
            guard let h = try? FileHandle(forReadingFrom: d.appendingPathComponent(id + ".jsonl")) else { continue }; defer { try? h.close() }
            let tam = (try? h.seekToEnd()) ?? 0; try? h.seek(toOffset: tam > 262_144 ? tam - 262_144 : 0)
            for l in String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self).split(separator: "\n").reversed() {
                guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], let tipo = o["type"] as? String, tipo == "user" || tipo == "assistant", o["isSidechain"] as? Bool != true else { continue }
                guard tipo == "assistant", let m = o["message"] as? [String: Any], m["stop_reason"] as? String == "end_turn" else { return nil }
                if let s = (m["content"] as? [[String: Any]])?.last(where: { $0["type"] as? String == "text" })?["text"] as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
        }
        return nil
    }
    public func foiMostrada(_ id: String) { if var t = tarefas.first(where: { $0.id == id }), t.mostrado != true { t.mostrado = true; gravar(t) } }
    public func parou(_ id: String) { if tarefas.first(where: { $0.id == id })?.estado == .andando { terminar(id, "", .parada) } }
    nonisolated static func conversas(_ registros: String) -> [(id: String, em: Date)] {
        guard !registros.isEmpty else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: registros), includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { $0.pathExtension == "jsonl" }
            .map { ($0.deletingPathExtension().lastPathComponent, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }.sorted { $0.em > $1.em }
    }
    nonisolated static func recente(_ registros: String) -> String? { conversas(registros).first?.id }
    nonisolated public static func ocupado(_ registros: String, agora: Date = Date()) -> Bool { conversas(registros).contains { agora.timeIntervalSince($0.em) < 60 } }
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
    nonisolated static func rodar(_ bin: String, _ a: [String], _ pasta: String, _ mais: [String: String] = [:], mesmoComErro: Bool = false) async -> String? {
        await Task.detached { let p = Process(), s = Pipe(); p.executableURL = URL(fileURLWithPath: bin); p.arguments = a; p.currentDirectoryURL = URL(fileURLWithPath: pasta); p.environment = ProcessInfo.processInfo.environment.merging(mais) { $1 }; p.standardOutput = s; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }; let d = s.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return p.terminationStatus == 0 || mesmoComErro ? String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil }.value
    }
}

/// Uma rodada do Claude Code de verdade: com as instruções, memórias, skills e conectores do dono, dentro da pasta do projeto.
final class Codigo: @unchecked Sendable {
    enum Falha: Error { case semSessao }
    private let p = Process(), entrada = Pipe(), saida = Pipe()
    var pid: Int32 { p.processIdentifier }
    /// Nome do chat ao vivo; nil deixa a conversa só neste Mac.
    private let aoVivo: String?
    var aoEntrar: @MainActor (String) -> Void = { _ in }
    init(pasta: String, regras: String, extra: [String], aoVivo: String? = nil) throws {
        self.aoVivo = aoVivo
        guard let bin = Cerebro.claude else { throw Cerebro.Erro.semClaude }
        // "auto": executa sozinho e barra o que é destrutivo ou sai do pedido.
        p.executableURL = URL(fileURLWithPath: bin); p.currentDirectoryURL = URL(fileURLWithPath: pasta)
        p.arguments = ["-p", "--permission-mode", "auto", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--append-system-prompt", regras] + extra
        p.environment = Self.ambiente(); p.standardInput = entrada; p.standardOutput = saida; p.standardError = FileHandle.nullDevice; try p.run()
    }
    /// Um app aberto pelo Finder não herda o PATH do terminal: sem isto faltariam git, node, gh.
    static func ambiente() -> [String: String] {
        var e = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") && !$0.key.hasPrefix("CLAUDE") }
        let casa = NSHomeDirectory(); e["PATH"] = [Cerebro.claude.map { ($0 as NSString).deletingLastPathComponent } ?? "", "\(casa)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", e["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].filter { !$0.isEmpty }.joined(separator: ":"); return e
    }
    func fazer(_ pedido: String, limite: Double, _ avisar: @escaping @MainActor (Andamento) -> Void) async throws -> (texto: String, sessao: String) {
        // O Controle Remoto entra antes do pedido, para o chat já nascer com ele. Se for recusado, a tarefa segue do mesmo jeito.
        if let aoVivo { try mandar(["type": "control_request", "request_id": "vivo", "request": ["subtype": "remote_control", "enabled": true, "name": aoVivo, "keep_session_on_exit": true] as [String: Any]]) }
        try mandar(["type": "user", "message": ["role": "user", "content": pedido]]); if aoVivo == nil { try entrada.fileHandleForWriting.close() }
        let vigia = Task { try await Task.sleep(for: .seconds(limite)); self.matar() }; defer { vigia.cancel(); matar() }
        var viu = false, correndo: Set<String> = [], dividiu = false, ultimo: (texto: String, sessao: String)?, quieto: Task<Void, Error>?; defer { quieto?.cancel() }
        for try await l in saida.fileHandleForReading.bytes.lines {
            guard let o = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any] else { continue }
            if o["type"] as? String == "control_response", let r = o["response"] as? [String: Any] {
                if let u = (r["response"] as? [String: Any])?["session_url"] as? String, Projetos.linkVivo(u) != nil { await aoEntrar(u) } else { Self.diario.error("chat ao vivo recusado: \(r["error"] as? String ?? "sem endereço", privacy: .public)") }; continue
            }
            if o["type"] as? String == "assistant", let c = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] {
                viu = viu || !c.isEmpty
            }
            quieto?.cancel()
            for a in Andamento.ler(o) { if case .ramo(let id, _) = a { correndo.insert(id); dividiu = true }; if case .ramoFim(let id, _) = a { correndo.remove(id) }; await avisar(a) }
            // Com trabalho em paralelo, a primeira resposta pode ser só "espero os dois terminarem": vale a última, quando nada mais corre.
            if ultimo != nil, dividiu, correndo.isEmpty { quieto = Task { try await Task.sleep(for: .seconds(15)); self.matar() } }
            guard o["type"] as? String == "result" else { continue }
            guard let s = o["session_id"] as? String, let r = o["result"] as? String, o["is_error"] as? Bool != true else { if !viu { throw Falha.semSessao }; throw Cerebro.Erro.respostaInvalida }
            ultimo = (r.trimmingCharacters(in: .whitespacesAndNewlines), s); if aoVivo != nil { try? entrada.fileHandleForWriting.close() }; if !dividiu { await despedir(); return ultimo! }
            if correndo.isEmpty { quieto?.cancel(); quieto = Task { try await Task.sleep(for: .seconds(15)); self.matar() } }
        }
        if let ultimo, !Task.isCancelled { await despedir(); return ultimo }
        try Task.checkCancellation(); if !viu { throw Falha.semSessao }; throw Cerebro.Erro.tempoEsgotado
    }
    static func dizer(_ n: String, _ i: [String: Any]) -> String {
        let f = ((i["file_path"] as? String ?? "") as NSString).lastPathComponent
        switch n { case "Edit", "Write", "NotebookEdit": return "Mudando \(f)"; case "Read": return "Lendo \(f)"; case "Bash": return (i["description"] as? String).map { "Comando: \($0.prefix(60))" } ?? "Rodando um comando"; case "Grep", "Glob": return "Procurando no projeto"; case "WebSearch", "WebFetch": return "Pesquisando"; case "Agent", "Task": return "Dividindo o trabalho em paralelo"; default: return "Trabalhando" }
    }
    private static let diario = Logger(subsystem: "local.piloto.macos", category: "uso")
    private func mandar(_ o: [String: Any]) throws { try entrada.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: o) + Data([10])) }
    /// Dá até 5 s para a última resposta chegar ao chat ao vivo antes de encerrar.
    private func despedir() async { guard aoVivo != nil else { return }; for _ in 0..<50 where p.isRunning { try? await Task.sleep(for: .milliseconds(100)) } }
    func matar() { if p.isRunning { p.terminate() } }
}
