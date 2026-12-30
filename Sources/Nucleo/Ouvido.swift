import AVFoundation
import Speech

/// Transcrição no próprio Mac (SpeechAnalyzer). O áudio não sai daqui; `aoSom` o entrega ao Diario, se a gravação estiver ligada.
public final class Ouvido: @unchecked Sendable {
    public struct Trecho: Sendable { public let texto: String; public let final: Bool
        public init(texto: String, final: Bool) { self.texto = texto; self.final = final } }
    /// Refeito a cada troca de aparelho: o macOS para o motor quando o microfone muda, e o antigo guarda o formato do anterior.
    private var motor: AVAudioEngine?
    private let fila = DispatchQueue(label: "microfone", qos: .userInitiated)
    private var montar: ((AVAudioEngine) throws -> Void)?, aparelho = AudioObjectID(0), aviso: NSObjectProtocol?, vigia: DispatchSourceTimer?, trocas: Aparelhos?
    private nonisolated(unsafe) var vez = 0 // qual motor vale: na troca, dois ficam abertos por um instante
    private var vistos = 0, mudos = 0, falhas = 0, proxima = Date.distantPast, avisos = 0, religadas = 0, reaberturas: [Date] = []
    /// Quantas vezes o microfone foi aberto de novo. Poucas é bom: cada uma pisca o ícone do macOS.
    public var vezesReaberto: Int { fila.sync { reaberturas.count } }
    public enum Troca: Sendable { case voltou(aparelho: String, outro: Bool), semMicrofone }
    /// O microfone parou e voltou, ou não há como voltar por enquanto.
    public var aoTrocar: (@Sendable (Troca) -> Void)?
    private var analisador: SpeechAnalyzer?
    private var fluxo: AsyncStream<AnalyzerInput>.Continuation?
    public struct Medida: Sendable { public var blocos = 0, pico: Float = 0, canais = 0, taxa = 0.0, canaisPico: [Float] = [] }
    private let trava = NSLock(); private var _medida = Medida()
    public var medida: Medida { trava.withLock { _medida } }
    public var aoSom: (@Sendable (AVAudioPCMBuffer) -> Void)?
    /// A voz começou (`frase` nil) ou parou, com a frase para transcrever.
    public var aoVoz: (@Sendable (_ numero: Int, _ frase: Frase?) -> Void)?
    private let escuta = Escuta()
    /// O que vier agora é outra frase, mesmo dito logo em seguida: um pedido terminou ou uma pergunta foi feita.
    public func virar() { escuta.virar() }
    public init() {}

