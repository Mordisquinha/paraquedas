import CryptoKit
import Foundation
import Network

/// Acha as TVs de todas as marcas na rede: escuta quem se anuncia (Bonjour) e pergunta uma vez quem está aí (SSDP). Não testa endereço por endereço.
@MainActor public final class Varredura {
    public private(set) var achados: [Aparelho] = []
    public private(set) var negado = false
    public var aoMudar: () -> Void = {}
    private var buscas: [NWBrowser] = [], vistos: Set<String> = [], perguntas: Task<Void, Never>?
    public init() {}
    /// Com as TVs simuladas, só elas aparecem.
    nonisolated static let ensaio = ProcessInfo.processInfo.environment["PILOTO_TV_DESLOCA"] != nil
    nonisolated static let bonjour: [(tipo: String, marca: FamiliaTV)] = [("_amzn-wplay._tcp", .fireTV), ("_androidtvremote2._tcp", .google), ("_airplay._tcp", .samsung), ("_philipstv_s_rpc._tcp", .philips), ("_philipstv_rpc._tcp", .philips), ("_viziocast._tcp", .vizio)]
    nonisolated static let ssdp: [(alvo: String, marca: FamiliaTV)] = [("roku:ecp", .roku), ("urn:lge-com:service:webos-second-screen:1", .lg), ("urn:samsung.com:device:RemoteControlReceiver:1", .samsung), ("urn:samsung.com:service:MainTVAgent2:1", .samsung), ("urn:schemas-sony-com:service:ScalarWebAPI:1", .sony), ("urn:panasonic-com:service:p00NetworkControl:1", .panasonic)]

    public func ligar() {
        parar(); achados = []
        for (tipo, marca) in Self.bonjour where !Self.ensaio {
            let b = NWBrowser(for: .bonjourWithTXTRecord(type: tipo, domain: "local."), using: .tcp); buscas.append(b)
            b.stateUpdateHandler = { [weak self] e in Task { @MainActor in guard let self, marca == .fireTV else { return }; let n = if case .waiting = e { true } else { false }; if n != self.negado { self.negado = n; self.aoMudar() } } }
            b.browseResultsChangedHandler = { [weak self] rs, _ in Task { @MainActor in for r in rs { self?.ler(r, marca) } } }; b.start(queue: .main)
        }
        perguntas = Task { [weak self] in for n in 0..<8 { if n > 0 { try? await Task.sleep(for: .seconds(n < 3 ? 0.2 : 5)) }; if Task.isCancelled { return }; let v = await Self.perguntar(2.2); for x in v { await self?.descrever(x) } } }
    }
    public func parar() { buscas.forEach { $0.cancel() }; buscas = []; perguntas?.cancel(); perguntas = nil; vistos = [] }
    /// O mesmo aparelho aparece por mais de um caminho. Vale o controle mais completo: o do Google antes do próprio da Sony ou da Philips.
    private func juntar(_ a: Aparelho) {
        let ordem = FamiliaTV.allCases, novo = ordem.firstIndex(of: a.marca ?? .fireTV)!
        if let i = achados.firstIndex(where: { $0.ip == a.ip }) { if ordem.firstIndex(of: achados[i].marca ?? .fireTV)! <= novo { return }; achados.remove(at: i) }
        achados.append(a); achados.sort { ($0.nome, $0.id) < ($1.nome, $1.id) }; aoMudar()
    }
    private func ler(_ r: NWBrowser.Result, _ m: FamiliaTV) {
        guard case .service(let servico, let tipo, _, _) = r.endpoint, case .bonjour(let t) = r.metadata, !vistos.contains(tipo + servico) else { return }
        if m == .samsung, !(t["manufacturer"] ?? "").lowercased().hasPrefix("samsung") { return } // AirPlay também é caixa de som e computador
        vistos.insert(tipo + servico); let id = t[m == .fireTV ? "u" : m == .google ? "bt" : "deviceid"] ?? servico, nome = m == .fireTV ? t["n"] ?? "" : servico
        Task { let f = Fio(r.endpoint); defer { f.fechar() }; guard (try? await f.abrir(3)) != nil, let ip = f.ip else { vistos.remove(tipo + servico); return }
            juntar(Aparelho(id: "\(m.rawValue):\(id)".replacingOccurrences(of: "fireTV:", with: ""), nome: nome.isEmpty ? m.nome : nome, ip: ip, modelo: t["model"] ?? t["md"] ?? "", marca: m)) }
    }
    private func descrever(_ x: (ip: String, local: String, marca: FamiliaTV)) async {
        guard !vistos.contains(x.ip + x.marca.rawValue), let u = URL(string: x.local), u.host == x.ip else { return } // só pergunta a quem respondeu
        vistos.insert(x.ip + x.marca.rawValue); let caminho = u.path.isEmpty ? "/" : u.path + (u.query.map { "?" + $0 } ?? "")
        guard let v = try? await Http.pedir("GET", x.ip, UInt16(u.port ?? 80), caminho, limite: 3) else { vistos.remove(x.ip + x.marca.rawValue); return }
        let nome = Http.campo("friendlyName", v.texto) ?? "", id = Http.campo("UDN", v.texto) ?? x.ip
        juntar(Aparelho(id: "\(x.marca.rawValue):\(id)", nome: nome.isEmpty || nome.contains(x.ip) ? x.marca.nome : nome, ip: x.ip, modelo: Http.campo("modelName", v.texto) ?? "", marca: x.marca))
    }

