import AppKit
import ApplicationServices

@MainActor public enum Maos {
    public enum Erro: LocalizedError {
        case naoAchei(String), semAcessibilidade, naoSei(String), senha, coberto
        public var errorDescription: String? {
            switch self {
            case .naoAchei(let s): "Não achei “\(s)”"
            case .semAcessibilidade: "Falta a permissão de Acessibilidade"
            case .naoSei(let s): "Ainda não sei fazer: \(s)"
            case .coberto: "Outra janela está na frente do alvo"
            case .senha: "Campo de senha: digite você"
            }
        }
    }
    static let pastas = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
    static let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")

    /// Nomes dos apps instalados, em português quando houver, para o Claude escolher o mais parecido com o que foi pedido.
    public static func instalados() -> String {
        var n: Set<String> = ["Finder"]
        for p in pastas { for f in (try? FileManager.default.contentsOfDirectory(atPath: p)) ?? [] where f.hasSuffix(".app") && f != "Paraquedas.app" {
            let u = URL(fileURLWithPath: p).appendingPathComponent(f); n.insert(nomesEmPortugues(u).first ?? String(f.dropLast(4)))
        } }
        return n.sorted().joined(separator: ", ")
    }

    public static func acharApp(_ nome: String) -> URL? {
        let q = normal(nome); guard q.count > 1 else { return nil }
        if q == "finder" { return finder }
        var lista: [(String, URL)] = []
        for p in pastas { for f in (try? FileManager.default.contentsOfDirectory(atPath: p)) ?? [] where f.hasSuffix(".app") {
            let u = URL(fileURLWithPath: p).appendingPathComponent(f)
            lista.append((normal(String(f.dropLast(4))), u))
            for n in nomesEmPortugues(u) { lista.append((normal(n), u)) }
        } }
        return lista.first { $0.0 == q }?.1 ?? lista.filter { $0.0.hasSuffix(" " + q) || $0.0.hasPrefix(q + " ") }.min { $0.0.count < $1.0.count }?.1
    }

    /// "abre o Dicionário e procura X" -> Dicionário. Resolve no Mac, sem mostrar ao Claude a janela da frente.
    public static func appInicial(_ fala: String) -> URL? {
        var p = normal(fala).split(separator: " ").map(String.init)
        guard let v = p.first, ["abre", "abra", "abrir"].contains(v) else { return nil }
        p.removeFirst(); if let a = p.first, ["o", "a", "os", "as", "meu", "minha"].contains(a) { p.removeFirst() }
        for n in stride(from: min(4, p.count), through: 1, by: -1) {
            // "ajustes do Xadrez" não é "Ajustes do Sistema": nome parcial só vale se o pedido acaba ali ou continua com "e", "para"…
            let q = p.prefix(n).joined(separator: " "), segue = p.count == n || ["e", "para", "pra", "depois", "ai"].contains(p[n])
            if let u = appExato(q) ?? (segue ? acharApp(q) : nil) { return u }
        }
        return nil
    }

    /// Pedido que o Mac entende sozinho: verbo + nome exato de um app instalado, e mais nada.
    public static func atalho(_ fala: String) -> Decisao? {
        var p = normal(fala).split(separator: " ").map(String.init)
        guard p.count >= 2, p.count <= 6 else { return nil }
        let v = p.removeFirst()
        let acao = ["abre", "abra", "abrir"].contains(v) ? "abrir_app" : ["fecha", "feche", "fechar"].contains(v) ? "fechar_app" : ""
        guard !acao.isEmpty else { return nil }
        if ["o", "a"].contains(p[0]) { p.removeFirst() }
        if let u = p.last, p.count > 1, ["ai", "agora"].contains(u) { p.removeLast() }
        let nome = p.joined(separator: " ")
        guard nome.count > 2, let u = appExato(nome) else { return nil }
        return Decisao(confianca: 100, acao: acao, alvo: u.deletingPathExtension().lastPathComponent, simples: true)
    }
    private static var catalogo: (em: Date, nomes: [String: URL])?
    static func appExato(_ q: String) -> URL? {
        if catalogo == nil || Date().timeIntervalSince(catalogo!.em) > 300 {
            var n: [String: URL] = [:]
            for p in pastas { for f in (try? FileManager.default.contentsOfDirectory(atPath: p)) ?? [] where f.hasSuffix(".app") {
                let u = URL(fileURLWithPath: p).appendingPathComponent(f)
                for x in [String(f.dropLast(4))] + nomesEmPortugues(u) where n[normal(x)] == nil { n[normal(x)] = u }
            } }
            catalogo = (Date(), n)
        }
        return catalogo!.nomes[normal(q)]
    }
    public static func prepararCatalogo() { _ = appExato("x") }

