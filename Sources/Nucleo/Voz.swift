import AVFoundation

/// Fala as respostas com a voz do próprio macOS. Usa a melhor voz em português do Brasil instalada.
@MainActor public final class Voz: NSObject, AVSpeechSynthesizerDelegate {
    private let s = AVSpeechSynthesizer()
    private var dito: Set<String> = []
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
        calar(); dito = Set(normal(f).split(separator: " ").map(String.init))
        let u = AVSpeechUtterance(string: f); u.voice = Self.melhor(); u.rate = 0.53; s.speak(u)
    }
    @discardableResult public func calar() -> Bool { guard s.isSpeaking else { return false }; calou = Date(); s.stopSpeaking(at: .immediate); return true }
    /// O microfone pode captar a própria voz dele: o que repete o que acabou de ser dito não é o dono falando.
    public func eco(_ ouvido: String, agora: Date = Date()) -> Bool {
        guard s.isSpeaking || agora.timeIntervalSince(calou) < 2 else { return false }
        return Self.repete(ouvido, dito)
    }
    /// O dono começou a falar por cima da resposta: são palavras que não estão no que ele está dizendo.
    public func porCima(_ ouvido: String) -> Bool { s.isSpeaking && ouvido.split(separator: " ").count > 1 && !Self.repete(ouvido, dito, 0.5) }
    public static func repete(_ ouvido: String, _ dito: Set<String>, _ parte: Double = 0.7) -> Bool { let p = normal(ouvido).split(separator: " ").map(String.init); return !p.isEmpty && Double(p.filter(dito.contains).count) >= parte * Double(p.count) }
    /// Endereços, fontes e marcação ficam só no texto.
    public static func falavel(_ t: String) -> String {
        var r = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        r = r.replacingOccurrences(of: #"\(?\bFontes?:.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        r = r.replacingOccurrences(of: #"https?://\S+|\bwww\.\S+"#, with: "", options: .regularExpression)
        return r.replacingOccurrences(of: #"[*_`#“”"]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.calou = Date(); self.aoCalar() } }
}