    // MARK: a pergunta
    /// Uma pergunta para toda a rede; quem é TV responde com o endereço da própria ficha.
    nonisolated static func perguntar(_ s: Double) async -> [(ip: String, local: String, marca: FamiliaTV)] {
        await withCheckedContinuation { k in DispatchQueue.global(qos: .utility).async {
            let f = socket(AF_INET, SOCK_DGRAM, 0); guard f >= 0 else { k.resume(returning: []); return }; defer { close(f) }
            var t = timeval(tv_sec: 0, tv_usec: 200_000), ttl: UInt8 = 2; setsockopt(f, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size)); setsockopt(f, IPPROTO_IP, IP_MULTICAST_TTL, &ttl, 1)
            let casa = ensaio // no ensaio, a TV simulada responde neste Mac
            for (a, _) in ssdp { enviar(f, Data("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\nST: \(a)\r\n\r\n".utf8), casa ? "127.0.0.1" : "239.255.255.250", casa ? FamiliaTV.porta(1900) : 1900) }
            var r: [(ip: String, local: String, marca: FamiliaTV)] = [], b = [UInt8](repeating: 0, count: 4096); let fim = Date().addingTimeInterval(s)
            while Date() < fim, r.count < 60 {
                var de = sockaddr_in(), tam = socklen_t(MemoryLayout<sockaddr_in>.size)
                let n = withUnsafeMutablePointer(to: &de) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(f, &b, b.count, 0, $0, &tam) } }; guard n > 0 else { continue }
                var ip = [CChar](repeating: 0, count: 16); inet_ntop(AF_INET, &de.sin_addr, &ip, 16); let endereco = String(cString: ip)
                if let x = ler(String(decoding: b[..<n], as: UTF8.self)), !r.contains(where: { $0.ip == endereco && $0.marca == x.marca }) { r.append((endereco, x.local, x.marca)) }
            }
            k.resume(returning: r)
        } }
    }
    nonisolated static func ler(_ s: String) -> (local: String, marca: FamiliaTV)? {
        var h: [String: String] = [:]; for l in s.components(separatedBy: "\r\n") { if let i = l.firstIndex(of: ":") { h[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
        guard s.hasPrefix("HTTP/1.1 200"), let l = h["location"], let m = ssdp.first(where: { $0.alvo.lowercased() == h["st"]?.lowercased() }) else { return nil }; return (l, m.marca)
    }
    nonisolated private static func enviar(_ f: Int32, _ d: Data, _ ip: String, _ porta: UInt16) {
        var a = sockaddr_in(); a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); a.sin_family = sa_family_t(AF_INET); a.sin_port = porta.bigEndian; inet_pton(AF_INET, ip, &a.sin_addr)
        _ = d.withUnsafeBytes { b in withUnsafePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(f, b.baseAddress, d.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } }
    }
    nonisolated static func mandarUdp(_ d: Data, _ ip: String, _ porta: UInt16) { let f = socket(AF_INET, SOCK_DGRAM, 0); guard f >= 0 else { return }; defer { close(f) }; var sim: Int32 = 1; setsockopt(f, SOL_SOCKET, SO_BROADCAST, &sim, 4); enviar(f, d, ip, porta) }

    /// A mesma TV depois de trocar de endereço.
    static func achar(_ a: Aparelho, _ s: Double = 5) async -> Aparelho? {
        let v = Varredura(), fim = Date().addingTimeInterval(s); v.ligar(); defer { v.parar() }
        while Date() < fim, !Task.isCancelled { if let x = v.achados.first(where: { $0.mesma(a) }) { return x }; try? await Task.sleep(for: .milliseconds(100)) }
        return nil
    }
}

/// Percebe que o Mac entrou em outra rede. Não lê o nome do Wi-Fi, que exigiria permissão de localização: reconhece a rede pelo roteador.
@MainActor public final class Rede {
    public var aoTrocar: (String) -> Void = { _ in }
    private var olho: NWPathMonitor?, espera: Task<Void, Never>?, atual: String?
    public init() {}
    public func ligar(ultima: String?) {
        atual = ultima; let o = NWPathMonitor(); olho = o
        o.pathUpdateHandler = { [weak self] p in
            guard p.status == .satisfied, !p.usesInterfaceType(.cellular), p.usesInterfaceType(.wifi) || p.usesInterfaceType(.wiredEthernet), let g = p.gateways.compactMap({ if case .hostPort(let h, _) = $0, case .ipv4(let v) = h { return v.rawValue.map(String.init).joined(separator: ".") }; return nil }).first else { return }
            Task { @MainActor in self?.mudou(g) } }
        o.start(queue: .global(qos: .utility))
    }
    public func parar() { olho?.cancel(); olho = nil; espera?.cancel() }
    private func mudou(_ roteador: String) {
        espera?.cancel(); espera = Task { // a rede leva uns segundos para assentar
            for _ in 0..<5 { try? await Task.sleep(for: .seconds(2)); if Task.isCancelled { return }
                if let a = await Self.assinatura(roteador) { if a != atual { atual = a; aoTrocar(a) }; return } } }
    }
    /// Um resumo que não se desfaz do endereço do roteador: serve para reconhecer a rede, não para dizer qual é.
    nonisolated static func assinatura(_ roteador: String) async -> String? {
        await Task.detached { let p = Process(), s = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/arp"); p.arguments = ["-n", roteador]; p.standardOutput = s; p.standardError = FileHandle.nullDevice; guard (try? p.run()) != nil else { return nil }
            let t = String(decoding: s.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); p.waitUntilExit(); guard let m = t.firstMatch(of: #/ at ([0-9a-f:]{11,17}) /#) else { return nil }
            return SHA256.hash(data: Data("\(roteador) \(m.1)".utf8)).prefix(8).map { String(format: "%02x", $0) }.joined() }.value
    }
}
