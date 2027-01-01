import CoreImage
import Darwin
import Foundation
import Network
import Security

/// Liga o app à extensão do navegador, sem sair deste Mac. Hoje leva a imagem da câmera com os efeitos.
/// A imagem é da câmera, então a porta só atende a própria extensão (pela origem, que um site não consegue forjar) rodando num navegador de verdade (pela assinatura do processo, que outro programa não tem).
public final class Ponte: @unchecked Sendable {
    public static let porta: UInt16 = 47863, extensao = "pcplacmahfpkndnflcoofljgafbdbhej"
    /// Alguma ligação está pedindo a imagem.
    public var aoPedir: ((Bool) -> Void)?
    /// A extensão deu sinal de vida, com a versão dela.
    public var aoVer: ((String) -> Void)?
    public var ligado: () -> Bool = { true }, versao = ""
    /// Quem está do outro lado é um navegador assinado? Trocável só no ensaio.
    var confere: (NWConnection) -> Bool = Ponte.navegador
    private final class Lado { let c: NWConnection; var video = false, devendo = 0; init(_ c: NWConnection) { self.c = c } }
    private let fila = DispatchQueue(label: "ponte"), pintura = DispatchQueue(label: "ponte.jpeg", qos: .userInteractive), ci = CIContext(options: [.cacheIntermediates: false])
    private var escuta: NWListener?, lados: [ObjectIdentifier: Lado] = [:], pedindo = false, pintando = false, tentar = true, onde = Ponte.porta
    public init() {}