    /// O nome em português vem do próprio app, seja qual for o idioma do Mac ("Calendar" -> "Calendário").
    static func nomesEmPortugues(_ app: URL) -> [String] {
        let r = app.appendingPathComponent("Contents/Resources")
        var tabelas: [[String: Any]] = []
        if let t = NSDictionary(contentsOf: r.appendingPathComponent("InfoPlist.loctable")) as? [String: Any] {
            tabelas += ["pt_BR", "pt"].compactMap { t[$0] as? [String: Any] }
        }
        for l in ["pt-BR", "pt_BR", "pt"] {
            if let t = NSDictionary(contentsOf: r.appendingPathComponent("\(l).lproj/InfoPlist.strings")) as? [String: Any] { tabelas.append(t) }
        }
        return tabelas.flatMap { t in ["CFBundleDisplayName", "CFBundleName"].compactMap { t[$0] as? String } }
    }

    /// Executa e confere o resultado. Só devolve sucesso quando viu o efeito, ou diz que não pôde conferir.
    public static func fazer(_ d: Decisao) async throws -> String {
        switch d.acao {
        case "abrir_app":
            guard let u = acharApp(d.alvo) else { throw Erro.naoAchei(d.alvo) }
            let c = NSWorkspace.OpenConfiguration(); c.activates = true
            let app = try await NSWorkspace.shared.openApplication(at: u, configuration: c)
            guard !app.isTerminated else { throw Erro.naoAchei(d.alvo) }
            let nome = app.localizedName ?? d.alvo
            return d.simples == true && !d.texto.isEmpty && !normal(d.texto).contains(normal(nome)) ? "Abri \(nome), o mais parecido com “\(d.texto)”" : "Abri \(nome)"
        case "fechar_app":
            guard let u = acharApp(d.alvo), let id = Bundle(url: u)?.bundleIdentifier,
                  let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { throw Erro.naoAchei(d.alvo) }
            app.terminate()
            for _ in 0..<30 { if app.isTerminated { return "Fechei \(d.alvo)" }; try await Task.sleep(for: .milliseconds(100)) }
            return "\(d.alvo) pediu algo antes de fechar"
        case "volume": try volume(d.alvo + d.texto); return "Volume ajustado"
        default: throw Erro.naoSei(d.alvo.isEmpty ? d.acao : d.alvo)
        }
    }

