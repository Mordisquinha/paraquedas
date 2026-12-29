import AppKit
import CoreAudio
import Foundation

private func ler<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ inicial: T) -> T? {
    var e = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var v = inicial, n = UInt32(MemoryLayout<T>.size)
    return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(obj, &e, 0, nil, &n, $0) } == noErr ? v : nil
}

public enum Reuniao {
    /// Há reunião quando outro processo está usando o microfone. Não lê o áudio de ninguém.
    public static func emCurso() -> Bool { algum(kAudioProcessPropertyIsRunningInput) }
    public static func macTocando() -> Bool { algum(kAudioProcessPropertyIsRunningOutput) }
    /// Outro Piloto com o microfone aberto não é reunião.
    private static func nosso(_ p: pid_t) -> Bool { p == getpid() || NSRunningApplication(processIdentifier: p)?.bundleIdentifier == "local.piloto.macos" }
    private static func algum(_ sel: AudioObjectPropertySelector) -> Bool {
        var e = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let sis = AudioObjectID(kAudioObjectSystemObject); var n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sis, &e, 0, nil, &n) == noErr else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sis, &e, 0, nil, &n, &ids) == noErr else { return false }
        return ids.contains { ler($0, sel, UInt32(0)) == 1 && !nosso(ler($0, kAudioProcessPropertyPID, pid_t(0)) ?? 0) }
    }
}

/// Mede só o volume do que sai do Mac, para saber QUE alguém da chamada falou. Não grava nem transcreve.
public final class SinalDosOutros: @unchecked Sendable {
    private var tap = AudioObjectID(kAudioObjectUnknown), agregado = AudioObjectID(kAudioObjectUnknown), proc: AudioDeviceIOProcID?
    private let trava = NSLock(); private var ultima: Date?
    public init() {}
    public var ultimaFala: Date? { trava.withLock { ultima } }

    public func iniciar() throws {
        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: []); d.isPrivate = true; d.muteBehavior = .unmuted
        try ok(AudioHardwareCreateProcessTap(d, &tap))
        let conf: [String: Any] = [kAudioAggregateDeviceNameKey: "Piloto", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString]]]
        do {
            try ok(AudioHardwareCreateAggregateDevice(conf as CFDictionary, &agregado))
            try ok(AudioDeviceCreateIOProcIDWithBlock(&proc, agregado, nil) { [weak self] _, dados, _, _, _ in
                var soma: Float = 0, n = 0
                for b in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: dados)) {
                    guard let p = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    let q = Int(b.mDataByteSize) / 4
                    for i in 0..<q { soma += p[i] * p[i] }
                    n += q
                }
                if n > 0, (soma / Float(n)).squareRoot() > 0.01 { self?.trava.withLock { self?.ultima = Date() } }
            })
            try ok(AudioDeviceStart(agregado, proc))
        } catch { parar(); throw error }
    }
    public func parar() {
        if let proc { AudioDeviceStop(agregado, proc); AudioDeviceDestroyIOProcID(agregado, proc) }
        if agregado != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(agregado) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; agregado = AudioObjectID(kAudioObjectUnknown); tap = AudioObjectID(kAudioObjectUnknown)
    }
    private func ok(_ s: OSStatus) throws { if s != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(s)) } }
}
