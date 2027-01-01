import AppKit
import Nucleo

/// Janela de teste dos corvos: mostra você como no espelho. Junte as mãos, ou aperte espaço, para sumir e voltar.
@MainActor final class Espelho: NSObject, NSWindowDelegate {
    static var vivo: Espelho?
    private let palco = Palco.novo()!, vista = CALayer(), ci = CIContext()
    static func abrir() {
        NSApplication.shared.setActivationPolicy(.regular); let e = Espelho(); vivo = e
        let j = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        j.title = "Junte as mãos para sumir. Junte de novo para voltar."; j.subtitle = "Espaço faz o mesmo"; j.contentAspectRatio = NSSize(width: 16, height: 9); j.delegate = e; j.isReleasedWhenClosed = false
        let v = NSView(); v.wantsLayer = true; v.layer = e.vista; e.vista.backgroundColor = .black; e.vista.contentsGravity = .resizeAspect; e.vista.transform = CATransform3DIdentity; j.contentView = v; j.center(); j.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { k in if k.keyCode == 49 { e.palco.alternar(); return nil }; return k }
        let reg = FileManager.default.temporaryDirectory.appendingPathComponent("paraquedas-espelho.txt"); try? "".write(to: reg, atomically: true, encoding: .utf8)
        let titulo = j.title; e.palco.aoContar = { s in DispatchQueue.main.async { if s == "mãos: nada" { j.title = titulo } else if s.hasPrefix("mãos") { j.title = s == "mãos: uma" ? "Vejo uma mão" : "Vejo as duas mãos juntas" } }; if let h = try? FileHandle(forWritingTo: reg) { h.seekToEndOfFile(); h.write(Data("\(Date().timeIntervalSince1970) \(s)\n".utf8)); try? h.close() } }
        let ci = e.ci, vista = e.vista
        e.palco.aoVer = { q in let i = CIImage(cvPixelBuffer: q); guard let g = ci.createCGImage(i.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -i.extent.width, y: 0)), from: i.extent) else { return }; DispatchQueue.main.async { CATransaction.begin(); CATransaction.setDisableActions(true); vista.contents = g; CATransaction.commit() } }
        Task { do { try await e.palco.ligar() } catch { let a = NSAlert(); a.messageText = "Não abri a câmera: \(error.localizedDescription)"; a.runModal(); NSApp.terminate(nil) } }
        NSApp.run()
    }
    func windowWillClose(_ n: Notification) { palco.desligar(); NSApp.terminate(nil) }
}
