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

/// Um diário pequeno e inventado, no mesmo formato do de verdade: pedido, ligação, conversa por perto, senha na tela e imagem ainda não lida.
func diarioDeMentira(_ u: URL, _ h: Date, peso: Int = 2000) throws {
    let f = FileManager.default, dia = Diario.chave(h), p = u.appendingPathComponent(dia); for s in ["telas", "camera", "audio"] { try f.createDirectory(at: p.appendingPathComponent(s), withIntermediateDirectories: true) }
    let c = JSONEncoder(); c.dateEncodingStrategy = .millisecondsSince1970; var l: [Data] = [], v: [String] = []
    func poe(_ s: Double, _ t: Momento.Tipo, _ a: String, _ texto: String, lido: String? = "tela comum", _ m: (inout Momento) -> Void = { _ in }) throws {
        var x = Momento(em: h.addingTimeInterval(s), tipo: t, texto: texto, app: "", arquivo: a); m(&x); l.append(try c.encode(x)); var d = Data((a.hasSuffix("jpg") ? [0xFF, 0xD8, 0xFF, 0xE0] : [0, 0, 0, 0x18]) as [UInt8]); d.append(Data((0..<peso).map { _ in UInt8.random(in: 0...255) })); try d.write(to: p.appendingPathComponent(a)); if let lido, t == .tela || t == .camera { v.append("{\"arquivo\":\"\(a)\",\"texto\":\"\(lido)\",\"rotulos\":[]}") }
    }
    try poe(0, .tela, "telas/pedido.jpg", "Planilha"); try poe(1, .camera, "camera/foto.jpg", "Câmera"); try poe(1, .video, "camera/video.mp4", "Vídeo da câmera") { $0.ponto = 3 }; try poe(2, .fala, "audio/pedido.m4a", "abre a planilha") { $0.comigo = true }
    try poe(60, .tela, "telas/solta.jpg", "Navegador"); try poe(70, .fala, "audio/ligacao.m4a", "bom dia a todos") { $0.reuniao = true; $0.doMac = true; $0.quem = "Bia" }; try poe(80, .fala, "audio/perto.m4a", "vamos almoçar")
    try poe(90, .tela, "telas/senha.jpg", "Conta", lido: "Senha: 48213"); try poe(91, .fala, "audio/senha.m4a", "minha senha é 48213") { $0.comigo = true }
    try poe(100, .camera, "camera/documento.jpg", "Câmera", lido: "CPF 123.456.789-09"); try poe(99, .video, "camera/documento.mp4", "Vídeo da câmera") { $0.ponto = 3 }
    try poe(120, .tela, "telas/nao-lida.jpg", "Algo", lido: nil); try poe(130, .tela, "telas/depois.jpg", "Depois")
    try Data(l.joined(separator: [10])).write(to: p.appendingPathComponent("dia.jsonl")); try v.joined(separator: "\n").write(to: p.appendingPathComponent("vistas.jsonl"), atomically: true, encoding: .utf8)
}

