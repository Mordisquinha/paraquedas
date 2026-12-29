import AppKit
import Nucleo
let args = CommandLine.arguments
func recurso() -> String {
    let u = Bundle.main.url(forResource: "decisor", withExtension: "md") ?? URL(fileURLWithPath: "Recursos/decisor.md")
    return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
}
if args.count > 1 {
    _ = MainActor.assumeIsolated { NSApplication.shared.setActivationPolicy(.accessory) } // ScreenCaptureKit exige conexão com a tela
    setbuf(stdout, nil)
    Task { @MainActor in
        do { try await Comandos.rodar(Array(args.dropFirst())); exit(0) } catch { print("ERRO", error); exit(1) }
    }
    RunLoop.main.run()
} else {
    MainActor.assumeIsolated {
        let d = Painel(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(d) { NSApplication.shared.run() }
    }
}
