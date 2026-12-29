import AVFoundation
import CryptoKit
import Foundation

/// Algo que ele ouviu ou viu. Fica só neste Mac: nunca acompanha os pedidos enviados ao Claude.
public struct Momento: Codable, Sendable, Identifiable, Equatable {
    public enum Tipo: String, Codable, Sendable { case fala, tela, camera }
    public var id = UUID(), em: Date, tipo: Tipo, texto: String, app: String
    /// `comigo`: a fala era para ele. `arquivo`: áudio ou imagem, dentro da pasta do dia. `ponto`: segundo do áudio em que a fala começa.
    public var reuniao: Bool?, comigo: Bool?, arquivo: String?, ponto: Double?
    /// Som que saiu do próprio Mac: vídeo, música ou colega da chamada.
    public var doMac: Bool?
    public init(em: Date, tipo: Tipo, texto: String, app: String, reuniao: Bool? = nil, arquivo: String? = nil, ponto: Double? = nil) {
        self.em = em; self.tipo = tipo; self.texto = texto; self.app = app; self.reuniao = reuniao; self.arquivo = arquivo; self.ponto = ponto
    }
}
/// Por onde passam as imagens que ele vê.
@MainActor public enum Testemunho { public static var aoVer: (Momento.Tipo, Data, String, String) -> Void = { _, _, _, _ in } }

/// Tudo o que ele ouviu e viu, uma pasta por dia: `2026-12-28/dia.jsonl`, `audio/`, `telas/`, `camera/`. Legível só pelo dono do Mac.
@MainActor public final class Diario: ObservableObject {
    @Published public private(set) var versao = 0
    @Published public var ligado = true { didSet { if !ligado { fecharAudio() }; if ligado != oldValue { avisou = false; aoLigar(ligado) } } }
    public var aoLigar: (Bool) -> Void = { _ in }
    public nonisolated let pasta: URL
    /// Avisa uma vez quando não dá para gravar (disco cheio ou erro).
    public var aoFalhar: (String) -> Void = { _ in }
    public nonisolated let gravador = Gravador()
    private var aberta: Momento?, abertaFim = Date.distantPast, ultima: (m: Momento, em: Date, final: Bool)?
    private var clipe: (dia: String, nome: String, inicio: Date)?, calar: Task<Void, Never>?, vistas: [Data] = [], avisou = false
    private var cache: [String: [Momento]] = [:]
    /// Espaço que ele sempre deixa livre no disco.
    static let folga = 5_000_000_000

    public init(_ pasta: URL) { self.pasta = pasta }

    private nonisolated static let fDia: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    private static let fHora: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH-mm-ss-SSS"; return f }()
    public nonisolated static func chave(_ d: Date) -> String { fDia.string(from: d) }
    public nonisolated static func data(_ chave: String) -> Date? { fDia.date(from: chave) }
    public nonisolated func pastaDo(_ dia: String) -> URL { pasta.appendingPathComponent(dia, isDirectory: true) }

