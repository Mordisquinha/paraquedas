import AVFoundation

/// Fala as respostas com a voz do próprio macOS. Usa a melhor voz em português do Brasil instalada.
@MainActor public final class Voz: NSObject, AVSpeechSynthesizerDelegate {
    private let s = AVSpeechSynthesizer()
    private var texto = "", mistura = Mistura()
    public private(set) var calou = Date.distantPast
    public var aoCalar: () -> Void = {}
    public var falando: Bool { s.isSpeaking }
    public override init() { super.init(); s.delegate = self }
    public static func melhor() -> AVSpeechSynthesisVoice? {
        let v = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "pt-BR" }
        return v.max { ($0.quality.rawValue, $0.name.hasPrefix("Luciana") ? 1 : 0) < ($1.quality.rawValue, $1.name.hasPrefix("Luciana") ? 1 : 0) }
    }
    public func falar(_ t: String) {
        let f = Self.falavel(t); guard !f.isEmpty else { return }
        calar(); texto = f; mistura = Mistura(f)
        let u = AVSpeechUtterance(string: f); u.voice = Self.melhor(); u.rate = 0.53; s.speak(u)
    }
    @discardableResult public func calar() -> Bool { guard s.isSpeaking else { return false }; calou = Date(); s.stopSpeaking(at: .immediate); return true }
    /// Tira da transcrição a própria resposta e devolve só o que o dono disse. `porCima`: ele está falando durante a resposta.
    public func doDono(_ ouvido: String, final: Bool) -> (texto: String, porCima: Bool) { mistura.doDono(ouvido, final: final, falando: falando, calou: calou) }
    /// Endereços, fontes e marcação ficam só no texto.
    public static func falavel(_ t: String) -> String {
        var r = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        r = r.replacingOccurrences(of: #"\(?\bFontes?:.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        r = r.replacingOccurrences(of: #"https?://\S+|\bwww\.\S+"#, with: "", options: .regularExpression)
        return r.replacingOccurrences(of: #"[*_`#“”"]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) {
        let n = normal((u.speechString as NSString).substring(to: min(u.speechString.utf16.count, r.location + r.length))).split(separator: " ").count
        Task { @MainActor in if u.speechString == self.texto { self.mistura.faladas = n } }
    }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.calou = Date(); self.aoCalar() } }
}
