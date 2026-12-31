import CryptoKit
import Foundation
import Network
import Security

/// As famílias de TV que ele sabe comandar. Cada uma fala uma língua na rede de casa.
public enum FamiliaTV: String, Codable, CaseIterable, Sendable {
    case fireTV, google, samsung, lg, roku, sony, philips, vizio, panasonic
    public var nome: String { switch self { case .fireTV: "Fire TV"; case .google: "Google TV"; case .samsung: "Samsung"; case .lg: "LG"; case .roku: "Roku"; case .sony: "Sony"; case .philips: "Philips"; case .vizio: "Vizio"; case .panasonic: "Panasonic" } }
    /// Portas do ensaio: a TV simulada roda neste Mac, em portas altas.
    static func porta(_ n: Int) -> UInt16 { UInt16(n + (Int(ProcessInfo.processInfo.environment["PILOTO_TV_DESLOCA"] ?? "") ?? 0)) }
}

/// O que a TV entregou quando o dono autorizou. Fica num arquivo que só esta conta do Mac lê.
struct Segredo: Codable, Equatable { var token = "", usuario = "", mac = "", caminho = "" }
struct Cofre {
    let arquivo: URL
    init(_ pasta: URL) { arquivo = pasta.appendingPathComponent("tvs.json") }
    private func tudo() -> [String: Segredo] { (try? Data(contentsOf: arquivo)).flatMap { try? JSONDecoder().decode([String: Segredo].self, from: $0) } ?? [:] }
    func ler(_ id: String) -> Segredo { tudo()[id] ?? Segredo() }
    func guardar(_ id: String, _ s: Segredo?) {
        var t = tudo(); guard t[id] != s else { return }; t[id] = s; guard let d = try? JSONEncoder().encode(t) else { return }
        try? FileManager.default.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        let novo = arquivo.appendingPathExtension("novo"); try? FileManager.default.removeItem(at: novo)
        guard FileManager.default.createFile(atPath: novo.path, contents: d, attributes: [.posixPermissions: 0o600]) else { return }; _ = try? FileManager.default.replaceItemAt(arquivo, withItemAt: novo)
    }
}