    public func abrir(porta: UInt16 = Ponte.porta) { fila.async { self.tentar = true; self.onde = porta; self.escutar() } }
    public func fechar() { fila.sync { tentar = false; escuta?.cancel(); escuta = nil; lados.values.forEach { $0.c.cancel() }; lados = [:]; contar() } }
    private func escutar() {
        guard tentar, escuta == nil else { return }
        let ws = NWProtocolWebSocket.Options(); ws.autoReplyPing = true; ws.maximumMessageSize = 4096
        ws.setClientRequestHandler(fila) { _, cabecalhos in .init(status: cabecalhos.contains { $0.name.lowercased() == "origin" && $0.value == "chrome-extension://\(Ponte.extensao)" } ? .accept : .reject, subprotocol: nil) }
        let p = NWParameters.tcp; p.defaultProtocolStack.applicationProtocols.insert(ws, at: 0); p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .init(rawValue: onde)!); p.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: p) else { return }; escuta = l
        l.newConnectionHandler = { [weak self] c in self?.receber(c) }
        // A porta pode estar com a versão que acabou de fechar: tenta de novo.
        l.stateUpdateHandler = { [weak self, weak l] s in if case .failed = s, let self { l?.cancel(); self.escuta = nil; self.fila.asyncAfter(deadline: .now() + 3) { self.escutar() } } }
        l.start(queue: fila)
    }
    private func receber(_ c: NWConnection) {
        let k = ObjectIdentifier(c); guard lados.count < 16 else { c.cancel(); return }
        c.stateUpdateHandler = { [weak self] s in guard let self else { return }
            switch s {
            case .ready: guard self.confere(c) else { c.cancel(); return }; self.lados[k] = Lado(c); self.ler(c)
            case .failed, .cancelled: self.lados[k] = nil; self.contar()
            default: break
            } }
        c.start(queue: fila)
    }
    private func ler(_ c: NWConnection) {
        c.receiveMessage { [weak self] d, ctx, _, erro in guard let self, let l = self.lados[ObjectIdentifier(c)] else { return }
            if erro != nil || (ctx?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode == .close { c.cancel(); return }
            if let d, d == Data("q".utf8) { l.devendo = max(0, l.devendo - 1) } else if let d, let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let tipo = m["tipo"] as? String {
                if let v = m["versao"] as? String { self.aoVer?(String(v.prefix(12))) }
                if tipo == "ola" { self.dizer(c, ["tipo": "ola", "ligado": self.ligado(), "versao": self.pedindo ? "" : self.versao]) }
                if tipo == "video" { if self.ligado() { l.video = true; self.contar() } else { self.dizer(c, ["tipo": "desligado"]) } }
            }
            self.ler(c) }
    }
    private func dizer(_ c: NWConnection, _ m: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: m) else { return }
        c.send(content: d, contentContext: .init(identifier: "texto", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)]), isComplete: true, completion: .idempotent)
    }
    private func contar() { let p = lados.values.contains { $0.video }; if p != pedindo { pedindo = p; aoPedir?(p) } }
    /// A câmera não abriu: a página usa a normal.
    public func falhou() { fila.async { for l in self.lados.values where l.video { self.dizer(l.c, ["tipo": "erro"]); l.video = false }; self.contar() } }

    /// Um quadro pronto. Se o anterior ainda está a caminho, este é descartado: atraso não se acumula.
    public func mandar(_ q: CVPixelBuffer, sumida: Bool) {
        fila.async {
            guard !self.pintando, self.lados.values.contains(where: { $0.video && $0.devendo < 2 }) else { return }; self.pintando = true
            self.pintura.async {
                let j = self.ci.jpegRepresentation(of: CIImage(cvPixelBuffer: q), colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.82])
                self.fila.async { self.pintando = false; guard let j else { return }; let d = Data([sumida ? 1 : 0]) + j
                    for l in self.lados.values where l.video && l.devendo < 2 { l.devendo += 1; l.c.send(content: d, contentContext: .init(identifier: "quadro", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)]), isComplete: true, completion: .idempotent) } }
            }
        }
    }

    /// Google, Microsoft, Brave, The Browser Company, Opera e Vivaldi.
    static let equipes = ["EQHXZ8M8AV", "UBF8T346G9", "KL8N8XSYF4", "S6N382Y83G", "A2P9LX4JPN", "4XF3XNRN6Y"]
    static func navegador(_ c: NWConnection) -> Bool { guard case .hostPort(_, let p) = c.endpoint, let pid = dono(p.rawValue) else { return false }; return assinado(pid) }
    static func assinado(_ pid: pid_t) -> Bool {
        var g: SecCode?, r: SecRequirement?; let regra = "anchor apple generic and (" + equipes.map { "certificate leaf[subject.OU] = \"\($0)\"" }.joined(separator: " or ") + ")"
        guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: pid] as CFDictionary, [], &g) == errSecSuccess, let g, SecRequirementCreateWithString(regra as CFString, [], &r) == errSecSuccess else { return false }
        return SecCodeCheckValidity(g, [], r) == errSecSuccess
    }
    /// De quem é esta porta aqui no Mac.
    static func dono(_ porta: UInt16) -> pid_t? {
        var ps = [pid_t](repeating: 0, count: 8192); let n = Int(proc_listpids(UInt32(PROC_ALL_PIDS), 0, &ps, Int32(ps.count * MemoryLayout<pid_t>.size))) / MemoryLayout<pid_t>.size
        for p in ps.prefix(n) where p > 0 && p != getpid() {
            var fs = [proc_fdinfo](repeating: .init(), count: 4096); let m = Int(proc_pidinfo(p, PROC_PIDLISTFDS, 0, &fs, Int32(fs.count * MemoryLayout<proc_fdinfo>.stride))) / MemoryLayout<proc_fdinfo>.stride; guard m > 0 else { continue }
            for f in fs.prefix(m) where f.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                var s = socket_fdinfo(); guard proc_pidfdinfo(p, f.proc_fd, PROC_PIDFDSOCKETINFO, &s, Int32(MemoryLayout<socket_fdinfo>.size)) > 0, s.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
                if UInt16(truncatingIfNeeded: s.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport).byteSwapped == porta { return p }
            }
        }
        return nil
    }
}
