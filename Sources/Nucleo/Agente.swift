import AppKit
import ApplicationServices

public struct Passo: Decodable, Sendable { public var acao: String, id: Int?, x: Double?, y: Double?, alvo: String?, texto: String?, tecla: String?, para_id: Int?, x2: Double?, y2: Double?, vezes: Int? }
struct Plano: Decodable { var passos: [Passo] }

/// `porVoz`: envio de mensagem, que o dono pode confirmar dizendo "pode enviar". O resto exige clique.
public struct Confirmacao: Sendable { public let texto: String, porVoz: Bool }

/// Vê a janela, age, olha de novo. Só termina quando a tela mostra o resultado.
@MainActor public final class Agente {
    public struct Resultado: Sendable { public let feito: Bool, texto: String, turnos: Int, primeiraAcao: Double?, total: Double }
    private var prompt: String
    private let modelo: String
    private var pronta: Sessao?
    /// Avisa onde agiu (texto nil) ou para onde apontar. Coordenadas com origem no alto da tela.
    public var aoMirar: (CGRect, String?) -> Void = { _, _ in }
    public init(prompt: String, modelo: String = "sonnet") { self.prompt = prompt; self.modelo = modelo }
    public func aquecer() { if pronta?.viva != true { pronta = try? Sessao(prompt: prompt, modelo: modelo) } }
    /// Instruções do dono mudaram: a sessão pronta com o texto antigo não serve mais.
    public func ajustar(_ novo: String) { if novo != prompt { prompt = novo; pronta?.matar(); pronta = nil; aquecer() } }
    public func encerrar() { pronta?.matar(); pronta = nil }

