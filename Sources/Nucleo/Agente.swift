import AppKit
import ApplicationServices

public struct Passo: Decodable, Sendable { public var acao: String, id: Int?, x: Double?, y: Double?, alvo: String?, texto: String?, tecla: String? }
struct Plano: Decodable { var passos: [Passo] }

/// Vê a janela, age, olha de novo. Só termina quando a tela mostra o resultado.
@MainActor public final class Agente {
    public struct Resultado: Sendable { public let feito: Bool, texto: String, turnos: Int, primeiraAcao: Double?, total: Double }
    private let prompt: String, modelo: String
    private var pronta: Sessao?
    public init(prompt: String, modelo: String = "sonnet") { self.prompt = prompt; self.modelo = modelo }
    public func aquecer() { if pronta?.viva != true { pronta = try? Sessao(prompt: prompt, modelo: modelo) } }
    public func encerrar() { pronta?.matar(); pronta = nil }

    /// `pidFixo` prende o agente a um app; sem ele, segue a janela em foco.
    public func cumprir(_ pedido: String, pidFixo: pid_t? = nil, telaPronta: Tela? = nil, maxTurnos: Int = 10, aviso: (String) -> Void = { _ in },
                        confirmar: (String) async -> Bool) async throws -> Resultado {
        let t0 = Date(); aquecer()
        guard let s = pronta else { throw Cerebro.Erro.semClaude }
        pronta = nil; defer { s.matar(); aquecer() }
        var primeira: Double?, nota = "", acionados: Set<String> = []
        for turno in 1...maxTurnos {
            try Task.checkCancellation()
            guard let pid = pidFixo ?? NSWorkspace.shared.frontmostApplication?.processIdentifier else { throw Olhos.Erro.semJanela }
            var tela: Tela?
            do { if turno == 1, let t = telaPronta, t.pid == pid { tela = t } else { tela = try await Olhos.olhar(pid: pid) } } catch Olhos.Erro.semJanela { nota += " Não há janela em foco." }
            var bloco: [[String: Any]] = []
            if let tela { bloco.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": tela.jpeg.base64EncodedString()]]) }
            bloco.append(["type": "text", "text": (turno == 1 ? "Pedido do dono: \(pedido)\n" : "") + (nota.isEmpty ? "" : "Resultado dos passos:\(nota)\n")
                + (tela.map { "App: \($0.app) | Janela: \($0.titulo)\nElementos (id papel \"nome\" (x,y)):\n\($0.lista)" } ?? "")])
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
                // Um botão aceito pelo macOS nunca é apertado de novo sozinho: repetir pode enviar ou criar duas vezes.
                let botao = p.acao == "clicar" ? tela?.elementos.first { $0.id == p.id && ["botão", "menu", "caixa", "chave"].contains($0.papel) } : nil
                let chave = botao.map { "\(pid)|\(tela?.titulo ?? "")|\($0.papel)|\($0.nome)|\(Int($0.quadro.midX - (tela?.janela.minX ?? 0))),\(Int($0.quadro.midY - (tela?.janela.minY ?? 0)))" }
                if let chave, acionados.contains(chave) { nota += " \(n + 1): não repeti; o macOS já aceitou esse clique. Se era só isso, conclua."; break }
                do {
                    if let motivo = risco(p, tela, pid) {
                        guard await confirmar(motivo) else { nota += " \(n + 1): o dono recusou."; break }
                    }
                    aviso([p.acao.replacingOccurrences(of: "_", with: " "), p.alvo ?? p.tecla ?? ""].joined(separator: " "))
                    try await executar(p, tela, pid)
                    if let chave { acionados.insert(chave) }
                    if primeira == nil { primeira = Date().timeIntervalSince(t0) }
                    nota += " \(n + 1): feito."
                } catch is CancellationError { throw CancellationError() } catch { nota += " \(n + 1): falhou, \(error.localizedDescription)."; break }
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        return Resultado(feito: false, texto: "Parei: muitos passos sem chegar ao resultado", turnos: maxTurnos, primeiraAcao: primeira, total: Date().timeIntervalSince(t0))
    }

    static let terminais = ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty"]
    /// Devolve o motivo quando o passo precisa do clique do dono.
    func risco(_ p: Passo, _ t: Tela?, _ pid: pid_t) -> String? {
        switch p.acao {
        case "clicar":
            // O nome real do elemento vale mais do que o nome que o modelo deu.
            var nomes = [p.alvo ?? ""]
            if let id = p.id, let e = t?.elementos.first(where: { $0.id == id }) { nomes.append(e.nome) }
            if let t, let x = p.x, let y = p.y {
                let c = CGPoint(x: t.janela.minX + x / t.escala, y: t.janela.minY + y / t.escala)
                nomes += t.elementos.filter { $0.papel != "linha" && $0.quadro.contains(c) && $0.quadro.width < 400 }.map(\.nome)
            }
            return nomes.contains(where: Politica.textoPerigoso) ? "Posso clicar em “\(nomes.last { !$0.isEmpty } ?? "?")”?" : nil
        case "tecla": return Politica.teclaLivre(p.tecla ?? "") ? nil : "Posso apertar \(p.tecla ?? "?")?"
        case "digitar":
            let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
            return Self.terminais.contains(id) || (p.texto ?? "").contains("\n") ? "Posso digitar “\(p.texto ?? "")”?" : nil
        case "fechar_app": return Politica.perigosa(Decisao(confianca: 100, acao: p.acao, alvo: p.alvo ?? "")) ? "Posso fechar \(p.alvo ?? "?")?" : nil
        default: return nil
        }
    }

    func executar(_ p: Passo, _ t: Tela?, _ pid: pid_t) async throws {
        switch p.acao {
        case "clicar":
            guard let t else { throw Olhos.Erro.semJanela }
            if let id = p.id {
                guard let e = t.elementos.first(where: { $0.id == id }) else { throw Maos.Erro.naoAchei("\(id)") }
                if AXUIElementPerformAction(e.ax, kAXPressAction as CFString) == .success { return }
                if ["campo", "área de texto", "busca"].contains(e.papel), AXUIElementSetAttributeValue(e.ax, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success { return }
                let q = Olhos.quadro(e.ax) ?? e.quadro // a janela pode ter mudado de lugar
                try await Maos.cliqueReal(CGPoint(x: q.midX, y: q.midY), pid)
            } else if let x = p.x, let y = p.y {
                try await Maos.cliqueReal(CGPoint(x: t.janela.minX + x / t.escala, y: t.janela.minY + y / t.escala), pid)
            } else { throw Maos.Erro.naoAchei(p.alvo ?? "alvo") }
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