    static func exigirAX() throws { if !AXIsProcessTrusted() { throw Erro.semAcessibilidade } }
    static func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }

    /// Eventos vão direto ao processo do app, então não caem na janela em que você estiver digitando.
    static func digitar(_ texto: String, _ pid: pid_t) async throws {
        try exigirAX()
        let foco = attr(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute)
        if let f = foco, attr(f as! AXUIElement, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole { throw Erro.senha }
        for parte in Array(texto.utf16).pedacos(18) {
            for baixo in [true, false] {
                let ev = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: baixo)
                ev?.keyboardSetUnicodeString(stringLength: parte.count, unicodeString: parte); ev?.postToPid(pid)
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        // As teclas chegam depois; um clique em Enviar chega na hora. Só segue quando o texto está no campo.
        let fim = normal(String(texto.suffix(14))); guard !fim.isEmpty else { return }
        for _ in 0..<25 {
            try await Task.sleep(for: .milliseconds(40))
            if let f = attr(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute), let v = attr(f as! AXUIElement, kAXValueAttribute) as? String, normal(v).contains(fim) { return }
        }
    }

    /// Clique de verdade, só se a janela visível naquele ponto for mesmo do app alvo.
    static func cliqueReal(_ c: CGPoint, _ pid: pid_t, direito: Bool = false, vezes: Int = 1, ate: CGPoint? = nil) async throws {
        try exigirAX()
        if !noTopo(c, pid) {
            NSRunningApplication(processIdentifier: pid)?.activate()
            let raiz = AXUIElementCreateApplication(pid)
            AXUIElementSetAttributeValue(raiz, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            if let j = attr(raiz, kAXMainWindowAttribute) { AXUIElementPerformAction(j as! AXUIElement, kAXRaiseAction as CFString) }
            for _ in 0..<10 where !noTopo(c, pid) { try await Task.sleep(for: .milliseconds(60)) }
            guard noTopo(c, pid) else { throw Erro.coberto }
        }
        aoClicar(true); defer { aoClicar(false) }
        let antes = CGEvent(source: nil)?.location
        func ev(_ t: CGEventType, _ p: CGPoint, _ n: Int = 1) async throws {
            let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: direito ? .right : .left)
            e?.setIntegerValueField(.mouseEventClickState, value: Int64(n)); e?.setIntegerValueField(.eventSourceUserData, value: Dono.selo); e?.post(tap: .cghidEventTap); try await Task.sleep(for: .milliseconds(15))
        }
        try await ev(.mouseMoved, c)
        if let ate { // arrastar: segura, anda em passos curtos e solta
            try await ev(.leftMouseDown, c); try await Task.sleep(for: .milliseconds(120))
            for k in 1...24 { let f = CGFloat(k) / 24; try await ev(.leftMouseDragged, CGPoint(x: c.x + (ate.x - c.x) * f, y: c.y + (ate.y - c.y) * f)) }
            try await Task.sleep(for: .milliseconds(120)); try await ev(.leftMouseUp, ate)
        } else { for n in 1...max(1, min(vezes, 3)) { try await ev(direito ? .rightMouseDown : .leftMouseDown, c, n); try await ev(direito ? .rightMouseUp : .leftMouseUp, c, n) } }
        if let antes { CGWarpMouseCursorPosition(antes) }
    }

    public static var aoClicar: (Bool) -> Void = { _ in }
    static let navegadores = ["com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox", "company.thebrowser.Browser", "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi"]
    /// Cursor na barra de endereço (campo do navegador fora da página) ou num campo de busca.
    static func focoEmBarra(_ pid: pid_t) -> Bool {
        guard let f = attr(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute) else { return false }
        var e = f as! AXUIElement
        if attr(e, kAXSubroleAttribute) as? String == "AXSearchField" { return true }
        guard focoEmTexto(pid), navegadores.contains(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "") else { return false }
        for _ in 0..<40 {
            if attr(e, kAXRoleAttribute) as? String == "AXWebArea" { return false }
            guard let p = attr(e, kAXParentAttribute) else { return true }
            e = p as! AXUIElement
        }
        return false
    }
    static func focoEmTexto(_ pid: pid_t) -> Bool {
        guard let f = attr(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute) else { return false }
        return ["AXTextArea", "AXTextField", "AXComboBox"].contains(attr(f as! AXUIElement, kAXRoleAttribute) as? String ?? "")
    }
    static func noTopo(_ c: CGPoint, _ pid: pid_t) -> Bool {
        let ws = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let topo = ws.first { w in
            let camada = w[kCGWindowLayer as String] as? Int ?? 0, dono = w[kCGWindowOwnerPID as String] as? pid_t
            guard camada == 0 || (dono == pid && Alcance.doSistema(pid)), let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
            return r.contains(c) }
        return topo?[kCGWindowOwnerPID as String] as? pid_t == pid
    }

    static func rolar(cima: Bool, em janela: CGRect?, _ pid: pid_t) async throws {
        try exigirAX()
        for _ in 0..<14 {
            let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: cima ? 45 : -45, wheel2: 0, wheel3: 0)
            if let j = janela { e?.location = CGPoint(x: j.midX, y: j.midY) }
            e?.postToPid(pid); try await Task.sleep(for: .milliseconds(12))
        }
    }

    /// Começo seguro de um pedido que ainda está sendo dito: "abre o WhatsApp e…". Só abre app ou aba, que se desfaz fechando.
    public enum Adianto: Equatable, Sendable { case app(URL), aba }
    public static func adiantar(_ parcial: String) -> Adianto? {
        let p = normal(parcial).split(separator: " ").map(String.init); guard p.count >= 4 else { return nil }
        let liga: Set<String> = ["e", "para", "pra", "depois"]
        if ["abre", "abra", "abrir"].contains(p[0]) {
            let i = ["o", "a"].contains(p[1]) ? 2 : 1
            for n in stride(from: min(3, p.count - i - 1), through: 1, by: -1) where liga.contains(p[i + n]) { let q = p[i..<i + n].joined(separator: " "); if q.count > 2, let u = appExato(q) { return .app(u) } }
        }
        let t = " " + p.joined(separator: " ") + " "
        if ["em uma nova aba ", "numa nova aba ", "em uma aba nova ", "numa aba nova ", "abre uma nova aba e ", "abre uma aba nova e "].contains(where: { t.hasPrefix(" " + $0) }) { return .aba }
        return nil
    }
    public static func navegadorNaFrente() -> pid_t? { NSWorkspace.shared.frontmostApplication.flatMap { navegadores.contains($0.bundleIdentifier ?? "") ? $0.processIdentifier : nil } }
    public static func abaNova(_ pid: pid_t) throws { try tecla("cmd+t", pid) }

    static let codigos: [String: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "plus": 24, "9": 25, "7": 26, "minus": 27, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "return": 36, "enter": 36, "l": 37, "j": 38,
        "k": 40, "n": 45, "m": 46, "tab": 48, "space": 49, "delete": 51, "esc": 53, "home": 115, "pageup": 116, "end": 119, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126]
    static func tecla(_ t: String, _ pid: pid_t) throws {
        try exigirAX()
        let ps = t.lowercased().replacingOccurrences(of: " ", with: "").split(separator: "+").map(String.init)
        guard let k = ps.last.flatMap({ codigos[$0] }) else { throw Erro.naoSei("tecla \(t)") }
        var f: CGEventFlags = []
        for m in ps.dropLast() { switch m { case "cmd": f.insert(.maskCommand); case "shift": f.insert(.maskShift); case "alt", "option": f.insert(.maskAlternate); case "ctrl": f.insert(.maskControl); default: throw Erro.naoSei("tecla \(t)") } }
        for b in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: b); e?.flags = f; e?.postToPid(pid) }
    }

    /// Cola imagens do Histórico no campo em foco, como se o dono tivesse copiado, e devolve o que ele tinha copiado antes.
    static func colar(_ us: [URL], _ pid: pid_t) async throws {
        try exigirAX(); let q = NSPasteboard.general, app = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        let antes = (q.pasteboardItems ?? []).map { i in let c = NSPasteboardItem(); for t in i.types { if let d = i.data(forType: t) { c.setData(d, forType: t) } }; return c }
        let itens: [NSPasteboardItem] = us.compactMap { u in
            let i = NSPasteboardItem(); i.setString("", forType: .init("org.nspasteboard.TransientType")) // apps que guardam o que foi copiado ignoram este
            // O Finder e os vídeos precisam do arquivo; nos outros, o arquivo viraria um caminho escrito.
            if u.pathExtension == "mp4" || app == "com.apple.finder" { i.setString(u.absoluteString, forType: .fileURL); return i }
            guard let g = NSImage(contentsOf: u), let t = g.tiffRepresentation, let p = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) else { return nil }
            i.setData(p, forType: .png); i.setData(t, forType: .tiff); return i
        }
        guard !itens.isEmpty else { throw Erro.naoAchei("imagem") }
        q.clearContents(); q.writeObjects(itens); let meu = q.changeCount
        try tecla("cmd+v", pid); try? await Task.sleep(for: .milliseconds(1200)) // o app lê a cópia um pouco depois da tecla
        if q.changeCount == meu { q.clearContents(); if !antes.isEmpty { q.writeObjects(antes) } }
    }

    static func volume(_ alvo: String) throws {
        guard let n = Int(alvo.filter(\.isNumber)), (0...100).contains(n) else { throw Erro.naoSei("volume \(alvo)") }
        var erro: NSDictionary?; NSAppleScript(source: "set volume output volume \(n)")?.executeAndReturnError(&erro)
        if erro != nil { throw Erro.naoSei("volume") }
    }
}
extension Array { func pedacos(_ n: Int) -> [[Element]] { stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) } } }
