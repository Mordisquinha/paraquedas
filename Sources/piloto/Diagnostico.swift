import AVFoundation
import Foundation
import Nucleo
/// `open -n build/Piloto.app --args diagnostico /caminho/saida.txt`: mede só volume e contagens; não guarda texto nem áudio.
@MainActor enum Diagnostico {
    static func rodar(_ saida: String) async {
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        var l = ["microfone autorizado: \(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)"]
        l.append("o Mac está tocando som: \(Reuniao.macTocando())")
        // Os dois modos ouvem os mesmos segundos, senão a comparação não vale.
        let a = Ouvido(), b = Ouvido(), na = Contador(), nb = Contador()
        do { try await b.ouvir(semEco: false) { _ in nb.somar() } } catch { l.append("bruto: erro \(error)") }
        do { try await a.ouvir(semEco: true) { _ in na.somar() } } catch { l.append("sem eco: erro \(error)") }
        try? await Task.sleep(for: .seconds(15))
        for (n, o, c) in [("sem eco", a, na), ("bruto", b, nb)] {
            let m = o.medida
            l.append("\(n): blocos=\(m.blocos) canais=\(m.canais) picoPorCanal=\(m.canaisPico.map { String(format: "%.4f", $0) }) trechos=\(c.valor)")
        }
        await a.parar(); await b.parar()
        try? l.joined(separator: "\n").write(toFile: saida, atomically: true, encoding: .utf8)
    }
}
final class Contador: @unchecked Sendable { private let t = NSLock(); private var n = 0; func somar() { t.withLock { n += 1 } }; var valor: Int { t.withLock { n } } }