/// Um pedido HTTP curto a um aparelho da casa.
enum Http {
    struct Volta { let codigo: Int, cabecalhos: [String: String], corpo: Data
        var json: Any? { try? JSONSerialization.jsonObject(with: corpo) }; var texto: String { String(decoding: corpo, as: UTF8.self) } }
    static func pedir(_ metodo: String, _ ip: String, _ porta: UInt16, _ caminho: String, tls: Bool = false, _ cab: [String: String] = [:], corpo: Data? = nil, limite: Double = 5) async throws -> Volta {
        let f = Fio(ip, porta, tls: tls); defer { f.fechar() }; try await f.abrir(min(limite, 4))
        return try await f.prazo(limite) {
            var h = "\(metodo) \(caminho) HTTP/1.1\r\nHost: \(ip):\(porta)\r\nConnection: close\r\nContent-Length: \(corpo?.count ?? 0)\r\n"; for (k, v) in cab { h += "\(k): \(v)\r\n" }
            try await f.mandar(Data((h + "\r\n").utf8) + (corpo ?? Data())); var d = Data()
            while true {
                if let v = ler(d, fim: false) { return v }
                guard d.count < 4 << 20, let p = try await f.pedaco() else { break }; d += p
            }
            guard let v = ler(d, fim: true) else { throw ErroTV.recusou("A TV respondeu algo que não entendi") }; return v
        }
    }
    static func json(_ metodo: String, _ ip: String, _ porta: UInt16, _ caminho: String, tls: Bool = false, _ cab: [String: String] = [:], _ dados: Any?, limite: Double = 5) async throws -> Volta {
        try await pedir(metodo, ip, porta, caminho, tls: tls, cab.merging(["Content-Type": "application/json"]) { a, _ in a }, corpo: try dados.map { try JSONSerialization.data(withJSONObject: $0) }, limite: limite)
    }
    /// nil: ainda falta chegar parte da resposta.
    static func ler(_ d: Data, fim: Bool) -> Volta? {
        guard let r = d.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let l = String(decoding: d[..<r.lowerBound], as: UTF8.self).components(separatedBy: "\r\n"), p = l[0].split(separator: " "); guard p.count > 1, let c = Int(p[1]) else { return nil }
        var h: [String: String] = [:]; for x in l.dropFirst() { if let i = x.firstIndex(of: ":") { let k = x[..<i].lowercased(), v = x[x.index(after: i)...].trimmingCharacters(in: .whitespaces); h[k] = h[k].map { $0 + "\n" + v } ?? v } }
        let resto = Data(d[r.upperBound...])
        if h["transfer-encoding"]?.lowercased().contains("chunked") == true {
            var corpo = Data(), i = 0
            while let q = resto.range(of: Data("\r\n".utf8), in: i..<resto.count) {
                guard let n = Int(String(decoding: resto[i..<q.lowerBound], as: UTF8.self).split(separator: ";").first ?? "", radix: 16), n >= 0 else { return nil }
                if n == 0 { return Volta(codigo: c, cabecalhos: h, corpo: corpo) }; guard q.upperBound + n + 2 <= resto.count else { return nil }; corpo += resto[q.upperBound..<q.upperBound + n]; i = q.upperBound + n + 2
            }
            return nil
        }
        if let n = h["content-length"].flatMap(Int.init) { return resto.count >= n ? Volta(codigo: c, cabecalhos: h, corpo: resto.prefix(n)) : nil }
        return fim || c == 204 ? Volta(codigo: c, cabecalhos: h, corpo: resto) : nil
    }
    static func campo(_ nome: String, _ xml: String) -> String? {
        guard let a = xml.range(of: "<(?:\\w+:)?\(nome)(?:\\s[^>]*)?>", options: .regularExpression), let b = xml.range(of: "</", range: a.upperBound..<xml.endIndex) else { return nil }
        return [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")].reduce(String(xml[a.upperBound..<b.lowerBound])) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func escapar(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
    static func url(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? "" }
    /// Uma ação UPnP: a língua que TVs de várias marcas usam para o volume.
    static func soap(_ ip: String, _ porta: UInt16, _ caminho: String, _ urn: String, _ acao: String, _ dentro: String) async throws -> String {
        let x = "<?xml version=\"1.0\" encoding=\"utf-8\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:\(acao) xmlns:u=\"urn:\(urn)\">\(dentro)</u:\(acao)></s:Body></s:Envelope>"
        let v = try await pedir("POST", ip, porta, caminho, ["Content-Type": "text/xml; charset=\"utf-8\"", "SOAPACTION": "\"urn:\(urn)#\(acao)\""], corpo: Data(x.utf8)); guard v.codigo == 200 else { throw ErroTV.recusou("A TV recusou o pedido (\(v.codigo))") }; return v.texto
    }
}

/// Conversa contínua com a TV (WebSocket).
final class Soquete: @unchecked Sendable {
    private let c: NWConnection
    init?(_ url: String) {
        guard let u = URL(string: url) else { return nil }
        let p: NWParameters; if url.hasPrefix("wss") { let t = NWProtocolTLS.Options(); sec_protocol_options_set_verify_block(t.securityProtocolOptions, { _, _, ok in ok(true) }, .global()); p = NWParameters(tls: t) } else { p = NWParameters.tcp }
        let w = NWProtocolWebSocket.Options(); w.autoReplyPing = true; w.maximumMessageSize = 4 << 20; p.defaultProtocolStack.applicationProtocols.insert(w, at: 0); c = NWConnection(to: .url(u), using: p)
    }
    func fechar() { c.cancel() }
    func abrir(_ limite: Double = 4) async throws { try await Fio.esperar(c, limite) }
    func mandar(_ s: String) async throws {
        let m = NWProtocolWebSocket.Metadata(opcode: .text), x = NWConnection.ContentContext(identifier: "t", metadata: [m])
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in c.send(content: Data(s.utf8), contentContext: x, isComplete: true, completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } }) }
    }
    func mandar(_ j: [String: Any]) async throws { try await mandar(String(decoding: try JSONSerialization.data(withJSONObject: j), as: UTF8.self)) }
    func ler() async throws -> [String: Any] {
        while true {
            let d: Data = try await withCheckedThrowingContinuation { k in c.receiveMessage { d, x, _, e in
                if let m = x?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata, m.opcode == .close { k.resume(throwing: NWError.posix(.ECONNRESET)); return }
                if let e { k.resume(throwing: e) } else if let d { k.resume(returning: d) } else { k.resume(throwing: NWError.posix(.ECONNRESET)) } } }
            if let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { return j }
        }
    }
    func prazo<T>(_ s: Double, _ f: () async throws -> T) async throws -> T { try await Fio.comPrazo(c, s, f) }
}

/// Acorda uma TV desligada: o pacote mágico leva o endereço da placa de rede dela 16 vezes.
enum Despertador {
    static func pacote(_ mac: String) -> Data? { let b = mac.split(whereSeparator: { ":-".contains($0) }).compactMap { UInt8($0, radix: 16) }; guard b.count == 6 else { return nil }; return Data(repeating: 0xff, count: 6) + (0..<16).reduce(into: Data()) { d, _ in d.append(contentsOf: b) } }
    static func tocar(_ mac: String, _ ip: String) async throws {
        guard let p = pacote(mac) else { throw ErroTV.recusou("Não sei acordar esta TV pela rede. Ligue no controle dela uma vez") }
        let rede = ip.split(separator: ".").dropLast().joined(separator: ".") + ".255"
        for _ in 0..<3 { for d in ["255.255.255.255", rede, ip] { Varredura.mandarUdp(p, d, FamiliaTV.porta(9)) }; try await Task.sleep(for: .milliseconds(150)) }
    }
}

