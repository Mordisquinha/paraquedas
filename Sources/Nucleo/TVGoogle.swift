import CryptoKit
import Foundation
import Network
import Security

/// O certificado que a Google TV aprende na primeira conexão. Criado aqui, guardado aqui.
struct Identidade {
    let ref: SecIdentity, chave: SecKey
    static func daqui(_ pasta: URL) throws -> Identidade {
        let k = pasta.appendingPathComponent("tv.google.chave"), c = pasta.appendingPathComponent("tv.google.cert"), como = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPrivate, kSecAttrKeySizeInBits: 2048] as CFDictionary
        if let a = try? Data(contentsOf: k), let b = try? Data(contentsOf: c), let chave = SecKeyCreateWithData(a as CFData, como, nil), let cert = SecCertificateCreateWithData(nil, b as CFData), let i = SecIdentityCreate(nil, cert, chave) { return Identidade(ref: i, chave: chave) }
        let chave = try ChaveTV.nova().chave, d = try certificado(chave)
        guard let cert = SecCertificateCreateWithData(nil, d as CFData), let i = SecIdentityCreate(nil, cert, chave), let cru = SecKeyCopyExternalRepresentation(chave, nil) as Data? else { throw ErroTV.recusou("Não consegui criar a identidade deste Mac para a TV") }
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        for (u, x) in [(k, cru), (c, d)] { guard FileManager.default.createFile(atPath: u.path, contents: x, attributes: [.posixPermissions: 0o600]) else { throw ErroTV.recusou("Não consegui guardar a identidade deste Mac para a TV") } }
        return Identidade(ref: i, chave: chave)
    }
    static func der(_ t: UInt8, _ c: Data) -> Data {
        var n = Data(); var x = c.count; if x < 128 { n = Data([UInt8(x)]) } else { var b = Data(); while x > 0 { b.insert(UInt8(x & 255), at: 0); x >>= 8 }; n = Data([0x80 | UInt8(b.count)]) + b }
        return Data([t]) + n + c
    }
    /// X.509 v3 assinado por ele mesmo, RSA com SHA-256: o que a Google TV espera de um controle.
    static func certificado(_ chave: SecKey, nome: String = "Paraquedas", agora: Date = Date()) throws -> Data {
        guard let p = SecKeyCopyPublicKey(chave).flatMap({ SecKeyCopyExternalRepresentation($0, nil) as Data? }) else { throw ErroTV.recusou("Não consegui criar a identidade deste Mac para a TV") }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyMMddHHmmss'Z'"
        func seq(_ d: Data...) -> Data { der(0x30, d.reduce(Data(), +)) }; func oid(_ b: [UInt8]) -> Data { der(6, Data(b)) }
        let sha = seq(oid([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 1, 1, 11]), Data([5, 0])), rsa = seq(oid([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 1, 1, 1]), Data([5, 0]))
        let quem = seq(der(0x31, seq(oid([0x55, 4, 3]), der(12, Data(nome.utf8))))), vale = seq(der(0x17, Data(f.string(from: agora.addingTimeInterval(-86400)).utf8)), der(0x17, Data(f.string(from: agora.addingTimeInterval(20 * 365 * 86400)).utf8)))
        let extras = der(0xa3, seq(seq(oid([0x55, 0x1d, 0x13]), der(4, seq(Data([1, 1, 0xff]), Data([2, 1, 0])))), seq(oid([0x55, 0x1d, 0x11]), der(4, seq(der(0x82, Data(nome.utf8)))))))
        let miolo = seq(der(0xa0, Data([2, 1, 2])), Data([2, 2, 3, 0xe8]), sha, quem, vale, quem, seq(rsa, der(3, Data([0]) + p)), extras)
        guard let s = SecKeyCreateSignature(chave, .rsaSignatureMessagePKCS1v15SHA256, miolo as CFData, nil) as Data? else { throw ErroTV.recusou("Não consegui criar a identidade deste Mac para a TV") }
        return seq(miolo, sha, der(3, Data([0]) + s))
    }
    /// Módulo e expoente, sem zeros à esquerda.
    static func numeros(_ k: SecKey) -> (n: Data, e: Data)? {
        guard let d = SecKeyCopyExternalRepresentation(k, nil) as Data?, let p = pedacos([UInt8](d)), p.count == 2 else { return nil }; return (Data(p[0].drop { $0 == 0 }), Data(p[1].drop { $0 == 0 }))
    }
    private static func pedacos(_ b: [UInt8]) -> [[UInt8]]? { // SEQUENCE { INTEGER, INTEGER }
        func tam(_ i: inout Int) -> Int? { guard i < b.count else { return nil }; let x = Int(b[i]); i += 1; if x < 128 { return x }; var n = 0; for _ in 0..<(x & 127) { guard i < b.count else { return nil }; n = n << 8 | Int(b[i]); i += 1 }; return n }
        var i = 1; guard b.first == 0x30, tam(&i) != nil else { return nil }; var r: [[UInt8]] = []
        while i < b.count { guard b[i] == 2 else { return nil }; i += 1; guard let n = tam(&i), i + n <= b.count else { return nil }; r.append(Array(b[i..<i + n])); i += n }; return r
    }
}

