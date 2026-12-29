import Foundation

/// O dia contado em ordem: pedidos com o que ele viu para cumpri-los, conversas com áudio e imagens soltas.
public struct Cena: Identifiable, Sendable {
    public enum Tipo: Sendable { case pedido, conversa, imagens }
    public var id: String, tipo: Tipo, em: Date, pedido: Registro? = nil, falas: [Momento] = [], imagens: [Momento] = []
    public var texto: String { ([pedido.map { $0.pedido + " " + $0.resultado + " " + $0.app } ?? ""] + (falas + imagens).map { $0.texto + " " + $0.app }).joined(separator: " ") }
    public var reuniao: Bool { falas.contains { $0.reuniao == true } }
    /// Quem disse cada fala. Só aparece quando a conversa tem mais de um lado.
    public func quem(_ m: Momento) -> String? {
        if let q = m.quem { return q }; if m.doMac == true { return reuniao ? "Participante" : "Som do Mac" }
        return falas.contains { $0.quem != nil || $0.doMac == true } ? "Você" : nil
    }
}
public enum LinhaDoTempo {
    public static func montar(_ rs: [Registro], _ ms: [Momento]) -> [Cena] {
        var pedidos = rs.enumerated().map { Cena(id: "p\($0.offset)-\($0.element.em.timeIntervalSince1970)", tipo: .pedido, em: $0.element.inicio ?? $0.element.em, pedido: $0.element) }, resto: [Cena] = []
        for m in ms.sorted(by: { $0.em < $1.em }) {
            if m.tipo == .fala {
                // A fala que virou pedido aparece no pedido, com o áudio, e não de novo na conversa.
                if m.comigo == true, let i = pedidos.lastIndex(where: { c in let r = c.pedido!; return m.em > (r.inicio ?? r.em).addingTimeInterval(-60) && m.em <= r.em && Diario.mesma(m.texto, r.pedido) }) { pedidos[i].falas.append(m); continue }
                if let i = resto.lastIndex(where: { $0.tipo == .conversa }), let u = resto[i].falas.last, u.arquivo == m.arquivo && m.arquivo != nil || m.em.timeIntervalSince(u.em) < 90, !pedidos.contains(where: { $0.em > u.em && $0.em < m.em }) { resto[i].falas.append(m) }
                else { resto.append(Cena(id: m.id.uuidString, tipo: .conversa, em: m.em, falas: [m])) }
            } else {
                if let i = pedidos.lastIndex(where: { c in let r = c.pedido!; return r.inicio.map { m.em > $0.addingTimeInterval(-3) && m.em <= r.em } ?? false }) { pedidos[i].imagens.append(m); continue }
                if let i = resto.lastIndex(where: { $0.tipo == .conversa }), let u = resto[i].falas.last, abs(m.em.timeIntervalSince(u.em)) < 15 { resto[i].imagens.append(m) }
                else if let i = resto.indices.last, resto[i].tipo == .imagens, m.em.timeIntervalSince(resto[i].imagens.last!.em) < 120 { resto[i].imagens.append(m) }
                else { resto.append(Cena(id: m.id.uuidString, tipo: .imagens, em: m.em, imagens: [m])) }
            }
        }
        return (pedidos + resto).sorted { $0.em < $1.em }
    }
}
