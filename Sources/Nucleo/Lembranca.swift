import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// O que procurar entre tudo o que ele viu e ouviu.
public struct Busca: Sendable {
    public var tipo: String, texto: String, dia: String?, das: String?, ate: String?
    public init(tipo: String = "tudo", texto: String, dia: String? = nil, das: String? = nil, ate: String? = nil) { self.tipo = tipo; self.texto = texto; self.dia = dia; self.das = das; self.ate = ate }
}
public struct Lembrado: Sendable { public let url: URL?, em: Date, descricao: String }

/// A memória do que ele viu. Cada imagem do Histórico é lida no próprio Mac (texto escrito nela e o que aparece),
/// e o resultado fica em `vistas.jsonl`, na pasta do dia: apagar o dia apaga também a lembrança.
public actor Lembranca {
    struct Visto: Codable, Sendable { var arquivo: String, texto: String, rotulos: [String] }
    private let pasta: URL
    public init(_ pasta: URL) { self.pasta = pasta }

    // MARK: ler as imagens
    /// Reconhece o que há na imagem sem sair do Mac: objetos (em inglês, como o macOS os chama) e texto.
    static func ler(_ u: URL, _ arquivo: String) -> Visto {
        let c = VNClassifyImageRequest(), o = VNRecognizeTextRequest(); o.recognitionLevel = .accurate; o.recognitionLanguages = ["pt-BR", "en-US"]
        let h = VNImageRequestHandler(url: u); try? h.perform([c]); try? h.perform([o])
        return Visto(arquivo: arquivo, texto: (o.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "), rotulos: (c.results ?? []).filter { $0.confidence > 0.12 }.prefix(14).map(\.identifier))
    }
    private func arquivo(_ dia: String) -> URL { pasta.appendingPathComponent(dia).appendingPathComponent("vistas.jsonl") }
    private func vistos(_ dia: String) -> [String: Visto] {
        var r: [String: Visto] = [:]; let d = JSONDecoder()
        for l in ((try? String(contentsOf: arquivo(dia), encoding: .utf8)) ?? "").split(separator: "\n") { if let v = try? d.decode(Visto.self, from: Data(l.utf8)) { r[v.arquivo] = v } }
        return r
    }
    private func anotar(_ v: Visto, _ dia: String) {
        // O dia pode ter sido apagado no meio da leitura: não recria nada.
        guard FileManager.default.fileExists(atPath: pasta.appendingPathComponent(dia).appendingPathComponent("dia.jsonl").path), let d = try? JSONEncoder().encode(v) else { return }
        let u = arquivo(dia); if !FileManager.default.fileExists(atPath: u.path) { FileManager.default.createFile(atPath: u.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        guard let h = try? FileHandle(forWritingTo: u) else { return }; defer { try? h.close() }; _ = try? h.seekToEnd(); try? h.write(contentsOf: d + Data([10]))
    }
    private func dias() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: pasta.path)) ?? []).filter { Diario.data($0) != nil }.sorted(by: >) }

    /// Lê, uma por vez e com folga, as imagens que ainda não foram lidas. `livre` diz se o Mac pode gastar com isso agora.
    public func porEmDia(soHoje: Bool = false, folga: Double = 2, livre: @Sendable () async -> Bool) async -> Int {
        var n = 0
        for dia in soHoje ? Array(dias().prefix(1)) : dias() {
            let ja = vistos(dia), faltam = Diario.lerDia(pasta, dia).filter { [.tela, .camera].contains($0.tipo) && $0.arquivo.map { ja[$0] == nil } == true }.sorted { ($0.tipo == .camera ? 1 : 0, $0.em) > ($1.tipo == .camera ? 1 : 0, $1.em) }
            for m in faltam {
                while await !livre() { try? await Task.sleep(for: .seconds(5)); if Task.isCancelled { return n } }
                if Task.isCancelled { return n }
                anotar(Self.ler(pasta.appendingPathComponent(dia).appendingPathComponent(m.arquivo!), m.arquivo!), dia); n += 1
                try? await Task.sleep(for: .seconds(folga))
            }
        }
        return n
    }

    // MARK: procurar
    static let vazias: Set<String> = Memoria.vazias.union(["foto", "fotos", "imagem", "imagens", "tela", "telas", "print", "camera", "ontem", "anteontem", "hoje", "mostrei", "mostra", "mostrar", "mostre", "viu", "vendo", "lembra", "lembrar", "que", "uma", "uns", "umas", "dos", "das", "por", "pra", "pro", "com", "nao", "sim", "tem", "ele", "ela", "meu", "minha", "the", "paraquedas"])
    static func termos(_ s: String) -> [String] { var v: [String] = []; for w in normal(s).split(separator: " ").map(String.init) where w.count > 2 && !vazias.contains(w) && !v.contains(w) { v.append(w) }; return v }
    /// "cachorro" acha "cachorros"; "dog" só acha "dog".
    static func casa(_ termo: String, _ palavras: Set<String>) -> Bool { palavras.contains(termo) || termo.count >= 5 && palavras.contains { $0.count >= 5 && abs($0.count - termo.count) <= 2 && ($0.hasPrefix(termo.dropLast()) || termo.hasPrefix($0.dropLast())) } }
    /// O pedido fala de algo que ele já viu ou ouviu: vale procurar antes de perguntar ao modelo.
    public static func pediu(_ dito: String) -> Bool {
        let s = " " + normal(dito) + " "; if [" mostrei ", " te mostrei ", " voce viu ", " ce viu ", " voce ouviu ", " que eu vi ", " eu tava vendo ", " eu estava vendo ", " lembra "].contains(where: { s.contains($0) }) { return true }
        return [" foto", " imagem", " print", " tela "].contains { s.contains($0) } && [" ontem ", " anteontem ", " hoje ", " aquela ", " aquele ", " daquela ", " daquele ", " mais cedo ", " semana ", " antes "].contains { s.contains($0) }
    }
    /// O dia que a fala cita, para a busca adiantada. O modelo manda o dia pronto.
    static func dia(_ dito: String, _ agora: Date) -> String? {
        let p = Set(normal(dito).split(separator: " ").map(String.init)), n = p.contains("anteontem") ? -2 : p.contains("ontem") ? -1 : p.contains("hoje") ? 0 : nil
        return n.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: agora) }.map(Diario.chave)
    }

    private struct Item { var m: Momento, dia: String, cena: Cena, visto: Visto?, campos: [(Double, Set<String>)] }
    /// Até `limite` lembranças, das que mais combinam, sem repetir a mesma cena. `registros` são os pedidos: a foto do cachorro é achada pelo que foi perguntado e respondido com ela na frente.
    public func procurar(_ b: Busca, registros: [Registro], limite: Int = 6, prazo: Double = 3) -> (achados: [Lembrado], aviso: String) {
        let t0 = Date(), termos = Self.termos(b.texto), todos = dias(); var itens: [Item] = [], aviso = ""
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = "dd/MM 'às' HH:mm"; let hora = DateFormatter(); hora.locale = Locale(identifier: "en_US_POSIX"); hora.dateFormat = "HH:mm"
        func quer(_ t: Momento.Tipo) -> Bool { b.tipo == t.rawValue || t != .video && (b.tipo == "tudo" || b.tipo == "imagem" && t != .fala) }
        for dia in b.dia.map({ [$0] }) ?? todos {
            if Date().timeIntervalSince(t0) > prazo { aviso = " Procurei só de \(dia) para cá; para antes, diga o dia."; break }
            let ms = Diario.lerDia(pasta, dia); var ja = vistos(dia)
            for c in LinhaDoTempo.montar(registros.filter { Diario.chave($0.em) == dia }, ms) {
                for m in c.imagens + c.falas where quer(m.tipo) {
                    let h = hora.string(from: m.em); if let x = b.das, h < x { continue }; if let x = b.ate, h > x { continue }
                    if m.tipo == .camera, let a = m.arquivo, ja[a] == nil { let v = Self.ler(pasta.appendingPathComponent(dia).appendingPathComponent(a), a); anotar(v, dia); ja[a] = v } // acabou de ser vista
                    let v = m.arquivo.flatMap { ja[$0] }
                    func p(_ s: String) -> Set<String> { Set(normal(s).split(separator: " ").map(String.init)) }
                    var campos: [(Double, Set<String>)] = [(2, p(m.texto + " " + m.app))]
                    if m.tipo != .fala { campos += [(3, Set(v?.rotulos.flatMap { $0.split(separator: "_").map(String.init) } ?? [])), (1.5, p(v?.texto ?? ""))]; if let r = c.pedido { campos += [(m.tipo != .tela ? 3 : 1, p(r.pedido)), (m.tipo != .tela ? 2 : 0.7, p(r.resultado))] } }
                    itens.append(Item(m: m, dia: dia, cena: c, visto: v, campos: campos))
                }
            }
        }
        guard !itens.isEmpty else { return ([], b.dia.map { " Não há nada guardado em \($0) com esse filtro." } ?? " Não há nada guardado com esse filtro.") }
        // Palavra rara vale mais: "matcha" diz muito, "Chrome" quase nada.
        let peso = Dictionary(uniqueKeysWithValues: termos.map { t in (t, log(1 + Double(itens.count) / Double(1 + itens.filter { $0.campos.contains { Self.casa(t, $0.1) } }.count))) })
        func nota(_ i: Item) -> Double { termos.reduce(0) { s, t in s + (peso[t] ?? 0) * i.campos.reduce(0) { max($0, Self.casa(t, $1.1) ? $1.0 : 0) } } + (i.m.comigo == true ? 0.1 : 0) }
        var v = itens.map { ($0, nota($0)) }; let achou = v.contains { $0.1 > 0.2 }
        if achou { let teto = v.map(\.1).max()!; v = v.filter { $0.1 > max(0.2, teto * 0.3) } } else if !termos.isEmpty { aviso += " Nada combinou com as palavras; estas são as mais recentes do filtro." }
        // Os rótulos do que foi perguntado desempatam entre fotos da mesma cena: a que tem o cachorro ganha da que só tem a estante.
        v.sort { ($0.1, $0.0.m.em) > ($1.1, $1.0.m.em) }
        var porCena: [String: Int] = [:], sai: [Item] = []
        for (i, _) in v {
            let k = i.m.tipo == .fala ? i.m.id.uuidString : i.cena.tipo == .pedido ? i.cena.id + i.m.tipo.rawValue : "\(i.m.tipo)\(i.m.app)\(i.m.texto)\(Int(i.m.em.timeIntervalSince1970 / 600))"
            if porCena[k, default: 0] >= (i.m.tipo == .camera ? 3 : 1) { continue }; porCena[k, default: 0] += 1; sai.append(i)
            if sai.count >= (b.tipo == "fala" ? limite * 3 : limite) { break }
        }
        return (sai.map { i in
            let onde = pasta.appendingPathComponent(i.dia), m = i.m
            var s = "\(f.string(from: m.em)), " + (m.tipo == .camera ? "foto da câmera" : m.tipo == .video ? "vídeo da câmera, \(Int(m.ponto ?? 0)) s" : m.tipo == .tela ? "tela de \(m.app.isEmpty ? "?" : m.app)\(m.texto.isEmpty ? "" : ", “\(Memoria.uma(m.texto, 80))”")" : "\(i.cena.quem(m) ?? "dono") disse “\(Memoria.uma(m.entendi ?? m.texto, 300))”")
            if m.tipo != .fala, let r = i.cena.pedido { s += " | ele tinha pedido “\(Memoria.uma(r.pedido, 120))” e você respondeu “\(Memoria.uma(r.resultado, 200))”" }
            if let x = i.visto, !x.texto.isEmpty, m.tipo != .fala { s += " | escrito nela: \(Memoria.uma(x.texto, m.tipo == .camera ? 160 : 260))" }
            return Lembrado(url: m.tipo == .fala ? nil : m.arquivo.map { onde.appendingPathComponent($0) }, em: m.em, descricao: s)
        }, aviso)
    }
    /// A imagem reduzida; de um vídeo, o quadro do meio.
    public static func miniatura(_ u: URL, _ lado: Int) -> CGImage? {
        if u.pathExtension == "mp4" { let a = AVURLAsset(url: u), g = AVAssetImageGenerator(asset: a); g.maximumSize = CGSize(width: lado, height: lado); g.appliesPreferredTrackTransform = true; return try? g.copyCGImage(at: CMTime(seconds: a.duration.seconds / 2, preferredTimescale: 600), actualTime: nil) }
        return CGImageSourceCreateWithURL(u as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: lado] as CFDictionary) }
    }
    /// A imagem para o modelo olhar: pequena na lista, inteira quando ele quer ver de perto.
    public static func jpeg(_ u: URL, lado: Int) -> Data? {
        guard let g = miniatura(u, lado) else { return nil }
        let d = NSMutableData(); guard let o = CGImageDestinationCreateWithData(d, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(o, g, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary); return CGImageDestinationFinalize(o) ? d as Data : nil
    }
}
