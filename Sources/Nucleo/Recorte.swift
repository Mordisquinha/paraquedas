import AppKit
import ScreenCaptureKit
import Vision

/// Print de um trecho sem mouse, sem atalho e sem selecionar nada: fotografa a janela em resolução cheia e corta no texto pedido.
public enum Recorte {
    /// Encaixa o pedaço marcado nas linhas de texto que ele cobre: nem linha pela metade, nem o parágrafo vizinho.
    /// Coordenadas com origem no alto. Se o trecho é mais figura do que texto, vale a marcação inteira.
    public nonisolated static func justo(_ t: CGRect, linhas: [CGRect], folga: CGFloat) -> CGRect {
        let d = linhas.filter { l in let i = l.intersection(t); return !i.isNull && i.height >= l.height * 0.5 && i.width >= min(l.width, t.width) * 0.3 }
        guard let p = d.first else { return t }
        var u = d.reduce(p) { $0.union($1) }
        // Linhas lado a lado contam uma vez só.
        var alto: CGFloat = 0, fim = -CGFloat.infinity; for l in d.sorted(by: { $0.minY < $1.minY }) { alto += max(0, l.maxY - max(l.minY, fim)); fim = max(fim, l.maxY) }
        if alto < t.height * 0.4 { u = u.union(t) }
        let fora = linhas.filter { l in !d.contains(l) && l.maxX > u.minX && l.minX < u.maxX }
        let cima = fora.filter { $0.midY < u.minY }.map { u.minY - $0.maxY }.min() ?? .infinity, baixo = fora.filter { $0.midY > u.maxY }.map { $0.minY - u.maxY }.min() ?? .infinity
        let a = max(0, min(folga, cima / 2)), b = max(0, min(folga, baixo / 2))
        return CGRect(x: u.minX - folga, y: u.minY - a, width: u.width + folga * 2, height: u.height + a + b)
    }
    nonisolated static func linhas(_ g: CGImage) -> [CGRect] {
        let o = VNRecognizeTextRequest(); o.recognitionLevel = .accurate; o.recognitionLanguages = ["pt-BR", "en-US"]; o.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: g).perform([o]); let l = CGFloat(g.width), a = CGFloat(g.height)
        return (o.results ?? []).map { let b = $0.boundingBox; return CGRect(x: b.minX * l, y: (1 - b.maxY) * a, width: b.width * l, height: b.height * a) }
    }
    /// `trecho` em pontos da tela; sem ele, a janela inteira. `tela`: tudo o que aparece no monitor.
    nonisolated static func tirar(pid: pid_t, janela q: CGRect, trecho: CGRect?, tela: Bool) async throws -> CGImage {
        let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true), conf = SCStreamConfiguration(); conf.showsCursor = false
        if tela {
            guard let d = c.displays.first(where: { $0.frame.contains(CGPoint(x: q.midX, y: q.midY)) }) ?? c.displays.first else { throw Olhos.Erro.semTela }
            let f = SCContentFilter(display: d, excludingApplications: c.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }, exceptingWindows: [])
            conf.width = Int(d.frame.width * CGFloat(f.pointPixelScale)); conf.height = Int(d.frame.height * CGFloat(f.pointPixelScale)); return try await SCScreenshotManager.captureImage(contentFilter: f, configuration: conf)
        }
        guard let w = c.windows.filter({ $0.owningApplication?.processID == pid }).min(by: { Olhos.dif($0.frame, q) < Olhos.dif($1.frame, q) }), Olhos.dif(w.frame, q) < 40 else { throw Olhos.Erro.semJanela }
        let f = SCContentFilter(desktopIndependentWindow: w), k = CGFloat(f.pointPixelScale); conf.width = Int(w.frame.width * k); conf.height = Int(w.frame.height * k); conf.ignoreShadowsSingleWindow = true
        let g = try await SCScreenshotManager.captureImage(contentFilter: f, configuration: conf); guard let trecho else { return g }
        return cortar(g, CGRect(x: (trecho.minX - w.frame.minX) * k, y: (trecho.minY - w.frame.minY) * k, width: trecho.width * k, height: trecho.height * k), folga: 12 * k) ?? g
    }
    /// Lê só a faixa em volta da marcação, para não gastar tempo com a página toda.
    public nonisolated static func cortar(_ g: CGImage, _ t: CGRect, folga: CGFloat) -> CGImage? {
        let tudo = CGRect(x: 0, y: 0, width: g.width, height: g.height), faixa = CGRect(x: 0, y: t.minY - folga * 5, width: tudo.width, height: t.height + folga * 10).intersection(tudo).integral
        guard !faixa.isEmpty, let p = g.cropping(to: faixa) else { return nil }
        return g.cropping(to: justo(t, linhas: linhas(p).map { $0.offsetBy(dx: faixa.minX, dy: faixa.minY) }, folga: folga).intersection(tudo).integral)
    }
    /// Guarda onde o macOS guarda os prints e deixa copiado, pronto para colar.
    @MainActor public static func entregar(_ g: CGImage) throws -> URL {
        guard let png = NSBitmapImageRep(cgImage: g).representation(using: .png, properties: [:]) else { throw Olhos.Erro.semJanela }
        let lugar = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd 'às' HH.mm.ss"; let nome = "Print \(f.string(from: Date())).png"
        if ProcessInfo.processInfo.environment["PILOTO_TESTE"] == nil { let q = NSPasteboard.general; q.clearContents(); q.setData(png, forType: .png) } // ensaio não mexe no que o dono copiou
        let ensaio = ProcessInfo.processInfo.environment["PILOTO_PRINTS"].map { URL(fileURLWithPath: $0) }
        for d in [ensaio ?? lugar, FileManager.default.temporaryDirectory] { let u = d.appendingPathComponent(nome); if (try? png.write(to: u)) != nil { return u } }
        throw Olhos.Erro.semJanela
    }
}
