import CryptoKit
import Foundation

/// Roku: aparelhos Roku e TVs com Roku, como várias Philco, AOC, Semp e TCL.
@MainActor final class TVRoku: Controle {
    let marca = FamiliaTV.roku; private let ip: String, s: Segredo
    init(_ ip: String, _ s: Segredo) { self.ip = ip; self.s = s }
    private func pedir(_ m: String, _ c: String, limite: Double = 5) async throws -> Http.Volta {
        let v = try await Http.pedir(m, ip, FamiliaTV.porta(8060), c, limite: limite); if v.codigo == 403 || v.codigo == 401 { throw ErroTV.recusou(Self.bloqueio) }; guard (200..<300).contains(v.codigo) else { throw ErroTV.recusou("A Roku recusou o pedido (\(v.codigo))") }; return v }
    static let bloqueio = "A Roku está bloqueando o controle. Nela: Configurações, Sistema, Configurações avançadas, Controle por apps móveis, Ativado"
    private func info(_ c: String) async throws -> String { Http.campo(c, try await pedir("GET", "/query/device-info", limite: 3).texto) ?? "" }
    /// Uma tecla que não existe não faz nada na tela, mas conta se o controle está liberado.
    func parear(_ precisa: Fabrica.Precisa) async throws {
        while true { let v = try await Http.pedir("POST", ip, FamiliaTV.porta(8060), "/keypress/Lit_"); if v.codigo != 403, v.codigo != 401 { return }; precisa(.liberar); try await Task.sleep(for: .seconds(2)) }
    }
    static let teclas = ["home": "Home", "voltar": "Back", "menu": "Info", "cima": "Up", "baixo": "Down", "esquerda": "Left", "direita": "Right", "ok": "Select", "play": "Play", "pause": "Play", "playpause": "Play", "avancar": "Fwd", "retroceder": "Rev", "proximo": "Fwd", "anterior": "InstantReplay", "mais": "VolumeUp", "menos": "VolumeDown", "mudo": "VolumeMute", "apagar": "Backspace"]
    func tecla(_ nome: String) async throws {
        guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }
        if ["play", "pause"].contains(nome), let e = try? await pedir("GET", "/query/media-player", limite: 2).texto, let m = e.firstMatch(of: #/state="(\w+)"/#), (m.1 == "play") == (nome == "play") { return } // a tecla só alterna: já está como ele pediu
        _ = try await pedir("POST", "/keypress/" + k)
    }
    func acesa() async throws -> Bool { do { return try await info("power-mode") == "PowerOn" } catch ErroTV.naoAchei { return false } }
    func energia(_ ligar: Bool) async throws {
        guard try await acesa() != ligar else { return }; if ligar { if let m = try? await info("wifi-mac"), !m.isEmpty { try? await Despertador.tocar(m, ip) } else if !s.mac.isEmpty { try? await Despertador.tocar(s.mac, ip) } }
        _ = try await pedir("POST", "/keypress/" + (ligar ? "PowerOn" : "PowerOff")); for _ in 0..<12 { if try await acesa() == ligar { return }; try await Task.sleep(for: .milliseconds(400)) }; throw ErroTV.recusou("Mandei \(ligar ? "ligar" : "desligar"), mas a Roku não mudou")
    }
    private func lista() async throws -> [(nome: String, id: String)] { try await pedir("GET", "/query/apps").texto.matches(of: #/<app id="([^"]+)"[^>]*>([^<]+)</app>/#).map { (Http.campo("a", "<a>\($0.2)</a>") ?? String($0.2), String($0.1)) } }
    func abrir(_ s: String) async throws -> String { let a = try escolher(s, try await lista()); _ = try await pedir("POST", "/launch/" + Http.url(a.id)); return a.nome }
    func apps() async throws -> [String] { try await lista().map(\.nome) }
    func naTela() async -> String? { (try? await pedir("GET", "/query/active-app", limite: 2).texto).flatMap { Http.campo("app", $0) } }
    func digitar(_ t: String) async throws { for c in t { _ = try await pedir("POST", "/keypress/Lit_" + Http.url(String(c))); try await Task.sleep(for: .milliseconds(60)) } }
    func buscar(_ t: String) async throws { _ = try await pedir("POST", "/search/browse?keyword=" + Http.url(t)) }
}

/// Sony Bravia sem o sistema do Google.
@MainActor final class TVSony: Controle {
    let marca = FamiliaTV.sony; private let ip: String, guardar: (Segredo) -> Void; private var s: Segredo, codigos: [String: String] = [:]
    init(_ ip: String, _ s: Segredo, _ g: @escaping (Segredo) -> Void) { self.ip = ip; self.s = s; guardar = g }
    private func pedir(_ servico: String, _ metodo: String, _ p: [Any] = [], versao: String = "1.0") async throws -> [Any] {
        let v = try await Http.json("POST", ip, FamiliaTV.porta(80), "/sony/" + servico, s.token.isEmpty ? [:] : ["Cookie": s.token], ["method": metodo, "params": p, "id": 1, "version": versao])
        if v.codigo == 401 || v.codigo == 403 { throw ErroTV.esqueceu }; let j = v.json as? [String: Any] ?? [:]
        if let e = j["error"] as? [Any] { if e.first as? Int == 401 || e.first as? Int == 403 { throw ErroTV.esqueceu }; throw ErroTV.recusou("A Sony recusou o pedido: \(e.dropFirst().first ?? "sem motivo")") }; return j["result"] as? [Any] ?? []
    }
    func parear(_ precisa: Fabrica.Precisa, _ codigo: Fabrica.Codigo) async throws {
        if !s.token.isEmpty, (try? await volume()) != nil { return }
        if s.usuario.isEmpty { s.usuario = "Paraquedas:" + UUID().uuidString.lowercased() }; var errado = false, pin: String?
        let corpo: [String: Any] = ["method": "actRegister", "params": [["clientid": s.usuario, "nickname": "Paraquedas", "level": "private"], [["value": "yes", "function": "WOL"]]], "id": 8, "version": "1.0"]
        while true {
            let v = try await Http.json("POST", ip, FamiliaTV.porta(80), "/sony/accessControl", pin.map { ["Authorization": "Basic " + Data(":\($0)".utf8).base64EncodedString()] } ?? [:], corpo, limite: 10)
            if v.codigo == 200, let c = v.cabecalhos["set-cookie"]?.split(separator: "\n").compactMap({ $0.split(separator: ";").first.map(String.init) }).first(where: { $0.hasPrefix("auth=") }) {
                s.token = c; if let i = try? await pedir("system", "getSystemInformation").first as? [String: Any], let m = i["macAddr"] as? String { s.mac = m }; guardar(s); return }
            guard v.codigo == 401 else { throw ErroTV.recusou("A Sony não aceitou a conexão. Nela, ligue o controle remoto por dispositivos em Rede") }
            errado = pin != nil; precisa(.codigo(errado: errado)); pin = try await codigo().filter(\.isNumber)
        }
    }
    static let teclas = ["home": "AAAAAQAAAAEAAABgAw==", "voltar": "AAAAAgAAAJcAAAAjAw==", "menu": "AAAAAgAAAJcAAAA2Aw==", "cima": "AAAAAQAAAAEAAAB0Aw==", "baixo": "AAAAAQAAAAEAAAB1Aw==", "esquerda": "AAAAAQAAAAEAAAA0Aw==", "direita": "AAAAAQAAAAEAAAAzAw==", "ok": "AAAAAQAAAAEAAABlAw==", "mais": "AAAAAQAAAAEAAAASAw==", "menos": "AAAAAQAAAAEAAAATAw==", "mudo": "AAAAAQAAAAEAAAAUAw==", "play": "AAAAAgAAAJcAAAAaAw==", "pause": "AAAAAgAAAJcAAAAZAw=="]
    func tecla(_ nome: String) async throws {
        var k = Self.teclas[nome]
        if k == nil, let n = ["avancar": "Forward", "retroceder": "Rewind", "proximo": "Next", "anterior": "Prev"][nome] {
            if codigos.isEmpty { for c in try await pedir("system", "getRemoteControllerInfo").compactMap({ $0 as? [[String: Any]] }).joined() { if let a = c["name"] as? String, let b = c["value"] as? String { codigos[a] = b } } }; k = codigos[n] }
        guard let k else { throw nao("usar \(nome)") }
        let x = "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:X_SendIRCC xmlns:u=\"urn:schemas-sony-com:service:IRCC:1\"><IRCCCode>\(k)</IRCCCode></u:X_SendIRCC></s:Body></s:Envelope>"
        for u in ["/sony/ircc", "/sony/IRCC"] { let v = try await Http.pedir("POST", ip, FamiliaTV.porta(80), u, ["Content-Type": "text/xml; charset=UTF-8", "SOAPACTION": "\"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC\"", "Cookie": s.token], corpo: Data(x.utf8)); if v.codigo == 200 { return }; if v.codigo == 401 || v.codigo == 403 { throw ErroTV.esqueceu }; if v.codigo != 404 { throw ErroTV.recusou("A Sony recusou a tecla (\(v.codigo))") } }
        throw ErroTV.recusou("A Sony não tem o serviço de teclas")
    }
    func volume() async throws -> (nivel: Int, mudo: Bool) { let v = (try await pedir("audio", "getVolumeInformation").first as? [[String: Any]] ?? []); guard let a = v.first(where: { $0["target"] as? String == "speaker" }) ?? v.first, let n = a["volume"] as? Int else { throw nao("ler o volume") }; return (n, a["mute"] as? Bool ?? false) }
    func porVolume(_ n: Int) async throws { _ = try await pedir("audio", "setAudioVolume", [["target": "speaker", "volume": "\(max(0, min(100, n)))"]]) }
    func mudo(_ m: Bool) async throws { _ = try await pedir("audio", "setAudioMute", [["status": m]]) }
    func acesa() async throws -> Bool { do { return (try await pedir("system", "getPowerStatus").first as? [String: Any])?["status"] as? String == "active" } catch ErroTV.naoAchei { return false } }
    func energia(_ ligar: Bool) async throws { guard try await acesa() != ligar else { return }; if ligar { try? await Despertador.tocar(s.mac, ip) }; _ = try await pedir("system", "setPowerStatus", [["status": ligar]]); for _ in 0..<12 { if try await acesa() == ligar { return }; try await Task.sleep(for: .milliseconds(400)) }; throw ErroTV.recusou("Mandei \(ligar ? "ligar" : "desligar"), mas a Sony não mudou") }
    private func lista() async throws -> [(nome: String, id: String)] { (try await pedir("appControl", "getApplicationList").first as? [[String: Any]] ?? []).compactMap { a in (a["title"] as? String).flatMap { t in (a["uri"] as? String).map { (Http.campo("a", "<a>\(t)</a>") ?? t, $0) } } } }
    func abrir(_ s: String) async throws -> String { let a = try escolher(s, try await lista()); _ = try await pedir("appControl", "setActiveApp", [["uri": a.id]]); return a.nome }
    func apps() async throws -> [String] { try await lista().map(\.nome) }
    func digitar(_ t: String) async throws { _ = try await pedir("appControl", "setTextForm", [t]) }
}

/// Philips com JointSpace.
@MainActor final class TVPhilips: Controle {
    let marca = FamiliaTV.philips; private let ip: String, guardar: (Segredo) -> Void; private var s: Segredo // usuario = id deste Mac, token = senha, caminho = versão do serviço
    init(_ ip: String, _ s: Segredo, _ g: @escaping (Segredo) -> Void) { self.ip = ip; self.s = s; guardar = g }
    private static let chave = SymmetricKey(data: Data(base64Encoded: "ZmVay1EQVFOaZhwQ4Kv81ypLAZNczV9sG4KkseXWn1NEk6cXmPKO/MCa9sryslvLCFMnNe4Z4CPXzToowvhHvA==")!) // pública, igual em todas as TVs da marca
    static func assinatura(_ ts: String, _ pin: String) -> String { Data(HMAC<Insecure.SHA1>.authenticationCode(for: Data((ts + pin).utf8), using: chave)).base64EncodedString() }
    static func md5(_ s: String) -> String { Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
    /// Autenticação Digest (RFC 2617), que as mais novas pedem em cada pedido.
    static func digest(_ desafio: String, _ metodo: String, _ uri: String, _ quem: String, _ senha: String, cnonce: String = UUID().uuidString.lowercased()) -> String {
        func p(_ k: String) -> String { desafio.firstMatch(of: try! Regex("\(k)=\"?([^\",]+)\"?", as: (Substring, Substring).self)).map { String($0.1) } ?? "" }
        let a = md5("\(quem):\(p("realm")):\(senha)"), b = md5("\(metodo):\(uri)"), n = p("nonce"), temQop = desafio.contains("qop"), r = temQop ? md5("\(a):\(n):00000001:\(cnonce):auth:\(b)") : md5("\(a):\(n):\(b)"), o = p("opaque")
        return "Digest username=\"\(quem)\", realm=\"\(p("realm"))\", nonce=\"\(n)\", uri=\"\(uri)\", response=\"\(r)\"" + (temQop ? ", qop=auth, nc=00000001, cnonce=\"\(cnonce)\"" : "") + (o.isEmpty ? "" : ", opaque=\"\(o)\"")
    }
    private var seis: Bool { s.caminho == "6" }
    private func pedir(_ m: String, _ c: String, _ d: Any? = nil, limite: Double = 5) async throws -> [String: Any] {
        let uri = "/\(s.caminho.isEmpty ? "1" : s.caminho)/" + c, porta = FamiliaTV.porta(seis ? 1926 : 1925)
        var v = try await Http.json(m, ip, porta, uri, tls: seis, [:], d, limite: limite)
        if v.codigo == 401, let w = v.cabecalhos["www-authenticate"], !s.token.isEmpty { v = try await Http.json(m, ip, porta, uri, tls: seis, ["Authorization": Self.digest(w, m, uri, s.usuario, s.token)], d, limite: limite) }
        if v.codigo == 401 || v.codigo == 403 { throw ErroTV.esqueceu }; guard (200..<300).contains(v.codigo) else { throw ErroTV.recusou("A Philips recusou o pedido (\(v.codigo))") }; return v.json as? [String: Any] ?? [:]
    }
    func parear(_ precisa: Fabrica.Precisa, _ codigo: Fabrica.Codigo) async throws {
        var achou = false
        for v in ["6", "5", "1"] where !achou { let antes = s.caminho; s.caminho = v; do { let i = try await pedir("GET", "system", limite: 3); achou = true; if let n = (i["api_version"] as? [String: Any])?["Major"] as? Int, n < 6, v == "6" { s.caminho = "\(n)" } } catch ErroTV.esqueceu { achou = true } catch is CancellationError { throw CancellationError() } catch { s.caminho = antes } }
        guard achou else { throw ErroTV.naoAchei }; if !seis || !s.token.isEmpty, (try? await volume()) != nil { guardar(s); return }
        guard seis else { throw ErroTV.recusou("Esta Philips não abriu o controle pela rede") }
        let quem = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined(), eu: [String: Any] = ["device_name": "Paraquedas", "device_os": "macOS", "app_name": "Paraquedas", "app_id": "local.piloto.macos", "type": "native", "id": quem]
        var errado = false; s.token = ""
        while true {
            let r = try await pedir("POST", "pair/request", ["scope": ["read", "write", "control"], "device": eu, "access": ["scope": ["read", "write", "control"]]], limite: 10)
            guard let senha = r["auth_key"] as? String, let ts = r["timestamp"].map({ "\($0)" }) else { throw ErroTV.recusou("A Philips não aceitou o pedido de conexão") }
            precisa(.codigo(errado: errado)); let pin = try await codigo().filter(\.isNumber); s.usuario = quem; s.token = senha
            let g = try await pedir("POST", "pair/grant", ["auth": ["auth_appId": "1", "auth_timestamp": Int(ts) ?? 0, "auth_signature": Self.assinatura(ts, pin), "pin": pin] as [String: Any], "device": eu], limite: 10)
            if (g["error_id"] as? String ?? "SUCCESS") == "SUCCESS" { guardar(s); return }; s.token = ""; errado = true
        }
    }
    static let teclas = ["home": "Home", "voltar": "Back", "menu": "Options", "cima": "CursorUp", "baixo": "CursorDown", "esquerda": "CursorLeft", "direita": "CursorRight", "ok": "Confirm", "play": "Play", "pause": "Pause", "playpause": "PlayPause", "avancar": "FastForward", "retroceder": "Rewind", "proximo": "Next", "anterior": "Previous", "mais": "VolumeUp", "menos": "VolumeDown", "mudo": "Mute"]
    func tecla(_ nome: String) async throws { guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }; _ = try await pedir("POST", "input/key", ["key": k]) }
    func volume() async throws -> (nivel: Int, mudo: Bool) { let v = try await pedir("GET", "audio/volume"); guard let n = v["current"] as? Int else { throw nao("ler o volume") }; return (n, v["muted"] as? Bool ?? false) }
    func porVolume(_ n: Int) async throws { let m = try await volume().mudo; _ = try await pedir("POST", "audio/volume", ["current": max(0, n), "muted": m]) }
    func mudo(_ m: Bool) async throws { _ = try await pedir("POST", "audio/volume", ["current": try await volume().nivel, "muted": m]) }
    func acesa() async throws -> Bool { do { return try await pedir("GET", "powerstate")["powerstate"] as? String != "Standby" } catch ErroTV.naoAchei { return false } }
    func energia(_ ligar: Bool) async throws { guard try await acesa() != ligar else { return }; if ligar { _ = try await pedir("POST", "powerstate", ["powerstate": "On"]) } else { _ = try await pedir("POST", "input/key", ["key": "Standby"]) } }
    private func lista() async throws -> [(nome: String, id: [String: Any])] { (try await pedir("GET", "applications")["applications"] as? [[String: Any]] ?? []).compactMap { a in (a["label"] as? String).flatMap { t in (a["intent"] as? [String: Any]).map { (t, $0) } } } }
    func abrir(_ s: String) async throws -> String { let a = try escolher(s, try await lista()); _ = try await pedir("POST", "activities/launch", ["intent": a.id]); return a.nome }
    func apps() async throws -> [String] { try await lista().map(\.nome) }
}

/// Vizio SmartCast.
@MainActor final class TVVizio: Controle {
    let marca = FamiliaTV.vizio; private let ip: String, guardar: (Segredo) -> Void; private var s: Segredo
    init(_ ip: String, _ s: Segredo, _ g: @escaping (Segredo) -> Void) { self.ip = ip; self.s = s; guardar = g }
    private func pedir(_ m: String, _ c: String, _ d: Any? = nil) async throws -> [String: Any] {
        var v: Http.Volta?; for p in s.caminho.isEmpty ? [7345, 9000] : [Int(s.caminho) ?? 7345] where v == nil { do { v = try await Http.json(m, ip, FamiliaTV.porta(p), c, tls: true, s.token.isEmpty ? [:] : ["AUTH": s.token], d); s.caminho = "\(p)" } catch ErroTV.depuracao { continue } }
        guard let v else { throw ErroTV.naoAchei }; let j = v.json as? [String: Any] ?? [:], r = ((j["STATUS"] as? [String: Any])?["RESULT"] as? String ?? "").uppercased()
        if v.codigo == 401 || v.codigo == 403 || r == "REQUIRES_PAIRING" { throw ErroTV.esqueceu }; guard r == "SUCCESS" else { throw ErroTV.recusou("A Vizio recusou o pedido: \(r)") }; return j
    }
    func parear(_ precisa: Fabrica.Precisa, _ codigo: Fabrica.Codigo) async throws {
        if !s.token.isEmpty, (try? await volume()) != nil { return }; s.token = ""; if s.usuario.isEmpty { s.usuario = UUID().uuidString }; var errado = false
        while true {
            guard let i = try await pedir("PUT", "/pairing/start", ["DEVICE_ID": s.usuario, "DEVICE_NAME": "Paraquedas"])["ITEM"] as? [String: Any] else { throw ErroTV.recusou("A Vizio não aceitou o pedido de conexão") }
            precisa(.codigo(errado: errado)); let pin = try await codigo().filter(\.isNumber)
            do { if let t = (try await pedir("PUT", "/pairing/pair", ["DEVICE_ID": s.usuario, "CHALLENGE_TYPE": i["CHALLENGE_TYPE"] ?? 1, "RESPONSE_VALUE": pin, "PAIRING_REQ_TOKEN": i["PAIRING_REQ_TOKEN"] ?? 0])["ITEM"] as? [String: Any])?["AUTH_TOKEN"] as? String { s.token = t; guardar(s); return } } catch ErroTV.recusou { _ = try? await pedir("PUT", "/pairing/cancel", ["DEVICE_ID": s.usuario, "CHALLENGE_TYPE": i["CHALLENGE_TYPE"] ?? 1, "RESPONSE_VALUE": "1111", "PAIRING_REQ_TOKEN": i["PAIRING_REQ_TOKEN"] ?? 0]) }; errado = true
        }
    }
    static let teclas: [String: (Int, Int)] = ["home": (4, 15), "voltar": (4, 0), "menu": (4, 8), "cima": (3, 8), "baixo": (3, 0), "esquerda": (3, 1), "direita": (3, 7), "ok": (3, 2), "play": (2, 3), "pause": (2, 2), "avancar": (2, 0), "retroceder": (2, 1), "proximo": (2, 0), "anterior": (2, 1), "mais": (5, 1), "menos": (5, 0), "mudo": (5, 4)]
    private func apertar(_ k: (Int, Int)) async throws { _ = try await pedir("PUT", "/key_command/", ["KEYLIST": [["CODESET": k.0, "CODE": k.1, "ACTION": "KEYPRESS"] as [String: Any]]]) }
    func tecla(_ nome: String) async throws { guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }; try await apertar(k) }
    private static let som = "/menu_native/dynamic/tv_settings/audio/"
    private func item(_ n: String) async throws -> (valor: Any, hash: Any) { guard let i = (try await pedir("GET", Self.som + n)["ITEMS"] as? [[String: Any]])?.first, let v = i["VALUE"], let h = i["HASHVAL"] else { throw nao("ler o volume") }; return (v, h) }
    func volume() async throws -> (nivel: Int, mudo: Bool) { guard let n = try await item("volume").valor as? Int else { throw nao("ler o volume") }; return (n, ((try? await item("mute"))?.valor as? String)?.lowercased() == "on") }
    func porVolume(_ n: Int) async throws { _ = try await pedir("PUT", Self.som + "volume", ["REQUEST": "MODIFY", "HASHVAL": try await item("volume").hash, "VALUE": max(0, min(100, n))]) }
    func mudo(_ m: Bool) async throws { if let v = try? await volume(), v.mudo == m { return }; try await tecla("mudo") }
    func acesa() async throws -> Bool { do { return ((try await pedir("GET", "/state/device/power_mode")["ITEMS"] as? [[String: Any]])?.first?["VALUE"] as? Int ?? 1) == 1 } catch ErroTV.naoAchei { return false } }
    func energia(_ ligar: Bool) async throws { guard try await acesa() != ligar else { return }; try await apertar((11, ligar ? 1 : 0)) }
    func abrir(_ s: String) async throws -> String { guard Televisao.app(s)?.nome == "Netflix" else { throw ErroTV.recusou("Na Vizio eu só sei abrir a Netflix") }; _ = try await pedir("PUT", "/app/launch", ["VALUE": ["APP_ID": "1", "NAME_SPACE": 3, "MESSAGE": NSNull()] as [String: Any]]); return "Netflix" }
}

/// Panasonic Viera. As de 2019 em diante cifram a conversa e ficam de fora.
@MainActor final class TVPanasonic: Controle {
    let marca = FamiliaTV.panasonic; private let ip: String, s: Segredo
    init(_ ip: String, _ s: Segredo) { self.ip = ip; self.s = s }
    func parear() async throws {
        let v = try await Http.pedir("GET", ip, FamiliaTV.porta(55000), "/nrc/sdd_0.xml"); guard v.codigo == 200 else { throw ErroTV.recusou("Esta Panasonic não abriu o controle pela rede. Nela, ligue o app remoto em Rede") }
        if v.texto.contains("X_GetEncryptSessionId") { throw ErroTV.recusou("Esta Panasonic usa uma conversa cifrada que ainda não sei falar") }; _ = try await volume()
    }
    private func nrc(_ a: String, _ x: String) async throws { _ = try await Http.soap(ip, FamiliaTV.porta(55000), "/nrc/control_0", "panasonic-com:service:p00NetworkControl:1", a, x) }
    static let teclas = ["home": "HOME", "voltar": "RETURN", "menu": "MENU", "cima": "UP", "baixo": "DOWN", "esquerda": "LEFT", "direita": "RIGHT", "ok": "ENTER", "play": "PLAY", "pause": "PAUSE", "avancar": "FF", "retroceder": "REW", "proximo": "SKIP_NEXT", "anterior": "SKIP_PREV", "mais": "VOLUP", "menos": "VOLDOWN", "mudo": "MUTE"]
    func tecla(_ nome: String) async throws { guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }; try await nrc("X_SendKey", "<X_KeyEvent>NRC_\(k)-ONOFF</X_KeyEvent>") }
    private func som(_ a: String, _ x: String = "") async throws -> String { try await Http.soap(ip, FamiliaTV.porta(55000), "/dmr/control_0", "schemas-upnp-org:service:RenderingControl:1", a, "<InstanceID>0</InstanceID><Channel>Master</Channel>" + x) }
    func volume() async throws -> (nivel: Int, mudo: Bool) { guard let n = Http.campo("CurrentVolume", try await som("GetVolume")).flatMap(Int.init) else { throw nao("ler o volume") }; return (n, (try? await som("GetMute")).flatMap { Http.campo("CurrentMute", $0) } == "1") }
    func porVolume(_ n: Int) async throws { _ = try await som("SetVolume", "<DesiredVolume>\(max(0, min(100, n)))</DesiredVolume>") }
    func mudo(_ m: Bool) async throws { _ = try await som("SetMute", "<DesiredMute>\(m ? 1 : 0)</DesiredMute>") }
    func acesa() async throws -> Bool { do { _ = try await volume(); return true } catch is CancellationError { throw CancellationError() } catch { return false } }
    func energia(_ ligar: Bool) async throws { guard try await acesa() != ligar else { return }; try await nrc("X_SendKey", "<X_KeyEvent>NRC_POWER-ONOFF</X_KeyEvent>") }
    static let produtos = ["Netflix": "0010000200000001", "YouTube": "0070000200180001", "Prime Video": "0010000100180001"]
    func abrir(_ s: String) async throws -> String { guard let n = Televisao.app(s)?.nome, let p = Self.produtos[n] else { throw ErroTV.recusou("Na Panasonic eu abro: " + Self.produtos.keys.sorted().joined(separator: ", ")) }; try await nrc("X_LaunchApp", "<X_AppType>vc_app</X_AppType><X_LaunchKeyword>product_id=\(p)</X_LaunchKeyword>"); return n }
}
