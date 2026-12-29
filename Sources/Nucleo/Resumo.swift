import CryptoKit
import Foundation
struct Resumo { private var s = SHA256(); mutating func somar(_ d: Data) { s.update(data: d) }; func fim() -> String { s.finalize().map { String(format: "%02x", $0) }.joined() } }
