import AppKit
import ApplicationServices

/// O que fica fora da janela da frente: barra de menus, Dock, itens à direita da barra e menus do botão direito.
@MainActor enum Alcance {
    struct SemOpcao: LocalizedError { let pedi: String, ha: [String]
        var errorDescription: String? { "não achei “\(pedi)”; opções: \(ha.prefix(40).joined(separator: ", "))" } }

    static func filhos(_ e: AXUIElement) -> [AXUIElement] { Maos.attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    static func texto(_ e: AXUIElement, _ a: String) -> String { (Maos.attr(e, a) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    static func nome(_ e: AXUIElement) -> String { let t = texto(e, kAXTitleAttribute); return t.isEmpty ? texto(e, kAXDescriptionAttribute) : t }
    static func app(_ id: String) -> AXUIElement? {
        guard let p = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return nil }
        let x = AXUIElementCreateApplication(p.processIdentifier); AXUIElementSetMessagingTimeout(x, 1); return x
    }
    /// Nome igual vale mais que começo, que vale mais que trecho.
    static func achar(_ q: String, em es: [AXUIElement]) throws -> AXUIElement {
        let n = normal(q), v = es.map { ($0, normal(nome($0))) }.filter { !$0.1.isEmpty }
        guard !n.isEmpty, let r = v.first(where: { $0.1 == n }) ?? v.first(where: { $0.1.hasPrefix(n) }) ?? v.first(where: { $0.1.contains(n) }) else { throw SemOpcao(pedi: q, ha: es.map(nome).filter { !$0.isEmpty }) }
        return r.0
    }
    static func caminho(_ s: String) -> [String] { s.split(whereSeparator: { ">▸›→".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    /// Desce por submenus até a última opção e aciona.
    static func escolher(_ passos: [String], no menu: AXUIElement) async throws {
        var m = menu
        for (i, q) in passos.enumerated() {
            for _ in 0..<20 where filhos(m).isEmpty { try await Task.sleep(for: .milliseconds(50)) }
            let it: AXUIElement
            do { it = try achar(q, em: filhos(m)) } catch { AXUIElementPerformAction(menu, kAXCancelAction as CFString); throw error }
            if (Maos.attr(it, kAXEnabledAttribute) as? Bool) == false { AXUIElementPerformAction(menu, kAXCancelAction as CFString); throw Maos.Erro.naoSei("“\(nome(it))” está desativado agora") }
            AXUIElementPerformAction(it, kAXPressAction as CFString)
            if i == passos.count - 1 { return }
            for _ in 0..<20 where filhos(it).isEmpty { try await Task.sleep(for: .milliseconds(50)) }
            guard let sub = filhos(it).first else { throw SemOpcao(pedi: passos[i + 1], ha: []) }
            m = sub
        }
    }

    // Barra de menus do app
    static func menusDoApp(_ pid: pid_t) -> [AXUIElement] { Maos.attr(AXUIElementCreateApplication(pid), kAXMenuBarAttribute).map { filhos($0 as! AXUIElement) } ?? [] }
    static func menu(_ c: String, _ pid: pid_t) async throws {
        try Maos.exigirAX(); var ps = caminho(c); guard !ps.isEmpty else { throw Maos.Erro.naoAchei(c) }
        let topo = try achar(ps.removeFirst(), em: menusDoApp(pid))
        guard let m = filhos(topo).first else { throw Maos.Erro.naoAchei(c) }
        if ps.isEmpty { throw SemOpcao(pedi: "uma opção dentro de \(nome(topo))", ha: filhos(m).map(nome).filter { !$0.isEmpty }) }
        try await escolher(ps, no: m)
    }

    // Dock
    static func itensDoDock() -> [AXUIElement] { app("com.apple.dock").map { filhos($0).flatMap(filhos) }?.filter { !nome($0).isEmpty } ?? [] }
    static func dock(_ alvo: String, _ opcao: String) async throws {
        try Maos.exigirAX(); let it = try achar(alvo, em: itensDoDock())
        if opcao.isEmpty { AXUIElementPerformAction(it, kAXPressAction as CFString); return }
        AXUIElementPerformAction(it, kAXShowMenuAction as CFString)
        for _ in 0..<30 where filhos(it).isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        guard let m = filhos(it).first else { throw Maos.Erro.naoAchei("menu de \(alvo) no Dock") }
        var ps = caminho(opcao)
        // "Remover do Dock" e afins ficam dentro de Opções; aceita o nome curto.
        if ps.count == 1, (try? achar(ps[0], em: filhos(m))) == nil, let o = try? achar("Opções", em: filhos(m)) { ps.insert(nome(o), at: 0) }
        try await escolher(ps, no: m)
    }

    // Itens à direita da barra de menus (Wi-Fi, Bateria, Central de Controle, Relógio, Buscar)
    static let donosDaBarra = ["com.apple.controlcenter", "com.apple.systemuiserver", "com.apple.Spotlight"]
    static func itensDaBarra() -> [(id: String, e: AXUIElement)] {
        donosDaBarra.flatMap { id in (app(id).flatMap { Maos.attr($0, "AXExtrasMenuBar") }.map { filhos($0 as! AXUIElement) } ?? []).filter { !nome($0).isEmpty }.map { (id, $0) } }
    }
    /// Abre o item e devolve o processo que mostra o painel, para o agente olhar para ele.
    static func barra(_ alvo: String) async throws -> pid_t? {
        try Maos.exigirAX(); let its = itensDaBarra(), e = try achar(alvo, em: its.map(\.e))
        AXUIElementPerformAction(e, kAXPressAction as CFString); try await Task.sleep(for: .milliseconds(500))
        return its.first { CFEqual($0.e, e) }.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0.id).first?.processIdentifier }
    }
    static func doSistema(_ pid: pid_t) -> Bool { (donosDaBarra + ["com.apple.dock", "com.apple.notificationcenterui"]).contains(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "") }

    /// Botão direito no elemento ou no ponto, e escolhe a opção.
    static func contexto(_ e: AXUIElement?, _ c: CGPoint, _ opcao: String, _ pid: pid_t) async throws {
        try Maos.exigirAX()
        if e == nil || AXUIElementPerformAction(e!, kAXShowMenuAction as CFString) != .success { try await Maos.cliqueReal(c, pid, direito: true) }
        var m: AXUIElement?
        for _ in 0..<24 where m == nil { try await Task.sleep(for: .milliseconds(50)); m = menuAberto(e, c, pid) }
        guard let m else { throw Maos.Erro.naoAchei("menu do botão direito") }
        try await escolher(caminho(opcao), no: m)
    }
    static func menuAberto(_ e: AXUIElement?, _ c: CGPoint, _ pid: pid_t) -> AXUIElement? {
        func menu(_ x: AXUIElement) -> AXUIElement? { filhos(x).first { texto($0, kAXRoleAttribute) == kAXMenuRole } }
        let raiz = AXUIElementCreateApplication(pid)
        if let e, let m = menu(e) { return m }
        if let m = menu(raiz) { return m }
        if let f = Maos.attr(raiz, kAXFocusedUIElementAttribute), let m = menu(f as! AXUIElement) { return m }
        for d in [CGPoint(x: 12, y: 12), CGPoint(x: 30, y: 30), CGPoint(x: 12, y: -12)] { // o menu abre junto do ponteiro
            var h: AXUIElement?
            guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(c.x + d.x), Float(c.y + d.y), &h) == .success, var x = h else { continue }
            for _ in 0..<4 { if texto(x, kAXRoleAttribute) == kAXMenuRole { return x }; guard let p = Maos.attr(x, kAXParentAttribute) else { break }; x = p as! AXUIElement }
        }
        return nil
    }

    /// Uma linha por lugar, para o Claude saber os nomes que existem.
    static func resumo(_ pid: pid_t) -> String {
        "\nMenus do app: " + menusDoApp(pid).dropFirst().map(nome).joined(separator: ", ") + "\nDock: " + itensDoDock().map(nome).joined(separator: ", ")
            + "\nBarra do sistema: " + itensDaBarra().map { nome($0.e).split(separator: ",").first.map(String.init) ?? "" }.joined(separator: ", ")
    }
}