/// O formato das mensagens da Google TV: número do campo, tipo e valor.
enum Proto {
    static func v(_ n: Int) -> Data { var x = UInt64(bitPattern: Int64(n)), d = Data(); repeat { var b = UInt8(x & 127); x >>= 7; if x > 0 { b |= 128 }; d.append(b) } while x > 0; return d }
    static func n(_ c: Int, _ x: Int) -> Data { v(c << 3) + v(x) }
    static func d(_ c: Int, _ x: Data) -> Data { v(c << 3 | 2) + v(x.count) + x }
    static func t(_ c: Int, _ s: String) -> Data { d(c, Data(s.utf8)) }
    struct Campos { var n: [Int: Int] = [:], d: [Int: Data] = [:]; func dentro(_ c: Int) -> Campos? { d[c].map(Proto.ler) }; func texto(_ c: Int) -> String { d[c].map { String(decoding: $0, as: UTF8.self) } ?? "" } }
    static func ler(_ x: Data) -> Campos {
        let b = [UInt8](x); var i = 0, r = Campos()
        func num() -> Int? { var n: UInt64 = 0, s: UInt64 = 0; while i < b.count, s < 64 { let c = b[i]; i += 1; n |= UInt64(c & 127) << s; if c < 128 { return Int(truncatingIfNeeded: n) }; s += 7 }; return nil }
        while i < b.count { guard let k = num() else { break }
            switch k & 7 { case 0: guard let v = num() else { return r }; r.n[k >> 3] = v
            case 2: guard let t = num(), t >= 0, i + t <= b.count else { return r }; r.d[k >> 3] = Data(b[i..<i + t]); i += t
            case 1: i += 8; case 5: i += 4; default: return r } }
        return r
    }
}
extension Fio {
    func mandarProto(_ d: Data) async throws { try await mandar(Proto.v(d.count) + d) }
    func lerProto() async throws -> Proto.Campos {
        var n = 0, s = 0; while true { let b = Int(try await ler(1)[0]); n |= (b & 127) << s; if b < 128 { break }; s += 7; guard s < 28 else { throw ErroTV.recusou("A TV respondeu algo que não entendi") } }
        guard n < 4 << 20 else { throw ErroTV.recusou("A TV respondeu algo que não entendi") }; return Proto.ler(try await ler(n))
    }
}

/// Google TV e Android TV: Mi Box, Chromecast, TCL, Sony, Philips e outras com o sistema do Google.
@MainActor final class TVGoogle: Controle {
    let marca = FamiliaTV.google; private let ip: String, eu: Identidade
    private var fio: Fio?, leitor: Task<Void, Never>?, abrindo: Task<Void, Error>?
    private var ligada: Bool?, som: (n: Int, max: Int, mudo: Bool)?, app = "", ime = 0, campo = 0, mostrouTeclado = Date.distantPast, sabe = 0, usado = Date.distantPast
    init(_ ip: String, _ eu: Identidade) { self.ip = ip; self.eu = eu }

    // MARK: o código de 6 letras
    private static func carta(_ d: Data) -> Data { Proto.n(1, 2) + Proto.n(2, 200) + d }
    /// SHA-256 das duas chaves públicas e do código. O começo do código confere o resto: digitou errado, ele sabe antes da TV.
    static func segredo(_ codigo: String, meu: SecKey, dela: SecKey) -> Data? {
        let c = codigo.uppercased().filter { $0.isHexDigit }; guard c.count == 6, let a = Identidade.numeros(meu), let b = Identidade.numeros(dela) else { return nil }
        let x = stride(from: 0, to: 6, by: 2).compactMap { i in UInt8(c.dropFirst(i).prefix(2), radix: 16) }; guard x.count == 3 else { return nil }
        let h = Data(SHA256.hash(data: a.n + a.e + b.n + b.e + Data(x[1...]))); return h[0] == x[0] ? h : nil
    }
    func parear(_ precisa: Fabrica.Precisa, _ codigo: Fabrica.Codigo) async throws {
        if (try? await conectar(3)) != nil { return } // já conhece este Mac
        fechar(); var errado = false
        while true {
            let f = Fio(ip, FamiliaTV.porta(6467), tls: true, identidade: eu.ref); defer { f.fechar() }; try await f.abrir()
            func troca(_ d: Data, _ espera: Int) async throws { try await f.prazo(10) { try await f.mandarProto(Self.carta(d)); let r = try await f.lerProto(); guard r.n[2] == 200, r.d[espera] != nil else { throw ErroTV.recusou("A TV não aceitou o pedido de conexão. Tente de novo") } } }
            let hexa = Proto.n(1, 3) + Proto.n(2, 6)
            try await troca(Proto.d(10, Proto.t(1, "atvremote") + Proto.t(2, "Paraquedas")), 11)
            try await troca(Proto.d(20, Proto.d(1, hexa) + Proto.n(3, 1)), 20)
            try await troca(Proto.d(30, Proto.d(1, hexa) + Proto.n(2, 1)), 31)
            guard let cert = f.certificado, let dela = SecCertificateCopyKey(cert), let minha = SecKeyCopyPublicKey(eu.chave) else { throw ErroTV.recusou("Não consegui ler o certificado da TV") }
            while true { // o código vale enquanto esta conexão estiver aberta
                precisa(.codigo(errado: errado)); let c = try await codigo(); try Task.checkCancellation()
                guard let s = Self.segredo(c, meu: minha, dela: dela) else { errado = true; continue }
                do { try await troca(Proto.d(40, Proto.d(1, s)), 41) } catch is CancellationError { throw CancellationError() } catch { errado = true; break } // a TV mostra um código novo
                f.fechar(); try await Task.sleep(for: .milliseconds(400)); try await conectar(); return
            }
        }
    }

