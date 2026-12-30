import Foundation
import IOKit.pwr_mgt

/// Mantém o Mac acordado, como o comando `caffeinate`. Vale até o prazo, até o dono desligar ou até o app fechar.
@MainActor public final class Vigilia {
    public static let uma = Vigilia()
    private var id = IOPMAssertionID(0), fim: Task<Void, Never>?
    public var ligada: Bool { id != 0 }
    public init() {}
    /// Minutos: 0 desliga, negativo não tem prazo. Devolve o que dizer ao dono.
    public func manter(_ minutos: Double) -> String {
        fim?.cancel(); fim = nil; let estava = ligada; if ligada { IOPMAssertionRelease(id); id = 0 }
        if minutos == 0 { return estava ? "Pronto. O Mac volta a dormir normalmente" : "O Mac já podia dormir normalmente" }
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Paraquedas: manter acordado" as CFString, &id) == kIOReturnSuccess else { id = 0; return "Não consegui manter o Mac acordado" }
        guard minutos > 0 else { return "O Mac e a tela vão ficar acordados até você me dizer para parar" }
        fim = Task { try? await Task.sleep(for: .seconds(minutos * 60)); if !Task.isCancelled { _ = manter(0) } }
        let m = Int(minutos.rounded()); return "O Mac e a tela vão ficar acordados por \(m % 60 == 0 ? "\(m / 60) h" : "\(m) min")"
    }
}
