import AppKit

/// Identidade do Paraquedas: preto e roxo nebulosa. O mesmo traço vale para o ícone do app, o favicon e a barra de menus.
enum Marca {
    static let nome = "Paraquedas"

    struct Traco { let gomos: [CGPath], linhas: CGPath, carga: CGPath, espessura: CGFloat }
    /// Paraquedas dentro de um quadrado, com o y para cima. `gomos` par deixa o desenho simétrico; poucos gomos servem para tamanhos pequenos.
    static func traco(_ q: CGRect, gomos n: Int, fresta: CGFloat, espessura: CGFloat) -> Traco {
        let u = q.width, topo = CGPoint(x: q.midX, y: q.minY + u * 0.95), base = q.minY + u * 0.50, meia = u * 0.46, carga = CGPoint(x: q.midX, y: q.minY + u * 0.09)
        // Junções dos gomos na borda: mais juntas nas pontas, como uma cúpula vista de frente.
        let xs = (0...n).map { q.midX - meia * cos(CGFloat($0) / CGFloat(n) * .pi) }
        func lado(_ p: CGMutablePath, _ x: CGFloat, subindo: Bool) {
            let k = (x - q.midX) / meia, a = CGPoint(x: x, y: base), c1 = CGPoint(x: x + k * u * 0.015, y: base + u * 0.26), c2 = CGPoint(x: q.midX + k * u * 0.27, y: topo.y)
            if subindo { p.addCurve(to: topo, control1: c1, control2: c2) } else { p.addCurve(to: a, control1: c2, control2: c1) }
        }
        let gs: [CGPath] = (0..<n).map { i in
            let p = CGMutablePath(), f = fresta / 2, a = xs[i] + (i == 0 ? 0 : f), b = xs[i + 1] - (i == n - 1 ? 0 : f)
            p.move(to: CGPoint(x: a, y: base)); lado(p, a, subindo: true); lado(p, b, subindo: false)
            p.addQuadCurve(to: CGPoint(x: a, y: base), control: CGPoint(x: (a + b) / 2, y: base + min(u * 0.10, (b - a) * 0.55))); p.closeSubpath(); return p
        }
        let l = CGMutablePath()
        for x in xs { l.move(to: CGPoint(x: x + (x < q.midX ? 1 : x > q.midX ? -1 : 0) * espessura / 2, y: base)); l.addLine(to: carga) }
        let r = u * 0.062
        return Traco(gomos: gs, linhas: l, carga: CGPath(ellipseIn: .init(x: carga.x - r, y: carga.y - r, width: r * 2, height: r * 2), transform: nil), espessura: espessura)
    }

    /// Ícone da barra de menus. Imagem-modelo: o macOS pinta de claro ou escuro conforme a barra.
    static func barra(ouvindo: Bool) -> NSImage {
        let i = NSImage(size: .init(width: 18, height: 18), flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            let t = traco(r.insetBy(dx: 0.5, dy: 0.5), gomos: 3, fresta: 1.1, espessura: 1.1)
            c.setFillColor(.black); c.setStrokeColor(.black); c.setLineWidth(1.1); c.setLineCap(.round); c.setLineJoin(.round)
            if ouvindo { t.gomos.forEach { c.addPath($0) }; c.fillPath() } else { c.setAlpha(0.5); c.beginTransparencyLayer(auxiliaryInfo: nil); let casco = traco(r.insetBy(dx: 1, dy: 1), gomos: 1, fresta: 0, espessura: 1.1); c.addPath(casco.gomos[0]); c.strokePath() }
            c.addPath(t.linhas); c.strokePath(); c.addPath(t.carga); c.fillPath(); if !ouvindo { c.endTransparencyLayer() }; return true
        }
        i.isTemplate = true; return i
    }

