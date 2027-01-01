import AppKit
import SwiftUI
import WebKit

/// Aperta os atalhos em janelas de verdade: um campo, um texto selecionável e uma página num painel que não ativa o app, como o do Muse.
/// A área de transferência da pessoa é guardada antes e devolvida no fim.
@MainActor func provarAtalhos() async throws {
    var falhas = 0; func ver(_ b: Bool, _ s: String) { print(b ? "ok  " : "FALHA", s); if !b { falhas += 1 } }
    final class Alvo: NSObject { var foi: [String] = []; @objc func ajustes() { foi.append("ajustes") }; @objc func sair() { foi.append("sair") } }
    let alvo = Alvo(), pb = NSPasteboard.general, antes = (pb.pasteboardItems ?? []).map { i in i.types.compactMap { t in i.data(forType: t).map { (t, $0) } } }
    defer { pb.clearContents(); pb.writeObjects(antes.map { v in let i = NSPasteboardItem(); v.forEach { i.setData($0.1, forType: $0.0) }; return i }) }
    let codigos: [String: UInt16] = ["a": 0, "c": 8, "v": 9, "x": 7, "z": 6, "w": 13, "m": 46, "q": 12, ",": 43, "r": 15, "=": 24, "-": 27, "0": 29]
    var perdeu = false
    func aperta(_ k: String, _ w: NSWindow, _ f: NSEvent.ModifierFlags = .command) async { if !w.isKeyWindow { perdeu = true }; for t in [NSEvent.EventType.keyDown, .keyUp] { let c = f.contains(.shift) ? k.uppercased() : k
        NSApp.sendEvent(NSEvent.keyEvent(with: t, location: .zero, modifierFlags: f, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: codigos[k]!)!) }; try? await Task.sleep(for: .milliseconds(150)) }
    func achar<T: NSView>(_ v: NSView?, _ t: T.Type) -> T? { guard let v else { return nil }; if let x = v as? T { return x }; for s in v.subviews { if let x = achar(s, t) { return x } }; return nil }
    struct Campo: View { @State var t = "paraquedas"; var body: some View { TextField("", text: $t).frame(width: 260).padding(30) } }
    func janela() -> NSWindow { let w = NSWindow(contentRect: .init(x: 80, y: 80, width: 320, height: 120), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = NSHostingView(rootView: Campo()); return w }
    // Não disputa o teclado com quem está usando o Mac.
    let desde = Date(); while CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 4 { if Date().timeIntervalSince(desde) > 40 { print("O Mac está em uso: prova adiada"); exit(2) }; try await Task.sleep(for: .milliseconds(500)) }
    // Como era: sem menu, nada acontece.
    NSApp.mainMenu = nil; let w = janela(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); try await Task.sleep(for: .milliseconds(400))
    guard let c = achar(w.contentView, NSTextField.self), w.makeFirstResponder(c), let e = w.fieldEditor(false, for: c) as? NSTextView else { print("FALHA campo de teste"); exit(1) }
    pb.clearContents(); e.selectAll(nil); await aperta("c", w); ver(pb.string(forType: .string) == nil, "sem o menu, ⌘C não copiava (o defeito)")
    Atalhos.por(alvo, ajustes: #selector(Alvo.ajustes), sair: #selector(Alvo.sair))
    e.setSelectedRange(.init(location: 0, length: 0)); await aperta("a", w); ver(e.selectedRange().length == 10, "⌘A seleciona tudo")
    await aperta("c", w); ver(pb.string(forType: .string) == "paraquedas", "⌘C copia")
    await aperta("x", w); ver(e.string.isEmpty, "⌘X recorta"); await aperta("v", w); await aperta("v", w); ver(e.string == "paraquedasparaquedas", "⌘V cola")
    await aperta("z", w); ver(e.string != "paraquedasparaquedas", "⌘Z desfaz")
    do { let x = NSWindow(contentRect: .init(x: 80, y: 80, width: 320, height: 120), styleMask: [.titled], backing: .buffered, defer: false); x.isReleasedWhenClosed = false; let t = NSTextView(frame: .init(x: 0, y: 0, width: 320, height: 120)); t.allowsUndo = true; x.contentView = t; x.makeKeyAndOrderFront(nil); x.makeFirstResponder(t); await aperta("v", x); let cheio = t.string
        await aperta("z", x); let vazio = t.string; await aperta("z", x, [.command, .shift]); ver(cheio == "paraquedas" && vazio.isEmpty && t.string == cheio, "⇧⌘Z refaz"); x.close(); w.makeKeyAndOrderFront(nil); w.makeFirstResponder(c) }
    await aperta(",", w); await aperta("q", w); ver(alvo.foi == ["ajustes", "sair"], "⌘, abre Ajustes e ⌘Q sai")
    await aperta("m", w); try await Task.sleep(for: .milliseconds(700)); ver(w.isMiniaturized, "⌘M minimiza"); w.deminiaturize(nil); try await Task.sleep(for: .milliseconds(700))
    w.makeKeyAndOrderFront(nil); await aperta("w", w); ver(!w.isVisible, "⌘W fecha")
    // O painel do Muse: página da internet, botões da janela escondidos e app fora de foco.
    NSApp.deactivate(); let p = PainelDigitavel(contentRect: .init(x: 80, y: 80, width: 360, height: 240), styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false); p.isReleasedWhenClosed = false
    for b in [NSWindow.ButtonType.miniaturizeButton, .zoomButton, .closeButton] { p.standardWindowButton(b)?.isHidden = true }
    let web = WKWebView(frame: .init(x: 0, y: 0, width: 360, height: 240)); p.web = web; p.contentView = web; web.loadHTMLString("<textarea id=t>nebulosa</textarea>", baseURL: nil); p.makeKeyAndOrderFront(nil); try await Task.sleep(for: .milliseconds(900)); p.makeFirstResponder(web)
    _ = try? await web.evaluateJavaScript("t.focus(); t.setSelectionRange(0,0); 1"); pb.clearContents(); await aperta("a", p); await aperta("c", p); try await Task.sleep(for: .milliseconds(300)); ver(pb.string(forType: .string) == "nebulosa", "página do painel: ⌘A e ⌘C")
    await aperta("x", p); await aperta("v", p); await aperta("v", p); try await Task.sleep(for: .milliseconds(300)); ver(try await web.evaluateJavaScript("t.value") as? String == "nebulosanebulosa", "página do painel: ⌘X e ⌘V")
    await aperta("z", p); try await Task.sleep(for: .milliseconds(200)); ver(try await web.evaluateJavaScript("t.value") as? String != "nebulosanebulosa", "página do painel: ⌘Z"); let z = try await web.evaluateJavaScript("t.value") as? String; await aperta("z", p, [.command, .shift]); try await Task.sleep(for: .milliseconds(200)); ver(try await web.evaluateJavaScript("t.value") as? String != z, "página do painel: ⇧⌘Z")
    await aperta("=", p); ver(web.pageZoom > 1.05, "página do painel: ⌘+ aumenta"); await aperta("0", p); ver(web.pageZoom == 1, "página do painel: ⌘0 volta")
    await aperta("w", p); ver(!p.isVisible, "página do painel: ⌘W fecha")
    if perdeu { print("A janela de teste perdeu o foco para quem está usando o Mac: esta rodada não vale"); exit(2) }
    print(falhas == 0 ? "ATALHOS OK" : "\(falhas) falhas"); if falhas > 0 { exit(1) }
}
