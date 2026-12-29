import CoreAudio
import Foundation

/// Avisa quando o microfone ou a saída de som do Mac mudam: fone que entra, fone que sai, escolha nova nos Ajustes.
public final class Aparelhos: @unchecked Sendable {
    public enum Lado: Sendable { case entrada, saida }
    private static let sistema = AudioObjectID(kAudioObjectSystemObject)
    private let fila = DispatchQueue(label: "aparelhos"); private var vigias: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    public init(_ aoMudar: @escaping @Sendable (Lado) -> Void) {
        for (sel, lado) in [(kAudioHardwarePropertyDefaultInputDevice, Lado.entrada), (kAudioHardwarePropertyDefaultOutputDevice, .saida)] {
            var e = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain); let b: AudioObjectPropertyListenerBlock = { _, _ in aoMudar(lado) }
            if AudioObjectAddPropertyListenerBlock(Self.sistema, &e, fila, b) == noErr { vigias.append((e, b)) }
        }
    }
    deinit { for (e, b) in vigias { var e = e; AudioObjectRemovePropertyListenerBlock(Self.sistema, &e, fila, b) } }

    /// O microfone que o macOS escolheu. Zero quando não há nenhum.
    public static var entrada: AudioObjectID { ler(sistema, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0)) ?? 0 }
    public static func nome(_ d: AudioObjectID) -> String { (ler(d, kAudioObjectPropertyName, nil as Unmanaged<CFString>?) ?? nil)?.takeRetainedValue() as String? ?? "microfone" }
}
