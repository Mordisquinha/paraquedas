import AppKit
import ApplicationServices

@MainActor public enum Maos {
    public enum Erro: LocalizedError {
        case naoAchei(String), semAcessibilidade, naoSei(String), senha
        public var errorDescription: String? {
            switch self {
            case .naoAchei(let s): "Não achei “\(s)”"
            case .semAcessibilidade: "Falta a permissão de Acessibilidade"
            case .naoSei(let s): "Ainda não sei fazer: \(s)"
            case .senha: "Campo de senha: digite você"
            }
        }
    }
    static let pastas = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]

    public static func acharApp(_ nome: String) -> URL? {
        let q = normal(nome); guard q.count > 1 else { return nil }
        var lista: [(String, URL)] = []
        for p in pastas { for f in (try? FileManager.default.contentsOfDirectory(atPath: p)) ?? [] where f.hasSuffix(".app") {
            let u = URL(fileURLWithPath: p).appendingPathComponent(f)
            lista.append((normal(String(f.dropLast(4))), u))
            for n in nomesEmPortugues(u) { lista.append((normal(n), u)) }
        } }
        return lista.first { $0.0 == q }?.1 ?? lista.filter { $0.0.hasSuffix(" " + q) || $0.0.hasPrefix(q + " ") }.min { $0.0.count < $1.0.count }?.1
    }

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
            return "Abri \(app.localizedName ?? d.alvo)"
        case "fechar_app":
            guard let u = acharApp(d.alvo), let id = Bundle(url: u)?.bundleIdentifier,
                  let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { throw Erro.naoAchei(d.alvo) }
            app.terminate()
            for _ in 0..<30 { if app.isTerminated { return "Fechei \(d.alvo)" }; try await Task.sleep(for: .milliseconds(100)) }
            return "\(d.alvo) pediu algo antes de fechar"
        case "clicar":
            let e = try achar(d.alvo)
            guard AXUIElementPerformAction(e, kAXPressAction as CFString) == .success else { throw Erro.naoAchei(d.alvo) }
            return "Cliquei em \(d.alvo)"
        case "digitar":
            try exigirAX(); if focoEmSenha() { throw Erro.senha }
            for parte in Array(d.texto.utf16).pedacos(18) {
                for baixo in [true, false] {
                    let ev = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: baixo)
                    ev?.keyboardSetUnicodeString(stringLength: parte.count, unicodeString: parte); ev?.post(tap: .cghidEventTap)
                }
            }
            return "Digitei, sem enviar"
        case "rolar":
            try exigirAX()
            let sobe = normal(d.alvo + " " + d.texto).split(separator: " ").contains { ["cima", "sobe", "subir", "topo", "up"].contains(String($0)) }
            for _ in 0..<12 { CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: sobe ? 45 : -45, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap); try await Task.sleep(for: .milliseconds(12)) }
            return "Rolei"
        default: throw Erro.naoSei(d.alvo.isEmpty ? d.acao : d.alvo)
        }
    }

    static func exigirAX() throws { if !AXIsProcessTrusted() { throw Erro.semAcessibilidade } }
    static func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    static func focoEmSenha() -> Bool {
        guard let f = attr(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) else { return false }
        return attr(f as! AXUIElement, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
    }
    static func achar(_ nome: String) throws -> AXUIElement {
        try exigirAX()
        guard let app = NSWorkspace.shared.frontmostApplication else { throw Erro.naoAchei(nome) }
        let raiz = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(raiz, 0.5)
        let q = normal(nome), fim = Date().addingTimeInterval(1.5)
        var fila = [raiz], i = 0, exatos: [AXUIElement] = [], parciais: [AXUIElement] = []
        while i < fila.count, i < 4000, Date() < fim {
            let e = fila[i]; i += 1
            var acoes: CFArray?; AXUIElementCopyActionNames(e, &acoes)
            if (acoes as? [String])?.contains(kAXPressAction) == true {
                let r = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { attr(e, $0) as? String }.map(normal)
                if r.contains(q) { exatos.append(e) } else if r.contains(where: { $0.hasPrefix(q + " ") }) { parciais.append(e) }
            }
            fila += attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        // Dois candidatos iguais: não adivinha.
        if exatos.count == 1 { return exatos[0] }
        if exatos.isEmpty, parciais.count == 1 { return parciais[0] }
        throw Erro.naoAchei(nome)
    }
}
extension Array { func pedacos(_ n: Int) -> [[Element]] { stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) } } }
