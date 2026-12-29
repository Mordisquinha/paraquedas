import Foundation

/// Texto em português do Brasil para os símbolos de som que o Kokoro aprendeu (os do espeak-ng: acento logo antes da vogal tônica).
public enum Pronuncia {
    static let vogais = Set("aeiouáéíóúâêôãõàü"), marcadas = Set("áéíóúâêôãõ")
    /// Palavras sem acento próprio na frase.
    static let leves: [String: String] = ["o": "ʊ", "a": "ɐ", "os": "ʊs", "as": "ɐs", "e": "i", "de": "ʤi", "do": "dʊ", "da": "dɐ", "dos": "dʊs", "das": "dɐs", "em": "eɪŋ", "no": "nʊ", "na": "nɐ", "nos": "nʊs", "nas": "nɐs", "um": "ũŋ", "que": "ki", "se": "si", "me": "mi", "te": "ʧi", "lhe": "ʎi", "por": "poɾ", "com": "kom", "ao": "aʊ", "à": "a", "às": "as", "para": "paɾɐ", "pra": "pɾɐ", "pro": "pɾʊ", "mas": "mas", "ou": "oʊ"]
    static let avulsas: [String: String] = ["é": "ˈɛ", "quer": "kˈɛɾ", "reunião": "ʁeuniˈɐ̃ʊ̃", "aqui": "akˈi", "muito": "mˈuɪ̃ntʊ", "muita": "mˈuɪ̃ntɐ", "muitos": "mˈuɪ̃ntʊs", "muitas": "mˈuɪ̃ntɐs", "sydney": "sˈidneɪ", "melbourne": "mˈɛwboɾni", "whatsapp": "wˌɔʦˈapi", "youtube": "jutˈubi", "safari": "safˈaɾi", "mac": "mˈɛki", "claude": "klˈaʊʤi", "e-mail": "imˈeɪʊ", "site": "sˈaɪʧi", "sexta": "sˈestɐ", "próximo": "pɾˈɔsimʊ", "próxima": "pɾˈɔsimɐ", "máximo": "mˈasimʊ", "exemplo": "ezˈeɪmplʊ", "trouxe": "tɾˈoʊsi", "hoje": "ˈoʒi", "ele": "ˈeli", "ela": "ˈɛlɐ", "agora": "aɡˈɔɾɐ", "você": "vosˈe", "só": "sˈɔ", "nove": "nˈɔvi", "sete": "sˈɛʧi", "dez": "dˈɛs", "terça": "tˈeɾsɐ", "pode": "pˈɔʤi", "aberto": "abˈɛɾtʊ", "aberta": "abˈɛɾtɐ", "certo": "sˈɛɾtʊ", "perto": "pˈɛɾtʊ", "nova": "nˈɔvɐ", "novo": "nˈovʊ", "porta": "pˈɔɾtɐ", "resposta": "ʁespˈɔstɐ", "conversa": "konvˈɛɾsɐ", "melhor": "meʎˈɔɾ", "maior": "maɪˈɔɾ", "menor": "menˈɔɾ", "depois": "depˈoɪs", "era": "ˈɛɾɐ", "essa": "ˈɛsɐ", "esta": "ˈɛstɐ", "isso": "ˈisʊ"]

    static let letras: [Character: String] = ["b": "bˈe", "c": "sˈe", "d": "dˈe", "f": "ˈɛfi", "g": "ʒˈe", "h": "aɡˈa", "j": "ʒˈɔtɐ", "k": "kˈa", "l": "ˈɛli", "m": "ˈemi", "n": "ˈeni", "p": "pˈe", "q": "kˈe", "r": "ˈɛʁi", "s": "ˈɛsi", "t": "tˈe", "v": "vˈe", "w": "dˈabliʊ", "x": "ʃˈis", "z": "zˈe"]

