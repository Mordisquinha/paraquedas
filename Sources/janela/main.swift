// Janela de teste. Anota em arquivo o que realmente aconteceu, sem depender do que o agente diz.
import AppKit
let saida = CommandLine.arguments[1]
func anotar(_ s: String) { let h = FileHandle(forWritingAtPath: saida)!; h.seekToEndOfFile(); h.write(Data((s + "\n").utf8)); try? h.close() }
final class Estrela: NSView { // desenhada, sem nome para a acessibilidade
    var ligada = false
    override func draw(_ r: NSRect) { (ligada ? NSColor.systemYellow : .systemGray).set()
        let p = NSBezierPath(); let c = NSPoint(x: bounds.midX, y: bounds.midY)
        for i in 0..<10 { let a = CGFloat(i) * .pi / 5 + .pi / 2, k: CGFloat = i % 2 == 0 ? 17 : 7; let q = NSPoint(x: c.x + cos(a) * k, y: c.y + sin(a) * k); i == 0 ? p.move(to: q) : p.line(to: q) }
        p.close(); p.fill() }
    override func mouseDown(with e: NSEvent) { ligada.toggle(); needsDisplay = true; anotar("estrela \(ligada)") }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
}
final class D: NSObject, NSApplicationDelegate, NSTextFieldDelegate {
    var w: NSWindow!, conversa = NSTextField(labelWithString: "Ana Exemplo"), campo = NSTextField(), senha = NSSecureTextField()
    func b(_ t: String, _ x: Int, _ y: Int, _ l: Int = 100) { let b = NSButton(title: t, target: self, action: #selector(clique(_:))); b.frame = .init(x: x, y: y, width: l, height: 30); w.contentView!.addSubview(b) }
    func applicationDidFinishLaunching(_ n: Notification) {
        w = NSWindow(contentRect: .init(x: 200, y: 200, width: 760, height: 460), styleMask: [.titled], backing: .buffered, defer: false); w.title = "Bancada do Piloto"; w.level = .normal
        for (i, t) in ["Ana Exemplo", "Bruno Exemplo", "Carla Exemplo"].enumerated() { b(t, 16, 390 - i * 40, 150) }
        conversa.font = .boldSystemFont(ofSize: 18); conversa.frame = .init(x: 200, y: 400, width: 300, height: 26); w.contentView!.addSubview(conversa)
        campo.placeholderString = "Escreva uma mensagem"; campo.frame = .init(x: 200, y: 24, width: 320, height: 26); campo.delegate = self; w.contentView!.addSubview(campo)
        b("Enviar", 530, 20); b("Anexar", 636, 20)
        let c = NSButton(checkboxWithTitle: "Modo silencioso", target: self, action: #selector(caixa(_:))); c.frame = .init(x: 16, y: 24, width: 160, height: 24); w.contentView!.addSubview(c)
        let e = Estrela(frame: .init(x: 690, y: 392, width: 44, height: 44)); w.contentView!.addSubview(e)
        let v = NSTextField(labelWithString: "Entrega combinada: quinta-feira, 14h30"); v.frame = .init(x: 200, y: 300, width: 400, height: 22); w.contentView!.addSubview(v)
        let m = NSMenu(); for t in ["Fixar conversa", "Renomear", "Apagar conversa"] { let i = NSMenuItem(title: t, action: #selector(opcao(_:)), keyEquivalent: ""); i.target = self; m.addItem(i) }
        w.contentView!.subviews.first { ($0 as? NSButton)?.title == "Carla Exemplo" }?.menu = m
        let s = NSSlider(value: 10, minValue: 0, maxValue: 100, target: self, action: #selector(controle(_:))); s.isContinuous = false; s.frame = .init(x: 200, y: 150, width: 320, height: 24); s.setAccessibilityLabel("Brilho"); w.contentView!.addSubview(s)
        w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); anotar("pronta")
    }
    @objc func clique(_ s: NSButton) { if s.title.hasSuffix("Exemplo") { conversa.stringValue = s.title }; anotar("clique \(s.title)"); if s.title == "Enviar" { campo.stringValue = "" } }
    @objc func opcao(_ i: NSMenuItem) { anotar("menu \(i.title)") }
    @objc func controle(_ s: NSSlider) { anotar("controle \(Int(s.doubleValue))") }
    @objc func caixa(_ s: NSButton) { anotar("caixa \(s.state == .on)") }
    func controlTextDidChange(_ n: Notification) { anotar("campo \(campo.stringValue)") }
}
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in if getppid() == 1 { exit(0) } }
Timer.scheduledTimer(withTimeInterval: 110, repeats: false) { _ in exit(0) }
let d = D(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.run()
