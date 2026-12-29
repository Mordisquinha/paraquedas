import Foundation

/// Uma combinação de teclas que vale em qualquer app. Os modificadores usam os números do sistema (Carbon).
public struct Tecla: Codable, Equatable, Sendable {
    public static let cmd: UInt32 = 0x100, shift: UInt32 = 0x200, opcao: UInt32 = 0x800, ctrl: UInt32 = 0x1000
    public var codigo: UInt32, modos: UInt32, nome: String
    public init(codigo: UInt32, modos: UInt32, nome: String) { self.codigo = codigo; self.modos = modos; self.nome = nome }
    /// P de Paraquedas. No Windows é Ctrl+Alt+P: as mesmas teclas.
    public static let ouvir = Tecla(codigo: 35, modos: ctrl | opcao, nome: "P"), escrever = Tecla(codigo: 49, modos: ctrl | opcao, nome: "Espaço")
    public var texto: String { [(Self.ctrl, "⌃"), (Self.opcao, "⌥"), (Self.shift, "⇧"), (Self.cmd, "⌘")].filter { modos & $0.0 != 0 }.map(\.1).joined() + nome }
    static let funcoes: [UInt32: String] = [122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20"]
    static let outras: [UInt32: String] = [49: "Espaço", 36: "↩", 48: "⇥", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟"]
    public static func nome(_ codigo: UInt32, _ letras: String?) -> String? {
        if let n = funcoes[codigo] ?? outras[codigo] { return n }
        guard let l = letras?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), l.count == 1, l.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value != 127 }) else { return nil }; return l
    }
    /// Por que esta combinação não serve. Um atalho global toma a tecla de todos os apps: ⌘C deixaria de copiar e ⌥P deixaria de escrever π.
    public var recusa: String? {
        if self == .init(codigo: Self.escrever.codigo, modos: Self.escrever.modos, nome: nome) { return "⌃⌥Espaço já abre a caixa de escrever." }
        let quantos = [Self.ctrl, Self.opcao, Self.shift, Self.cmd].filter { modos & $0 != 0 }.count, forte = modos & (Self.ctrl | Self.cmd) != 0
        if Self.funcoes[codigo] != nil { return quantos >= 1 ? nil : "Junte ⌃, ⌥, ⇧ ou ⌘ a \(nome)." }
        return quantos >= 2 && forte ? nil : "Use duas teclas de apoio, com ⌃ ou ⌘ entre elas, como ⌃⌥P."
    }
}

/// O som de ligar sobe; o de desligar desce. Feito aqui para ser igual no Mac e no Windows.
public enum Toque {
    public static func onda(ligou: Bool, taxa: Int = 44100) -> Data {
        let notas: [Double] = ligou ? [587.33, 880] : [880, 587.33], dura = 0.085, n = Int(dura * Double(taxa)); var pcm = Data()
        for f in notas { for i in 0..<n {
            let t = Double(i) / Double(taxa), sobe = min(1, t / 0.006), desce = min(1, (dura - t) / 0.045)
            withUnsafeBytes(of: Int16(sin(2 * .pi * f * t) * sobe * desce * 0.16 * 32767).littleEndian) { pcm.append(contentsOf: $0) }
        } }
        var d = Data(); func t(_ s: String) { d.append(Data(s.utf8)) }; func q(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }; func m(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        t("RIFF"); q(36 + pcm.count); t("WAVEfmt "); q(16); m(1); m(1); q(taxa); q(taxa * 2); m(2); m(16); t("data"); q(pcm.count); d.append(pcm); return d
    }
}
