import Foundation
import Network
import Security

/// O que pode dar errado entre o Mac e a TV, já nas palavras que o dono lê.
public enum ErroTV: LocalizedError, Equatable {
    case semConexao, semRede, naoAchei, depuracao, faltaAceitar, demorou, semSom, esqueceu, naoEntendi(String), recusou(String)
    public var errorDescription: String? {
        switch self {
        case .semConexao: "A TV ainda não está conectada"
        case .semRede: "O macOS não deixou eu usar a rede local. Libere em Ajustes do Sistema, Privacidade, Rede Local"
        case .naoAchei: "Não achei a TV. Ela está ligada e no mesmo Wi-Fi do Mac?"
        case .depuracao: "A TV recusou. A Depuração ADB está ligada nela?"
        case .faltaAceitar: "Falta aceitar este Mac na TV: marque “Sempre permitir” e escolha OK"
        case .demorou: "A TV demorou para responder"
        case .semSom: "Falta escolher de quem é o volume, em Controle da TV, no menu"
        case .esqueceu: "A TV não reconhece mais este Mac. Conecte de novo em Controle da TV, no menu"
        case .naoEntendi(let s): "Não sei fazer isso na TV: \(s)"
        case .recusou(let s): s }
    }
}

/// Uma conexão com a TV, lida em pedaços de tamanho certo. Com TLS, aceita o certificado próprio que o Google Cast usa na rede de casa.
final class Fio: @unchecked Sendable {
    private let c: NWConnection
    /// O certificado que a TV mostrou: o código da Google TV é calculado com ele.
    var certificado: SecCertificate? { visto() }
    init(_ e: NWEndpoint, tls: Bool = false, identidade: SecIdentity? = nil) {
        final class Caixa: @unchecked Sendable { var c: SecCertificate? }; let caixa = Caixa()
        let p: NWParameters, tcp = NWProtocolTCP.Options(); tcp.noDelay = true // tecla é um pacote minúsculo: esperar juntar mais custa 60 ms
        if tls { let t = NWProtocolTLS.Options(); sec_protocol_options_set_verify_block(t.securityProtocolOptions, { _, x, ok in caixa.c = (SecTrustCopyCertificateChain(sec_trust_copy_ref(x).takeRetainedValue()) as? [SecCertificate])?.first; ok(true) }, .global()); if let i = identidade.flatMap(sec_identity_create) { sec_protocol_options_set_local_identity(t.securityProtocolOptions, i) }; p = NWParameters(tls: t, tcp: tcp) } else { p = NWParameters(tls: nil, tcp: tcp) }
        (p.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        c = NWConnection(to: e, using: p); visto = { caixa.c }
    }
    private let visto: @Sendable () -> SecCertificate?
    convenience init(_ ip: String, _ porta: UInt16, tls: Bool = false, identidade: SecIdentity? = nil) { self.init(.hostPort(host: .init(ip), port: .init(rawValue: porta)!), tls: tls, identidade: identidade) }
    var ip: String? { if case .hostPort(let h, _)? = c.currentPath?.remoteEndpoint, case .ipv4(let v) = h { return v.rawValue.map(String.init).joined(separator: ".") }; return nil }
    func fechar() { c.cancel() }

    /// Passou do prazo ou o pedido foi trocado: fechar a conexão é o que solta quem estava esperando.
    func prazo<T>(_ s: Double, _ f: () async throws -> T) async throws -> T { try await Self.comPrazo(c, s, f) }
    static func comPrazo<T>(_ c: NWConnection, _ s: Double, _ f: () async throws -> T) async throws -> T {
        let estourou = Uma(), relogio = Task { try await Task.sleep(for: .seconds(s)); _ = estourou.vez(); c.cancel() }; defer { relogio.cancel() }
        do { return try await withTaskCancellationHandler { try await f() } onCancel: { c.cancel() } }
        catch { try Task.checkCancellation(); if !estourou.vez() { throw ErroTV.demorou }; throw error }
    }
    private final class Uma: @unchecked Sendable { private let t = NSLock(); private var foi = false; func vez() -> Bool { t.withLock { defer { foi = true }; return !foi } } }
    func abrir(_ limite: Double = 4) async throws { try await Self.esperar(c, limite) }
    static func esperar(_ c: NWConnection, _ limite: Double) async throws {
        do { try await comPrazo(c, limite) { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            let uma = Uma()
            c.stateUpdateHandler = { [c] e in
                switch e {
                case .ready: if uma.vez() { k.resume() }
                case .waiting(let x), .failed(let x):
                    let erro: ErroTV = c.currentPath?.unsatisfiedReason == .localNetworkDenied ? .semRede : x == .posix(.ECONNREFUSED) ? .depuracao : { if case .tls = x { true } else { false } }() ? .esqueceu : .naoAchei
                    if uma.vez() { k.resume(throwing: erro) }
                case .cancelled: if uma.vez() { k.resume(throwing: ErroTV.naoAchei) }
                default: break }
            }
            c.start(queue: .global(qos: .userInitiated))
        } } } catch ErroTV.demorou { throw ErroTV.naoAchei }
    }
    func mandar(_ d: Data) async throws { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in c.send(content: d, completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } }) } }
    /// O que tiver chegado. nil: o outro lado terminou.
    func pedaco() async throws -> Data? { try await withCheckedThrowingContinuation { k in c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { d, _, fim, e in if let d, !d.isEmpty { k.resume(returning: d) } else if fim || e == .posix(.ENODATA) { k.resume(returning: nil) } else { k.resume(throwing: e ?? .posix(.ECONNRESET)) } } } }
    func ler(_ n: Int) async throws -> Data {
        guard n > 0 else { return Data() }
        return try await withCheckedThrowingContinuation { k in c.receive(minimumIncompleteLength: n, maximumLength: n) { d, _, _, e in if let d, d.count == n { k.resume(returning: d) } else { k.resume(throwing: e ?? .posix(.ECONNRESET)) } } }
    }
}

