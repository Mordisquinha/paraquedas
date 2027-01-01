import AppKit
import Nucleo
let args = CommandLine.arguments
func recurso(_ nome: String = "decisor") -> String {
    let u = Bundle.main.url(forResource: nome, withExtension: "md") ?? URL(fileURLWithPath: "Recursos/\(nome).md")
    return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
}
func recursoSolto(_ nome: String) -> URL? { let u = URL(fileURLWithPath: "Recursos/\(nome)"); return FileManager.default.fileExists(atPath: u.path) ? u : nil }
/// Modelo da voz Santa: dentro do app, ou em Modelos/voz durante o desenvolvimento.
let pastaVoz: URL? = [Bundle.main.resourceURL?.appendingPathComponent("voz"), URL(fileURLWithPath: "Modelos/voz")].compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("vocab_index.json").path) }
/// O que o dono escreveu em "Minhas instruções": preferências que valem para todo pedido.
let pastaDados = ProcessInfo.processInfo.environment["PILOTO_DADOS"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Piloto")
let arquivoInstrucoes = pastaDados.appendingPathComponent("instrucoes.md")
/// Ensaio nunca escreve no histórico de verdade.
let arquivoHistorico: URL = {
    let e = ProcessInfo.processInfo.environment
    if let p = e["PILOTO_HISTORICO"] { return URL(fileURLWithPath: p) }
    return e["PILOTO_TESTE"] == nil ? pastaDados.appendingPathComponent("historico.jsonl") : FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-\(UUID().uuidString).jsonl")
}()
let arquivoGatilhos: URL = {
    let e = ProcessInfo.processInfo.environment; if let p = e["PILOTO_GATILHOS"] { return URL(fileURLWithPath: p) }
    return e["PILOTO_TESTE"] == nil ? pastaDados.appendingPathComponent("gatilhos.json") : FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-gatilhos-\(UUID().uuidString).json")
}()
/// O que ele sabe sobre o dono, um arquivo Markdown por tema.
let pastaMemoria: URL = {
    let e = ProcessInfo.processInfo.environment; if let p = e["PILOTO_MEMORIA"] { return URL(fileURLWithPath: p) }
    return e["PILOTO_TESTE"] == nil ? pastaDados.appendingPathComponent("Memoria") : FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-memoria-\(UUID().uuidString)")
}()
/// As tarefas pedidas por voz e o número do chat de cada uma.
let arquivoProjetos: URL = ProcessInfo.processInfo.environment["PILOTO_TESTE"] == nil ? pastaDados.appendingPathComponent("tarefas.json") : FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-projetos-\(UUID().uuidString).json")
/// Conversas, áudios, telas e fotos, uma pasta por dia. No ensaio, numa pasta temporária.
let pastaDiario: URL = {
    let e = ProcessInfo.processInfo.environment
    if let p = e["PILOTO_DIARIO"] { return URL(fileURLWithPath: p) }
    return e["PILOTO_TESTE"] == nil ? pastaDados.appendingPathComponent("Diario") : FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-diario-\(UUID().uuidString)")
}()
func instrucoes() -> String {
    let t = ((try? String(contentsOf: arquivoInstrucoes, encoding: .utf8)) ?? "").split(separator: "\n").filter { !$0.hasPrefix("#") }.joined(separator: "\n")
    return t.isEmpty ? "" : "\n\nInstruções permanentes do dono:\n" + String(t.prefix(4000))
}
@MainActor func promptDecisor() -> String { recurso() + "\n\nApps instalados neste Mac: " + Maos.instalados() }
/// Sempre o mais rápido. Quando o pedido exige mais, ele mesmo passa para o Opus ("aprofundar").
func modeloAgente() -> Modelo { .rapido }
func promptPesquisa() -> String { recurso("pesquisa") + "\nHoje é " + Date().formatted(Date.FormatStyle(date: .complete, time: .shortened, locale: Locale(identifier: "pt_BR"))) + "." + instrucoes() }
@MainActor func promptAgente() -> String { recurso("agente") + "\n\nSeu nome, escolhido pelo dono: \(Nome.atual)." + "\n\nApps instalados neste Mac: " + Maos.instalados() + instrucoes() }

if args.count > 1, args[1] == "espelho" { MainActor.assumeIsolated { Espelho.abrir() }; exit(0) }
if args.count > 1 {
    _ = MainActor.assumeIsolated { NSApplication.shared.setActivationPolicy(.accessory) } // ScreenCaptureKit exige conexão com a tela
    setbuf(stdout, nil)
    Task { @MainActor in
        do { try await Comandos.rodar(Array(args.dropFirst())); exit(0) } catch { print("ERRO", error); exit(1) }
    }
    if args[1] == "dados" || (args[1].hasPrefix("muse") || args[1] == "ajustesjanela" || args[1] == "atalhosprova") { MainActor.assumeIsolated { NSApplication.shared.run() } } else { RunLoop.main.run() } // a animação só anda com o ciclo de janelas do app
} else {
    setbuf(stdout, nil)
    MainActor.assumeIsolated {
        let d = Painel(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(d) { NSApplication.shared.run() }
    }
}
