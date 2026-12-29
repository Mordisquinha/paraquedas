import Foundation

/// O que uma tarefa deixou para ver. Ninguém abre nada sozinho: isto só diz o que abrir quando o dono quiser.
public enum ParaVer {
    /// No ensaio, a pasta de teste.
    public static let casa = ProcessInfo.processInfo.environment["PILOTO_CASA"] ?? NSHomeDirectory()
    /// Só documentos: um caminho escrito por um modelo nunca pode virar programa ou script rodando.
    static let tipos: Set<String> = ["html", "htm", "pdf", "md", "txt", "rtf", "csv", "png", "jpg", "jpeg", "gif", "svg", "webp", "heic", "xlsx", "docx", "pptx", "numbers", "pages", "key", "mp3", "wav", "m4a", "mp4", "mov"]
    /// Separa da última mensagem a linha "Ver: caminho" ou "Ver: caminho | app".
    public static func separar(_ r: String) -> (texto: String, ver: String?) {
        var l = r.components(separatedBy: "\n"), v: String?
        l.removeAll { x in
            let s = x.trimmingCharacters(in: CharacterSet(charactersIn: " *`_-\t")); guard s.lowercased().hasPrefix("ver:") else { return false }
            v = s.dropFirst(4).trimmingCharacters(in: CharacterSet(charactersIn: " *`<>\t")); return true
        }
        return (l.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), v.flatMap { $0.isEmpty ? nil : $0 })
    }
    /// Endereço da web, ou documento que existe dentro da pasta do dono.
    public static func abrir(_ v: String, pasta: String, casa: String = ParaVer.casa) -> (url: URL, app: String?)? {
        let p = v.components(separatedBy: " | "), app = p.count > 1 ? p[1].trimmingCharacters(in: .whitespaces) : nil
        var c = p[0].trimmingCharacters(in: CharacterSet(charactersIn: " `\"'"))
        if c.hasPrefix("http://") || c.hasPrefix("https://") { return URL(string: c).flatMap { $0.host == nil ? nil : ($0, app) } }
        if c.hasPrefix("file://") { c = URL(string: c)?.path ?? c }; if c.hasPrefix("~/") { c = casa + c.dropFirst(1) }; if !c.hasPrefix("/") { c = pasta + "/" + c }
        let u = URL(fileURLWithPath: c).resolvingSymlinksInPath(), raiz = URL(fileURLWithPath: casa).resolvingSymlinksInPath().path
        guard u.path.hasPrefix(raiz + "/"), tipos.contains(u.pathExtension.lowercased()), FileManager.default.fileExists(atPath: u.path) else { return nil }
        return (u, app)
    }
    /// Tarefas antigas não têm a linha: vale a página da pasta, ou o único documento dela.
    static func adivinhar(_ pasta: String) -> String? {
        if FileManager.default.fileExists(atPath: pasta + "/index.html") { return pasta + "/index.html" }
        let d = ((try? FileManager.default.contentsOfDirectory(atPath: pasta)) ?? []).filter { !$0.hasPrefix(".") && tipos.contains(($0 as NSString).pathExtension.lowercased()) }
        return d.count == 1 ? pasta + "/" + d[0] : nil
    }
}
public extension Politica {
    /// Resposta a "Quer ver?".
    static func querVer(_ s: String) -> Bool {
        let p = normal(s).split(separator: " ").map(String.init), pede: Set<String> = ["quero", "mostra", "mostre", "mostrar", "abre", "abra", "abrir", "ver"], liga: Set<String> = ["eu", "me", "deixa", "pra", "para", "mim", "agora", "ja", "ele", "ela", "isso", "o", "a", "resultado", "site", "pagina", "arquivo", "sim"]
        guard (1...7).contains(p.count), !recusa(s), !depois(s) else { return false }
        return confirma(s) || p.contains(where: pede.contains) && p.allSatisfy { pede.contains($0) || liga.contains($0) || afirma.contains($0) || acompanha.contains($0) }
    }
    static func depois(_ s: String) -> Bool { let t = " " + normal(s) + " "; return t.split(separator: " ").count <= 7 && [" depois ", " mais tarde ", " daqui a pouco ", " agora nao "].contains { t.contains($0) } }
}
