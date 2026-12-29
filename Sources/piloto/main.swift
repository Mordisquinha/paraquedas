import AppKit
import Nucleo
let args = CommandLine.arguments
func recurso(_ nome: String = "decisor") -> String {
    let u = Bundle.main.url(forResource: nome, withExtension: "md") ?? URL(fileURLWithPath: "Recursos/\(nome).md")
    return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
}
/// O que o dono escreveu em "Minhas instruções": preferências que valem para todo pedido.
let arquivoInstrucoes = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Piloto/instrucoes.md")
func instrucoes() -> String {
    let t = ((try? String(contentsOf: arquivoInstrucoes, encoding: .utf8)) ?? "").split(separator: "\n").filter { !$0.hasPrefix("#") }.joined(separator: "\n")
    return t.isEmpty ? "" : "\n\nInstruções permanentes do dono:\n" + String(t.prefix(4000))
}
@MainActor func promptDecisor() -> String { recurso() + "\n\nApps instalados neste Mac: " + Maos.instalados() }
@MainActor func promptAgente() -> String { recurso("agente") + "\n\nApps instalados neste Mac: " + Maos.instalados() + instrucoes() }

if args.count > 1 {
    _ = MainActor.assumeIsolated { NSApplication.shared.setActivationPolicy(.accessory) } // ScreenCaptureKit exige conexão com a tela
    setbuf(stdout, nil)
    Task { @MainActor in
        do { try await Comandos.rodar(Array(args.dropFirst())); exit(0) } catch { print("ERRO", error); exit(1) }
    }
    RunLoop.main.run()
} else {
    setbuf(stdout, nil)
    MainActor.assumeIsolated {
        let d = Painel(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(d) { NSApplication.shared.run() }
    }
}