    static func transcritor() -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: "pt_BR"), transcriptionOptions: [],
                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    }

    public static func transcrever(arquivo: URL) async throws -> String {
        let t = transcritor()
        let f = try AVAudioFile(forReading: arquivo)
        async let texto: String = { var s = ""; for try await r in t.results where r.isFinal { s += String(r.text.characters) }; return s }()
        let a = SpeechAnalyzer(modules: [t])
        if let ultimo = try await a.analyzeSequence(from: f) { try await a.finalizeAndFinish(through: ultimo) } else { await a.cancelAndFinishNow() }
        return try await texto.trimmingCharacters(in: .whitespaces)
    }

    /// O pacote de português da Apple. Num Mac novo ele não vem instalado, e sem ele não há transcrição.
    public static func idiomaPronto() async -> Bool { await AssetInventory.status(forModules: [transcritor()]) == .installed }
    public static func baixarIdioma() async throws { if let r = try await AssetInventory.assetInstallationRequest(supporting: [transcritor()]) { try await r.downloadAndInstall() } }

    /// `limpo`: tira o som do próprio Mac com o cancelador daqui, sem mexer no volume dos outros apps.
    /// `semEco`: o recurso do macOS, que baixa o microfone de todos; só para comparar.
    /// `arquivo`: em vez do microfone, uma gravação em tempo real. Só para os ensaios.
    public func ouvir(semEco: Bool = false, limpo: Bool = true, arquivo: URL? = nil, _ aoOuvir: @escaping @Sendable (Trecho) -> Void) async throws {
        if await !Self.idiomaPronto() { try await Self.baixarIdioma() }
        try await AssetInventory.reserve(locale: Locale(identifier: "pt_BR"))
        let t = Self.transcritor(), a = SpeechAnalyzer(modules: [t])
        guard let formato = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw CocoaError(.featureUnsupported) }
        let (seq, cont) = AsyncStream<AnalyzerInput>.makeStream()
        analisador = a; fluxo = cont; escuta.zerar()
        Task { do { for try await r in t.results { aoOuvir(Trecho(texto: String(r.text.characters), final: r.isFinal)) } } catch { NSLog("Transcrição parou: \(error)") } }
        try await a.start(inputSequence: seq)
        if let arquivo { try await tocar(arquivo); return }
        try fila.sync {
        montar = { [self] motor in
        vez += 1; let minha = vez
        let mic = motor.inputNode
        // Tira do microfone o som que sai do próprio Mac: colegas da chamada, vídeos e música.
        if semEco { try mic.setVoiceProcessingEnabled(true) }
        if semEco { mic.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min) }
        let f = mic.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
        var conhecido: (origem: AVAudioFormat, mono: AVAudioFormat, conv: AVAudioConverter)?
        // Sem formato fixo: no meio da troca de um fone Bluetooth ele muda, e pedir o errado derruba o app.
        mic.installTap(onBus: 0, bufferSize: 2048, format: nil) { [self] b, quando in
            guard minha == vez else { return }
            if conhecido?.origem != b.format { conhecido = AVAudioFormat(standardFormatWithSampleRate: b.format.sampleRate, channels: 1).flatMap { m in AVAudioConverter(from: m, to: formato).map { (b.format, m, $0) } } }
            guard let (origem, mono, conv) = conhecido, let m = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: b.frameLength), let de = b.floatChannelData, let para = m.floatChannelData else { return }
            m.frameLength = b.frameLength
            let picos = (0..<Int(origem.channelCount)).map { c in (0..<Int(b.frameLength)).reduce(Float(0)) { max($0, abs(de[c][$1])) } }
            let pico = picos.first ?? 0
            self.trava.withLock {
                if self._medida.canaisPico.count != picos.count { self._medida.canaisPico = picos } else { self._medida.canaisPico = zip(self._medida.canaisPico, picos).map { max($0, $1) } }
                self._medida.blocos += 1; self._medida.pico = max(self._medida.pico, pico); self._medida.canais = Int(origem.channelCount); self._medida.taxa = origem.sampleRate }
            memcpy(para[0], de[0], Int(b.frameLength) * MemoryLayout<Float>.size)
            let n = AVAudioFrameCount(Double(b.frameLength) * formato.sampleRate / origem.sampleRate) + 32
            guard let o = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: n) else { return }
            var dado = false
            conv.convert(to: o, error: nil) { _, s in if dado { s.pointee = .noDataNow; return nil }; dado = true; s.pointee = .haveData; return m }
            if limpo, !semEco, o.frameLength > 0, formato.sampleRate == Eco.taxa, let i = o.int16ChannelData {
                let c = Limpeza.uma.passar((0..<Int(o.frameLength)).map { Float(i[0][$0]) / 32768 }, hora: quando.hostTime)
                guard !c.isEmpty, let q = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(c.count)) else { return }
                q.frameLength = AVAudioFrameCount(c.count); for k in 0..<c.count { q.int16ChannelData![0][k] = Int16(max(-1, min(1, c[k])) * 32767) }
                entregar(q); return
            }
            if o.frameLength > 0 { entregar(o) }
        }
        }
        try abrir(); vistos = 0; mudos = 0; falhas = 0
        trocas = Aparelhos { [weak self] l in if l == .entrada { self?.conferirLogo() } }
        let v = DispatchSource.makeTimerSource(queue: fila); v.schedule(deadline: .now() + 1, repeating: 1); v.setEventHandler { [weak self] in self?.conferir() }; v.resume(); vigia = v
        }
    }

    /// Todo som do microfone passa por aqui: Histórico, fim de fala e transcrição ao vivo.
    private func entregar(_ b: AVAudioPCMBuffer) {
        aoSom?(b); fluxo?.yield(AnalyzerInput(buffer: b))
        guard let i = b.int16ChannelData, b.format.sampleRate == Eco.taxa else { return }
        switch escuta.passar(i[0], Int(b.frameLength)) { case .comecou(let n)?: aoVoz?(n, nil); case .parou(let f)?: aoVoz?(f.numero, f); case nil: break }
    }
    private func tocar(_ u: URL) async throws {
        let f = try AVAudioFile(forReading: u, commonFormat: .pcmFormatInt16, interleaved: false), t0 = Date(); var n = 0.0
        func esperar() async throws { n += 0.05; try await Task.sleep(for: .seconds(max(0, n - Date().timeIntervalSince(t0)))) }
        while f.framePosition < f.length { let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 800)!; try f.read(into: b, frameCount: 800); if b.frameLength == 0 { break }; entregar(b); try await esperar() }
        for _ in 0..<70 { let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 800)!; b.frameLength = 800; for k in 0..<800 { b.int16ChannelData![0][k] = Int16.random(in: -20...20) }; entregar(b); try await esperar() }
    }

    // Daqui para baixo, tudo na `fila`.
    private func abrir() throws {
        let m = AVAudioEngine(), d = Aparelhos.entrada; guard d != 0 else { throw CocoaError(.featureUnsupported) }
        do { try montar?(m); m.prepare(); try m.start() } catch { m.inputNode.removeTap(onBus: 0); m.stop(); throw error }
        // O novo abre antes de o antigo fechar: um fone Bluetooth sai do modo de chamada quando ninguém o usa, e isso geraria outra troca.
        largar(); motor = m; aparelho = d; religadas = 0
        aviso = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: m, queue: nil) { [weak self] _ in self?.conferirLogo() }
    }
    private func largar() { if let aviso { NotificationCenter.default.removeObserver(aviso) }; aviso = nil; motor?.inputNode.removeTap(onBus: 0); motor?.stop(); motor = nil }
    /// Um fone manda vários avisos seguidos ao entrar: só o último, depois de meio segundo de sossego, vale.
    private func conferirLogo() { fila.async { [weak self] in guard let self, vigia != nil else { return }; avisos += 1; let a = avisos; fila.asyncAfter(deadline: .now() + 0.5) { [weak self] in if let self, a == avisos { conferir(tique: false) } } } }
    /// Vale o som chegando, não o que o motor diz de si. Primeiro religa o mesmo motor; só abre outro se o aparelho mudou ou se religar não bastou.
    private func conferir(tique: Bool = true) {
        guard vigia != nil else { return }
        let n = medida.blocos, outro = Aparelhos.entrada != aparelho
        if tique { mudos = n == vistos ? mudos + 1 : 0; vistos = n }
        if !outro, motor?.isRunning == true, mudos < 3 { if tique, mudos == 0 { religadas = 0; falhas = 0 }; return }
        guard Date() >= proxima else { return }
        if !outro, religadas < 2, let m = motor, !m.isRunning {
            religadas += 1; proxima = Date().addingTimeInterval(1); m.prepare(); if (try? m.start()) != nil { mudos = 0; aoTrocar?(.voltou(aparelho: Aparelhos.nome(aparelho), outro: false)); return }
        }
        // Se está reabrindo demais, espera cada vez mais: ciclo nenhum vale um microfone piscando.
        reaberturas.append(Date()); let recentes = reaberturas.filter { $0.timeIntervalSinceNow > -30 }.count
        do { let antes = aparelho; try abrir(); mudos = 0; falhas = 0; proxima = Date().addingTimeInterval(min(20, pow(2, Double(recentes - 1)))); aoTrocar?(.voltou(aparelho: Aparelhos.nome(aparelho), outro: aparelho != antes)) }
        catch { falhas += 1; proxima = Date().addingTimeInterval(min(10, Double(falhas))); if falhas == 3 { aoTrocar?(.semMicrofone) } }
    }
    public func parar() async {
        fila.sync { vigia?.cancel(); vigia = nil; trocas = nil; largar(); montar = nil }; fluxo?.finish(); await analisador?.cancelAndFinishNow(); analisador = nil
    }
}
