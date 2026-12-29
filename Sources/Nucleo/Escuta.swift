import Foundation

/// Decide quando usar o cancelamento de eco do macOS. Ele baixa o microfone em cerca de 34 dB para TODOS os apps,
/// então só entra se o Mac estiver tocando som e sai assim que outro app abre o microfone (áudio do WhatsApp, chamada).
public struct Escuta: Sendable {
    private var inicio: Date?, ultimo = Date.distantPast
    public init() {}
    public mutating func querEco(atual: Bool, outroGravando: Bool, som: Date?, agora: Date = Date()) -> Bool {
        if let s = som, agora.timeIntervalSince(s) < 1 { if inicio == nil || agora.timeIntervalSince(ultimo) > 2 { inicio = agora }; ultimo = agora }
        if outroGravando { return false }
        if atual { return agora.timeIntervalSince(ultimo) < 15 }
        return agora.timeIntervalSince(ultimo) < 1 && inicio.map { agora.timeIntervalSince($0) > 1.5 } ?? false // um aviso sonoro curto não conta
    }
}
