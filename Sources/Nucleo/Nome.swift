import Foundation

/// O nome que o dono escolheu para ele. Chamar pelo nome diz que é com ele; sem o nome, tudo continua como antes.
public enum Nome {
    public static let padrao = "Paraquedas", chave = "nomeDele"
    public static var atual: String { ProcessInfo.processInfo.environment["PILOTO_NOME"] ?? UserDefaults.standard.string(forKey: chave) ?? padrao }

    public struct Recusado: LocalizedError { let motivo: String; public var errorDescription: String? { motivo } }
    /// Um nome que também é ordem ou resposta ("Para", "Sim") faria toda frase parecer dirigida a ele.
    public static func conferir(_ s: String) throws -> String {
        let n = s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)).split(separator: " ").joined(separator: " "), ps = normal(n).split(separator: " ").map(String.init)
        guard !ps.isEmpty else { throw Recusado(motivo: "Escreva um nome.") }
        guard ps.count <= 3, n.count <= 30 else { throw Recusado(motivo: "Use até três palavras.") }
        guard ps.joined().count >= 3 else { throw Recusado(motivo: "Use pelo menos três letras, para eu não confundir com outra palavra.") }
        guard !(ps.count == 1 && (comuns.contains(ps[0]) || Politica.afirma.contains(ps[0]) || Politica.recusa(ps[0]) || Politica.ordemDeParar(ps[0]))) else { throw Recusado(motivo: "“\(n)” aparece demais em conversa. Escolha um nome mais raro.") }
        return n
    }
    @discardableResult public static func guardar(_ s: String) throws -> String { let n = try conferir(s); UserDefaults.standard.set(n, forKey: chave); return n }
    static let comuns: Set<String> = ["que", "isso", "aqui", "voce", "ele", "ela", "eles", "nos", "mas", "por", "com", "uma", "sem", "nao", "bem", "bom", "boa", "hoje", "agora", "entao", "tipo", "gente", "cara", "mano", "amor", "abre", "abrir", "fecha", "fechar", "pausa", "pausar", "toca", "tocar", "volta", "voltar", "mostra", "escreve", "busca", "pesquisa", "tela", "video", "como", "quando", "onde", "quem", "qual"]

    /// O que antecede um chamado: "ei Nina", "oi Nina", "tá, Nina". "A Nina" e "da Nina" falam dela, não com ela.
    static let abre: Set<String> = ["ei", "hei", "hey", "oi", "ola", "alo", "opa", "ok", "okay", "e", "ai", "fala", "escuta", "entao", "agora", "ta", "bom", "boa", "dia", "tarde", "noite", "por", "favor", "o", "ow"]
    static let liga: Set<String> = ["a", "o", "as", "os", "da", "do", "de", "das", "dos", "com", "pra", "pro", "para", "na", "no", "e", "ou", "que", "pela", "pelo", "sobre", "chama", "chamar", "chamada", "chamado", "nome", "uma", "um", "minha", "meu", "sua", "seu", "entre", "igual", "como", "ate", "sem", "nem"]

    /// Se o dono chamou pelo nome, no começo ou no fim da frase, o que sobra dela sem o nome. Vazio: só chamou.
    public static func chamou(_ fala: String, _ nome: String = atual) -> String? {
        let ps = fala.split(whereSeparator: \.isWhitespace).map(String.init), ns = ps.map(normal); guard !ps.isEmpty else { return nil }
        func resto(_ r: ArraySlice<String>) -> String { r.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.!–-")) }
        // Começo da fala, ou de uma frase nova no meio dela.
        var inicios = [0]; for i in ps.indices.dropLast() where ".?!".contains(ps[i].last!) { inicios.append(i + 1) }
        for a in inicios { var i = a; while i < ps.count, i - a <= 4 {
            if let k = trecho(ns, i, nome) {
                let r = resto(ps[(i + k)...])
                // "Ô Nina, abre…" chama; "o Paraquedas ficou bom" fala dele.
                if i > a, ns[i - 1] == "o", !r.isEmpty, !Politica.pareceOrdem(r) { break }
                return r
            }
            guard abre.contains(ns[i]) || ns[i].isEmpty else { break }; i += 1 } }
        var fim = ps.count; if ns.suffix(2) == ["por", "favor"] { fim -= 2 }
        for i in stride(from: fim - 1, through: max(1, fim - 5), by: -1) where trecho(ns, i, nome).map({ i + $0 == fim }) == true && !liga.contains(ns[i - 1]) { return resto(ps[..<i]) }
        return nil
    }
    /// O nome aparece em algum lugar da fala.
    public static func citado(_ fala: String, _ nome: String = atual) -> Bool { let ns = normal(fala).split(separator: " ").map(String.init); return ns.indices.contains { trecho(ns, $0, nome) != nil } }

    /// Quantas palavras, a partir de `i`, soam como o nome. A transcrição junta, separa e troca letras: "jarves", "para quedas".
    static func trecho(_ ns: [String], _ i: Int, _ nome: String) -> Int? {
        let alvo = som(nome), n = normal(nome).split(separator: " ").count
        return (1...(n + 1)).first { k in
            guard i + k <= ns.count else { return false }; let x = som(ns[i..<(i + k)].joined()); if x == alvo { return true }
            return alvo.count >= 5 && k <= n && x.first == alvo.first && abs(x.count - alvo.count) <= 1 && distancia(Array(x), Array(alvo)) <= 1
        }
    }
    static func som(_ s: String) -> String {
        var r = ""; for c in normal(s).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "ph", with: "f").replacingOccurrences(of: "qu", with: "k") { let d: Character? = c == "y" ? "i" : c == "w" ? "v" : c == "c" || c == "q" ? "k" : c == "h" ? nil : c; if let d, r.last != d { r.append(d) } }; return r
    }
    static func distancia(_ a: [Character], _ b: [Character]) -> Int {
        var l = Array(0...b.count); for i in a.indices { var antes = l[0]; l[0] = i + 1; for j in b.indices { let x = l[j + 1]; l[j + 1] = min(x + 1, l[j] + 1, antes + (a[i] == b[j] ? 0 : 1)); antes = x } }; return l[b.count]
    }
}