/// O que cada marca precisa saber fazer. O que ela não aceita, ela diz em palavras claras.
@MainActor protocol Controle: AnyObject {
    var marca: FamiliaTV { get }
    func tecla(_ nome: String) async throws
    func volume() async throws -> (nivel: Int, mudo: Bool)
    func porVolume(_ n: Int) async throws
    func mudo(_ m: Bool) async throws
    func abrir(_ s: String) async throws -> String
    func apps() async throws -> [String]
    func digitar(_ t: String) async throws
    func buscar(_ t: String) async throws
    func acesa() async throws -> Bool
    func energia(_ ligar: Bool) async throws
    /// O app que está na tela, quando ela conta.
    func naTela() async -> String?
    /// Está numa loja, onde um OK pode comprar.
    var naLoja: Bool { get }
    func aquecer() async
    func fechar()
}
extension Controle {
    func nao(_ oque: String) -> ErroTV { .recusou("A \(marca.nome) não deixa \(oque) pela rede") }
    func volume() async throws -> (nivel: Int, mudo: Bool) { throw nao("ler o volume") }
    func porVolume(_ n: Int) async throws { throw ErroTV.recusou("A \(marca.nome) não deixa escolher o número do volume. Diga “aumenta” ou “abaixa”") }
    func mudo(_ m: Bool) async throws { try await tecla("mudo") }
    func apps() async throws -> [String] { throw nao("ver a lista de apps") }
    func digitar(_ t: String) async throws { throw nao("escrever") }
    func buscar(_ t: String) async throws { throw ErroTV.recusou("A \(marca.nome) não deixa fazer a busca geral pela rede. Peça para abrir o app e procure lá") }
    func naTela() async -> String? { nil }
    var naLoja: Bool { false }
    func aquecer() async {}
    func fechar() {}
    /// Casa o nome falado com a lista que a TV informou.
    func escolher<T>(_ s: String, _ v: [(nome: String, id: T)]) throws -> (nome: String, id: T) {
        let nomes = ([s] + (Televisao.app(s).map { [$0.nome] + $0.outros } ?? [])).map { normal($0).replacingOccurrences(of: " ", with: "") }, n = v.map { ($0, normal($0.nome).replacingOccurrences(of: " ", with: "")) }
        if let x = n.first(where: { nomes.contains($0.1) }) { return x.0 }
        let q = n.filter { x in nomes.contains { $0.count > 2 && x.1.contains($0) } }; guard q.count == 1 else { throw ErroTV.recusou(q.isEmpty ? "\(Televisao.app(s)?.nome ?? s) não está instalado na TV" : "Mais de um app da TV combina com \(s)") }; return q[0].0
    }
}

/// O que falta a pessoa fazer, na TV ou aqui.
public enum PedidoTV: Sendable, Equatable { case aceite, depuracao, codigo(errado: Bool), liberar }

/// Liga a marca ao controle dela, e autoriza na primeira vez.
@MainActor enum Fabrica {
    typealias Precisa = @MainActor (PedidoTV) -> Void
    typealias Codigo = @MainActor () async throws -> String
    static func controle(_ a: Aparelho, _ pasta: URL) throws -> Controle {
        let c = Cofre(pasta), s = c.ler(a.id), guardar: (Segredo) -> Void = { c.guardar(a.id, $0) }
        switch a.marca ?? .fireTV {
        case .fireTV: throw ErroTV.semConexao
        case .google: return TVGoogle(a.ip, try Identidade.daqui(pasta))
        case .samsung: return TVSamsung(a.ip, s, guardar)
        case .lg: return TVLG(a.ip, s, guardar)
        case .roku: return TVRoku(a.ip, s)
        case .sony: return TVSony(a.ip, s, guardar)
        case .philips: return TVPhilips(a.ip, s, guardar)
        case .vizio: return TVVizio(a.ip, s, guardar)
        case .panasonic: return TVPanasonic(a.ip, s) }
    }
    /// Volta quando a TV aceitou de verdade: cada marca prova com um pedido que não muda nada nela.
    static func parear(_ a: Aparelho, _ pasta: URL, precisa: @escaping Precisa, codigo: @escaping Codigo) async throws -> Controle {
        let c = try controle(a, pasta)
        switch c {
        case let g as TVGoogle: try await g.parear(precisa, codigo)
        case let s as TVSamsung: try await s.parear(precisa)
        case let l as TVLG: try await l.parear(precisa)
        case let r as TVRoku: try await r.parear(precisa)
        case let s as TVSony: try await s.parear(precisa, codigo)
        case let p as TVPhilips: try await p.parear(precisa, codigo)
        case let v as TVVizio: try await v.parear(precisa, codigo)
        case let p as TVPanasonic: try await p.parear()
        default: break }
        return c
    }
}
