import AppKit
import CoreVideo
import Nucleo

/// A ponte de verdade com uma imagem inventada, para testar a extensão sem abrir a câmera. Muda de "à vista" para "fora" a cada 4 s.
@MainActor func provarPonte(_ segundos: Double, _ porta: UInt16) async throws {
    let p = Ponte(); p.versao = Extensao.versao(Extensao.origem) ?? ""; nonisolated(unsafe) var pede = false; p.aoPedir = { pede = $0; print("pedindo", $0); fflush(stdout) }; p.aoVer = { print("extensão", $0); fflush(stdout) }; p.abrir(porta: porta); print("aberta"); fflush(stdout)
    var b: CVPixelBuffer?; CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b); guard let b else { return }; let t0 = Date(); var n = 0
    while Date().timeIntervalSince(t0) < segundos {
        let s = Date().timeIntervalSince(t0), fora = Int(s / 4) % 2 == 1; CVPixelBufferLockBaseAddress(b, []); let m = CVPixelBufferGetBaseAddress(b)!, l = CVPixelBufferGetBytesPerRow(b), x0 = Int(s * 200) % 1180
        var cor: UInt32 = fora ? 0xFF20_2060 : 0xFF00_8000; memset_pattern4(m, &cor, l * 720); if !fora { for y in 200..<300 { memset(m + y * l + x0 * 4, 255, 400) } }; CVPixelBufferUnlockBaseAddress(b, [])
        if pede { p.mandar(b, sumida: fora); n += 1 }; try await Task.sleep(for: .milliseconds(33))
    }
    print("ofereceu \(n) quadros"); p.fechar()
}

import CryptoKit
/// A pasta que vai para o Chrome, e o endereço que a ponte aceita.
@MainActor func testarExtensao(_ ver: (Bool, String) -> Void) {
    guard let o = Extensao.origem, let d = try? Data(contentsOf: o.appendingPathComponent("manifest.json")), let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let k = (m["key"] as? String).flatMap({ Data(base64Encoded: $0) }) else { ver(false, "extensão: veio com o app"); return }
    let id = SHA256.hash(data: k).prefix(16).flatMap { [$0 >> 4, $0 & 15] }.map { String(UnicodeScalar(97 + $0)) }.joined(); ver(id == Ponte.extensao, "extensão: o endereço é o que a ponte aceita")
    let p = FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-extensao-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: p) }
    ver(Extensao.por(de: o, em: p) && ["manifest.json", "camera.js", "rele.js", "ponte.html", "ponte.js", "fundo.js", "estado.html", "estado.js", "icone48.png", "icone128.png"].allSatisfy { FileManager.default.fileExists(atPath: p.appendingPathComponent($0).path) }, "extensão: a pasta sai completa")
    try? Data("meu".utf8).write(to: p.appendingPathComponent("camera.js")); Extensao.por(de: o, em: p); ver((try? Data(contentsOf: p.appendingPathComponent("camera.js"))) == Data("meu".utf8), "extensão: mesma versão, não mexe na pasta")
    try? Data("{\"version\":\"0.1\"}".utf8).write(to: p.appendingPathComponent("manifest.json")); Extensao.por(de: o, em: p); ver(Extensao.versao(p) == Extensao.versao(o) && (try? Data(contentsOf: p.appendingPathComponent("camera.js"))) != Data("meu".utf8), "extensão: versão nova atualiza a pasta")
}
