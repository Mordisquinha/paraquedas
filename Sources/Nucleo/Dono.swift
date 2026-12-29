import AppKit

/// Percebe quando o dono pega o mouse ou o teclado durante uma tarefa. Os cliques do próprio Paraquedas não contam.
@MainActor public final class Dono {
    public private(set) var mexeu = Date.distantPast
    private var monitor: Any?, soma: CGFloat = 0, desde = Date.distantPast
    public init() {}
    /// Marca dos eventos que nós criamos.
    nonisolated static let selo: Int64 = 0x5041_5241
    public func ligar() {
        mexeu = .distantPast; soma = 0; guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel, .keyDown]) { [weak self] e in
            guard e.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.selo, !(e.type == .keyDown && e.keyCode == 53) else { return }
            let d = e.type == .mouseMoved ? hypot(e.deltaX, e.deltaY) : 1000
            MainActor.assumeIsolated { self?.notar(d) }
        }
    }
    public func desligar() { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil }
    /// Um esbarrão não pausa; um movimento de verdade, sim.
    public func notar(_ d: CGFloat, agora: Date = Date()) {
        if agora.timeIntervalSince(desde) > 0.5 { soma = 0; desde = agora }
        soma += d; if soma > 40 { mexeu = agora }
    }
    public func quieto(_ s: Double) -> Bool { Date().timeIntervalSince(mexeu) >= s }
}
