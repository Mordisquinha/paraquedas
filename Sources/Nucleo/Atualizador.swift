import Foundation
import Security

/// Procura versão nova no GitHub, baixa, confere e troca o app. Só entra o que veio do repositório, bate com o SHA-256 publicado
/// e foi assinado com a mesma chave deste app; por isso o macOS também mantém as permissões.
public enum Atualizador {
    public struct Nova: Sendable, Equatable { public let versao: String, url: URL, sha: String, tamanho: Int64 }
    public enum Falha: LocalizedError { case rede, corrompido, assinatura, versao, semEspaco, semAcesso
        public var errorDescription: String? { switch self { case .rede: "não consegui baixar"; case .corrompido: "o arquivo chegou diferente do publicado"; case .assinatura: "a assinatura não é a do Paraquedas"; case .versao: "o pacote traz outra versão"; case .semEspaco: "falta espaço no disco"; case .semAcesso: "não tenho acesso à pasta onde o app está" } } }
    static let repositorio = "Mordisquinha/paraquedas"
    public static let pagina = URL(string: "https://github.com/\(repositorio)/releases/latest")!

    public static func maior(_ a: String, que b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
    /// Lê a resposta do GitHub. Rascunho, pré-lançamento, versão do Windows, arquivo de fora ou sem impressão digital não servem.
    public static func ler(_ d: Data, atual: String) -> Nova? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["draft"] as? Bool == false, o["prerelease"] as? Bool == false,
              let tag = o["tag_name"] as? String, tag.range(of: #"^v\d+(\.\d+){1,3}$"#, options: .regularExpression) != nil, maior(String(tag.dropFirst()), que: atual),
              let a = (o["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == "Paraquedas.zip" }),
              a["browser_download_url"] as? String == "https://github.com/\(repositorio)/releases/download/\(tag)/Paraquedas.zip", let u = (a["browser_download_url"] as? String).flatMap(URL.init(string:)),
              let s = a["digest"] as? String, s.range(of: "^sha256:[0-9a-f]{64}$", options: .regularExpression) != nil, let n = a["size"] as? Int64 ?? (a["size"] as? Int).map(Int64.init) else { return nil }
        return Nova(versao: String(tag.dropFirst()), url: u, sha: String(s.dropFirst(7)), tamanho: n)
    }
    /// A consulta não leva nada sobre a pessoa nem sobre o uso; o GitHub vê o endereço de rede, como em qualquer página.
    public static func procurar(atual: String) async throws -> Nova? {
        var r = URLRequest(url: URL(string: "https://api.github.com/repos/\(repositorio)/releases/latest")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20); r.setValue("Paraquedas", forHTTPHeaderField: "User-Agent")
        let (d, h) = try await URLSession(configuration: .ephemeral).data(for: r); guard (h as? HTTPURLResponse)?.statusCode == 200 else { throw Falha.rede }
        return ler(d, atual: atual)
    }

    /// Devolve o app novo já conferido, numa pasta provisória do mesmo disco do atual.
    public static func baixar(_ n: Nova, para atual: URL, requisito: SecRequirement, _ progresso: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let f = FileManager.default
        guard f.isWritableFile(atPath: atual.deletingLastPathComponent().path), f.isWritableFile(atPath: atual.path) else { throw Falha.semAcesso }
        if let v = try? atual.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage, v < n.tamanho * 3 { throw Falha.semEspaco }
        let pasta = try f.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: atual, create: true)
        do {
            let zip = pasta.appendingPathComponent("novo.zip"), s = URLSession(configuration: .ephemeral, delegate: Medidor(n.tamanho, progresso), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
            let (t, h) = try await s.download(from: n.url); guard (h as? HTTPURLResponse)?.statusCode == 200 else { throw Falha.rede }; try f.moveItem(at: t, to: zip)
            guard try resumo(zip) == n.sha else { throw Falha.corrompido }
            let dentro = pasta.appendingPathComponent("aberto"); guard await Projetos.rodar("/usr/bin/ditto", ["-x", "-k", zip.path, dentro.path], pasta.path) != nil else { throw Falha.corrompido }; try? f.removeItem(at: zip)
            let app = dentro.appendingPathComponent("Paraquedas.app"); try conferir(app, versao: n.versao, requisito: requisito); try Task.checkCancellation(); return app
        } catch { try? f.removeItem(at: pasta); throw error }
    }
    static func resumo(_ u: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }; var s = Resumo(); while let d = try autoreleasepool(invoking: { try h.read(upToCount: 1 << 22) }), !d.isEmpty { s.somar(d) }; return s.fim()
    }
    /// A exigência da assinatura deste app: mesmo identificador e mesmo certificado. Sem assinatura fixa não há atualização.
    public static func requisitoDeste() -> SecRequirement? {
        var c: SecCode?, e: SecStaticCode?, r: SecRequirement?, t: CFString?
        guard SecCodeCopySelf([], &c) == errSecSuccess, let c, SecCodeCopyStaticCode(c, [], &e) == errSecSuccess, let e, SecCodeCopyDesignatedRequirement(e, [], &r) == errSecSuccess, let r,
              SecRequirementCopyString(r, [], &t) == errSecSuccess, (t as String?)?.contains("certificate leaf") == true else { return nil }
        return r
    }
    public static func conferir(_ app: URL, versao: String, requisito: SecRequirement) throws {
        var c: SecStaticCode?; let regras = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &c) == errSecSuccess, let c, SecStaticCodeCheckValidity(c, regras, requisito) == errSecSuccess else { throw Falha.assinatura }
        let i = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")); guard i?["CFBundleShortVersionString"] as? String == versao else { throw Falha.versao }
    }
    /// Troca por renomeação: ou o novo fica no lugar, ou o antigo volta. Devolve onde o antigo ficou.
    public static func trocar(_ atual: URL, por novo: URL) throws -> URL {
        let f = FileManager.default, antigo = novo.deletingLastPathComponent().appendingPathComponent("anterior.app"); try f.moveItem(at: atual, to: antigo)
        do { try f.moveItem(at: novo, to: atual) } catch { try? f.moveItem(at: antigo, to: atual); throw error }
        return antigo
    }
}
private final class Medidor: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let total: Int64, avisar: @Sendable (Double) -> Void; private var obs: NSKeyValueObservation?, ultimo = -1
    init(_ t: Int64, _ a: @escaping @Sendable (Double) -> Void) { total = t; avisar = a }
    func urlSession(_ s: URLSession, didCreateTask t: URLSessionTask) {
        obs = t.observe(\.countOfBytesReceived) { [weak self] t, _ in guard let self else { return }; let p = Int(100 * t.countOfBytesReceived / max(1, total)); if p != ultimo { ultimo = p; avisar(Double(p) / 100) } }
    }
}