/// O histórico que vai sozinho: nenhuma janela aparece, nada se repete e nada fica largado no campo.
@MainActor func museAParProva(_ pagina: String) async throws {
    func ver(_ ok: Bool, _ t: String) { print(ok ? "ok  " : "FALHA", t) }; func s(_ x: Double) async { try? await Task.sleep(for: .seconds(x)) }
    let nome = "local.piloto.ensaio.apar", d = UserDefaults(suiteName: nome)!; d.removePersistentDomain(forName: nome); defer { d.removePersistentDomain(forName: nome) }
    let h = Date(); var r = (0..<60).map { Registro(em: h.addingTimeInterval(Double($0 - 60) * 60), pedido: "pedido \($0) " + String(repeating: "a", count: 190), resultado: String(repeating: "b", count: 200), feito: true) }
    let m = MuseAqui(casa: URL(fileURLWithPath: pagina), guardar: false, historico: { r }); func js(_ s: String) async -> String { "\((try? await m.web.evaluateJavaScript(s)) ?? "nil")" }
    _ = m.web; await s(1); _ = await js("entrar('editavel')"); await s(0.5); let oculto = await js("getComputedStyle(campo).display"); ver(oculto == "none", "escondida, a página nem desenha o campo, como no Muse"); var t = h
    await m.porAPar(d, agora: t); let a = await js("mensagens.length"); ver(a == "1" && !m.aberto && !NSApp.windows.contains { $0.title == "Muse" && $0.isVisible && $0.alphaValue > 0.03 }, "a primeira parte foi, e nenhuma janela apareceu (\(m.ultimoEnvio.map { String(format: "%.1f s", $0) } ?? "nunca"))")
    await m.porAPar(d, agora: t.addingTimeInterval(60)); let b = await js("mensagens.length"); ver(b == "1", "a seguinte espera dez minutos"); var n = 1; while d.object(forKey: "museProximo") as? Date ?? t <= t.addingTimeInterval(601), n < 9 { t += 601; await m.porAPar(d, agora: t); n += 1 }
    let todos = await js("(()=>{const x=mensagens.join('\\n').match(/pedido \\d+/g);return x.length+'/'+new Set(x).size})()"); ver(todos == "60/60", "em \(n) partes, os 60 pedidos chegaram uma vez cada: \(todos)")
    t += 4 * 3600; await m.porAPar(d, agora: t); let c = await js("mensagens.length"); ver(c == "\(n)", "sem novidade, não manda nada")
    r.append(Registro(em: h.addingTimeInterval(5), pedido: "pedido novo", resultado: "ok", feito: true)); _ = await js("rascunho('meu texto')"); await m.porAPar(d, agora: t); let e = await js("texto()+mensagens.length"); ver(e == "meu texto\(n)", "com um texto seu no campo, não mexe"); _ = await js("rascunho('')")
    _ = await js("travado=true"); t += 700; await m.porAPar(d, agora: t); let f = await js("texto()"); ver(f.isEmpty, "se a página não envia, o texto não fica largado no campo"); _ = await js("travado=false")
    t += 700; async let g: Void = m.porAPar(d, agora: t); await s(0.15); let v = await m.levar("pedido por voz"); await g; let z = await js("mensagens.slice(-2).map(x=>x.includes('pedido novo')?'historico':x).join('|')"); ver(v.bem && z == "historico|pedido por voz", "um pedido por voz no meio espera a vez e vai: \(z)")
    // Com imagens e áudios
    m.esconder()
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("muse-ensaio-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: u) }; let q = h.addingTimeInterval(-2 * 86400); try diarioDeMentira(u, q, peso: 1_200_000); r.append(Registro(em: q.addingTimeInterval(2.5), pedido: "abre a planilha", resultado: "ok", feito: true)); d.set(true, forKey: "museMidia"); d.removeObject(forKey: "museProximo")
    t += 700; _ = await js("recusa=true"); r.append(Registro(em: t, pedido: "só texto", resultado: "ok", feito: true)); await m.porAPar(d, agora: t, diario: u); let w = await js("mensagens.at(-1).includes('só texto')+' '+chegaram.at(-1).length+' '+anexos.length"); ver(w == "true 0 0" && d.object(forKey: "museMidiaAte") == nil, "anexo recusado: o texto vai mesmo assim, e os arquivos ficam para depois: \(w)"); let volta = d.object(forKey: "museProximo") as? Date ?? t; ver(volta.timeIntervalSince(t) == 600, "um tropeço espera dez minutos, não uma hora"); _ = await js("recusa=false")
    t += 4000; d.set(true, forKey: "museTudo"); let i0 = Date(); await m.porAPar(d, agora: t, diario: u); let an = await js("chegaram.at(-1).map(a=>a.nome.split('.').pop()+':'+a.tipo+':'+a.cabeca+':'+(a.bytes>1e6)).join(' ')"); ver(an == "jpg:image/jpeg:ffd8ffe0:true jpg:image/jpeg:ffd8ffe0:true zip:application/zip:504b0304:true" && !m.aberto && !NSApp.windows.contains { $0.title == "Muse" && $0.isVisible && $0.alphaValue > 0.03 }, "imagens e zip chegam inteiros, sem janela, em \(String(format: "%.1f s", Date().timeIntervalSince(i0))): \(an)")
    let leg = await js("mensagens.at(-1)"); ver(leg.contains("4 imagens, 3 áudios, 1 vídeo"), "a mensagem diz o que vai: \(leg.suffix(130))"); let nm = await js("mensagens.length"); t += 4 * 3600; await m.porAPar(d, agora: t, diario: u); ver(await js("mensagens.length") == nm, "arquivo já enviado não vai de novo")
    m.esconder(); m.soltar(0.2); await s(1); ver(!m.carregada, "escondida, a página é descartada e libera a memória")
}