    // MARK: a conversa
    private func pronta() async throws -> Fio {
        if let f = fio, leitor != nil { usado = Date(); return f }
        if let a = abrindo { try await a.value } else { let a = Task { try await conectar() }; abrindo = a; defer { abrindo = nil }; try await a.value }
        guard let f = fio else { throw ErroTV.naoAchei }; usado = Date(); return f
    }
    private func conectar(_ limite: Double = 6) async throws {
        fechar(); let f = Fio(ip, FamiliaTV.porta(6466), tls: true, identidade: eu.ref); try await f.abrir(min(4, limite))
        // Uma TV que não conhece este Mac derruba a conversa logo na primeira leitura.
        do { try await f.prazo(limite) { while ligada == nil { try await tratar(try await f.lerProto(), f) } } } catch ErroTV.demorou { if sabe == 0 { f.fechar(); throw ErroTV.demorou }; f.fechar(); throw ErroTV.demorou } catch is CancellationError { throw CancellationError() } catch { f.fechar(); throw sabe == 0 ? ErroTV.esqueceu : ErroTV.naoAchei }
        fio = f; leitor = Task { [weak self] in while !Task.isCancelled, let m = try? await f.lerProto(), let self { try? await tratar(m, f) }; if let self, fio === f { fechar() } }
    }
    private func tratar(_ m: Proto.Campos, _ f: Fio) async throws {
        if let c = m.dentro(1) { // ela diz o que sabe fazer; ele responde só com o que usa
            sabe = max(1, (c.n[1] ?? 0) & 615); try await f.mandarProto(Proto.d(1, Proto.n(1, sabe) + Proto.d(2, Proto.n(3, 1) + Proto.t(4, "1") + Proto.t(5, "atvremote") + Proto.t(6, "1.0.0"))))
        }
        if m.d[2] != nil { try await f.mandarProto(Proto.d(2, Proto.n(1, max(1, sabe)))) }
        if let p = m.dentro(8) { try await f.mandarProto(Proto.d(9, Proto.n(1, p.n[1] ?? 0))) }
        if let s = m.dentro(40) { ligada = (s.n[1] ?? 0) != 0 }
        if let v = m.dentro(50) { som = (v.n[7] ?? 0, v.n[6] ?? 0, (v.n[8] ?? 0) != 0) }
        if let i = m.dentro(20) { if let a = i.dentro(1) { app = a.texto(12); ime = a.n[1] ?? ime }; if let t = i.dentro(2) { campo = t.n[1] ?? campo } }
        if let i = m.dentro(22) { mostrouTeclado = Date(); if let t = i.dentro(2) { campo = t.n[1] ?? campo } }
    }
    private func mandar(_ d: Data) async throws { let f = try await pronta(); do { try await f.mandarProto(d) } catch { fechar(); throw ErroTV.naoAchei } }
    func fechar() { leitor?.cancel(); leitor = nil; fio?.fechar(); fio = nil; ligada = nil; campo = 0; mostrouTeclado = .distantPast }
    func aquecer() async { _ = try? await pronta() }

