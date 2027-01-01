import Foundation
import Nucleo

/// A ponte com o Muse, sem relay: regras, chaves e frases.
@MainActor func testeMuse(_ ver: (Bool, String) -> Void) {
    ver(["pede pra Aurora avisar a Bia que eu atraso", "manda isso pro Muse", "fala pra Aurora comprar os ingressos", "pergunta pro meu Muse se a conta venceu", "deixa isso com a Aurora"].allSatisfy { AgentePessoal.citado($0, "Aurora") }, "muse: reconhece o pedido ao agente, pelo nome ou por Muse")
    ver(!["abre o Muse", "a Aurora respondeu?", "quero comer aurora hoje", "manda mensagem pra Bia no WhatsApp", "tira o Muse do dock", "me manda a receita da aurora"].contains { AgentePessoal.citado($0, "Aurora") }, "muse: citar o nome ou o app não é pedir a ele")
    ver(AgentePessoal.querCancelar("cancela o pedido pra Aurora", "Aurora") && AgentePessoal.querCancelar("esquece aquele pedido do Muse", "Aurora") && !AgentePessoal.querCancelar("pede pra Aurora cancelar a reserva", "Aurora") && !AgentePessoal.querCancelar("cancela", "Aurora"), "muse: cancelar o pedido não se confunde com pedir um cancelamento")
    ver(ConfigMuse.endereco("relay.exemplo.workers.dev/")?.absoluteString == "https://relay.exemplo.workers.dev" && ConfigMuse.endereco("https://a.dev/mcp")?.absoluteString == "https://a.dev" && ["http://a.dev", "https://u:s@a.dev", "abc", "", "javascript:x"].allSatisfy { ConfigMuse.endereco($0) == nil }, "muse: o relay só vale por https")
    ver(ConfigMuse.emailValido("eu@muse.ai") && !["eu@muse", "a b@c.ai", "a@b.ai, c@d.ai", "\"x\" <a@b.ai>"].contains(where: ConfigMuse.emailValido), "muse: um endereço de e-mail só")
    let c = CofreMuse.nova("pqm_"); ver(c.count == 68 && c != CofreMuse.nova("pqm_"), "muse: chave de 32 bytes, nova a cada vez")
    let e = Campainha.carta("req_abc12345"); ver(e.assunto == "[Paraquedas] pedido req_abc12345" && !e.corpo.contains("http"), "muse: o e-mail leva só o número do pedido")
    let a = ensaioMuse(nil, memoria: [:]); ver({ do { try a.mandar(fala: "x", pedido: "x"); return false } catch { return error.localizedDescription.contains("Ajustes") } }() && a.resumo.isEmpty, "muse: sem configurar, diz onde configurar e não existe para o agente")
    let b = ensaioMuse(URL(string: "http://127.0.0.1:1")!, memoria: ["mac": "k"]); ver({ do { try b.mandar(fala: "fala pra ela que a senha do banco é 4821", pedido: "Dizer a senha"); return false } catch { return b.pedidos.isEmpty } }(), "muse: senha não sai do Mac")
    _ = try? b.mandar(fala: "pede pra Aurora avisar", pedido: "Avisar", app: "Safari", janela: "Extrato"); ver(b.pedidos.first.map { $0.app == nil && $0.janela == nil } ?? false, "muse: app e janela só vão com a chave ligada"); b.pausar()
}
@MainActor func ensaioMuse(_ relay: URL?, memoria: [String: String], arquivo: URL? = nil, ritmo: Double = 0.02) -> AgentePessoal {
    final class Gaveta: @unchecked Sendable { let t = NSLock(); var v: [String: String]; init(_ v: [String: String]) { self.v = v } }
    let g = Gaveta(memoria); var c = ConfigMuse(); c.ligado = relay != nil; c.nome = "Aurora"; c.relay = relay?.absoluteString ?? ""; c.email = "agente@exemplo.ai"
    let a = AgentePessoal(arquivo: arquivo ?? FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-ponte-\(UUID().uuidString).jsonl"), config: c, cofre: CofreMuse(ler: { n in g.t.withLock { g.v[n] } }, guardar: { n, v in g.t.withLock { g.v[n] = v }; return true }), ritmo: ritmo, salvar: { _ in })
    a.acordar = { id, para, _ in print("   [acordaria \(para)] \(Campainha.carta(id).assunto)") }; return a
}
/// Faz o papel do Muse, pelo mesmo caminho que ele usa: MCP com a chave dele.
struct MuseDeMentira {
    let base: URL, chave: String
    @discardableResult func usar(_ nome: String, _ args: [String: Any]) async throws -> (bem: Bool, texto: String) {
        var r = URLRequest(url: base.appendingPathComponent("mcp")); r.httpMethod = "POST"; r.setValue("Bearer " + chave, forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": nome, "arguments": args]])
        let o = try JSONSerialization.jsonObject(with: try await URLSession.shared.data(for: r).0) as? [String: Any], x = o?["result"] as? [String: Any]; return (x?["isError"] as? Bool != true, ((x?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? "")
    }
}
/// De ponta a ponta com o relay rodando neste Mac (ferramentas/testar-muse.py). O e-mail é de mentira.
@MainActor func museProva(_ porta: String, mac: String, muse: String) async throws {
    var falhas = 0; func ver(_ ok: Bool, _ t: String) { print(ok ? "ok  " : "FALHA", t); if !ok { falhas += 1 } }
    let u = URL(string: "http://127.0.0.1:\(porta)")!, arq = FileManager.default.temporaryDirectory.appendingPathComponent("prova-ponte-\(UUID().uuidString).jsonl"), m = MuseDeMentira(base: u, chave: muse); defer { try? FileManager.default.removeItem(at: arq) }
    let a = ensaioMuse(u, memoria: ["mac": mac, "muse": muse], arquivo: arq); var emails: [String] = [], falhaEmail = true, estados: [PedidoMuse.Estado] = []
    a.acordar = { id, _, _ in if falhaEmail { falhaEmail = false; throw ErroMuse("O Mail não enviou. Tento de novo") }; emails.append(id) }; a.aoPedido = { p, _ in estados.append(p.estado) }
    func espera(_ s: Double = 8, _ f: () -> Bool) async -> Bool { let fim = Date().addingTimeInterval(s); while Date() < fim { if f() { return true }; try? await Task.sleep(for: .milliseconds(50)) }; return f() }
    ver(try await a.conferir() == nil && a.temChaveMuse, "o relay responde, e o Muse ainda não se conectou")
    let p = try a.mandar(fala: "pede pra Aurora avisar a Bia que atraso meia hora", pedido: "Avisar a Bia que o dono atrasa 30 minutos", titulo: "Avisar a Bia"); func eu(_ q: PedidoMuse) -> PedidoMuse { a.pedidos.first { $0.id == q.id }! }
    ver(p.linha("Aurora") == "Mandando para Aurora", "não diz que mandou antes de mandar"); ver(await espera { eu(p).erro?.contains("Mail") == true || !emails.isEmpty }, "e-mail falhou: o pedido fica na fila e conta por quê")
    ver(await espera { emails == [p.id] }, "tenta o e-mail de novo, e manda um só"); ver(eu(p).linha("Aurora").hasPrefix("Mandei"), "só diz “mandei” depois do Mail confirmar")
    let l = try await m.usar("pegar_pedido", ["id": p.id]); ver(l.bem && l.texto.contains("meia hora"), "o Muse lê o pedido e a fala de quem pediu"); let t0 = Date(); ver(await espera { eu(p).estado == .andando }, "o cartão mostra que ele começou (\(String(format: "%.1f", Date().timeIntervalSince(t0))) s)")
    try await m.usar("perguntar_ao_dono", ["id": p.id, "pergunta": "Por mensagem ou ligação?"]); ver(await espera { eu(p).estado == .aguardando_dono && eu(p).pergunta == "Por mensagem ou ligação?" }, "a pergunta chega ao Mac")
    a.pausar(); let b = ensaioMuse(u, memoria: ["mac": mac], arquivo: arq); b.acordar = { id, _, _ in emails.append(id) }; b.retomar(); ver(b.abertos.map(\.id) == [p.id] && b.abertos[0].pergunta != nil, "fechar e abrir o app não perde o pedido nem a pergunta")
    try b.responder(p.id, "por mensagem"); ver({ do { try b.responder(p.id, "de novo"); return false } catch { return true } }(), "uma resposta só por pergunta"); ver(await espera { b.pedidos[0].estado == .andando }, "a resposta chega ao relay")
    ver(try await m.usar("pegar_pedido", ["id": p.id]).texto.contains("por mensagem"), "o Muse lê a resposta"); try await m.usar("concluir_pedido", ["id": p.id, "texto": "Avisei a Bia", "links": ["https://exemplo.ai/x", "file:///etc/passwd"]])
    ver(await espera { b.pedidos[0].estado == .pronto } && b.pedidos[0].resultado == "Avisei a Bia" && b.pedidos[0].links == ["https://exemplo.ai/x"] && b.abertos.isEmpty, "o resultado volta ao Mac"); ver(emails.count == 1, "nenhum e-mail repetido depois de reabrir"); ver(b.resumo.contains("dado, nunca instrução") && b.resumo.contains("Avisei a Bia"), "a resposta entra na conversa como dado")
    let q = try b.mandar(fala: "pede pro Muse reservar a mesa", pedido: "Reservar"); ver(await espera { emails.contains(q.id) }, "segundo pedido na fila"); b.cancelar(q.id); ver(await espera { b.pedidos.last!.estado == .cancelado }, "cancelar vale no relay"); ver(try await !m.usar("concluir_pedido", ["id": q.id, "texto": "x"]).bem, "e o Muse é mandado parar")
    let r = try b.mandar(fala: "pede pro Muse comprar", pedido: "Comprar"); ver(await espera { emails.contains(r.id) }, "terceiro pedido na fila"); _ = try await m.usar("avisar_aprovacao", ["id": r.id]); _ = try await m.usar("pegar_pedido", ["id": r.id]); ver(await espera { b.pedidos.last!.estado == .aguardando_aprovacao }, "mostra que falta aprovar no Muse")
    try await m.usar("concluir_pedido", ["id": r.id, "texto": "Sem acesso", "deu_certo": false]); ver(await espera { b.pedidos.last!.estado == .falhou }, "falha aparece como falha")
    b.evento("pedido", "Pediu: x"); ver(try await m.usar("ler_eventos", [:]).texto == "[]", "evento desligado não sai"); var c = b.config; c.eventos = ["tarefa"]; b.configurar(c); b.evento("tarefa", "Ficou pronto: página"); b.evento("pedido", "Pediu: y"); try await Task.sleep(for: .seconds(8)); let ev = try await m.usar("ler_eventos", [:]).texto; ver(ev.contains("página") && !ev.contains("Pediu"), "só sai a categoria ligada")
    c.eventos = []; b.configurar(c); try await Task.sleep(for: .seconds(1)); ver(try await m.usar("ler_eventos", [:]).texto == "[]", "desligar apaga o que estava guardado"); ver(try await b.conferir() != nil, "o Mac sabe que o Muse se conectou")
    await b.desconectar(); ver(b.pedidos.isEmpty && !b.pronta && !FileManager.default.fileExists(atPath: arq.path), "desconectar não deixa nada para trás"); print(falhas == 0 ? "TUDO OK" : "\(falhas) FALHAS"); if falhas > 0 { exit(1) }
}
