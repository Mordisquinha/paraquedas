import AppKit

/// Os atalhos padrão do Mac. O app mora na barra de menus e não mostra menu próprio, mas é o menu que dá vida a ⌘C, ⌘V, ⌘W e aos outros:
/// sem ele, nenhuma janela do Paraquedas responde ao teclado. Cada ação vai para quem estiver em foco, seja campo, texto ou página.
@MainActor enum Atalhos {
    static func por(_ alvo: AnyObject?, ajustes: Selector?, sair: Selector?) { NSApplication.shared.mainMenu = menu(alvo, ajustes: ajustes, sair: sair) }
    static func menu(_ alvo: AnyObject?, ajustes: Selector?, sair: Selector?) -> NSMenu {
        let m = NSMenu(); typealias L = (String, Selector?, String, NSEvent.ModifierFlags)
        func grupo(_ nome: String, _ l: [L?]) { let g = NSMenu(title: nome), i = NSMenuItem(title: nome, action: nil, keyEquivalent: ""); i.submenu = g; m.addItem(i)
            for x in l { guard let x else { g.addItem(.separator()); continue }; let i = NSMenuItem(title: x.0, action: x.1, keyEquivalent: x.2); i.keyEquivalentModifierMask = x.3; if x.1 == ajustes || x.1 == sair { i.target = alvo }; g.addItem(i) } }
        grupo("Paraquedas", [("Ajustes…", ajustes, ",", .command), nil, ("Ocultar Paraquedas", #selector(NSApplication.hide(_:)), "h", .command), ("Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), nil, ("Sair", sair, "q", .command)])
        grupo("Arquivo", [("Fechar Janela", #selector(NSWindow.performClose(_:)), "w", .command)])
        grupo("Editar", [("Desfazer", Selector(("undo:")), "z", .command), ("Refazer", Selector(("redo:")), "Z", .command), nil,
            ("Recortar", #selector(NSText.cut(_:)), "x", .command), ("Copiar", #selector(NSText.copy(_:)), "c", .command), ("Colar", #selector(NSText.paste(_:)), "v", .command),
            ("Colar sem Estilo", #selector(NSTextView.pasteAsPlainText(_:)), "V", [.command, .option]), ("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a", .command)])
        grupo("Visualizar", [("Recarregar", #selector(PainelDigitavel.reler(_:)), "r", .command), ("Voltar", #selector(PainelDigitavel.voltar(_:)), "[", .command), ("Avançar", #selector(PainelDigitavel.avancar(_:)), "]", .command), nil,
            ("Aumentar", #selector(PainelDigitavel.maior(_:)), "+", .command), ("Aumentar ", #selector(PainelDigitavel.maior(_:)), "=", .command), ("Diminuir", #selector(PainelDigitavel.menor(_:)), "-", .command), ("Tamanho Real", #selector(PainelDigitavel.normal(_:)), "0", .command), nil,
            ("Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])])
        grupo("Janela", [("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m", .command), ("Zoom", #selector(NSWindow.performZoom(_:)), "", [])])
        return m
    }
}
