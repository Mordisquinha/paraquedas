import AVFoundation
import CryptoKit
import Foundation

/// Algo que ele ouviu ou viu. Fica neste Mac; só volta ao Claude o que o dono pedir para lembrar (veja Lembranca).
public struct Momento: Codable, Sendable, Identifiable, Equatable {
    public enum Tipo: String, Codable, Sendable { case fala, tela, camera, video }
    public var id = UUID(), em: Date, tipo: Tipo, texto: String, app: String
    /// `comigo`: a fala era para ele. `arquivo`: áudio ou imagem, dentro da pasta do dia. `ponto`: segundo do áudio em que a fala começa; num vídeo, a duração.
    public var reuniao: Bool?, comigo: Bool?, arquivo: String?, ponto: Double?
    /// Som que saiu do próprio Mac: vídeo, música ou colega da chamada.
    public var doMac: Bool?
    /// Quem falou, quando não foi o dono: "Participante" ou o nome lido na chamada.
    public var quem: String?
    /// A frase inteira, relida no modo preciso, e o que ele decidiu fazer com ela. Mostra por que um pedido não andou.
    public var entendi: String?, porque: String?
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
    /// O microfone e o som do Mac correm separados: cada um com a sua frase aberta e o seu arquivo de áudio.
    @MainActor private final class Canal {
        let gravador: Gravador, sufixo: String
        var aberta: Momento?, abertaFim = Date.distantPast, ultima: (m: Momento, em: Date, final: Bool)?, clipe: (dia: String, nome: String, inicio: Date)?, calar: Task<Void, Never>?
        init(_ g: Gravador, _ s: String) { gravador = g; sufixo = s }
    }
    public nonisolated let gravador = Gravador(), gravadorDoMac = Gravador()
    private lazy var meu = Canal(gravador, "")
    private lazy var deles = Canal(gravadorDoMac, "-mac")
    private var vistas: [Data] = [], avisou = false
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
    public func ouvir(_ texto: String, final: Bool, app: String, doMac: Bool = false, reuniao: @autoclosure () -> Bool, em agora: Date = Date()) { ouvir(meu, texto, final, app, doMac, nil, reuniao, agora) }
    /// O que saiu do Mac: um participante da chamada ou um vídeo.
    public func ouvirMac(_ texto: String, final: Bool, app: String, quem: String?, reuniao: @autoclosure () -> Bool, em agora: Date = Date()) { ouvir(deles, texto, final, app, true, quem, reuniao, agora) }
    private func ouvir(_ c: Canal, _ texto: String, _ final: Bool, _ app: String, _ doMac: Bool, _ quem: String?, _ reuniao: () -> Bool, _ agora: Date) {
        let s = texto.trimmingCharacters(in: .whitespacesAndNewlines); guard ligado, !s.isEmpty else { return }
        if c.aberta == nil {
            if let u = c.ultima, !u.final, agora.timeIntervalSince(u.em) < 60, Self.mesma(u.m.texto, s) { c.aberta = u.m } else {
                guard final || s.count > 1, abrirAudio(c, agora) else { return }
                let p = c.clipe.map { max(0, agora.timeIntervalSince($0.inicio) - 1.2) }
                c.aberta = Momento(em: agora, tipo: .fala, texto: s, app: app, reuniao: reuniao() ? true : nil, arquivo: c.clipe.map { "audio/" + $0.nome }, ponto: p)
            }
        }
        if doMac { c.aberta?.doMac = true }; if let quem { c.aberta?.quem = quem }; c.aberta?.texto = s; c.abertaFim = agora
        if final { fecharFala(c, final: true) }
        c.calar?.cancel(); c.calar = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4)); if Task.isCancelled { return }; self?.fecharFala(c, final: false)
            try? await Task.sleep(for: .seconds(3)); if Task.isCancelled { return }; self?.fecharAudio(c)
        }
    }
    /// Esta fala, em curso ou recém-terminada, virou um pedido.
    public func comigo(_ fala: String) {
        if let a = meu.aberta, Self.mesma(a.texto, fala) { meu.aberta!.comigo = true; meu.aberta!.doMac = nil } else if var u = meu.ultima, Date().timeIntervalSince(u.em) < 20, Self.mesma(u.m.texto, fala) { u.m.comigo = true; u.m.doMac = nil; meu.ultima = u; guardar(u.m) }
    }
    /// O que ele entendeu da fala mais recente e o que resolveu.
    public func julgou(_ frase: String, _ motivo: String) {
        func por(_ m: inout Momento) { m.porque = motivo; m.entendi = normal(m.texto) == normal(frase) ? nil : frase }
        if meu.aberta != nil { por(&meu.aberta!) } else if var u = meu.ultima, Date().timeIntervalSince(u.em) < 30 { por(&u.m); meu.ultima = u; guardar(u.m) }
    }
    /// Outra parte do Histórico mudou (um pedido novo): quem estiver olhando atualiza.
    public func mudou() { versao += 1 }
    public nonisolated static func mesma(_ a: String, _ b: String) -> Bool {
        let x = normal(a), y = normal(b); if x.hasPrefix(y) || y.hasPrefix(x) { return true }
        let p = Set(x.split(separator: " ")), q = Set(y.split(separator: " ")); return !p.isEmpty && Double(p.intersection(q).count) >= 0.6 * Double(min(p.count, q.count)) && min(p.count, q.count) > 2
    }
    private func fecharFala(_ c: Canal, final: Bool) { guard let m = c.aberta else { return }; c.aberta = nil; c.ultima = (m, c.abertaFim, final); guardar(m) }
    private func abrirAudio(_ c: Canal, _ agora: Date) -> Bool {
        if let k = c.clipe, agora.timeIntervalSince(k.inicio) > 600 || k.dia != Self.chave(agora) { encerrarClipe(c) }
        guard c.clipe == nil else { return true }; guard temEspaco() else { return false }
        let dia = Self.chave(agora), nome = Self.fHora.string(from: agora) + c.sufixo + ".m4a"
        guard let u = preparar(dia, "audio")?.appendingPathComponent(nome) else { return false }
        c.clipe = (dia, nome, agora.addingTimeInterval(-c.gravador.comecar(u))); return true
    }
    private func encerrarClipe(_ c: Canal) { c.gravador.terminar(); c.clipe = nil }
    private func fecharAudio(_ c: Canal) { c.calar?.cancel(); fecharFala(c, final: false); encerrarClipe(c) }
    /// Fecha as falas e os áudios em curso, para poderem ser ouvidos ou exportados.
    public func fecharAudio() { fecharAudio(meu); fecharAudio(deles) }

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

    /// Traz para o dia o vídeo que a câmera gravou. Sem espaço, ou com o Histórico desligado, ele é apagado.
    public func filmou(_ de: URL, em: Date, dura: Double) {
        let dia = Self.chave(em), nome = Self.fHora.string(from: em) + ".mp4"
        guard ligado, temEspaco(), let u = preparar(dia, "camera")?.appendingPathComponent(nome), (try? FileManager.default.moveItem(at: de, to: u)) != nil else { try? FileManager.default.removeItem(at: de); return }
        guardar(Momento(em: em, tipo: .video, texto: "Vídeo da câmera", app: "", arquivo: "camera/\(nome)", ponto: dura))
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
        if let v = cache[dia] { return v }; let v = Self.lerDia(pasta, dia); cache[dia] = v; return v
    }
    /// O dia direto do disco, fora da tela principal.
    nonisolated static func lerDia(_ pasta: URL, _ dia: String) -> [Momento] {
        let decodifica = JSONDecoder(); decodifica.dateDecodingStrategy = .millisecondsSince1970
        var ordem: [UUID] = [], por: [UUID: Momento] = [:]
        for l in ((try? String(contentsOf: pasta.appendingPathComponent(dia).appendingPathComponent("dia.jsonl"), encoding: .utf8)) ?? "").split(separator: "\n") {
            guard let m = try? decodifica.decode(Momento.self, from: Data(l.utf8)) else { continue }
            if por[m.id] == nil { ordem.append(m.id) }; por[m.id] = m
        }
        return ordem.compactMap { por[$0] }.sorted { $0.em < $1.em }
    }
    public func dias() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: pasta.path)) ?? []).filter { Self.data($0) != nil }.sorted(by: >) }
    public nonisolated func tamanho(_ dia: String? = nil) -> Int {
        let e = FileManager.default.enumerator(at: dia.map(pastaDo) ?? pasta, includingPropertiesForKeys: [.fileSizeKey])
        var n = 0; while let u = e?.nextObject() as? URL { n += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }; return n
    }
    public func apagar(_ dia: String) throws { fecharAudio(); let u = pastaDo(dia); if Self.data(dia) != nil, FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }; esquecer() }
    public func apagarTudo() throws { fecharAudio(); for d in dias() { try FileManager.default.removeItem(at: pastaDo(d)) }; esquecer() }
    private func esquecer() { cache = [:]; meu.ultima = nil; deles.ultima = nil; vistas = []; versao += 1 }
}

/// Grava o som do microfone em AAC, a partir de alguns segundos antes de a fala ser reconhecida.
public final class Gravador: @unchecked Sendable {
    public init() {}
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
