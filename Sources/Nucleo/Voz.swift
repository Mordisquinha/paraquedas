import AVFoundation
import OSLog

/// Fala as respostas com a voz Santa. Se o modelo dela faltar ou falhar, usa a melhor voz em português do macOS.
@MainActor public final class Voz: NSObject, AVSpeechSynthesizerDelegate {
    private let s = AVSpeechSynthesizer()
    private var texto = "", mistura = Mistura()
    public private(set) var calou = Date.distantPast
    public var aoCalar: () -> Void = {}
    public var falando: Bool { fala != nil || s.isSpeaking }
    private var carga: Task<Santa?, Never>?, fala: Task<Void, Never>?, alto: Alto?
    public var volume: Float = 1
    public var faladas: Int { mistura.faladas }
    /// Quanto demorou do pedido até o primeiro som, para medir.
    public private(set) var demora = 0.0
    private let diario = Logger(subsystem: "local.piloto.macos", category: "uso")
    /// `modelo`: pasta da voz Santa. Carrega em segundo plano, para a primeira resposta não esperar.
    public init(modelo: URL? = nil) {
        super.init(); s.delegate = self; guard let modelo else { return }
        carga = Task.detached(priority: .utility) { [diario] in
            let t = Date()
            do { let v = try Santa(modelo); diario.notice("voz carregada em \(Date().timeIntervalSince(t), privacy: .public)s"); return v } catch { diario.error("voz Santa não carregou: \(error.localizedDescription, privacy: .public)"); return nil }
        }
    }
    public func pronta() async -> Bool { await carga?.value != nil }
    public static func melhor() -> AVSpeechSynthesisVoice? {
        let v = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "pt-BR" }
        return v.max { ($0.quality.rawValue, $0.name.hasPrefix("Luciana") ? 1 : 0) < ($1.quality.rawValue, $1.name.hasPrefix("Luciana") ? 1 : 0) }
    }
    public func falar(_ t: String) {
        let f = Self.falavel(t); guard !f.isEmpty else { return }
        calar(); texto = f; mistura = Mistura(f); guard let carga else { doMac(f); return }
        let t0 = Date(), palavras = normal(f).split(separator: " ").count
        fala = Task {
            guard let v = await carga.value else { if !Task.isCancelled { fala = nil; doMac(f) }; return }
            let partes = await Task.detached { Santa.trechos(f) }.value; guard !Task.isCancelled else { return }
            do {
                let a = try Alto(volume: volume); alto = a; a.prever(partes.reduce(0) { $0 + $1.count })
                let anda = Task { while !Task.isCancelled { mistura.faladas = Int((a.andamento * Double(palavras)).rounded(.up)); try? await Task.sleep(for: .milliseconds(80)) } }; defer { anda.cancel() }
                var trocas = 0 // a saída de som mudou no meio (fone): abre de novo e continua de onde parou
                @MainActor func seguir() throws { guard a.travou, trocas < 4 else { return }; trocas += 1; diario.notice("saída de som mudou; continua"); try a.reabrir() }
                for (i, p) in partes.enumerated() {
                    let som = try await v.som(p); guard !Task.isCancelled else { return }
                    if i == 0 { demora = Date().timeIntervalSince(t0); diario.notice("primeiro som em \(self.demora, privacy: .public)s") }; a.juntar(som, letras: p.count); try seguir()
                }
                while !a.vazio, !a.travou || trocas < 4 { try seguir(); try? await Task.sleep(for: .milliseconds(40)); if Task.isCancelled { return } }
                diario.notice("falou tudo=\(a.vazio, privacy: .public)"); a.parar()
            } catch { guard !Task.isCancelled else { return }; diario.error("voz Santa falhou: \(error.localizedDescription, privacy: .public)"); let comecou = alto?.andamento ?? 0 > 0; alto?.parar(); alto = nil; fala = nil; if !comecou { doMac(f) }; return }
            alto = nil; fala = nil; calou = Date(); aoCalar()
        }
    }
    /// Só para o ensaio: conta como falando, sem som.
    public func fingir(_ s: Double) { calar(); fala = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { fala = nil } } }
    private func doMac(_ f: String) {
        let u = AVSpeechUtterance(string: f); u.voice = Self.melhor(); u.rate = 0.53; s.speak(u)
    }
    @discardableResult public func calar() -> Bool { guard falando else { return false }; calou = Date(); fala?.cancel(); fala = nil; alto?.parar(); alto = nil; s.stopSpeaking(at: .immediate); return true }
    /// Tira da transcrição a própria resposta e devolve só o que o dono disse. `porCima`: ele está falando durante a resposta.
    public func doDono(_ ouvido: String, final: Bool) -> (texto: String, porCima: Bool) { mistura.doDono(ouvido, final: final, falando: falando, calou: calou) }
    /// Endereços, fontes e marcação ficam só no texto.
    public static func falavel(_ t: String) -> String {
        var r = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        r = r.replacingOccurrences(of: #"\(?\bFontes?:.{0,120}$"#, with: "", options: [.regularExpression, .caseInsensitive])
        r = r.replacingOccurrences(of: #"https?://\S+|\bwww\.\S+"#, with: "", options: .regularExpression)
        return r.replacingOccurrences(of: #"[*_`#“”"]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) {
        let n = normal((u.speechString as NSString).substring(to: min(u.speechString.utf16.count, r.location + r.length))).split(separator: " ").count
        Task { @MainActor in if u.speechString == self.texto { self.mistura.faladas = n } }
    }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.calou = Date(); self.aoCalar() } }
}
