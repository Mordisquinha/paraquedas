import AppKit
import CoreAudio
import Foundation

func ler<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ inicial: T) -> T? {
    var e = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var v = inicial, n = UInt32(MemoryLayout<T>.size)
    return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(obj, &e, 0, nil, &n, $0) } == noErr ? v : nil
}

public enum Reuniao {
    /// Há reunião quando outro processo está usando o microfone. Não lê o áudio de ninguém.
    public static func emCurso() -> Bool {
        let t = Date(); if let (v, em) = trava.withLock({ ultimo }), t.timeIntervalSince(em) < 1 { return v } // perguntado a cada pedaço de fala
        let v = algum(kAudioProcessPropertyIsRunningInput, fora: gravadores.union(ditadores)); trava.withLock { ultimo = (v, t) }; return v
    }
    private static let trava = NSLock()
    nonisolated(unsafe) private static var ultimo: (Bool, Date)?
    /// Só tocadores de música soando: não há fala a transcrever.
    public static func soMusica() -> Bool { algum(kAudioProcessPropertyIsRunningOutput) && !algum(kAudioProcessPropertyIsRunningOutput, fora: ["com.apple.Music", "com.spotify.client", "com.apple.WebKit.GPU.Music", "com.deezer.deezer-desktop", "com.tidal.desktop"]) }
    /// Qualquer outro app com o microfone aberto, inclusive os que só gravam.
    public static func outroGravando() -> Bool { algum(kAudioProcessPropertyIsRunningInput) }
    /// Gravar a tela ou a voz não é reunião: não há outra pessoa na conversa.
    static let gravadores: Set<String> = ["com.obsproject.obs-studio", "com.apple.QuickTimePlayerX", "com.apple.VoiceMemos", "com.apple.screencaptureui"]
    /// Apps em que se dita: o microfone aberto ali é o dono sozinho, não uma ligação. Tratar como reunião deixava tudo mais lento e medroso.
    static let ditadores: Set<String> = ["com.anthropic.claudefordesktop", "com.openai.chat", "com.openai.codex", "com.electron.wispr-flow", "com.superduper.superwhisper", "com.apple.DictationIM", "com.apple.inputmethod.DictationIM"]
    /// O dono está ditando para outro app agora.
    public static func ditando() -> Bool { algum(kAudioProcessPropertyIsRunningInput, so: ditadores) }
    /// De fone, o microfone não ouve o que sai do Mac: não há eco a tirar.
    public static func deFone() -> Bool {
        let sis = AudioObjectID(kAudioObjectSystemObject); guard let s = ler(sis, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0)), s != 0 else { return false }
        func bt(_ d: AudioObjectID) -> Bool { [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(ler(d, kAudioDevicePropertyTransportType, UInt32(0)) ?? 0) }
        if bt(s) { return ler(sis, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0)).map(bt) ?? false } // caixa de som Bluetooth não tem microfone em uso
        var e = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDataSource, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain), v: UInt32 = 0, n = UInt32(4)
        return AudioObjectGetPropertyData(s, &e, 0, nil, &n, &v) == noErr && v == 0x6864706E // 'hdpn'
    }
    public static func macTocando() -> Bool { algum(kAudioProcessPropertyIsRunningOutput) }
    /// Outro Piloto com o microfone aberto não é reunião.
    private static func nosso(_ p: pid_t) -> Bool { p == getpid() || NSRunningApplication(processIdentifier: p)?.bundleIdentifier == "local.piloto.macos" }
    private static func algum(_ sel: AudioObjectPropertySelector, fora: Set<String> = [], so: Set<String> = []) -> Bool {
        var e = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let sis = AudioObjectID(kAudioObjectSystemObject); var n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sis, &e, 0, nil, &n) == noErr else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sis, &e, 0, nil, &n, &ids) == noErr else { return false }
        return ids.contains {
            guard ler($0, sel, UInt32(0)) == 1, let p = ler($0, kAudioProcessPropertyPID, pid_t(0)), !nosso(p) else { return false }
            if fora.isEmpty, so.isEmpty { return true }
            // O microfone de um app Electron fica num processo auxiliar: "com.empresa.app.helper".
            let id = NSRunningApplication(processIdentifier: p)?.bundleIdentifier ?? ler($0, kAudioProcessPropertyBundleID, "" as CFString).map { $0 as String } ?? ""
            func na(_ l: Set<String>) -> Bool { l.contains { id == $0 || id.hasPrefix($0 + ".") } }
            return so.isEmpty ? !na(fora) : na(so)
        }
    }
}

