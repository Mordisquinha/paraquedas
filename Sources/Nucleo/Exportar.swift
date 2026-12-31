import Foundation

/// Um arquivo .zip com uma página por dia, que abre em qualquer navegador, mais áudios, imagens e os dados em JSON.
public enum Exportar {
    public struct Dia: Sendable { public var chave: String, registros: [Registro], momentos: [Momento]
        public init(chave: String, registros: [Registro], momentos: [Momento]) { self.chave = chave; self.registros = registros; self.momentos = momentos } }
    public enum Erro: LocalizedError { case zip; public var errorDescription: String? { "Não consegui compactar o Histórico" } }

    public static func zip(_ dias: [Dia], pasta: URL, para destino: URL) throws {
        let f = FileManager.default, tmp = f.temporaryDirectory.appendingPathComponent("exportar-\(UUID().uuidString)"), nome = destino.deletingPathExtension().lastPathComponent, raiz = tmp.appendingPathComponent(nome)
        try f.createDirectory(at: raiz, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); defer { try? f.removeItem(at: tmp) }
        let c = JSONEncoder(); c.dateEncodingStrategy = .iso8601; c.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        struct Dados: Encodable { let dia: String, pedidos: [Registro], momentos: [Momento] }
        for d in dias {
            let de = pasta.appendingPathComponent(d.chave), para = raiz.appendingPathComponent(d.chave)
            if f.fileExists(atPath: de.path) { try f.copyItem(at: de, to: para); try? f.removeItem(at: para.appendingPathComponent("dia.jsonl")); try? f.removeItem(at: para.appendingPathComponent("vistas.jsonl")) } else { try f.createDirectory(at: para, withIntermediateDirectories: true) }
            try pagina(d, voltar: dias.count > 1).write(to: para.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
            try c.encode(Dados(dia: d.chave, pedidos: d.registros, momentos: d.momentos)).write(to: para.appendingPathComponent("dados.json"))
        }
        let abertura = dias.count == 1 ? "<meta http-equiv=\"refresh\" content=\"0; url=\(dias[0].chave)/index.html\"><a href=\"\(dias[0].chave)/index.html\">Abrir o dia</a>"
            : "<h1>Histórico do Paraquedas</h1><p class=\"resumo\">\(dias.count) dias</p>" + dias.map { "<a class=\"dia\" href=\"\($0.chave)/index.html\"><b>\(limpo(titulo($0.chave)))</b><span>\(limpo(resumo($0.registros, $0.momentos)))</span></a>" }.joined()
        try html("Histórico do Paraquedas", abertura).write(to: raiz.appendingPathComponent("Abrir.html"), atomically: true, encoding: .utf8)
        let novo = tmp.appendingPathComponent("pronto.zip"), p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); p.arguments = ["-c", "-k", "--keepParent", raiz.path, novo.path]
        try p.run(); p.waitUntilExit(); guard p.terminationStatus == 0 else { throw Erro.zip }
        if f.fileExists(atPath: destino.path) { _ = try f.replaceItemAt(destino, withItemAt: novo) } else { try f.moveItem(at: novo, to: destino) }
        try? f.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destino.path)
    }
    public static func titulo(_ chave: String) -> String {
        guard let d = Diario.data(chave) else { return chave }
        let s = d.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: "pt_BR"))); return s.prefix(1).uppercased() + s.dropFirst()
    }
    static func n(_ q: Int, _ um: String, _ varios: String) -> String { "\(q) \(q == 1 ? um : varios)" }
    public static func resumo(_ rs: [Registro], _ ms: [Momento]) -> String {
        let f = ms.filter { $0.tipo == .fala }.count, t = ms.filter { $0.tipo == .tela }.count, c = ms.filter { $0.tipo == .camera }.count, v = ms.filter { $0.tipo == .video }.count
        return [rs.isEmpty ? nil : n(rs.count, "pedido", "pedidos"), f == 0 ? nil : n(f, "fala", "falas"), t == 0 ? nil : n(t, "tela", "telas"), c == 0 ? nil : n(c, "foto", "fotos"), v == 0 ? nil : n(v, "vídeo", "vídeos")].compactMap { $0 }.joined(separator: " · ")
    }
    /// O texto veio de falas e de telas: nunca entra na página como código.
    static func limpo(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;") }
    static func hora(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d) }
    static func pagina(_ d: Dia, voltar: Bool) -> String {
        var s = (voltar ? "<a class=\"voltar\" href=\"../Abrir.html\">Todos os dias</a>" : "") + "<h1>\(limpo(titulo(d.chave)))</h1><p class=\"resumo\">\(limpo(resumo(d.registros, d.momentos)))</p>"
        for c in LinhaDoTempo.montar(d.registros, d.momentos) {
            s += "<article class=\"\(c.tipo == .pedido ? "pedido" : "")\"><time>\(hora(c.em))</time><div>"
            if let p = c.pedido { s += "<small>Pedido\(p.app.isEmpty ? "" : " · " + limpo(p.app))</small><h2>\(limpo(p.pedido))</h2><p class=\"\(p.feito ? "" : "erro")\">\(limpo(p.resultado))</p>"; if !p.passos.isEmpty { s += "<details><summary>Passos</summary><ol>\(p.passos.map { "<li>\(limpo($0))</li>" }.joined())</ol></details>" } }
            else if c.tipo == .conversa { s += "<small>\(c.reuniao ? "Conversa em reunião" : "Conversa")\(c.falas[0].app.isEmpty ? "" : " · " + limpo(c.falas[0].app))</small>" + c.falas.map { "<p>\(c.quem($0).map { "<small>\(limpo($0))</small> " } ?? "")\(limpo($0.texto))</p>" }.joined() }
            var ja: Set<String> = []; for a in c.falas.compactMap(\.arquivo) where ja.insert(a).inserted { s += "<audio controls preload=\"none\" src=\"\(limpo(a))\"></audio>" }
            if !c.imagens.isEmpty { s += "<div class=\"fotos\">" + c.imagens.compactMap { m in m.arquivo.map { m.tipo == .video ? "<video controls preload=\"metadata\" src=\"\(limpo($0))\"></video>" : "<a href=\"\(limpo($0))\"><img loading=\"lazy\" src=\"\(limpo($0))\" alt=\"\(limpo(m.tipo == .camera ? "Foto da câmera" : "Tela: \(m.app) \(m.texto)"))\"></a>" } }.joined() + "</div>" }
            s += "</div></article>"
        }
        return html(titulo(d.chave), s)
    }
    static func html(_ t: String, _ corpo: String) -> String { """
        <!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file:; media-src 'self' file:; style-src 'unsafe-inline'"><title>\(limpo(t))</title><style>
        :root{color-scheme:dark}*{box-sizing:border-box}body{margin:0 auto;max-width:860px;padding:64px 24px 96px;background:#09050f;background-image:radial-gradient(60rem 40rem at 90% -10%,#3b1a78aa,transparent);background-repeat:no-repeat;color:#efe9fb;font:16px/1.55 -apple-system,system-ui,sans-serif}
        h1{font:600 40px/1.1 Fraunces,"New York",Georgia,serif;letter-spacing:-.01em;margin:0 0 8px}.resumo{color:#bd94ff;margin:0 0 40px}article{display:grid;grid-template-columns:56px 1fr;gap:16px;padding:20px 0;border-top:1px solid #ffffff14}time{color:#ffffff8c;font-variant-numeric:tabular-nums}
        h2{font-size:18px;line-height:1.35;margin:2px 0 6px}p{margin:0 0 6px;overflow-wrap:anywhere}small{color:#ffffff8c;font-size:13px}.pedido small{color:#bd94ff}.erro{color:#ff8f99}audio{width:100%;height:36px;margin-top:10px}details{color:#ffffffa6;font-size:14px;margin-top:6px}
        .fotos{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:10px;margin-top:12px}img,video{width:100%;height:120px;object-fit:cover;object-position:top;border-radius:10px;display:block;border:1px solid #ffffff1f}a{color:#bd94ff}.dia{display:flex;justify-content:space-between;gap:16px;padding:18px 0;border-top:1px solid #ffffff14;text-decoration:none;color:inherit}.dia span{color:#ffffff8c}.voltar{display:inline-block;margin-bottom:24px}
        </style></head><body>\(corpo)</body></html>
        """ }
}