    static let codigos = Televisao.codigos.merging(["mudo": 164, "mais": 24, "menos": 25, "enter": 66, "busca": 84, "apagar": 67]) { $1 }
    private func codigo(_ c: Int) async throws { try await mandar(Proto.d(10, Proto.n(1, c) + Proto.n(2, 3))) }
    func tecla(_ nome: String) async throws { guard let c = Self.codigos[nome] else { throw nao("usar \(nome)") }; try await codigo(c) }
    func acesa() async throws -> Bool { _ = try await pronta(); return ligada ?? true }
    func energia(_ ligar: Bool) async throws { // a tecla só alterna: confere antes e depois
        guard try await acesa() != ligar else { return }; try await codigo(26); for _ in 0..<25 where ligada != ligar { try await Task.sleep(for: .milliseconds(200)); if fio == nil, !ligar { return } }
        if ligada != ligar { throw ErroTV.recusou("Mandei \(ligar ? "ligar" : "desligar"), mas a TV não mudou") }
    }
    private func escala() async throws -> (n: Int, max: Int, mudo: Bool) {
        _ = try await pronta(); for _ in 0..<10 where som == nil { try await Task.sleep(for: .milliseconds(100)) }
        guard let s = som, s.max > 0 else { throw nao("ler o volume") }; return s
    }
    func volume() async throws -> (nivel: Int, mudo: Bool) { let s = try await escala(); return (s.n, s.mudo) }
    /// Ela não aceita um número direto: sobe ou desce de um em um e confere o que ela responde.
    func porVolume(_ n: Int) async throws {
        var s = try await escala(); let alvo = min(max(0, n), s.max)
        for _ in 0..<3 where s.n != alvo { let k = alvo - s.n; for _ in 0..<min(100, abs(k)) { try await codigo(k > 0 ? 24 : 25); try await Task.sleep(for: .milliseconds(90)) }; try await Task.sleep(for: .milliseconds(400)); let antes = s.n; s = try await escala(); if s.n == antes { break } }
        guard s.n == alvo else { throw ErroTV.recusou("Pedi volume \(alvo), mas a TV parou em \(s.n)") }
    }
    func mudo(_ m: Bool) async throws { if let s = try? await escala(), s.mudo == m { return }; try await codigo(164) }

    static let links: [String: String] = ["Netflix": "netflix://", "YouTube": "https://www.youtube.com", "Prime Video": "https://app.primevideo.com", "Disney+": "https://www.disneyplus.com", "Max": "https://play.hbomax.com", "Globoplay": "https://globoplay.globo.com", "Spotify": "spotify://", "Apple TV": "https://tv.apple.com", "Twitch": "https://www.twitch.tv", "Plex": "plex://"]
    func abrir(_ s: String) async throws -> String {
        guard let a = Televisao.app(s), let l = Self.links[a.nome] else { throw ErroTV.recusou("Na Google TV eu abro pelo nome: " + Self.links.keys.sorted().joined(separator: ", ")) }
        _ = try await pronta(); let antes = app; try await link(l)
        for _ in 0..<30 { if a.pacotes.contains(app) || !app.isEmpty && app != antes && !app.contains("launcher") { return a.nome }; try await Task.sleep(for: .milliseconds(100)) }
        if a.pacotes.contains(antes) || sabe & 4 == 0 { return a.nome }
        throw ErroTV.recusou("Mandei abrir \(a.nome), mas a TV não trocou de app. Ele está instalado nela?")
    }
    private func link(_ l: String) async throws { try await mandar(Proto.d(90, Proto.t(1, l))) }
    func apps() async throws -> [String] { throw ErroTV.recusou("A Google TV não conta quais apps tem. Eu tento abrir pelo nome: " + Self.links.keys.sorted().joined(separator: ", ")) }
    var naLoja: Bool { ["com.android.vending", "com.google.android.videos"].contains(app) }
    func naTela() async -> String? { guard fio != nil, !app.isEmpty else { return nil }; return Televisao.apps.first { $0.pacotes.contains(app) }?.nome }
    func digitar(_ t: String) async throws {
        guard !t.isEmpty else { return }; _ = try await pronta(); guard campo > 0 || mostrouTeclado > .distantPast else { throw ErroTV.recusou("Não vi onde escrever na TV. Abra a busca e peça de novo") }; let fim = t.utf16.count - 1
        try await mandar(Proto.d(21, Proto.n(1, ime) + Proto.n(2, campo) + Proto.d(3, Proto.n(1, 1) + Proto.d(2, Proto.n(1, fim) + Proto.n(2, fim) + Proto.t(3, t)))))
    }
    func buscar(_ t: String) async throws {
        if let m = t.firstMatch(of: #/(?i)^(.+?)\s+(?:em|no|na)\s+you ?tube$/#) { try await link("https://www.youtube.com/results?search_query=" + Http.url(String(m.1))); return }
        let antes = Date(); try await codigo(84); for _ in 0..<40 where mostrouTeclado < antes { try await Task.sleep(for: .milliseconds(100)) }
        guard mostrouTeclado >= antes else { throw ErroTV.recusou("Abri a busca da TV, mas ela não mostrou onde escrever") }
        try await digitar(t); try await Task.sleep(for: .milliseconds(300)); try await codigo(66)
    }
}