    public static func fonemas(_ t: String) -> String {
        var r = "", p = ""
        func fecha() { guard !p.isEmpty else { return }; if let u = r.last, !u.isWhitespace, !"“(".contains(u) { r += " " }; r += palavra(p); p = "" }
        for c in Numeros.porExtenso(t).lowercased() {
            if c.isLetter || (c == "-" && !p.isEmpty) { p.append(c) } else { fecha(); if ".,;:!?—…".contains(c) { r.append(c) } }
        }
        fecha(); return r
    }
    static func palavra(_ w0: String) -> String {
        let w = w0.trimmingCharacters(in: CharacterSet(charactersIn: "-")); if let x = leves[w] ?? avulsas[w] { return x }
        // Sigla sem vogal ("PDF") é soletrada.
        if w.count > 1, !w.contains(where: { vogais.contains($0) || $0 == "y" || $0 == "-" }) { return w.compactMap { letras[$0] }.joined(separator: " ") }
        if w.contains("-") { return w.split(separator: "-").map { palavra(String($0)) }.joined(separator: " ") }
        if w.hasSuffix("mente"), w.count > 7 { return palavra(String(w.dropLast(5))).replacingOccurrences(of: "ˈ", with: "ˌ") + "mˈeɪnʧi" }
        return sons(Array(w), tonica(Array(w)))
    }
    /// Posição da vogal tônica, pelas regras de acentuação.
    static func tonica(_ c: [Character]) -> Int {
        if let i = c.lastIndex(where: { "áéíóúâêô".contains($0) }) { return i }; if let i = c.lastIndex(where: { "ãõ".contains($0) }) { return i }
        var nucleos: [Int] = []; var i = 0
        while i < c.count {
            if vogais.contains(c[i]) {
                if c[i] == "u" || c[i] == "ü", i > 0, "qg".contains(c[i - 1]), i + 1 < c.count, vogais.contains(c[i + 1]) { i += 1; continue }
                nucleos.append(i)
                if i + 1 < c.count, "iu".contains(c[i + 1]), !"iu".contains(c[i]) || (c[i] == "u" && c[i + 1] == "i"), !(i + 2 < c.count && (c[i + 2] == "n" && i + 3 < c.count && c[i + 3] == "h" || i + 2 == c.count - 1 && "rlz".contains(c[i + 2]))) { i += 1 }
            }
            i += 1
        }
        guard let u = nucleos.last else { return -1 }; if nucleos.count == 1 { return u }
        let f = String(c[u...]); let grave = ["a", "e", "o", "as", "es", "os", "am", "em", "ens"].contains(f)
        return grave ? nucleos[nucleos.count - 2] : u
    }
    static func sons(_ c: [Character], _ t: Int) -> String {
        var r = "", i = 0; let n = c.count
        func em(_ k: Int) -> Character? { k >= 0 && k < n ? c[k] : nil }
        func vog(_ k: Int) -> Bool { em(k).map(vogais.contains) ?? false }
        func suave(_ k: Int) -> Bool { em(k).map { "eiéêí".contains($0) } ?? false }
        /// "ti" e "di" chiam no Brasil, e também o "te" e o "de" átonos do fim.
        func chia(_ k: Int) -> Bool { em(k) == "i" || em(k) == "í" || em(k) == "e" && k != t && (k == n - 1 || k == n - 2 && em(k + 1) == "s") }
        while i < n {
            let x = c[i], s = em(i + 1)
            if vogais.contains(x) {
                let forte = i == t ? "ˈ" : "", fim = i == n - 1 || i == n - 2 && s == "s"
                let nasal = (s == "m" || s == "n") && !vog(i + 2) && em(i + 2) != "h"
                if x == "ã" { if s == "o" { r += forte + "ɐ̃ʊ̃"; i += 2 } else if s == "e" { r += forte + "ɐ̃ɪ̃"; i += 2 } else { r += forte + "ɐ̃"; i += 1 }; continue }
                if x == "õ" { r += forte + (s == "e" ? "õɪ̃" : "õ"); i += s == "e" ? 2 : 1; continue }
                if nasal {
                    let ultimo = i + 2 >= n || i + 3 == n && em(i + 2) == "s", m = s == "m" || ["p", "b"].contains(em(i + 2)) ? "m" : "n"
                    switch x {
                    case "a", "á", "â": r += forte + (ultimo && s == "m" ? "ɐ̃ʊ̃" : "ɐ̃" + (ultimo ? "ŋ" : m))
                    case "e", "é", "ê": r += forte + "eɪ" + (ultimo ? "ŋ" : m)
                    case "i", "í": r += forte + "i" + (ultimo ? "ŋ" : m)
                    case "o", "ó", "ô": r += forte + "o" + (ultimo ? "ŋ" : m)
                    default: r += forte + "u" + (ultimo ? "ŋ" : m)
                    }
                    i += 2; continue
                }
                // Ditongos que descem: "pai", "meu", "dois".
                let prox = em(i + 1).map { "iu".contains($0) } ?? false, quebra = em(i + 2) == "n" && em(i + 3) == "h" || i + 3 == n && ["r", "l", "z"].contains(em(i + 2))
                let base: String
                switch x {
                case "a": base = fim && i != t ? "ɐ" : "a"; case "á", "à": base = "a"; case "â": base = "ɐ"
                case "e": base = fim && i != t ? "i" : "e"; case "é": base = "ɛ"; case "ê": base = "e"
                case "i", "í": base = !fim && i != t && vog(i + 1) && i > 0 ? "j" : "i"
                case "o": base = fim && i != t ? "ʊ" : "o"; case "ó": base = "ɔ"; case "ô": base = "o"
                default: base = i > 0 && "qg".contains(c[i - 1]) && vog(i + 1) ? "w" : "u"
                }
                r += forte + base
                if prox, i + 1 != t, !"iuíú".contains(x) || x == "u" && s == "i", !quebra { r += s == "i" ? "ɪ" : "ʊ"; i += 2; continue }
                i += 1; continue
            }
            switch x {
            case "b": r += "b"; case "f": r += "f"; case "j": r += "ʒ"; case "k": r += "k"; case "m": r += "m"; case "p": if s == "h" { r += "f"; i += 1 } else { r += "p" }
            case "v": r += "v"; case "w": r += "w"; case "y": r += "i"; case "ç": r += "s"
            case "c": if s == "h" { r += "ʃ"; i += 1 } else if s == "c" && suave(i + 2) { r += "ks"; i += 1 } else { r += suave(i + 1) ? "s" : "k" }
            case "d": r += chia(i + 1) ? "ʤ" : "d"
            case "t": if s == "h" { i += 1; r += "t" } else { r += chia(i + 1) ? "ʧ" : "t" }
            case "g": if s == "u", suave(i + 2) { r += "ɡ"; i += 1 } else { r += suave(i + 1) ? "ʒ" : "ɡ" }
            case "q": r += "k"; if s == "u", suave(i + 2) { i += 1 }
            case "h": break
            case "l": if s == "h" { r += "ʎ"; i += 1 } else if vog(i + 1) { r += "l" } else { r += "ʊ" }
            case "n": if s == "h" { r += "ɲ"; i += 1 } else { r += "n" }
            case "r": if s == "r" { r += "ʁ"; i += 1 } else if i == 0 || ["n", "l", "s"].contains(em(i - 1)) { r += "ʁ" } else { r += "ɾ" }
            case "s": if s == "s" { r += "s"; i += 1 } else if s == "c", suave(i + 2) { r += "s"; i += 1 } else if s == "h" { r += "ʃ"; i += 1 } else if i > 0, vog(i - 1), vog(i + 1) { r += "z" } else { r += em(i + 1).map { "bdgvmnlrz".contains($0) } == true ? "z" : "s" }
            case "x": if i == 1, em(0) == "e" { r += vog(2) ? "z" : "s" } else { r += "ʃ" }
            case "z": r += i == n - 1 ? "s" : "z"
            default: break
            }
            i += 1
        }
        return r
    }
}
/// Números viram palavras: o modelo só conhece sons.
enum Numeros {
    static let f: NumberFormatter = { let f = NumberFormatter(); f.locale = Locale(identifier: "pt_BR"); f.numberStyle = .spellOut; return f }()
    static func porExtenso(_ t: String) -> String {
        var s = t
        func troca(_ er: String, _ g: ([String]) -> String?) {
            let re = try! NSRegularExpression(pattern: er)
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() { let v = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }; if let x = g(v), let q = Range(m.range, in: s) { s.replaceSubrange(q, with: x) } }
        }
        func n(_ x: String) -> String? { Int(x.replacingOccurrences(of: ".", with: "")).flatMap { f.string(from: NSNumber(value: $0)) } }
        troca(#"R\$ ?(\d(?:[\d.]*\d)?)(?:,(\d{2}))?"#) { v in n(v[1]).map { $0 + (v[1] == "1" ? " real" : " reais") + (v[2].isEmpty || v[2] == "00" ? "" : " e " + (n(v[2]) ?? "") + " centavos") } }
        troca(#"\b(\d{1,2})[:h](\d{2})\b"#) { v in n(v[1]).map { $0 + (v[2] == "00" ? " horas" : " e " + (n(v[2]) ?? "")) } }
        troca(#"(\d(?:[\d.]*\d)?),(\d+)"#) { v in n(v[1]).flatMap { a in n(v[2]).map { a + " vírgula " + $0 } } }
        troca(#"\d+(?:\.\d{3})*"#) { v in n(v[0]) }
        return s.replacingOccurrences(of: "%", with: " por cento").replacingOccurrences(of: "°", with: " graus").replacingOccurrences(of: "&", with: " e ")
    }
}
