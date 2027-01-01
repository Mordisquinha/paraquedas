import AppKit
import Nucleo

struct PassoMuse { var titulo: String, texto: String }

/// O que o painel faz com o agente pessoal: levar o pedido, mostrar a pergunta e trazer a resposta.
extension Painel {
    @objc func abrirMuse() { janelaMuse.abrir(muse) }
    /// Só o primeiro link, e só quando o dono clica.
    func linkMuse(_ cartao: UUID) -> URL? { muse.pedidos.first { $0.cartao == cartao }?.links.first.flatMap(URL.init(string:)) }
    func mandarMuse(_ texto: String, _ titulo: String, _ contexto: String, _ dito: String) throws -> String {
        let f = NSWorkspace.shared.frontmostApplication
        _ = try muse.mandar(fala: dito, pedido: texto, contexto: contexto, titulo: titulo, app: f?.localizedName, janela: f.flatMap { Self.tituloDaJanela($0.processIdentifier) }); return "Mandando para \(muse.nome)"
    }
    private static func tituloDaJanela(_ pid: pid_t) -> String? {
        var w: CFTypeRef?, t: CFTypeRef?; guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute as CFString, &w) == .success, let w, CFGetTypeID(w) == AXUIElementGetTypeID(), AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success else { return nil }; return t as? String
    }
    /// O passo "muse" do agente daqui.
    func passoMuse(_ p: Passo, _ dito: String) throws -> String {
        guard ["responder", "cancelar"].contains(p.operacao ?? "") else { return try mandarMuse(p.texto ?? dito, p.titulo ?? p.alvo ?? "", p.contexto ?? "", dito) }
        let v = muse.abertos.filter { !$0.teste }; guard let n = p.id ?? (v.count == 1 ? 1 : nil), v.indices.contains(n - 1) else { throw ErroMuse("Não achei esse pedido com \(muse.nome)") }
        if p.operacao == "cancelar" { muse.cancelar(v[n - 1].id); return "Cancelando com \(muse.nome)" }; try muse.responder(v[n - 1].id, p.texto ?? dito); perguntouMuse = nil; return "Levando para \(muse.nome)"
    }
    /// A pergunta que está no ar, por dois minutos.
    var perguntaMuse: PedidoMuse? { perguntouMuse.flatMap { q in Date().timeIntervalSince(q.em) < 120 ? muse.abertos.first { $0.id == q.id && $0.estado == .aguardando_dono && $0.resposta == nil } : nil } }
    func responderMuse(_ q: PedidoMuse, _ fala: String) {
        do { try muse.responder(q.id, fala); perguntouMuse = nil; avisarMuse("Levando para \(muse.nome)", fala, .pronto) } catch { avisarMuse(error.localizedDescription, fala, .erro) }
    }
    /// O que não precisa do Claude: um sim ou não à pergunta dele, e cancelar o único pedido aberto.
    func conversaMuse(_ fala: String) -> (() -> Void)? {
        if let q = perguntaMuse, Politica.confirma(fala) || Politica.recusa(fala) && !Politica.ordemDeParar(fala) { return { self.responderMuse(q, fala) } }
        let v = muse.abertos.filter { !$0.teste && !$0.cancelar }
        if v.count == 1, AgentePessoal.querCancelar(fala, muse.nome) { return { self.muse.cancelar(v[0].id); self.perguntouMuse = nil; self.avisarMuse("Cancelando com \(self.muse.nome)", fala, .pronto) } }; return nil
    }
    func chegouDoMuse(_ p: PedidoMuse) {
        guard !p.teste else { return }
        switch p.estado {
        case .cancelado: fundo.parar(p.cartao)
        case .pronto, .falhou, .expirado: fundo.museAcabou(p.cartao, p.resultado ?? p.linha(muse.nome), p.estado == .pronto)
        case .aguardando_dono where p.resposta == nil: perguntarPeloMuse(p)
        default: break }
    }
    /// Um resumo por dia, depois das 20 h, só com contagens.
    func contarODia() {
        let d = UserDefaults.standard, hoje = Date().formatted(.iso8601.year().month().day()); guard muse.pronta, muse.config.eventos.contains("resumo_dia"), Calendar.current.component(.hour, from: Date()) >= 20, d.string(forKey: "museResumo") != hoje else { return }
        d.set(hoje, forKey: "museResumo"); let r = registrosDeHoje, t = r.filter { $0.pedido.hasPrefix("(projeto") && $0.feito }.count, p = r.filter { !$0.pedido.hasPrefix("(") }
        guard !r.isEmpty else { return }; muse.evento("resumo_dia", "Hoje: \(p.count) pedidos, \(t) tarefas prontas, \(p.filter { !$0.feito }.count) não deram certo")
    }
    /// Ensaio: a fala passa pelo caminho da voz, e um Muse de mentira pega, pergunta (se houver pergunta), lê a resposta falada e conclui.
    func ensaiarMuse(_ q: [String], _ falar: (String) async -> Void) async {
        let p = (ProcessInfo.processInfo.environment["PILOTO_PONTE"] ?? "").split(separator: "|").map(String.init), antes = muse.pedidos.count; await falar(q[0]); print("» \(q[0])")
        guard p.count > 2, muse.pedidos.count > antes, let x = muse.pedidos.last else { print("   nada foi para o Muse"); return }; let m = MuseDeMentira(base: URL(string: p[0])!, chave: p[2])
        func agora() -> PedidoMuse { muse.pedidos.first { $0.id == x.id }! }; func ate(_ f: () -> Bool) async { for _ in 0..<150 where !f() { try? await Task.sleep(for: .milliseconds(100)) } }
        print("   foi: “\(x.pedido)” | título: \(x.titulo) | contexto: \(x.contexto)"); await ate { agora().acordado != nil }; _ = try? await m.usar("pegar_pedido", ["id": x.id]); await ate { agora().estado == .andando }; print("   cartão:", fundo.itens.map(\.etapa))
        if q.count > 3 { _ = try? await m.usar("perguntar_ao_dono", ["id": x.id, "pergunta": q[1]]); await ate { self.perguntaMuse != nil }; try? await Task.sleep(for: .milliseconds(500)); print("   cartão:", fundo.itens.map(\.etapa)); await falar(q[2]); await ate { agora().estado == .andando || agora().estado.fim }; let l = (try? await m.usar("pegar_pedido", ["id": x.id]).texto) ?? ""; print("   o Muse leu a resposta “\(q[2])”:", l.contains(q[2])) }
        if let r = q.last, q.count > 1 { _ = try? await m.usar("concluir_pedido", ["id": x.id, "texto": r]); await ate { agora().estado.fim }; try? await Task.sleep(for: .seconds(3)); print("   fim:", agora().estado.rawValue, "| cartões:", fundo.itens.count) }
    }
}