    // MARK: ouvir
    /// Recebe a transcrição enquanto ela cresce. A mesma fala é uma linha só; a conversa sem pausa longa é um áudio só.
    public func ouvir(_ texto: String, final: Bool, app: String, doMac: Bool = false, reuniao: @autoclosure () -> Bool, em agora: Date = Date()) {
        let s = texto.trimmingCharacters(in: .whitespacesAndNewlines); guard ligado, !s.isEmpty else { return }
        if aberta == nil {
            if let u = ultima, !u.final, agora.timeIntervalSince(u.em) < 60, Self.mesma(u.m.texto, s) { aberta = u.m } else {
                guard final || s.count > 1, abrirAudio(agora) else { return }
                let p = clipe.map { max(0, agora.timeIntervalSince($0.inicio) - 1.2) }
                aberta = Momento(em: agora, tipo: .fala, texto: s, app: app, reuniao: reuniao() ? true : nil, arquivo: clipe.map { "audio/" + $0.nome }, ponto: p)
            }
        }
        if doMac { aberta?.doMac = true }; aberta?.texto = s; abertaFim = agora
        if final { fecharFala(final: true) }
        calar?.cancel(); calar = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4)); if Task.isCancelled { return }; self?.fecharFala(final: false)
            try? await Task.sleep(for: .seconds(3)); if Task.isCancelled { return }; self?.fecharAudio()
        }
    }
    /// Esta fala, em curso ou recém-terminada, virou um pedido.
    public func comigo(_ fala: String) {
        if let a = aberta, Self.mesma(a.texto, fala) { aberta!.comigo = true } else if var u = ultima, Date().timeIntervalSince(u.em) < 20, Self.mesma(u.m.texto, fala) { u.m.comigo = true; ultima = u; guardar(u.m) }
    }
    /// Outra parte do Histórico mudou (um pedido novo): quem estiver olhando atualiza.
    public func mudou() { versao += 1 }
    public nonisolated static func mesma(_ a: String, _ b: String) -> Bool {
        let x = normal(a), y = normal(b); if x.hasPrefix(y) || y.hasPrefix(x) { return true }
        let p = Set(x.split(separator: " ")), q = Set(y.split(separator: " ")); return !p.isEmpty && Double(p.intersection(q).count) >= 0.6 * Double(min(p.count, q.count)) && min(p.count, q.count) > 2
    }
    private func fecharFala(final: Bool) { guard let m = aberta else { return }; aberta = nil; ultima = (m, abertaFim, final); guardar(m) }
    private func abrirAudio(_ agora: Date) -> Bool {
        if let c = clipe, agora.timeIntervalSince(c.inicio) > 600 || c.dia != Self.chave(agora) { encerrarClipe() }
        guard clipe == nil else { return true }; guard temEspaco() else { return false }
        let dia = Self.chave(agora), nome = Self.fHora.string(from: agora) + ".m4a"
        guard let u = preparar(dia, "audio")?.appendingPathComponent(nome) else { return false }
        clipe = (dia, nome, agora.addingTimeInterval(-gravador.comecar(u))); return true
    }
    private func encerrarClipe() { gravador.terminar(); clipe = nil }
    /// Fecha a fala e o áudio em curso, para poderem ser ouvidos ou exportados.
    public func fecharAudio() { calar?.cancel(); fecharFala(final: false); encerrarClipe() }

    // MARK: ver
    public func ver(_ tipo: Momento.Tipo, _ jpeg: Data, app: String, titulo: String, em agora: Date = Date()) {
        guard ligado else { return }
        let h = Data(SHA256.hash(data: jpeg)); guard !vistas.contains(h), temEspaco() else { return } // a mesma imagem não entra duas vezes
        vistas.append(h); if vistas.count > 12 { vistas.removeFirst() }
        let dia = Self.chave(agora), sub = tipo == .camera ? "camera" : "telas", nome = Self.fHora.string(from: agora) + "-\(String(UUID().uuidString.prefix(4))).jpg"
        guard let u = preparar(dia, sub)?.appendingPathComponent(nome) else { return }
        let m = Momento(em: agora, tipo: tipo, texto: titulo, app: app, arquivo: "\(sub)/\(nome)")
        guard FileManager.default.createFile(atPath: u.path, contents: jpeg, attributes: [.posixPermissions: 0o600]) else { falhar("Não consegui salvar uma imagem no Histórico"); return }
        guardar(m)
    }

    // MARK: disco
    private func temEspaco() -> Bool {
        let v = try? pasta.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        if let v, v > 0, v < Self.folga { falhar("Parei de gravar o Histórico: restam menos de 5 GB no Mac"); return false }; return true
    }
    private func falhar(_ s: String) { if !avisou { avisou = true; aoFalhar(s) } }
    private func preparar(_ dia: String, _ sub: String) -> URL? {
        let u = pastaDo(dia).appendingPathComponent(sub, isDirectory: true)
        do { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); return u } catch { falhar("Não consegui criar a pasta do Histórico"); return nil }
    }
    private static let codifica: JSONEncoder = { let c = JSONEncoder(); c.dateEncodingStrategy = .millisecondsSince1970; c.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return c }()
    private static let decodifica: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970; return d }()
    /// Só acrescenta linhas. Uma correção repete o `id`, e vale a última.
    private func guardar(_ m: Momento) {
        let dia = Self.chave(m.em); guard preparar(dia, "") != nil, let d = try? Self.codifica.encode(m) else { return }
        let u = pastaDo(dia).appendingPathComponent("dia.jsonl")
        if !FileManager.default.fileExists(atPath: u.path) { FileManager.default.createFile(atPath: u.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        do { let h = try FileHandle(forWritingTo: u); defer { try? h.close() }; try h.seekToEnd(); try h.write(contentsOf: d + Data([10])) } catch { falhar("Não consegui gravar no Histórico"); return }
        if var v = cache[dia] { if let i = v.lastIndex(where: { $0.id == m.id }) { v[i] = m } else { v.append(m) }; cache[dia] = v }
        versao += 1
    }
    public func momentos(_ dia: String) -> [Momento] {
        if let v = cache[dia] { return v }
        var ordem: [UUID] = [], por: [UUID: Momento] = [:]
        for l in ((try? String(contentsOf: pastaDo(dia).appendingPathComponent("dia.jsonl"), encoding: .utf8)) ?? "").split(separator: "\n") {
            guard let m = try? Self.decodifica.decode(Momento.self, from: Data(l.utf8)) else { continue }
            if por[m.id] == nil { ordem.append(m.id) }; por[m.id] = m
        }
        let v = ordem.compactMap { por[$0] }.sorted { $0.em < $1.em }; cache[dia] = v; return v
    }
    public func dias() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: pasta.path)) ?? []).filter { Self.data($0) != nil }.sorted(by: >) }
    public nonisolated func tamanho(_ dia: String? = nil) -> Int {
        let e = FileManager.default.enumerator(at: dia.map(pastaDo) ?? pasta, includingPropertiesForKeys: [.fileSizeKey])
        var n = 0; while let u = e?.nextObject() as? URL { n += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }; return n
    }
    public func apagar(_ dia: String) throws { fecharAudio(); let u = pastaDo(dia); if Self.data(dia) != nil, FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }; esquecer() }
    public func apagarTudo() throws { fecharAudio(); for d in dias() { try FileManager.default.removeItem(at: pastaDo(d)) }; esquecer() }
    private func esquecer() { cache = [:]; ultima = nil; vistas = []; versao += 1 }
}

