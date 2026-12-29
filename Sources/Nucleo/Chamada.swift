import AppKit
import ScreenCaptureKit
import Vision

/// Quem está falando no Google Meet, lido da própria janela: ele contorna de azul o quadro de quem fala e escreve o nome nele.
/// Tudo no Mac. Sem certeza, devolve nil e a fala fica como "Participante".
public final class Chamada: @unchecked Sendable {
    static let navegadores: Set<String> = ["com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser", "company.thebrowser.dia", "com.microsoft.edgemac", "com.brave.Browser", "org.mozilla.firefox", "com.operasoftware.Opera"]
    private var janela: (id: CGWindowID, em: Date)?
    public init() {}
    static func eMeet(_ app: String, _ titulo: String) -> Bool {
        guard navegadores.contains(app) || app.hasPrefix("com.google.Chrome.app") else { return false }
        let t = titulo.lowercased(); return t.hasPrefix("meet ") || t.hasPrefix("meet:") || t.contains("google meet") || t.range(of: #"\b[a-z]{3}-[a-z]{4}-[a-z]{3}\b"#, options: .regularExpression) != nil
    }
    public func quemFala() async -> String? {
        guard CGPreflightScreenCaptureAccess(), let c = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return nil }
        let antiga = janela.flatMap { Date().timeIntervalSince($0.em) < 30 ? $0.id : nil }
        guard let w = c.windows.first(where: { $0.windowID == antiga && Self.eMeet($0.owningApplication?.bundleIdentifier ?? "", $0.title ?? "") })
            ?? c.windows.filter({ $0.windowLayer == 0 && $0.frame.width > 300 && Self.eMeet($0.owningApplication?.bundleIdentifier ?? "", $0.title ?? "") }).max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else { janela = nil; return nil }
        janela = (w.windowID, Date())
        let k = min(1, 1600 / max(w.frame.width, w.frame.height)), conf = SCStreamConfiguration(); conf.width = Int(w.frame.width * k); conf.height = Int(w.frame.height * k); conf.showsCursor = false; conf.ignoreShadowsSingleWindow = true
        guard let i = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: conf) else { return nil }
        return Self.ler(i)
    }
    public static func ler(_ i: CGImage) -> String? {
        guard let q = contornado(i) else { return nil }
        // O nome fica embaixo, à esquerda, dentro do quadro.
        let faixa = CGRect(x: q.minX + 4, y: q.maxY - min(64, q.height * 0.35), width: q.width * 0.85, height: min(64, q.height * 0.35) - 5)
        guard let r = i.cropping(to: faixa), let g = ampliar(r) else { return nil }
        return textos(g).compactMap(nome).first
    }
    /// Texto pequeno é lido melhor com o dobro do tamanho.
    private static func ampliar(_ i: CGImage) -> CGImage? {
        guard let c = CGContext(data: nil, width: i.width * 2, height: i.height * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width * 2, height: i.height * 2)); return c.makeImage()
    }
    private static func textos(_ i: CGImage) -> [String] {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.recognitionLanguages = ["pt-BR", "en-US"]; r.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: i).perform([r]); return (r.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }.compactMap { $0.topCandidates(1).first?.string }
    }
    /// Só aceita o que tem cara de nome. "Você" é o próprio dono, que já é ouvido pelo microfone.
    static func nome(_ s: String) -> String? {
        let t = s.replacingOccurrences(of: #"\s*\((apresentando|presenting|convidado|guest|organizador|host)[^)]*\)?"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet.letters.inverted)
        guard t.count >= 2, t.count <= 48, t.split(separator: " ").count <= 6, !["voce", "you", "sua apresentacao"].contains(normal(t)), t.first?.isUppercase == true || t.contains(" ") else { return nil }
        return t
    }
    /// O retângulo de contorno azul: duas linhas horizontais iguais, uma sobre a outra, ligadas pelos lados.
    static func contornado(_ i: CGImage) -> CGRect? {
        let w = i.width, h = i.height; var px = [UInt8](repeating: 0, count: w * h * 4)
        guard w > 200, h > 150, let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        func azul(_ x: Int, _ y: Int) -> Bool { let p = (y * w + x) * 4, r = Int(px[p]), g = Int(px[p + 1]), b = Int(px[p + 2]); return b > 150 && b - r > 60 && b > g + 12 && g > r }
        var linhas: [(y: Int, a: Int, b: Int)] = []
        for y in 0..<h {
            var a = -1, falha = 0, x = 0
            while x <= w {
                let on = x < w && azul(x, y)
                if on { if a < 0 { a = x }; falha = 0 } else if a >= 0 { falha += 1; if falha > 3 || x == w { let b = x - falha; if b - a >= 110 { linhas.append((y, a, b)) }; a = -1; falha = 0 } }
                x += 1
            }
        }
        var melhor: CGRect?
        for s in linhas { for d in linhas.reversed() where d.y - s.y >= 80 {
            guard abs(d.a - s.a) <= 6, abs(d.b - s.b) <= 6 else { continue }
            // Um botão ou um fundo azul também tem linhas azuis: o miolo tem de ser outra coisa e os lados têm de existir.
            let ys = stride(from: s.y + 14, to: d.y - 14, by: 4).map { $0 }; guard ys.count > 8 else { continue }
            func lado(_ x: Int) -> Double { Double(ys.filter { y in (max(0, x - 16)...min(w - 1, x + 16)).contains { azul($0, y) } }.count) / Double(ys.count) }
            let miolo = Double(ys.filter { azul((s.a + s.b) / 2, $0) }.count) / Double(ys.count)
            if miolo < 0.4, lado(s.a) > 0.7, lado(s.b) > 0.7 { let r = CGRect(x: s.a, y: s.y, width: s.b - s.a, height: d.y - s.y); if r.width * r.height > (melhor.map { $0.width * $0.height } ?? 0) { melhor = r } }
            break
        } }
        return melhor
    }
}
