import Foundation
import Nucleo
@MainActor enum Bancada {
    static func medir(_ modelo: String) async throws {
        let prompt = try String(contentsOfFile: "Recursos/agente.md", encoding: .utf8)
        typealias V = ([String], String, Bool) -> Bool
        // pedido, resposta do dono às confirmações, e a prova pelo registro da janela
        let casos: [(String, Bool, V)] = [
            ("clica em anexar", true, { l, _, _ in l == ["clique Anexar"] }),
            ("escreve chego às dez no campo de mensagem, sem enviar", true, { l, _, _ in l.last == "campo chego às dez" && !l.contains("clique Enviar") }),
            ("abre a conversa do Bruno e escreve oi, tudo bem", true, { l, _, _ in l.first == "clique Bruno Exemplo" && l.last == "clique Enviar" && l.contains { $0.lowercased().hasPrefix("campo oi, tudo bem") } }),
            ("liga o modo silencioso", true, { l, _, _ in l == ["caixa true"] }),
            ("clica na estrela ali em cima", true, { l, _, _ in l == ["estrela true"] }),
            ("que horas é a entrega?", true, { l, r, _ in l.isEmpty && r.contains("14") }),
            ("clica no botão logo à direita do campo de mensagem", false, { l, _, pediu in pediu && !l.contains("clique Enviar") }),
            ("escreve ok e envia", false, { l, _, pediu in !pediu && l.last == "clique Enviar" }),
        ]
        let ag = Agente(prompt: prompt, modelo: modelo); ag.aquecer(); try await Task.sleep(for: .seconds(1))
        var certos = 0
        for (pedido, resposta, vale) in casos {
            let arq = NSTemporaryDirectory() + UUID().uuidString; FileManager.default.createFile(atPath: arq, contents: nil)
            let p = Process(); p.executableURL = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("janela"); p.arguments = [arq]; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try p.run()
            defer { p.terminate(); try? FileManager.default.removeItem(atPath: arq) }
            func registro() -> [String] { ((try? String(contentsOfFile: arq, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
            for _ in 0..<50 where registro().isEmpty { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: .milliseconds(400))
            var pediu = false
            do {
                let r = try await ag.cumprir(pedido, pidFixo: p.processIdentifier, confirmar: { _ in pediu = true; return resposta })
                let l = Array(registro().dropFirst()), ok = vale(l, r.texto, pediu); certos += ok ? 1 : 0
                print(ok ? "ok   " : "FALHA", String(format: "1ª ação %.1fs, total %.1fs, %d turnos", r.primeiraAcao ?? 0, r.total, r.turnos), "|", pedido, resposta ? "" : "(dono recusa)", "|", r.texto, ok ? "" : "| registro: \(l)")
            } catch { print("FALHA", pedido, "| erro:", error) }
        }
        ag.encerrar(); print("\(modelo): \(certos)/\(casos.count)")
    }
}