/// Grava o som do microfone em AAC, a partir de alguns segundos antes de a fala ser reconhecida.
public final class Gravador: @unchecked Sendable {
    private let fila = DispatchQueue(label: "gravador", qos: .utility)
    private var arquivo: AVAudioFile?, antes: [AVAudioPCMBuffer] = [], quadros = 0
    static let previo = 4.0
    public func receber(_ b: AVAudioPCMBuffer) {
        fila.async { [self] in
            if let a = arquivo { try? a.write(from: b); return }
            antes.append(b); quadros += Int(b.frameLength)
            while let p = antes.first, Double(quadros - Int(p.frameLength)) > Self.previo * b.format.sampleRate { quadros -= Int(p.frameLength); antes.removeFirst() }
        }
    }
    /// Devolve quantos segundos de som anterior entraram no arquivo. Sem som chegando (pedido em ensaio), o arquivo nem é criado.
    func comecar(_ u: URL) -> Double {
        fila.sync {
            guard let f = antes.first?.format else { return 0 }
            let conf: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: f.sampleRate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32000]
            guard let a = try? AVAudioFile(forWriting: u, settings: conf, commonFormat: f.commonFormat, interleaved: f.isInterleaved) else { return 0 }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
            for b in antes { try? a.write(from: b) }
            let s = Double(quadros) / f.sampleRate; antes = []; quadros = 0; arquivo = a; return s
        }
    }
    func terminar() { fila.sync { arquivo?.close(); arquivo = nil } }
    /// Ao trocar de microfone, o som guardado do anterior não serve mais.
    public func limpar() { fila.sync { arquivo?.close(); arquivo = nil; antes = []; quadros = 0 } }
}
