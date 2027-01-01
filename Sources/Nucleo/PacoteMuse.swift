import Foundation

/// As imagens e os áudios que vão ao Muse junto com o histórico: até quatro imagens soltas, para ele ver na hora, e um zip com tudo e um índice.
/// O original nunca sai do lugar nem é alterado.
public struct PacoteMuse: Sendable {
    public var zip: Data, soltas: [(nome: String, dados: Data)], ate: Date, resta: Bool, imagens = 0, audios = 0, videos = 0, barrados = 0
    public var resumo: String {
        func n(_ k: Int, _ um: String, _ v: String) -> String? { k == 0 ? nil : "\(k) \(k == 1 ? um : v)" }
        return [n(imagens, "imagem", "imagens"), n(audios, "áudio", "áudios"), n(videos, "vídeo", "vídeos")].compactMap { $0 }.joined(separator: ", ")
    }
    private struct Peca { var dia: String, arquivo: String, em: Date, tipo: Momento.Tipo, linha: String, doPedido: Bool, bytes: Int, dura = 0.0, lidos: [String] = [], vetado = false }

    /// `tudo`: também ligações, som do Mac e o que se falou por perto. Sem isso, só o que faz parte de um pedido do dono.
    /// Fica fora o que mostra ou diz senha, documento ou cartão. Imagem que ainda não foi lida espera; se em uma hora ninguém leu, não vai.
    public static func montar(_ pasta: URL, desde: Date, agora: Date = Date(), tudo: Bool, pedidos: [Registro], limite: Int = 15_000_000) throws -> PacoteMuse? {
        let f = FileManager.default, janelas = pedidos.filter { !$0.pedido.isEmpty && !$0.pedido.hasPrefix("(") }.map { (($0.inicio ?? $0.em).addingTimeInterval(-3), $0.em.addingTimeInterval(1)) }
        func noPedido(_ d: Date) -> Bool { janelas.contains { $0.0 <= d && d <= $0.1 } }
        var ponta = agora.addingTimeInterval(-180), v: [Peca] = [] // os últimos minutos ainda podem estar sendo gravados
        let hora = Date.FormatStyle(date: .omitted, time: .standard, locale: Locale(identifier: "pt_BR"))
        for dia in ((try? f.contentsOfDirectory(atPath: pasta.path)) ?? []).filter({ $0.wholeMatch(of: #/\d{4}-\d{2}-\d{2}/#) != nil }).sorted() where dia >= Diario.chave(desde) {
            let u = pasta.appendingPathComponent(dia), ms = Diario.lerDia(pasta, dia); var textos: [String: String] = [:]
            for l in ((try? String(contentsOf: u.appendingPathComponent("vistas.jsonl"), encoding: .utf8)) ?? "").split(separator: "\n") { if let x = try? JSONDecoder().decode(Lembranca.Visto.self, from: Data(l.utf8)) { textos[x.arquivo] = x.texto } }
            func bytes(_ a: String) -> Int { ((try? f.attributesOfItem(atPath: u.appendingPathComponent(a).path))?[.size] as? Int) ?? 0 }
            for m in ms where m.tipo != .fala && m.em > desde {
                guard let a = m.arquivo, case let b = bytes(a), b > 0, b <= limite else { continue }; let dele = m.tipo != .tela || noPedido(m.em); guard tudo || dele else { continue }
                let t = m.tipo == .video ? "" : textos[a]; if t == nil, agora.timeIntervalSince(m.em) < 3600 { ponta = min(ponta, m.em.addingTimeInterval(-0.001)); continue }
                v.append(Peca(dia: dia, arquivo: a, em: m.em, tipo: m.tipo, linha: [m.app, m.texto].filter { !$0.isEmpty }.joined(separator: ": "), doPedido: dele, bytes: b, dura: m.tipo == .video ? m.ponto ?? 0 : 0, lidos: [t ?? "", m.texto], vetado: t == nil))
            }
            for (a, fs) in Dictionary(grouping: ms.filter { $0.tipo == .fala && $0.arquivo != nil }, by: { $0.arquivo! }) {
                let em = fs[0].em, b = bytes(a); guard em > desde, b > 0, b <= limite else { continue }; if fs.last!.em > ponta { ponta = min(ponta, em.addingTimeInterval(-0.001)) }
                guard tudo || fs.contains(where: { $0.comigo == true }) && !fs.contains(where: { $0.reuniao == true || $0.doMac == true }) else { continue }
                v.append(Peca(dia: dia, arquivo: a, em: em, tipo: .fala, linha: fs.map { "\($0.quem ?? ($0.doMac == true ? "Som do Mac" : "Microfone")): “\($0.entendi ?? $0.texto)”" }.joined(separator: " "), doPedido: true, bytes: b, lidos: fs.flatMap { [$0.texto, $0.entendi ?? ""] }))
            }
        }
        // Procurar senha é a parte lenta: só olha o que cabe nesta remessa.
        let fila = v.filter { $0.em <= ponta }.sorted { $0.em < $1.em }; var total = 0, barrados = 0, ate = desde, resta = false; v = []
        func mau(_ p: Peca) -> Bool { p.vetado || p.lidos.contains { Fatos.segredo($0) } }
        for p in fila {
            if total + p.bytes > limite, !v.isEmpty, p.em > ate { resta = true; break }; ate = p.em
            // Um vídeo sai junto com a foto barrada que foi tirada enquanto ele gravava.
            if mau(p) || p.tipo == .video && fila.contains(where: { $0.tipo == .camera && $0.em >= p.em.addingTimeInterval(-2) && $0.em <= p.em.addingTimeInterval(p.dura + 2) && mau($0) }) { barrados += 1; continue }
            v.append(p); total += p.bytes
        }
        guard !v.isEmpty else { return nil }

        let tmp = f.temporaryDirectory.appendingPathComponent("muse-\(UUID().uuidString)"), raiz = tmp.appendingPathComponent("Paraquedas \(v[0].dia)"); defer { try? f.removeItem(at: tmp) }
        try f.createDirectory(at: raiz, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); var indice = "Histórico do Paraquedas: o que o assistente do meu Mac viu e ouviu.\n", dia = ""
        for p in v {
            if p.dia != dia { dia = p.dia; indice += "\n\(dia)\n" }; let para = raiz.appendingPathComponent(p.dia).appendingPathComponent(p.arquivo)
            try f.createDirectory(at: para.deletingLastPathComponent(), withIntermediateDirectories: true); try f.copyItem(at: pasta.appendingPathComponent(p.dia).appendingPathComponent(p.arquivo), to: para); indice += "- \(p.em.formatted(hora)) \(p.dia)/\(p.arquivo) | \(p.linha.prefix(600))\n"
        }
        try indice.write(to: raiz.appendingPathComponent("indice.txt"), atomically: true, encoding: .utf8); let z = tmp.appendingPathComponent("p.zip"), q = Process(); q.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); q.arguments = ["-c", "-k", "--norsrc", "--keepParent", raiz.path, z.path]
        try q.run(); q.waitUntilExit(); guard q.terminationStatus == 0 else { throw Exportar.Erro.zip }
        // A câmera primeiro; depois as telas dos pedidos, espalhadas pelo período.
        let fotos = v.filter { $0.tipo == .camera }, telas = v.filter { $0.tipo == .tela && $0.doPedido }; var s = Array(fotos.suffix(4)); let falta = 4 - s.count
        if falta > 0, !telas.isEmpty { s += Set((0..<falta).map { telas.count * ($0 + 1) / falta - 1 }.filter { $0 >= 0 }).sorted().map { telas[$0] } }
        let soltas = try s.map { p in (nome: "\(p.dia) \((p.arquivo as NSString).lastPathComponent)", dados: try Data(contentsOf: pasta.appendingPathComponent(p.dia).appendingPathComponent(p.arquivo))) }
        return PacoteMuse(zip: try Data(contentsOf: z), soltas: soltas, ate: ate, resta: resta, imagens: v.filter { $0.tipo == .tela || $0.tipo == .camera }.count, audios: v.filter { $0.tipo == .fala }.count, videos: v.filter { $0.tipo == .video }.count, barrados: barrados)
    }
}
