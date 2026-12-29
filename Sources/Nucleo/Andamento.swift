import Foundation

/// O que o Claude Code conta enquanto trabalha. É isto que move os cartões na lateral da tela.
public enum Andamento: Sendable, Equatable {
    /// O que ele está fazendo neste instante.
    case etapa(String)
    /// As etapas que ele mesmo listou no começo, e em qual está (a partir de 1).
    case plano([String]), passo(Int)
    /// Um subagente ou comando que corre em paralelo: tem cartão próprio.
    case ramo(String, String), ramoEtapa(String, String), ramoFim(String, Bool)

    /// Lê uma linha do `stream-json`, ou do arquivo da conversa, que tem o mesmo miolo.
    static func ler(_ o: [String: Any]) -> [Andamento] {
        let tipo = o["type"] as? String
        if tipo == "system" {
            guard let id = o["tool_use_id"] as? String, o["owned_by_subagent"] as? Bool != true else { return [] }
            switch o["subtype"] as? String {
            case "task_started" where o["task_type"] as? String == "local_agent" || o["is_backgrounded"] as? Bool == true: return [.ramo(id, String((o["description"] as? String ?? "Em paralelo").prefix(60)))]
            case "task_notification": return [.ramoFim(id, o["status"] as? String == "completed")]
            default: return []
            }
        }
        guard tipo == "assistant", o["isSidechain"] as? Bool != true, let c = (o["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return [] }
        let uso = c.last { $0["type"] as? String == "tool_use" }.map { Codigo.dizer($0["name"] as? String ?? "", $0["input"] as? [String: Any] ?? [:]) }
        if let pai = o["parent_tool_use_id"] as? String { return uso.map { [.ramoEtapa(pai, $0)] } ?? [] }
        return c.flatMap { $0["type"] as? String == "text" ? marcos($0["text"] as? String ?? "") : [] } + (uso.map { [.etapa($0)] } ?? [])
    }
    /// "Etapas: a | b | c" e "Etapa 2", que as regras pedem para ele escrever.
    static func marcos(_ t: String) -> [Andamento] {
        t.split(separator: "\n").compactMap { l in
            let s = l.filter { !"*`#_".contains($0) }.trimmingCharacters(in: .whitespaces), b = s.lowercased()
            if b.hasPrefix("etapas:") { let p = s.dropFirst(7).split(separator: "|").map { String($0.trimmingCharacters(in: .whitespaces).prefix(60)) }.filter { !$0.isEmpty }; return (2...8).contains(p.count) ? .plano(p) : nil }
            if b.hasPrefix("etapa "), let n = Int(b.dropFirst(6).prefix { $0.isNumber }) { return .passo(n) }
            return nil
        }
    }
}

public struct Ramo: Identifiable, Sendable, Equatable { public let id: String, titulo: String, inicio: Date; public internal(set) var etapa = "", bem: Bool? }

public extension Fundo.Item {
    mutating func andar(_ a: Andamento) {
        switch a {
        case .etapa(let s): etapa = s; if ultimos.last != s { ultimos = Array((ultimos + [s]).suffix(5)) }
        case .plano(let p): plano = p; passo = 1
        case .passo(let n): if (1...max(plano.count, 1)).contains(n), !plano.isEmpty { passo = n }
        case .ramo(let id, let t): if !ramos.contains(where: { $0.id == id }) { ramos.append(Ramo(id: id, titulo: t, inicio: Date())) }
        case .ramoEtapa(let id, let s): if let k = ramos.firstIndex(where: { $0.id == id }) { ramos[k].etapa = s }
        case .ramoFim(let id, let b): if let k = ramos.firstIndex(where: { $0.id == id }) { ramos[k].bem = b }
        }
    }
    /// Parte já concluída, só quando ele listou as etapas. Sem lista não há como saber, e o cartão apenas gira.
    var fracao: Double? { plano.isEmpty ? nil : Double(passo - 1) / Double(plano.count) }
}
