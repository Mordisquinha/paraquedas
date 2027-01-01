import AppKit
import WebKit
import Nucleo

/// O painel de verdade numa página de mentira (`ferramentas/muse-de-mentira.html`), sem conta, sem rede e com a sessão descartada. Tira uma foto no fim.
@MainActor func museAquiProva(_ pagina: String, _ png: String) async throws {
    func ver(_ ok: Bool, _ t: String) { print(ok ? "ok  " : "FALHA", t) }
    for campo in ["textarea", "editavel"] {
        let h = Date(), m = MuseAqui(casa: URL(fileURLWithPath: pagina), guardar: false, historico: { [Registro(em: h, pedido: "abre a planilha de custos", resultado: "Abri a planilha", feito: true), Registro(em: h, pedido: "manda um oi pra Bia", resultado: "Enviei", feito: true)] })
        func js(_ s: String) async -> String { "\((try? await m.web.evaluateJavaScript(s)) ?? "nil")" }; func s(_ x: Double) async { try? await Task.sleep(for: .seconds(x)) }
        func tempo() -> String { m.ultimoEnvio.map { String(format: "%.2f s", $0) } ?? "nunca" }
        let a = await m.levar("reserve uma mesa \"para dois\"\nno sábado"); ver(m.estado == .entrar && m.espera != nil && a.texto.hasPrefix("Entre"), "\(campo): sem entrar na conta, o pedido espera"); _ = await js("entrar('\(campo)')"); await s(1.5)
        let g = await js("mensagens.join('|')"); ver(g.contains("para dois") && g.contains("no sábado") && m.espera == nil, "\(campo): entrou, e o pedido foi sozinho")
        let b = await m.levar("compre pão"); let n2 = await js("mensagens.length"); ver(b.bem && n2 == "2", "\(campo): enviado em \(tempo())")
        _ = await js("rascunho('meu texto')"); let c = await m.levar("outro"); let t2 = await js("texto()"); ver(c.texto.hasPrefix("Há um texto") && t2 == "meu texto", "\(campo): não escreve por cima do rascunho"); _ = await js("rascunho('')"); await s(1.2); ver(await js("mensagens[2]") == "outro", "\(campo): rascunho saiu, o pedido seguiu")
        m.mandarHistorico(); await s(1.2); ver(await js("mensagens[3]").contains("planilha") && m.historicoFoi, "\(campo): histórico chegou")
        _ = await js("travado=true"); let d = await m.levar("não vai"); let n4 = await js("mensagens.length"); ver(!d.bem && n4 == "4", "\(campo): página que não envia é avisada, não fingida"); _ = await js("travado=false;rascunho('')")
        _ = await js("sair()"); await s(0.6); let e = await m.levar("esquecido"); ver(e.texto.hasPrefix("Entre"), "\(campo): sessão caiu, pede para entrar"); m.esconder(); _ = await js("entrar('\(campo)')"); m.mostrar(); await s(1); ver((await js("mensagens.length")) == "4", "\(campo): esconder o painel desiste do que esperava")
        let presa = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] != nil || CGDisplayIsAsleep(CGMainDisplayID()) != 0
        if presa { print("--   \(campo): tela apagada ou bloqueada, nenhuma janela aparece; não dá para conferir a visibilidade") } else { for _ in 0..<30 where await js("document.visibilityState") != "visible" { await s(0.1) }; let v = await js("document.visibilityState"); ver(v == "visible", "\(campo): a página está à vista") }
        // A foto é montada da própria janela: funciona com a tela apagada.
        let v = NSApp.windows.first { $0.title == "Muse" && $0.contentView?.window != nil && m.web.window === $0 }!.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        let w = try await m.web.takeSnapshot(configuration: nil), q = m.web.convert(m.web.bounds, to: v), i = NSImage(size: v.bounds.size, flipped: false) { a in
            r.draw(in: a); let y = v.isFlipped ? a.height - q.maxY : q.minY, k = NSRect(x: q.minX, y: y, width: q.width, height: q.height); NSBezierPath(roundedRect: k, xRadius: 12, yRadius: 12).addClip(); w.draw(in: k); return true }
        try NSBitmapImageRep(data: i.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: png)); m.esconder()
    }
}

/// O histórico que vai sozinho: nenhuma janela aparece, nada se repete e nada fica largado no campo.
@MainActor func museAParProva(_ pagina: String) async throws {
    func ver(_ ok: Bool, _ t: String) { print(ok ? "ok  " : "FALHA", t) }; func s(_ x: Double) async { try? await Task.sleep(for: .seconds(x)) }
    let nome = "local.piloto.ensaio.apar", d = UserDefaults(suiteName: nome)!; d.removePersistentDomain(forName: nome); defer { d.removePersistentDomain(forName: nome) }
    let h = Date(); var r = (0..<60).map { Registro(em: h.addingTimeInterval(Double($0 - 60) * 60), pedido: "pedido \($0) " + String(repeating: "a", count: 190), resultado: String(repeating: "b", count: 200), feito: true) }
    let m = MuseAqui(casa: URL(fileURLWithPath: pagina), guardar: false, historico: { r }); func js(_ s: String) async -> String { "\((try? await m.web.evaluateJavaScript(s)) ?? "nil")" }
    _ = m.web; await s(1); _ = await js("entrar('editavel')"); var t = h
    await m.porAPar(d, agora: t); let a = await js("mensagens.length"); ver(a == "1" && !m.aberto && !NSApp.windows.contains { $0.title == "Muse" && $0.isVisible }, "a primeira parte foi, e nenhuma janela apareceu (\(m.ultimoEnvio.map { String(format: "%.1f s", $0) } ?? "nunca"))")
    await m.porAPar(d, agora: t.addingTimeInterval(60)); let b = await js("mensagens.length"); ver(b == "1", "a seguinte espera dez minutos"); var n = 1; while d.object(forKey: "museProximo") as? Date ?? t <= t.addingTimeInterval(601), n < 9 { t += 601; await m.porAPar(d, agora: t); n += 1 }
    let todos = await js("(()=>{const x=mensagens.join('\\n').match(/pedido \\d+/g);return x.length+'/'+new Set(x).size})()"); ver(todos == "60/60", "em \(n) partes, os 60 pedidos chegaram uma vez cada: \(todos)")
    t += 4 * 3600; await m.porAPar(d, agora: t); let c = await js("mensagens.length"); ver(c == "\(n)", "sem novidade, não manda nada")
    r.append(Registro(em: h.addingTimeInterval(5), pedido: "pedido novo", resultado: "ok", feito: true)); _ = await js("rascunho('meu texto')"); await m.porAPar(d, agora: t); let e = await js("texto()+mensagens.length"); ver(e == "meu texto\(n)", "com um texto seu no campo, não mexe"); _ = await js("rascunho('')")
    _ = await js("travado=true"); t += 700; await m.porAPar(d, agora: t); let f = await js("texto()"); ver(f.isEmpty, "se a página não envia, o texto não fica largado no campo"); _ = await js("travado=false")
    t += 700; async let g: Void = m.porAPar(d, agora: t); await s(0.15); let v = await m.levar("pedido por voz"); await g; let z = await js("mensagens.slice(-2).map(x=>x.includes('pedido novo')?'historico':x).join('|')"); ver(v.bem && z == "historico|pedido por voz", "um pedido por voz no meio espera a vez e vai: \(z)")
    m.esconder(); m.soltar(0.2); await s(1); ver(!m.carregada, "escondida, a página é descartada e libera a memória")
}