    /// `dito` é só a fala do dono, sem o contexto anterior: é ela que autoriza. `pidFixo` prende o agente a um app; sem ele, segue a janela em foco.
    public func cumprir(_ pedido: String, dito: String? = nil, pidFixo: pid_t? = nil, telaPronta: Tela? = nil, maxTurnos: Int = 10, aviso: (String) -> Void = { _ in }, antesDeEnviar: () async -> Void = {},
                        confirmar: (Confirmacao) async -> Bool) async throws -> Resultado {
        let t0 = Date(); aquecer()
        guard let s = pronta else { throw Cerebro.Erro.semClaude }
        pronta = nil; defer { s.matar(); aquecer() }
        var primeira: Double?, nota = "", ditado: [String] = [], barra = false, painel: pid_t?, acionados: Set<String> = []
        for turno in 1...maxTurnos {
            try Task.checkCancellation()
            if let p = painel, (Maos.attr(AXUIElementCreateApplication(p), kAXWindowsAttribute) as? [AXUIElement])?.isEmpty != false { painel = nil } // o painel do sistema fechou
            guard let pid = painel ?? pidFixo ?? NSWorkspace.shared.frontmostApplication?.processIdentifier else { throw Olhos.Erro.semJanela }
            var tela: Tela?
            do { if turno == 1, let t = telaPronta, t.pid == pid { tela = t } else { tela = try await Olhos.olhar(pid: pid) } } catch Olhos.Erro.semJanela { nota += " Não há janela em foco." }
            var bloco: [[String: Any]] = []
            if let tela { bloco.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": tela.jpeg.base64EncodedString()]]) }
            bloco.append(["type": "text", "text": (turno == 1 ? "Pedido do dono: \(pedido)\n" : "") + (nota.isEmpty ? "" : "Resultado dos passos:\(nota)\n")
                + (tela.map { "App: \($0.app) | Janela: \($0.titulo)\nElementos (id papel \"nome\" (x,y)):\n\($0.lista)" } ?? "") + (turno == 1 ? Alcance.resumo(pid) : "")])
            let r = try await s.trocar(bloco, limite: 25)
            try Task.checkCancellation()
            guard let a = r.firstIndex(of: "{"), let b = r.lastIndex(of: "}"), a < b,
                  let plano = try? JSONDecoder().decode(Plano.self, from: Data(r[a...b].utf8)), !plano.passos.isEmpty else { nota = " formato inválido; responda só com o JSON."; continue }
            nota = ""
            for (n, p) in plano.passos.prefix(8).enumerated() {
                try Task.checkCancellation()
                if p.acao == "concluido" {
                    // Não aceita "pronto" no mesmo turno em que agiu: precisa ver o efeito.
                    if n > 0 { nota += " ainda não concluído: confira a tela."; break }
                    return Resultado(feito: true, texto: p.texto ?? "Pronto", turnos: turno, primeiraAcao: primeira, total: Date().timeIntervalSince(t0))
                }
                if p.acao == "impossivel" { return Resultado(feito: false, texto: p.texto ?? "Não consegui", turnos: turno, primeiraAcao: primeira, total: Date().timeIntervalSince(t0)) }
                if p.acao == "apontar" {
                    guard let q = quadroDe(p, tela) else { nota += " \(n + 1): não achei esse ponto."; break }
                    let t = p.texto ?? "É aqui"; aoMirar(q, t)
                    return Resultado(feito: true, texto: t, turnos: turno, primeiraAcao: Date().timeIntervalSince(t0), total: Date().timeIntervalSince(t0))
                }
                // Um botão aceito pelo macOS nunca é apertado de novo sozinho: repetir pode enviar ou criar duas vezes.
                let botao = p.acao == "clicar" ? tela?.elementos.first { $0.id == p.id && ["botão", "menu", "caixa", "chave"].contains($0.papel) } : nil
                let chave = botao.map { "\(pid)|\(tela?.titulo ?? "")|\($0.papel)|\($0.nome)|\(Int($0.quadro.midX - (tela?.janela.minX ?? 0))),\(Int($0.quadro.midY - (tela?.janela.minY ?? 0)))" }
                if let chave, acionados.contains(chave) { nota += " \(n + 1): não repeti; o macOS já aceitou esse clique. Se era só isso, conclua."; break }
                do {
                    if let motivo = risco(p, tela, pid, dito ?? pedido, ditado, barra: barra) {
                        guard await confirmar(motivo) else { nota += " \(n + 1): o dono recusou."; break }
                    }
                    // Envio sem pergunta: se o dono voltou a falar, espera; um pedido novo cancela este.
                    if risco(p, tela, pid, dito ?? pedido, ditado, barra: barra, livre: false)?.porVoz == true { await antesDeEnviar(); try Task.checkCancellation() }
                    aviso(Self.dizer(p, tela))
                    if p.acao == "sistema" { painel = try await Alcance.barra(p.alvo ?? "") } else { try await executar(p, tela, pid) }
                    if ["abrir_app", "dock", "menu"].contains(p.acao) { painel = nil }
                    if p.acao == "clicar", let q = quadroDe(p, tela) { aoMirar(q, nil) }
                    if p.acao == "digitar" { ditado.append(p.texto ?? "") }
                    // cmd+t e cmd+l põem o cursor na barra de endereço; cmd+f, na busca. Um clique ou Return encerra isso.
                    if p.acao == "tecla" { let k = (p.tecla ?? "").lowercased().replacingOccurrences(of: " ", with: ""); if ["cmd+t", "cmd+l", "cmd+f", "cmd+k"].contains(k) { barra = true } else if k.hasSuffix("return") || k.hasSuffix("enter") { barra = false } }
                    if p.acao == "clicar" || p.acao == "abrir_app" { barra = false }
                    if let chave { acionados.insert(chave) }
                    if primeira == nil { primeira = Date().timeIntervalSince(t0) }
                    nota += " \(n + 1): feito."
                } catch is CancellationError { throw CancellationError() } catch { nota += " \(n + 1): falhou, \(error.localizedDescription)."; break }
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        return Resultado(feito: false, texto: "Parei: muitos passos sem chegar ao resultado", turnos: maxTurnos, primeiraAcao: primeira, total: Date().timeIntervalSince(t0))
    }

    func quadroDe(_ p: Passo, _ t: Tela?) -> CGRect? {
        if let id = p.id { return t?.elementos.first { $0.id == id }.map { Olhos.quadro($0.ax) ?? $0.quadro } }
        guard let t, let x = p.x, let y = p.y else { return nil }
        return CGRect(x: t.janela.minX + x / t.escala - 18, y: t.janela.minY + y / t.escala - 18, width: 36, height: 36)
    }
    /// O passo, dito para gente.
    static func dizer(_ p: Passo, _ t: Tela?) -> String {
        let nome = t?.elementos.first { $0.id == p.id }.map(\.nome).flatMap { $0.isEmpty ? nil : $0 } ?? p.alvo ?? ""
        let curto = nome.count > 40 ? nome.prefix(40) + "…" : nome
        switch p.acao {
        case "clicar": return curto.isEmpty ? "Clicando" : "Clicando em \(curto)"
        case "menu": return "Menu \(p.alvo ?? "")"
        case "dock": return "Dock: \(p.alvo ?? "")" + ((p.texto ?? "").isEmpty ? "" : ", \(Alcance.caminho(p.texto!).last ?? "")")
        case "sistema": return "Abrindo \(p.alvo ?? "") na barra de menus"
        case "contexto": return "Botão direito: \(p.texto ?? "")"
        case "arrastar": return "Arrastando \(curto)"
        case "digitar": let x = p.texto ?? ""; return "Digitando “\(x.count > 60 ? x.prefix(60) + "…" : x)”"
        case "tecla":
            switch (p.tecla ?? "").lowercased() { case "cmd+t": return "Abrindo uma aba"; case "return", "enter": return "Confirmando"; case "cmd+a": return "Selecionando tudo"; case "cmd+l": return "Indo à barra de endereço"; default: return "Apertando \(p.tecla ?? "")" }
        case "rolar": return normal(p.alvo ?? "").contains("cima") ? "Subindo a página" : "Descendo a página"
        case "abrir_app": return "Abrindo \(p.alvo ?? "")"
        case "fechar_app": return "Fechando \(p.alvo ?? "")"
        case "volume": return "Ajustando o volume"
        case "esperar": return "Esperando carregar"
        default: return "Trabalhando"
        }
    }

    static let conversas = ["net.whatsapp.WhatsApp", "com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "ru.keepcoder.Telegram", "org.telegram.desktop", "com.microsoft.teams2", "com.hnc.Discord"]
    static let correios = ["com.apple.mail", "com.microsoft.Outlook"]
    static let terminais = ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty"]
    /// Pergunta só quando o passo arriscado não estava no que o dono pediu.
    func risco(_ p: Passo, _ t: Tela?, _ pid: pid_t, _ dito: String, _ ditado: [String], barra: Bool = false, livre: Bool = true) -> Confirmacao? {
        // Tela com cara de pagamento nunca é confirmada por voz.
        // Em app de conversa, "pix" ou "comprar" costuma ser só texto de mensagem; ali vale o nome do próprio botão.
        let app = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        let pagamento = Self.conversas.contains(app) ? false
            : t?.elementos.contains { ["botão", "link"].contains($0.papel) && $0.nome.split(separator: " ").count <= 4 && Politica.falaDePagamento($0.nome) } ?? true
        let titulo = normal(t?.titulo ?? ""), email = Self.correios.contains(app) || titulo.contains("gmail") || titulo.contains("outlook")
        // Escreveu a mensagem, envia. Só não vale para e-mail, pagamento ou se o dono disse para não enviar.
        let enviaJa = livre && !ditado.isEmpty && !pagamento && !email && !Politica.negouEnvio(dito, ditado: ditado)
        let digitado = ditado.last ?? ""
        let pediuEnvio = !pagamento && Politica.disse(dito, ["envi", "mand", "send"], ditado: ditado)
        let envio = digitado.isEmpty ? "Enviar em “\(t?.titulo ?? "")”?" : "Enviar “\(digitado.prefix(60))”?"
        switch p.acao {
        case "menu", "dock", "contexto":
            // Dentro de um menu, o que vale é a opção final.
            let final = Alcance.caminho((p.acao == "menu" ? p.alvo : p.texto) ?? "").last ?? ""
            guard Politica.textoPerigoso(final), !(livre && Politica.jaPediu(dito, botao: final, ditado: ditado)) else { return nil }
            return Confirmacao(texto: "Posso escolher “\(final)”?", porVoz: false)
        case "clicar":
            // O nome real do elemento vale mais do que o nome que o modelo deu.
            var nomes = [p.alvo ?? ""]
            if let id = p.id, let e = t?.elementos.first(where: { $0.id == id }) { nomes.append(e.nome) }
            if let t, let x = p.x, let y = p.y {
                let c = CGPoint(x: t.janela.minX + x / t.escala, y: t.janela.minY + y / t.escala)
                nomes += t.elementos.filter { $0.papel != "linha" && $0.quadro.contains(c) && $0.quadro.width < 400 }.map(\.nome)
            }
            let ruins = nomes.filter(Politica.textoPerigoso)
            guard !ruins.isEmpty else { return nil }
            if enviaJa, ruins.allSatisfy(Politica.soEnvio), !ruins.contains(where: Politica.falaDePagamento) { return nil }
            if livre, !pagamento, ruins.allSatisfy({ Politica.jaPediu(dito, botao: $0, ditado: ditado) }) { return nil }
            if !pagamento, ruins.allSatisfy(Politica.soEnvio), !ruins.contains(where: Politica.falaDePagamento) { return Confirmacao(texto: envio, porVoz: true) }
            return Confirmacao(texto: "Posso clicar em “\(nomes.last { !$0.isEmpty } ?? "?")”?", porVoz: false)
        case "tecla":
            let k = (p.tecla ?? "").lowercased().replacingOccurrences(of: " ", with: "")
            if Politica.teclaLivre(k) { return nil }
            // Ir a um endereço ou buscar não envia nada a ninguém.
            if ["return", "enter"].contains(k), barra || Maos.focoEmBarra(pid) { return nil }
            if ["delete", "backspace"].contains(k), Maos.focoEmTexto(pid) { return nil }
            if livre, Politica.jaPediu(dito, tecla: k, ditado: ditado) { return nil }
            if ["return", "enter", "cmd+return", "cmd+enter"].contains(k), livre, !pagamento {
                if enviaJa, Self.conversas.contains(app) || Maos.focoEmTexto(pid) { return nil }
                if pediuEnvio, Maos.focoEmTexto(pid) { return nil }
                if Politica.disse(dito, ["enter", "return"], ditado: ditado) { return nil }
                // Return de busca, desde que a tela não tenha botão de enviar.
                if Politica.disse(dito, ["busc", "procur", "pesquis"], ditado: ditado), t?.elementos.contains(where: { $0.papel == "botão" && Politica.soEnvio($0.nome) }) == false { return nil }
            }
            // Return só conta como envio logo depois de escrever, com o cursor num campo de texto.
            if ["return", "enter", "cmd+return", "cmd+enter"].contains(k), !digitado.isEmpty, !pagamento, Self.conversas.contains(app) || Maos.focoEmTexto(pid) { return Confirmacao(texto: envio, porVoz: true) }
            return Confirmacao(texto: "Posso apertar \(p.tecla ?? "?")?", porVoz: false)
        case "digitar":
            let x = p.texto ?? "", terminal = Self.terminais.contains(app), literal = (" " + normal(dito) + " ").contains(" \(normal(x)) ")
            if !x.contains("\n") ? literal : (terminal ? literal && Politica.disse(dito, ["roda", "rode", "execut", "enter"], ditado: [x]) : pediuEnvio) { return nil }
            return terminal || (p.texto ?? "").contains("\n") ? Confirmacao(texto: "Posso digitar “\(p.texto ?? "")”?", porVoz: false) : nil
        case "fechar_app": return !Politica.disse(dito, ["fech", "encerr"], ditado: ditado) && Politica.perigosa(Decisao(confianca: 100, acao: p.acao, alvo: p.alvo ?? "")) ? Confirmacao(texto: "Posso fechar \(p.alvo ?? "?")?", porVoz: false) : nil
        default: return nil
        }
    }

    func executar(_ p: Passo, _ t: Tela?, _ pid: pid_t) async throws {
        switch p.acao {
        case "clicar":
            guard let t else { throw Olhos.Erro.semJanela }
            if let n = p.vezes, n > 1 {
                guard let q = quadroDe(p, t) else { throw Maos.Erro.naoAchei(p.alvo ?? "alvo") }
                try await Maos.cliqueReal(CGPoint(x: q.midX, y: q.midY), pid, vezes: n); return
            }
            if let id = p.id {
                guard let e = t.elementos.first(where: { $0.id == id }) else { throw Maos.Erro.naoAchei("\(id)") }
                if AXUIElementPerformAction(e.ax, kAXPressAction as CFString) == .success { return }
                if ["campo", "área de texto", "busca"].contains(e.papel), AXUIElementSetAttributeValue(e.ax, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success { return }
                let q = Olhos.quadro(e.ax) ?? e.quadro // a janela pode ter mudado de lugar
                try await Maos.cliqueReal(CGPoint(x: q.midX, y: q.midY), pid)
            } else if let x = p.x, let y = p.y {
                try await Maos.cliqueReal(CGPoint(x: t.janela.minX + x / t.escala, y: t.janela.minY + y / t.escala), pid)
            } else { throw Maos.Erro.naoAchei(p.alvo ?? "alvo") }
        case "menu": try await Alcance.menu(p.alvo ?? "", pid); try await Task.sleep(for: .milliseconds(250))
        case "dock": try await Alcance.dock(p.alvo ?? "", p.texto ?? ""); try await Task.sleep(for: .milliseconds(300))
        case "contexto":
            guard let q = quadroDe(p, t) else { throw Maos.Erro.naoAchei(p.alvo ?? "alvo") }
            try await Alcance.contexto(t?.elementos.first { $0.id == p.id }?.ax, CGPoint(x: q.midX, y: q.midY), p.texto ?? "", pid)
        case "arrastar":
            guard let t, let de = quadroDe(p, t) else { throw Maos.Erro.naoAchei(p.alvo ?? "alvo") }
            let fim = p.para_id.flatMap { i in t.elementos.first { $0.id == i } }.map { CGPoint(x: $0.quadro.midX, y: $0.quadro.midY) }
                ?? p.x2.flatMap { x in p.y2.map { CGPoint(x: t.janela.minX + x / t.escala, y: t.janela.minY + $0 / t.escala) } }
            guard let fim else { throw Maos.Erro.naoAchei("destino") }
            try await Maos.cliqueReal(CGPoint(x: de.midX, y: de.midY), pid, ate: fim)
        case "digitar":
            if let id = p.id, let e = t?.elementos.first(where: { $0.id == id }) {
                guard e.valor != "(senha)" else { throw Maos.Erro.senha }
                if AXUIElementSetAttributeValue(e.ax, kAXFocusedAttribute as CFString, kCFBooleanTrue) != .success { try await Maos.cliqueReal(CGPoint(x: e.quadro.midX, y: e.quadro.midY), pid) }
                try await Task.sleep(for: .milliseconds(60))
            }
            try await Maos.digitar(p.texto ?? "", pid)
        case "tecla": try Maos.tecla(p.tecla ?? "", pid)
        case "esperar": try await Task.sleep(for: .milliseconds(700))
        case "volume": try Maos.volume(p.alvo ?? "")
        case "rolar": try await Maos.rolar(cima: normal(p.alvo ?? "").contains("cima"), em: t?.janela, pid)
        case "abrir_app", "fechar_app": _ = try await Maos.fazer(Decisao(confianca: 100, acao: p.acao, alvo: p.alvo ?? "")); try await Task.sleep(for: .milliseconds(400))
        default: throw Maos.Erro.naoSei(p.acao)
        }
    }
}