/// A chave que a TV aprende quando o dono escolhe "Sempre permitir". Nunca sai deste Mac.
struct ChaveTV {
    let chave: SecKey
    /// Quem já usa o adb neste Mac tem uma chave que a TV talvez já conheça: vale a mesma. Senão, cria a do Paraquedas.
    static func daqui(_ pasta: URL, adb: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".android/adbkey")) throws -> ChaveTV {
        if let s = try? String(contentsOf: adb, encoding: .utf8), let c = ler(pem: s) { return ChaveTV(chave: c) }
        let u = pasta.appendingPathComponent("tv.chave")
        if let d = try? Data(contentsOf: u), let c = abrir(d) { return ChaveTV(chave: c) }
        let c = try nova(); guard let d = SecKeyCopyExternalRepresentation(c.chave, nil) as Data? else { throw ErroTV.recusou("Não consegui criar a chave da TV") }
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: u.path, contents: d, attributes: [.posixPermissions: 0o600]) else { throw ErroTV.recusou("Não consegui guardar a chave da TV") }
        return c
    }
    static func nova() throws -> ChaveTV { guard let c = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil) else { throw ErroTV.recusou("Não consegui criar a chave da TV") }; return ChaveTV(chave: c) }
    private static func abrir(_ d: Data) -> SecKey? { SecKeyCreateWithData(d as CFData, [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPrivate, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil) }
    /// PKCS#8 é um envelope de 26 bytes em volta da chave que a Apple lê.
    static func ler(pem: String) -> SecKey? {
        guard pem.contains("BEGIN PRIVATE KEY"), let d = Data(base64Encoded: pem.split(separator: "\n").filter { !$0.hasPrefix("-----") }.joined()), d.count > 1100 else { return nil }
        return abrir(d.subdata(in: 26..<d.count))
    }
    func assinar(_ desafio: Data) throws -> Data {
        guard let s = SecKeyCreateSignature(chave, .rsaSignatureDigestPKCS1v15SHA1, desafio as CFData, nil) as Data? else { throw ErroTV.recusou("Não consegui assinar o pedido da TV") }; return s
    }
    /// O formato próprio do Android: tamanho, -1/n mod 2³², n, 2⁴⁰⁹⁶ mod n e o expoente, tudo do menor byte para o maior.
    func publica() throws -> Data {
        guard let p = SecKeyCopyPublicKey(chave), let der = SecKeyCopyExternalRepresentation(p, nil) as Data?, der.count == 270 else { throw ErroTV.recusou("A chave da TV está num formato que não conheço") }
        let b = [UInt8](der)[9..<265], n: [UInt32] = stride(from: b.endIndex - 4, through: b.startIndex, by: -4).map { i in b[i..<i + 4].reduce(0) { $0 << 8 | UInt32($1) } }
        var inv: UInt32 = 1; for _ in 0..<5 { inv = inv &* (2 &- n[0] &* inv) }
        var r = [UInt32](repeating: 0, count: 64); r[0] = 1
        for _ in 0..<4096 { // dobra e, se passou de n, tira n
            var vai: UInt32 = 0; for i in 0..<64 { let v = r[i]; r[i] = v << 1 | vai; vai = v >> 31 }
            var maior = vai == 1; if !maior { maior = true; for i in (0..<64).reversed() where r[i] != n[i] { maior = r[i] > n[i]; break } }
            if maior { var pede: UInt64 = 0; for i in 0..<64 { let x = UInt64(r[i]) &- UInt64(n[i]) &- pede; r[i] = UInt32(truncatingIfNeeded: x); pede = x >> 63 } }
        }
        return ([64, 0 &- inv] + n + r + [65537]).reduce(into: Data()) { d, v in withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    }
}

/// O protocolo ADB, só o que o controle da TV precisa: entrar e rodar um comando por vez.
actor Adb {
    private static let cnxn: UInt32 = 0x4e58_4e43, auth: UInt32 = 0x4854_5541, open: UInt32 = 0x4e45_504f, okay: UInt32 = 0x5941_4b4f, clse: UInt32 = 0x4553_4c43, wrte: UInt32 = 0x4554_5257
    let ip: String, porta: UInt16; private let chave: ChaveTV
    private var fio: Fio?, usado = Date.distantPast, canal: UInt32 = 0, remoto: UInt32?, ultimo: Task<Data, Error>?
    init(_ ip: String, porta: UInt16 = 5555, chave: ChaveTV) { self.ip = ip; self.porta = porta; self.chave = chave }

    static func pacote(_ c: UInt32, _ a: UInt32, _ b: UInt32, _ d: Data = Data()) -> Data {
        [c, a, b, UInt32(d.count), d.reduce(0) { $0 &+ UInt32($1) }, ~c].reduce(into: Data()) { r, v in withUnsafeBytes(of: v.littleEndian) { r.append(contentsOf: $0) } } + d
    }
    private func receber(_ f: Fio) async throws -> (c: UInt32, a: UInt32, b: UInt32, d: Data) {
        let h = [UInt8](try await f.ler(24)), v = stride(from: 0, to: 24, by: 4).map { i in (0..<4).reduce(UInt32(0)) { $0 | UInt32(h[i + $1]) << (8 * UInt32($1)) } }
        guard v[0] == ~v[5], v[3] <= 1 << 20 else { throw ErroTV.recusou("Quem respondeu não parece ser uma Fire TV") }
        return (v[0], v[1], v[2], try await f.ler(Int(v[3])))
    }
    /// `aceite`: quantos segundos esperar o dono escolher "Permitir" na TV. Zero não espera.
    func entrar(aceite: Double = 0, aoPedir: @Sendable () -> Void = {}) async throws {
        fechar(); let f = Fio(ip, porta); try await f.abrir()
        do {
            var m = try await f.prazo(6) { try await f.mandar(Self.pacote(Self.cnxn, 0x0100_0000, 256 * 1024, Data("host::paraquedas\0".utf8))); return try await receber(f) }
            if m.c == Self.auth { let s = try chave.assinar(m.d); m = try await f.prazo(6) { try await f.mandar(Self.pacote(Self.auth, 2, 0, s)); return try await receber(f) } }
            if m.c == Self.auth { // esta TV ainda não conhece este Mac: ela pergunta ao dono na tela
                let p = Data((try chave.publica().base64EncodedString() + " paraquedas@mac\0").utf8); try await f.mandar(Self.pacote(Self.auth, 3, 0, p)); aoPedir()
                do { m = try await f.prazo(max(aceite, 0.4)) { var x = try await receber(f); while x.c == Self.auth { x = try await receber(f) }; return x } } catch is CancellationError { throw CancellationError() } catch { throw ErroTV.faltaAceitar }
            }
            guard m.c == Self.cnxn else { throw ErroTV.recusou("Quem respondeu não parece ser uma Fire TV") }
        } catch { f.fechar(); throw error }
        fio = f; usado = Date()
    }
    func fechar() { fio?.fechar(); fio = nil; remoto = nil }

    /// Um comando de cada vez, na ordem em que chegaram.
    func rodar(_ comando: String, limite: Double = 15) async throws -> String {
        String(decoding: try await baixar(comando, limite: limite), as: UTF8.self).replacingOccurrences(of: "\r", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// O que o comando escreveu, byte a byte: serve para imagem.
    func baixar(_ comando: String, limite: Double = 15) async throws -> Data {
        let antes = ultimo, t = Task { _ = await antes?.result; try Task.checkCancellation(); return try await self.ja(comando, limite) }; ultimo = t
        return try await withTaskCancellationHandler { try await t.value } onCancel: { t.cancel() }
    }
    private func ja(_ comando: String, _ limite: Double) async throws -> Data {
        // Conexão parada pode ter caído sem avisar. Entrar de novo custa um décimo de segundo; repetir um OK pode confirmar algo.
        if fio == nil || Date().timeIntervalSince(usado) > 20 { try await entrar() }
        guard let f = fio else { throw ErroTV.naoAchei }; canal += 1; let meu = canal
        do {
            return try await f.prazo(limite) {
                try await f.mandar(Self.pacote(Self.open, meu, 0, Data("exec:\(comando)\0".utf8))); var saida = Data(), aberto = false
                while true {
                    let m = try await receber(f); guard m.b == meu else { continue }
                    switch m.c {
                    case Self.okay: aberto = true
                    case Self.wrte: saida += m.d; guard saida.count < 40_000_000 else { throw ErroTV.recusou("A TV mandou dados demais") }; try await f.mandar(Self.pacote(Self.okay, meu, m.a))
                    case Self.clse: usado = Date(); guard aberto else { throw ErroTV.recusou("A TV recusou o comando") }; return saida
                    default: break }
                }
            }
        } catch { fechar(); if error is NWError { throw ErroTV.naoAchei }; throw error }
    }
}

/// Um canal ADB exclusivo para a prévia, independente das teclas e dos prints.
extension Adb {
    func transmitir(_ entregar: (Data, Bool) async throws -> Void) async throws {
        let dex = "/data/local/tmp/paraquedas-fluxo1.dex"
        defer { fechar() }
        _ = try await ja("test -s \(dex) || { echo \(Self.fluxoTV) | base64 -d > \(dex); chmod 600 \(dex); }", 6)
        guard let f = fio else { throw ErroTV.naoAchei }
        canal += 1
        let meu = canal
        let remoto = try await f.prazo(6) {
            let comando = "exec:CLASSPATH=\(dex) exec app_process /system/bin FluxoTV 2>/dev/null\0"
            try await f.mandar(Self.pacote(Self.open, meu, 0, Data(comando.utf8)))
            let m = try await receber(f)
            guard m.b == meu, m.c == Self.okay else { throw ErroTV.recusou("A TV não abriu a transmissão") }
            return m.a
        }
        while true {
            try Task.checkCancellation()
            let inicio = ContinuousClock.now
            let jpeg = try await f.prazo(6) {
                try await f.mandar(Self.pacote(Self.wrte, meu, remoto, Data([1])))
                var bytes = Data(), tamanho: Int?
                while true {
                    let m = try await receber(f)
                    guard m.b == meu, m.a == remoto else { throw ErroTV.recusou("Canal de imagem inválido") }
                    if m.c == Self.okay { continue }
                    guard m.c == Self.wrte else { throw ErroTV.recusou("A TV encerrou a transmissão") }
                    try await f.mandar(Self.pacote(Self.okay, meu, remoto))
                    bytes.append(m.d)
                    if tamanho == nil, bytes.count >= 4 {
                        let n = bytes.prefix(4).reduce(0) { $0 * 256 + Int($1) }
                        guard (4...1_048_576).contains(n) else { throw ErroTV.recusou("Tamanho de quadro inválido") }
                        tamanho = n
                    }
                    if let tamanho, bytes.count >= tamanho + 4 {
                        guard bytes.count == tamanho + 4 else { throw ErroTV.recusou("Quadro de TV inválido") }
                        return Data(bytes.dropFirst(4))
                    }
                }
            }
            guard let quadro = Televisao.revelar(jpeg) else { throw ErroTV.recusou("Não consegui ler a imagem da TV") }
            try await entregar(quadro.jpeg, quadro.preta)
            // Até dez quadros por segundo. Não acumula imagens quando o Wi-Fi demora.
            try await Task.sleep(until: inicio.advanced(by: .milliseconds(100)), clock: .continuous)
        }
    }

    /// Gerado por ferramentas/fluxo_tv.py.
    private static let fluxoTV = "ZGV4CjAzNQDs2gjJbHw+ITCV8Io19BJ++2q9NAmIAyFYBQAAcAAAAHhWNBIAAAAAAAAAAMQEAAAiAAAAcAAAABAAAAD4AAAABwAAADgBAAADAAAAjAEAAA0AAACkAQAAAQAAAAwCAAAsAwAALAIAAOoCAADyAgAA9QIAAPsCAAAGAwAADQMAADcDAABSAwAAawMAAIoDAACrAwAAxwMAAN4DAAD2AwAADQQAACEEAAA1BAAAOAQAADwEAABABAAAQwQAAEkEAABeBAAAaAQAAG8EAABzBAAAeQQAAH4EAACEBAAAjQQAAJQEAACgBAAApgQAALAEAAABAAAAAwAAAAUAAAAGAAAABwAAAAgAAAAJAAAACgAAAAsAAAAMAAAADQAAAA4AAAAPAAAAEAAAABMAAAAVAAAAAQAAAAAAAAAAAAAABAAAAAMAAAC8AgAAEAAAAA0AAAAAAAAAEQAAAA0AAADIAgAAEgAAAA0AAADQAgAAEgAAAA0AAADYAgAAFAAAAA4AAADgAgAAAgACAAIAAAAMAAgAGAAAAAwACgAaAAAAAQAFABkAAAADAAYAFgAAAAMAAgAcAAAABAACAAAAAAAFAAEAHgAAAAYAAgAAAAAABgACAB0AAAAGAAAAHwAAAAYABAAhAAAABwAEAAAAAAAHAAIAFwAAAAcAAwAgAAAACAAAABsAAAABAAAAAQAAAAsAAAAAAAAA/////wAAAAC5BAAAAAAAAAwAAQAEAAAAAAAAAD8AAAAiAAQAcBADAAAAEwHgARMCDgESAyIEBgBwEAUABABiCAIAIgUHAHAgCQCFAGIGAQASF24QDAAGAAoIM3ghAHFABAAQMgwIbhAGAAQAYgkAABMKSwBuQAEAmEpuEAIACABuEAcABAAKCG4gCwCFAG4gCABUAG4QCgAFACjcDgAAAAQAAAAEAAAAAAAAAAEAAAAAAAAAAQAAAAkAAAABAAAADwAAAAMAAAACAAAACQAGPGluaXQ+AAFJAARKUEVHAAlMRmx1eG9UVjsABUxMSUlJAChMYW5kcm9pZC9ncmFwaGljcy9CaXRtYXAkQ29tcHJlc3NGb3JtYXQ7ABlMYW5kcm9pZC9ncmFwaGljcy9CaXRtYXA7ABdMYW5kcm9pZC9ncmFwaGljcy9SZWN0OwAdTGFuZHJvaWQvdmlldy9TdXJmYWNlQ29udHJvbDsAH0xqYXZhL2lvL0J5dGVBcnJheU91dHB1dFN0cmVhbTsAGkxqYXZhL2lvL0RhdGFPdXRwdXRTdHJlYW07ABVMamF2YS9pby9JbnB1dFN0cmVhbTsAFkxqYXZhL2lvL091dHB1dFN0cmVhbTsAFUxqYXZhL2lvL1ByaW50U3RyZWFtOwASTGphdmEvbGFuZy9PYmplY3Q7ABJMamF2YS9sYW5nL1N5c3RlbTsAAVYAAlZJAAJWTAABWgAEWkxJTAATW0xqYXZhL2xhbmcvU3RyaW5nOwAIY29tcHJlc3MABWZsdXNoAAJpbgAEbWFpbgADb3V0AARyZWFkAAdyZWN5Y2xlAAVyZXNldAAKc2NyZWVuc2hvdAAEc2l6ZQAId3JpdGVJbnQAB3dyaXRlVG8AAAABAAAJrAQAAAAMAAAAAAAAAAEAAAAAAAAAAQAAACIAAABwAAAAAgAAABAAAAD4AAAAAwAAAAcAAAA4AQAABAAAAAMAAACMAQAABQAAAA0AAACkAQAABgAAAAEAAAAMAgAAASAAAAEAAAAsAgAAARAAAAUAAAC8AgAAAiAAACIAAADqAgAAACAAAAEAAAC5BAAAABAAAAEAAADEBAAA"
}

/// O ajudante que fica aberto na TV recebendo teclas: 0,02 s cada, contra 1,1 s de um `input keyevent`. Tem uma conexão só dele.
extension Adb {
    /// "keyevent 22" ou "text ola". Volta quando a TV terminou de tratar a tecla.
    func tecla(_ linha: String) async throws {
        let antes = ultimo, t = Task { _ = await antes?.result; try Task.checkCancellation(); try await self.teclar(linha); return Data() }; ultimo = t
        _ = try await withTaskCancellationHandler { try await t.value } onCancel: { t.cancel() }
    }
    private func teclar(_ linha: String) async throws {
        // Parado há um tempo: uma tecla nula prova que o canal está vivo, sem o risco de repetir uma de verdade.
        if remoto != nil, Date().timeIntervalSince(usado) > 15 { do { try await passar("keyevent 0", 0.8) } catch { fechar() } }
        if fio == nil || remoto == nil {
            _ = try await ja("test -s \(Self.ajudante) || { echo \(Televisao.teclado) | base64 -d > \(Self.ajudante); chmod 600 \(Self.ajudante); }", 6)
            guard let f = fio else { throw ErroTV.naoAchei }; canal += 1; let meu = canal
            do {
                remoto = try await f.prazo(6) {
                    try await f.mandar(Self.pacote(Self.open, meu, 0, Data("exec:CLASSPATH=/system/framework/input.jar:\(Self.ajudante) exec app_process /system/bin Paraquedas 2>&1\0".utf8)))
                    while true { let m = try await receber(f); if m.b == meu { guard m.c == Self.okay else { throw ErroTV.recusou("A TV não aceitou o controle") }; return m.a } }
                }
            } catch { fechar(); throw error }
        }
        do { try await passar(linha, 8) } catch { fechar(); if error is NWError { throw ErroTV.naoAchei }; throw error }
    }
    private func passar(_ linha: String, _ limite: Double) async throws {
        guard let f = fio, let r = remoto else { throw ErroTV.naoAchei }; let meu = canal
        try await f.prazo(limite) {
            try await f.mandar(Self.pacote(Self.wrte, meu, r, Data((linha + "\n").utf8))); var dito = ""
            while !dito.contains(linha + "\n") {
                let m = try await receber(f); guard m.b == meu else { continue }
                if m.c == Self.wrte { dito += String(decoding: m.d, as: UTF8.self); try await f.mandar(Self.pacote(Self.okay, meu, r)) }
                if m.c == Self.clse { throw ErroTV.recusou(dito.contains("permission") ? "A TV não deixou apertar teclas" : "O controle da TV fechou") }
            }
        }
        usado = Date()
    }
    private static let ajudante = "/data/local/tmp/paraquedas1.dex"
}

/// O volume é do televisor, não do Fire TV: vai por Google Cast.
enum Cast {
    static func pacote(_ espaco: String, _ dados: [String: Any]) throws -> Data {
        func campo(_ n: UInt8, _ b: Data) -> Data { var t = b.count, r = Data([n << 3 | 2]); while t > 127 { r.append(UInt8(t & 127 | 128)); t >>= 7 }; r.append(UInt8(t)); return r + b }
        let c = Data([8, 0]) + campo(2, Data("sender-0".utf8)) + campo(3, Data("receiver-0".utf8)) + campo(4, Data("urn:x-cast:com.google.cast.\(espaco)".utf8)) + Data([0x28, 0]) + campo(6, try JSONSerialization.data(withJSONObject: dados))
        return withUnsafeBytes(of: UInt32(c.count).bigEndian) { Data($0) } + c
    }
    /// Sem `mudar`, só lê. Devolve o que o televisor diz depois.
    static func volume(_ ip: String, _ mudar: [String: Any]? = nil) async throws -> (nivel: Int, mudo: Bool) {
        let f = Fio(ip, 8009, tls: true); defer { f.fechar() }; try await f.abrir()
        return try await f.prazo(5) {
            try await f.mandar(pacote("tp.connection", ["type": "CONNECT"])); var r: (Int, Bool)?
            for (i, p) in ((mudar.map { [["type": "SET_VOLUME", "volume": $0]] } ?? []) + [["type": "GET_STATUS"]]).enumerated() {
                try await f.mandar(pacote("receiver", p.merging(["requestId": i + 1]) { $1 }))
                while true {
                    let t = try await f.ler(4).reduce(0) { $0 << 8 | Int($1) }; guard t > 0, t < 1 << 20 else { throw ErroTV.recusou("O televisor não entendeu o pedido de volume") }
                    let d = try await f.ler(t); guard let a = d.firstIndex(of: 0x7b), let b = d.lastIndex(of: 0x7d), a < b, let j = try? JSONSerialization.jsonObject(with: d[a...b]) as? [String: Any], j["requestId"] as? Int == i + 1 else { continue }
                    if let v = (j["status"] as? [String: Any])?["volume"] as? [String: Any], let n = v["level"] as? Double { r = (Int((n * 100).rounded()), v["muted"] as? Bool ?? false) }; break
                }
            }
            guard let r else { throw ErroTV.recusou("O televisor não informou o volume") }; return r
        }
    }
}
