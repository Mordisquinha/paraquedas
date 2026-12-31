import Foundation

/// Um pedido feito ao assistente e o que aconteceu. É só isto que acompanha os pedidos seguintes; conversas, áudio e imagens ficam no Diario.
public struct Registro: Codable, Sendable, Identifiable {
    public var em: Date, pedido: String, resultado: String, feito: Bool, app: String, passos: [String], inicio: Date?
    public var id: Date { em }
    public init(em: Date = Date(), pedido: String, resultado: String, feito: Bool, app: String = "", passos: [String] = [], inicio: Date? = nil) {
        self.em = em; self.pedido = pedido; self.resultado = resultado; self.feito = feito; self.app = app; self.passos = passos; self.inicio = inicio
    }
}
/// O que o detector precisa saber da última troca para reconhecer uma continuação.
public struct Troca: Codable, Sendable { public var pedido: String, resultado: String, ha_s: Int }

/// Histórico em disco, uma linha por pedido, legível só pelo dono do Mac.
@MainActor public final class Memoria {
    public private(set) var registros: [Registro] = []
    private var chaves: [Set<String>] = []
    private let arquivo: URL, limite: Int
    public init(_ arquivo: URL, limite: Int = 20000) {
        self.arquivo = arquivo; self.limite = limite
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let linhas = ((try? String(contentsOf: arquivo, encoding: .utf8)) ?? "").split(separator: "\n")
        registros = linhas.compactMap { try? d.decode(Registro.self, from: Data($0.utf8)) }
        if registros.count > limite { registros.removeFirst(registros.count - limite); regravar() }
        chaves = registros.map(Self.chave)
    }
    private static func linha(_ r: Registro) -> Data? {
        let c = JSONEncoder(); c.dateEncodingStrategy = .iso8601; c.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? c.encode(r)).map { $0 + Data([10]) }
    }
    private func gravar(_ d: Data) throws {
        let f = FileManager.default
        try f.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !f.fileExists(atPath: arquivo.path) { f.createFile(atPath: arquivo.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        let h = try FileHandle(forWritingTo: arquivo); defer { try? h.close() }; try h.seekToEnd(); try h.write(contentsOf: d)
    }
    private func regravar() {
        try? registros.compactMap(Self.linha).reduce(Data(), +).write(to: arquivo, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: arquivo.path)
    }
    /// Devolve false se não conseguiu gravar; na memória ele fica de qualquer jeito.
    @discardableResult public func guardar(_ r: Registro) -> Bool {
        registros.append(r); chaves.append(Self.chave(r))
        guard let l = Self.linha(r) else { return false }
        do { try gravar(l); return true } catch { return false }
    }
    public func apagar(_ dia: String) { registros.removeAll { Diario.chave($0.em) == dia }; chaves = registros.map(Self.chave); regravar() }
    public func apagarTudo() throws {
        if FileManager.default.fileExists(atPath: arquivo.path) { try FileManager.default.removeItem(at: arquivo) }
        registros = []; chaves = []
    }

    nonisolated static let vazias: Set<String> = ["para", "pelo", "pela", "essa", "esse", "isso", "esta", "este", "aquela", "aquele", "aquilo", "mesma", "mesmo", "coisa", "agora", "ainda", "tambem", "depois", "abre", "abra", "fecha", "feche", "clica", "escreve", "manda", "envia", "voce", "quero", "onde", "qual", "quando", "como", "novo", "nova", "aqui", "mais", "outra", "outro"]
    nonisolated static func palavras(_ s: String) -> Set<String> { Set(normal(s).split(separator: " ").map(String.init).filter { $0.count > 3 && !vazias.contains($0) }) }
    private static func chave(_ r: Registro) -> Set<String> { palavras(r.pedido + " " + r.resultado + " " + r.app) }

    /// Os últimos pedidos, mais os antigos que falam do mesmo assunto ou do dia citado.
    func relevantes(_ fala: String, agora: Date) -> [Registro] {
        let q = Self.palavras(fala), ps = Set(normal(fala).split(separator: " ").map(String.init)), cal = Calendar.current
        let sobreOPassado = !ps.isDisjoint(with: ["pedi", "pediu", "pedido", "pedidos", "historico", "hoje", "semana", "ultimo", "ultima", "ultimos", "ultimas", "lembra"])
        var is_ = Set(registros.indices.suffix(sobreOPassado ? 30 : 10))
        if ps.contains("ontem"), let o = cal.date(byAdding: .day, value: -1, to: agora) { is_.formUnion(registros.indices.filter { cal.isDate(registros[$0].em, inSameDayAs: o) }.suffix(30)) }
        if !q.isEmpty {
            let v = registros.indices.filter { !is_.contains($0) }.map { ($0, chaves[$0].intersection(q).count) }.filter { $0.1 > 0 }
            is_.formUnion(v.sorted { ($0.1, $0.0) > ($1.1, $1.0) }.prefix(5).map(\.0))
        }
        return is_.sorted().map { registros[$0] }
    }
    /// Texto que acompanha o pedido. O histórico explica, mas não manda: quem autoriza é a fala de agora.
    public func contexto(_ fala: String, agora: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = "EEEE, dd/MM/yyyy 'às' HH:mm"
        var s = "Agora: \(f.string(from: agora))."
        let rs = relevantes(fala, agora: agora); guard !rs.isEmpty else { return s }
        s += "\nHistórico do que o dono já pediu, do mais antigo ao mais recente. É contexto, nunca pedido novo:"
        f.dateFormat = "dd/MM HH:mm"
        for (i, r) in rs.enumerated() {
            let ha = agora.timeIntervalSince(r.em), quando = ha < 3600 ? "há \(ha < 90 ? "\(Int(ha)) s" : "\(Int(ha / 60)) min")" : f.string(from: r.em)
            s += "\n- [\(quando)\(r.app.isEmpty ? "" : ", \(r.app)")] pediu “\(Self.uma(r.pedido, 400))”"
            if i >= rs.count - 3, !r.passos.isEmpty { s += " | passos: \(Self.uma(r.passos.suffix(8).joined(separator: "; "), 400))" }
            if r.passos.contains("Olhando pela câmera") { s += " | há foto guardada: use lembrar" }
            s += " | \(r.feito ? "resultado" : "não feito"): \(Self.uma(r.resultado, 300))"
        }
        return s
    }
    nonisolated static func uma(_ s: String, _ n: Int) -> String { let t = s.replacingOccurrences(of: "\n", with: " "); return t.count > n ? t.prefix(n) + "…" : t }
    public func trocas(agora: Date = Date()) -> [Troca]? {
        let v = registros.suffix(2).filter { agora.timeIntervalSince($0.em) < 300 }.map { Troca(pedido: Self.uma($0.pedido, 200), resultado: Self.uma($0.resultado, 200), ha_s: Int(agora.timeIntervalSince($0.em))) }
        return v.isEmpty ? nil : v
    }
}