    // Nebulosa: ruído em camadas, sempre igual para a mesma semente.
    private static func acaso(_ x: Int, _ y: Int, _ s: Int) -> Double {
        var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263 &+ s &* 1274126177)); h = (h ^ (h >> 13)) &* 1274126177; h ^= h >> 16
        return Double(h & 0xFFFFFF) / Double(0xFFFFFF)
    }
    private static func ruido(_ x: Double, _ y: Double, _ s: Int) -> Double {
        let i = Int(floor(x)), j = Int(floor(y)), f = x - floor(x), g = y - floor(y), u = f * f * (3 - 2 * f), v = g * g * (3 - 2 * g)
        return (acaso(i, j, s) * (1 - u) + acaso(i + 1, j, s) * u) * (1 - v) + (acaso(i, j + 1, s) * (1 - u) + acaso(i + 1, j + 1, s) * u) * v
    }
    private static func nuvem(_ x: Double, _ y: Double, _ s: Int) -> Double { var t = 0.0, a = 0.5, f = 1.0; for k in 0..<6 { t += a * ruido(x * f, y * f, s + k); a *= 0.5; f *= 2.03 }; return t }
    static func nebulosa(_ n: Int) -> CGImage {
        var px = [UInt8](repeating: 255, count: n * n * 4)
        func liso(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        for j in 0..<n { for i in 0..<n {
            let x = Double(i) / Double(n), y = Double(j) / Double(n)
            let dx = nuvem(x * 2.6 + 3, y * 2.6, 11), dy = nuvem(x * 2.6, y * 2.6 + 7, 23), d = nuvem(x * 2.4 + dx * 1.9, y * 2.4 + dy * 1.9, 5)
            let faixa = exp(-pow((x * 0.75 + y * 0.66 - 0.72 + (dx - 0.5) * 0.35) / 0.30, 2)) // corre na diagonal; os cantos ficam pretos
            let gas = liso(0.34, 0.74, d) * (0.18 + faixa), brasa = liso(0.55, 0.82, d) * faixa, frio = liso(0.45, 0.8, dy) * 0.35 * (1 - faixa * 0.5)
            let c = [0.030 + gas * 0.33 + brasa * 0.27 + frio * 0.06, 0.018 + gas * 0.10 + brasa * 0.20 + frio * 0.07, 0.055 + gas * 0.70 + brasa * 0.26 + frio * 0.42]
            for k in 0..<3 { px[(j * n + i) * 4 + k] = UInt8(min(1, c[k]) * 255) }
        } }
        return px.withUnsafeMutableBytes { b in CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()! }
    }

    /// Fundo do visor: a mesma nebulosa, escurecida para o texto ler bem.
    static let fundo = NSImage(cgImage: nebulosa(240), size: .init(width: 240, height: 240))

    /// `margem` true segue a grade de ícones do macOS; false ocupa o quadro todo, para favicon.
    static func icone(_ n: Int, fundo: CGImage, margem: Bool) -> CGImage {
        let s = CGFloat(n), sp = CGColorSpace(name: CGColorSpace.sRGB)!, c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: sp, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        func cor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: sp, components: [r, g, b, a])! }
        c.interpolationQuality = .high
        let q = margem ? CGRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * 0.0977, dy: s * 0.0977) : CGRect(x: 0, y: 0, width: s, height: s)
        let casca = CGPath(roundedRect: q, cornerWidth: q.width * 0.2237, cornerHeight: q.width * 0.2237, transform: nil), pequeno = n <= 48
        c.saveGState(); c.addPath(casca); c.clip(); c.draw(fundo, in: q)
        if !pequeno { for k in 0..<70 { // estrelas
            let x = q.minX + acaso(k, 1, 77) * q.width, y = q.minY + acaso(k, 2, 77) * q.height, r = q.width * (0.0008 + 0.0022 * pow(acaso(k, 3, 77), 4))
            c.setFillColor(cor(0.93, 0.88, 1, 0.25 + 0.65 * acaso(k, 4, 77))); c.fillEllipse(in: .init(x: x - r, y: y - r, width: r * 2, height: r * 2)) } }
        let halo = CGGradient(colorsSpace: sp, colors: [cor(0.72, 0.45, 1, 0.38), cor(0.72, 0.45, 1, 0)] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(halo, startCenter: CGPoint(x: q.midX, y: q.minY + q.height * 0.62), startRadius: 0, endCenter: CGPoint(x: q.midX, y: q.minY + q.height * 0.62), endRadius: q.width * 0.46, options: [])
        let area = q.insetBy(dx: q.width * (pequeno ? 0.13 : 0.19), dy: q.width * (pequeno ? 0.13 : 0.19)), esp = q.width * (pequeno ? 0.045 : 0.0135)
        let t = traco(area, gomos: pequeno ? 3 : 5, fresta: q.width * (pequeno ? 0.03 : 0.008), espessura: esp)
        c.setStrokeColor(cor(0.90, 0.84, 1, 0.92)); c.setLineWidth(esp); c.setLineCap(.round); c.addPath(t.linhas); c.strokePath()
        let luz = CGGradient(colorsSpace: sp, colors: [cor(1, 0.985, 1), cor(0.80, 0.66, 1)] as CFArray, locations: [0, 1])!, sombra = CGGradient(colorsSpace: sp, colors: [cor(0.79, 0.62, 1), cor(0.49, 0.25, 0.90)] as CFArray, locations: [0, 1])!
        for (i, g) in t.gomos.enumerated() {
            c.saveGState(); c.addPath(g); c.clip()
            c.drawLinearGradient(pequeno || i % 2 == 0 ? luz : sombra, start: CGPoint(x: area.midX, y: area.maxY), end: CGPoint(x: area.midX, y: area.midY), options: [.drawsAfterEndLocation, .drawsBeforeStartLocation]); c.restoreGState()
        }
        c.setShadow(offset: .zero, blur: q.width * 0.05, color: cor(0.80, 0.50, 1, 0.95)); c.setFillColor(cor(1, 0.97, 1)); c.addPath(t.carga); c.fillPath(); c.restoreGState()
        c.addPath(casca); c.setStrokeColor(cor(0.80, 0.66, 1, 0.22)); c.setLineWidth(max(1, q.width * 0.004)); c.strokePath()
        return c.makeImage()!
    }

    /// Gera o conjunto do app, o favicon e uma prova da barra de menus.
    static func gerar(_ pasta: String) throws {
        let u = URL(fileURLWithPath: pasta), set = u.appendingPathComponent("Paraquedas.iconset"); try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        let neb = nebulosa(1024)
        func salvar(_ i: CGImage, _ d: URL) throws { try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: d) }
        for b in [16, 32, 128, 256, 512] { try salvar(icone(b, fundo: neb, margem: true), set.appendingPathComponent("icon_\(b)x\(b).png")); try salvar(icone(b * 2, fundo: neb, margem: true), set.appendingPathComponent("icon_\(b)x\(b)@2x.png")) }
        try salvar(icone(1024, fundo: neb, margem: true), u.appendingPathComponent("icone-1024.png"))
        for b in [16, 32, 48, 180, 512] { try salvar(icone(b, fundo: neb, margem: false), u.appendingPathComponent("favicon-\(b).png")) }
        for (n, v) in [("barra-ouvindo", true), ("barra-parado", false)] {
            let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 144, pixelsHigh: 144, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); barra(ouvindo: v).draw(in: .init(x: 0, y: 0, width: 144, height: 144)); NSGraphicsContext.restoreGraphicsState()
            try r.representation(using: .png, properties: [:])!.write(to: u.appendingPathComponent(n + ".png"))
        }
    }
}