/// Recebe uma cópia do som que sai do Mac: serve para tirar o eco, saber que alguém falou e transcrever os participantes.
public final class SinalDosOutros: @unchecked Sendable {
    private var tap = AudioObjectID(kAudioObjectUnknown), agregado = AudioObjectID(kAudioObjectUnknown), proc: AudioDeviceIOProcID?
    private let trava = NSLock(); private var ultima: Date?, som: Date?
    public init() {}
    public var ultimaFala: Date? { trava.withLock { ultima } }

    /// Qualquer som saindo do Mac, mesmo baixo.
    public var ultimoSom: Date? { trava.withLock { som } }

    private let fila = DispatchQueue(label: "som dos outros", qos: .userInitiated)
    /// Fora da tela: o macOS pode segurar esta chamada por muito tempo, e o app não pode congelar junto.
    public func iniciar() async throws { try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in fila.async { do { self.fechar(); try self.abrir(); c.resume() } catch { c.resume(throwing: error) } } } }
    public func parar() { fila.async { self.fechar() } }
    private func abrir() throws {
        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: []); d.isPrivate = true; d.muteBehavior = .unmuted
        try ok(AudioHardwareCreateProcessTap(d, &tap))
        let conf: [String: Any] = [kAudioAggregateDeviceNameKey: "Piloto", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString]]]
        do {
            try ok(AudioHardwareCreateAggregateDevice(conf as CFDictionary, &agregado))
            var f = AudioStreamBasicDescription(), tam = UInt32(MemoryLayout<AudioStreamBasicDescription>.size), e = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            let taxa = AudioObjectGetPropertyData(tap, &e, 0, nil, &tam, &f) == noErr ? f.mSampleRate : 0
            try ok(AudioDeviceCreateIOProcIDWithBlock(&proc, agregado, nil) { [weak self] _, dados, quando, _, _ in
                var soma: Float = 0, n = 0
                // Cópia do que vai para o alto-falante: é com ela que a voz do próprio Mac sai do microfone.
                let bs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: dados))
                if let b = bs.first, let p = b.mData?.assumingMemoryBound(to: Float.self), taxa > 0 {
                    let c = max(1, Int(b.mNumberChannels)), q = Int(b.mDataByteSize) / 4 / c
                    SomDoMac.um.receber((0..<q).map { i in (0..<c).reduce(Float(0)) { $0 + p[i * c + $1] } / Float(c) }, taxa: taxa, hora: quando.pointee.mHostTime)
                }
                for b in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: dados)) {
                    guard let p = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    let q = Int(b.mDataByteSize) / 4
                    for i in 0..<q { soma += p[i] * p[i] }
                    n += q
                }
                let v = n > 0 ? (soma / Float(n)).squareRoot() : 0
                if v > 0.002 { self?.trava.withLock { let t = Date(); self?.som = t; if v > 0.01 { self?.ultima = t } } }
            })
            try ok(AudioDeviceStart(agregado, proc))
        } catch { fechar(); throw error }
    }
    private func fechar() {
        if let proc { AudioDeviceStop(agregado, proc); AudioDeviceDestroyIOProcID(agregado, proc) }
        if agregado != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(agregado) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; agregado = AudioObjectID(kAudioObjectUnknown); tap = AudioObjectID(kAudioObjectUnknown)
    }
    private func ok(_ s: OSStatus) throws { if s != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(s)) } }
}
