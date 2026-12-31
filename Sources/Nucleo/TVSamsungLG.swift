import Foundation
import Network

/// Samsung com Tizen, de 2016 em diante.
@MainActor final class TVSamsung: Controle {
    let marca = FamiliaTV.samsung; private let ip: String, guardar: (Segredo) -> Void; private var s: Segredo, w: Soquete?, leitor: Task<Void, Never>?
    init(_ ip: String, _ s: Segredo, _ g: @escaping (Segredo) -> Void) { self.ip = ip; self.s = s; guardar = g }
    func fechar() { leitor?.cancel(); leitor = nil; w?.fechar(); w = nil }
    private func dados() async throws -> [String: Any] { ((try await Http.pedir("GET", ip, FamiliaTV.porta(8001), "/api/v2/", limite: 3)).json as? [String: Any])?["device"] as? [String: Any] ?? [:] }

    func parear(_ precisa: Fabrica.Precisa) async throws {
        if let m = try? await dados()["wifiMac"] as? String { s.mac = m; guardar(s) }
        if s.token.isEmpty { precisa(.aceite) }
        for _ in 0..<4 { do { _ = try await conectar(espera: 40); return } catch ErroTV.demorou { precisa(.aceite) } } // a pergunta da TV some sozinha: pergunta de novo
        throw ErroTV.recusou("A TV não recebeu a resposta. Escolha Permitir quando ela perguntar")
    }
    private func conectar(espera: Double = 6) async throws -> Soquete {
        if let w, leitor != nil { return w }; fechar()
        let u = "wss://\(ip):\(FamiliaTV.porta(8002))/api/v2/channels/samsung.remote.control?name=" + Http.url(Data("Paraquedas".utf8).base64EncodedString()) + (s.token.isEmpty ? "" : "&token=" + Http.url(s.token))
        guard let n = Soquete(u) else { throw ErroTV.naoAchei }; try await n.abrir()
        do { try await n.prazo(espera) {
            while true { let j = try await n.ler(); switch j["event"] as? String {
                case "ms.channel.connect": if let t = (j["data"] as? [String: Any])?["token"].map({ "\($0)" }), !t.isEmpty { s.token = t; guardar(s) }; return
                case "ms.channel.unauthorized": throw ErroTV.recusou("A TV não autorizou este Mac. Nela, libere o Paraquedas em Configurações, Geral, Gerenciador de dispositivos externos")
                case "ms.channel.timeOut": throw ErroTV.demorou
                default: continue } } } } catch { n.fechar(); if error is NWError { throw ErroTV.naoAchei }; throw error }
        w = n; leitor = Task { [weak self] in while !Task.isCancelled, (try? await n.ler()) != nil {}; if let self, w === n { fechar() } }; return n
    }
    func aquecer() async { _ = try? await conectar() }
    private func mandar(_ p: [String: Any]) async throws { let c = try await conectar(); do { try await c.mandar(["method": "ms.remote.control", "params": p]) } catch { fechar(); throw ErroTV.naoAchei } }
    static let teclas = ["home": "HOME", "voltar": "RETURN", "menu": "MENU", "cima": "UP", "baixo": "DOWN", "esquerda": "LEFT", "direita": "RIGHT", "ok": "ENTER", "play": "PLAY", "pause": "PAUSE", "playpause": "PLAY_BACK", "avancar": "FF", "retroceder": "REWIND", "proximo": "FF", "anterior": "REWIND", "mais": "VOLUP", "menos": "VOLDOWN", "mudo": "MUTE"]
    func tecla(_ nome: String) async throws { guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }; try await apertar(k) }
    private func apertar(_ k: String, _ como: String = "Click") async throws { try await mandar(["Cmd": como, "DataOfCmd": "KEY_" + k, "Option": "false", "TypeOfRemote": "SendRemoteKey"]) }
    func acesa() async throws -> Bool { do { return try await dados()["PowerState"] as? String != "standby" } catch ErroTV.naoAchei { return false } catch ErroTV.demorou { return false } }
    func energia(_ ligar: Bool) async throws {
        guard try await acesa() != ligar else { return }
        if ligar { fechar(); try await Despertador.tocar(s.mac, ip); for _ in 0..<20 { if try await acesa() { return }; try await Task.sleep(for: .milliseconds(500)) }; throw ErroTV.recusou("Chamei a TV pela rede e ela não acordou. Nela, ligue a opção de ligar pelo celular") }
        if try await dados()["FrameTVSupport"] as? String == "true" { try await apertar("POWER", "Press"); try await Task.sleep(for: .seconds(4)); try await apertar("POWER", "Release") } else { try await apertar("POWER") } // The Frame: um toque só mostra o quadro
    }
    private static let som = "schemas-upnp-org:service:RenderingControl:1", canal = "<InstanceID>0</InstanceID><Channel>Master</Channel>"
    private func upnp(_ a: String, _ x: String = "") async throws -> String { try await Http.soap(ip, FamiliaTV.porta(9197), "/upnp/control/RenderingControl1", Self.som, a, Self.canal + x) }
    func volume() async throws -> (nivel: Int, mudo: Bool) {
        guard let n = Http.campo("CurrentVolume", try await upnp("GetVolume")).flatMap(Int.init) else { throw nao("ler o volume") }
        let m = try? await upnp("GetMute"); return (n, m.flatMap { Http.campo("CurrentMute", $0) }.map { ["1", "true"].contains($0.lowercased()) } ?? false)
    }
    func porVolume(_ n: Int) async throws { _ = try await upnp("SetVolume", "<DesiredVolume>\(max(0, min(100, n)))</DesiredVolume>") }
    func mudo(_ m: Bool) async throws { do { _ = try await upnp("SetMute", "<DesiredMute>\(m ? 1 : 0)</DesiredMute>") } catch ErroTV.recusou { try await tecla("mudo") } }
    /// O número do app muda de um modelo para outro: tenta os conhecidos e usa o que existir nesta TV.
    static let ids: [String: [String]] = ["Netflix": ["3201907018807", "11101200001"], "YouTube": ["111299001912"], "Prime Video": ["3201910019365", "3201512006785"], "Disney+": ["3201901017640"], "Spotify": ["3201606009684"], "Apple TV": ["3201807016597"], "Max": ["3202301029760", "3201601007230"]]
    private func existe(_ id: String) async -> [String: Any]? { guard let v = try? await Http.pedir("GET", ip, FamiliaTV.porta(8001), "/api/v2/applications/" + id, limite: 3), v.codigo == 200 else { return nil }; return v.json as? [String: Any] }
    func abrir(_ s: String) async throws -> String {
        guard let a = Televisao.app(s), let v = Self.ids[a.nome] else { throw ErroTV.recusou("Na Samsung eu abro pelo nome: " + Self.ids.keys.sorted().joined(separator: ", ")) }
        for id in v where await existe(id) != nil { let r = try await Http.pedir("POST", ip, FamiliaTV.porta(8001), "/api/v2/applications/" + id); if (200..<300).contains(r.codigo) { return a.nome } }
        throw ErroTV.recusou("Não achei \(a.nome) nesta TV")
    }
    func apps() async throws -> [String] { var r: [String] = []; for (n, v) in Self.ids.sorted(by: { $0.key < $1.key }) { for id in v where await existe(id) != nil { r.append(n); break } }; return r }
    func naTela() async -> String? { for (n, v) in Self.ids { for id in v { if let a = await existe(id), a["visible"] as? Bool == true { return n } } }; return nil }
    func digitar(_ t: String) async throws { try await mandar(["Cmd": Data(t.utf8).base64EncodedString(), "DataOfCmd": "base64", "TypeOfRemote": "SendInputString"]); try await mandar(["TypeOfRemote": "SendInputEnd"]) }
}

/// LG com webOS.
@MainActor final class TVLG: Controle {
    let marca = FamiliaTV.lg; private let ip: String, guardar: (Segredo) -> Void; private var s: Segredo, w: Soquete?, botoes: Soquete?, leitor: Task<Void, Never>?, conta = 0, espera: [String: CheckedContinuation<[String: Any], Error>] = [:]
    init(_ ip: String, _ s: Segredo, _ g: @escaping (Segredo) -> Void) { self.ip = ip; self.s = s; guardar = g }
    func fechar() { leitor?.cancel(); leitor = nil; w?.fechar(); botoes?.fechar(); w = nil; botoes = nil; let e = espera; espera = [:]; e.values.forEach { $0.resume(throwing: ErroTV.naoAchei) } }

    /// O pedido de conexão das TVs LG, com a assinatura pública que as antigas exigem para liberar as teclas. Da biblioteca aberta aiowebostv (Apache 2.0).
    private static func pedido(assinado: Bool, _ chave: String) -> [String: Any] {
        let p = ["LAUNCH", "LAUNCH_WEBAPP", "APP_TO_APP", "CLOSE", "TEST_OPEN", "TEST_PROTECTED", "CONTROL_AUDIO", "CONTROL_DISPLAY", "CONTROL_INPUT_JOYSTICK", "CONTROL_INPUT_MEDIA_RECORDING", "CONTROL_INPUT_MEDIA_PLAYBACK", "CONTROL_INPUT_TV", "CONTROL_POWER", "CONTROL_TV_SCREEN", "READ_APP_STATUS", "READ_CURRENT_CHANNEL", "READ_INPUT_DEVICE_LIST", "READ_NETWORK_STATE", "READ_RUNNING_APPS", "READ_TV_CHANNEL_LIST", "WRITE_NOTIFICATION_TOAST", "READ_POWER_STATE", "READ_COUNTRY_INFO", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS", "READ_SETTINGS"]
        let q = ["TEST_SECURE", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS", "READ_LGE_SDX", "READ_NOTIFICATIONS", "SEARCH", "WRITE_SETTINGS", "WRITE_NOTIFICATION_ALERT", "CONTROL_POWER", "READ_CURRENT_CHANNEL", "READ_RUNNING_APPS", "READ_UPDATE_INFO", "UPDATE_FROM_REMOTE_APP", "READ_LGE_TV_INPUT_EVENTS", "READ_TV_CURRENT_TIME"]
        var m: [String: Any] = ["appVersion": "1.1", "manifestVersion": 1, "permissions": assinado ? p : p + q.filter { !p.contains($0) }]
        if assinado {
            m["signatures"] = [["signature": "eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbmctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9.hrVRgjCwXVvE2OOSpDZ58hR+59aFNwYDyjQgKk3auukd7pcegmE2CzPCa0bJ0ZsRAcKkCTJrWo5iDzNhMBWRyaMOv5zWSrthlf7G128qvIlpMT0YNY+n/FaOHE73uLrS/g7swl3/qH/BGFG2Hu4RlL48eb3lLKqTt2xKHdCs6Cd4RMfJPYnzgvI4BNrFUKsjkcu+WD4OO2A27Pq1n50cMchmcaXadJhGrOqH5YmHdOCj5NSHzJYrsW0HPlpuAx/ECMeIZYDh6RMqaFM2DXzdKX9NmmyqzJ3o/0lkk/N97gfVRLW5hA29yeAwaCViZNCP8iC9aO0q9fQojoa7NQnAtw==", "signatureVersion": 1]]
            m["signed"] = ["appId": "com.lge.test", "created": "20140509", "localizedAppNames": ["": "LG Remote App", "ko-KR": "리모컨 앱", "zxx-XX": "ЛГ Rэмotэ AПП"], "localizedVendorNames": ["": "LG Electronics"], "permissions": q, "serial": "2f930e2d2cfe083771f68e4fe7bb07", "vendorId": "com.lge"] as [String: Any]
        }
        var r: [String: Any] = ["forcePairing": false, "pairingType": "PROMPT", "manifest": m]; if !chave.isEmpty { r["client-key"] = chave }; return ["type": "register", "id": "register_0", "payload": r]
    }
    func parear(_ precisa: @escaping Fabrica.Precisa) async throws {
        for _ in 0..<3 { do { _ = try await conectar(espera: 125, precisa); if let i = try? await pedir("com.webos.service.connectionmanager/getinfo"), let m = ["wiredInfo", "wifiInfo"].compactMap({ (i[$0] as? [String: Any])?["macAddress"] as? String }).first(where: { $0.count > 11 }) { s.mac = m; guardar(s) }; return } catch ErroTV.demorou { precisa(.aceite) } }
        throw ErroTV.recusou("A TV não recebeu a resposta. Escolha Aceitar quando ela perguntar")
    }
    private func conectar(espera: Double = 6, _ precisa: Fabrica.Precisa? = nil) async throws -> Soquete {
        if let w, leitor != nil { return w }; fechar()
        var n: Soquete?, erro: Error = ErroTV.naoAchei
        for u in ["wss://\(ip):\(FamiliaTV.porta(3001))", "ws://\(ip):\(FamiliaTV.porta(3000))"] where n == nil { if let x = Soquete(u) { do { try await x.abrir(); n = x } catch { x.fechar(); erro = error; if error is CancellationError { throw error } } } }
        guard let n else { throw erro }
        do { try await n.prazo(espera) {
            var assinado = true; try await n.mandar(Self.pedido(assinado: true, s.token))
            while true { let j = try await n.ler(); switch j["type"] as? String {
                case "registered": if let k = (j["payload"] as? [String: Any])?["client-key"] as? String, k != s.token { s.token = k; guardar(s) }; return
                case "response": if (j["payload"] as? [String: Any])?["pairingType"] as? String == "PROMPT" { if let precisa { precisa(.aceite) } else { throw ErroTV.esqueceu } }
                case "error": let x = j["error"] as? String ?? ""; if x.contains("403") || x.lowercased().contains("denied") && !assinado { throw ErroTV.recusou("Alguém escolheu Recusar na TV. Tente de novo e escolha Aceitar") }; guard assinado else { throw ErroTV.recusou("A TV recusou a conexão") }; assinado = false; try await n.mandar(Self.pedido(assinado: false, s.token)) // sistema novo não aceita a assinatura antiga
                default: continue } } } } catch { n.fechar(); if error is NWError { throw ErroTV.naoAchei }; throw error }
        w = n; leitor = Task { [weak self] in while !Task.isCancelled, let j = try? await n.ler() { if let self, let id = j["id"] as? String, let k = self.espera.removeValue(forKey: id) { k.resume(returning: j) } }; if let self, w === n { fechar() } }; return n
    }
    @discardableResult private func pedir(_ uri: String, _ dados: [String: Any] = [:]) async throws -> [String: Any] {
        let c = try await conectar(); conta += 1; let id = "p\(conta)"
        let limite = Task { [weak self] in try await Task.sleep(for: .seconds(6)); self?.espera.removeValue(forKey: id)?.resume(throwing: ErroTV.demorou) }; defer { limite.cancel() }
        let j: [String: Any] = try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { k in espera[id] = k; Task { do { try await c.mandar(["id": id, "type": "request", "uri": "ssap://" + uri, "payload": dados]) } catch { fechar() } } } } onCancel: { Task { @MainActor [weak self] in self?.espera.removeValue(forKey: id)?.resume(throwing: CancellationError()) } }
        let p = j["payload"] as? [String: Any] ?? [:]; if j["type"] as? String == "error" || p["returnValue"] as? Bool == false { throw ErroTV.recusou("A TV recusou o pedido" + ((j["error"] ?? p["errorText"]) as? String).map { ": " + $0 }.orVazio) }; return p
    }
    func aquecer() async { _ = try? await controle() }
    private func controle() async throws -> Soquete {
        if let b = botoes, w != nil, leitor != nil { return b }
        guard let u = try await pedir("com.webos.service.networkinput/getPointerInputSocket")["socketPath"] as? String, URL(string: u)?.host == ip, let b = Soquete(u) else { throw ErroTV.recusou("A TV não abriu o controle de teclas") }; try await b.abrir(); botoes = b; return b
    }
    static let teclas = ["home": "HOME", "voltar": "BACK", "menu": "MENU", "cima": "UP", "baixo": "DOWN", "esquerda": "LEFT", "direita": "RIGHT", "ok": "ENTER", "play": "PLAY", "pause": "PAUSE", "avancar": "FASTFORWARD", "retroceder": "REWIND", "proximo": "FASTFORWARD", "anterior": "REWIND", "mais": "VOLUMEUP", "menos": "VOLUMEDOWN", "mudo": "MUTE"]
    private var tocando = true
    func tecla(_ nome: String) async throws {
        var nome = nome; if nome == "playpause" { nome = tocando ? "pause" : "play" }; if nome == "play" { tocando = true }; if nome == "pause" { tocando = false }
        guard let k = Self.teclas[nome] else { throw nao("usar \(nome)") }
        do { try await controle().mandar("type:button\nname:\(k)\n\n") } catch is NWError { botoes?.fechar(); botoes = nil; try await controle().mandar("type:button\nname:\(k)\n\n") }
    }
    func volume() async throws -> (nivel: Int, mudo: Bool) { let p = try await pedir("audio/getVolume"), q = p["volumeStatus"] as? [String: Any] ?? p; guard let n = q["volume"] as? Int else { throw nao("ler o volume") }; return (n, (q["muteStatus"] ?? q["muted"] ?? q["mute"]) as? Bool ?? false) }
    func porVolume(_ n: Int) async throws { try await pedir("audio/setVolume", ["volume": max(0, min(100, n))]) }
    func mudo(_ m: Bool) async throws { try await pedir("audio/setMute", ["mute": m]) }
    private func lista() async throws -> [(nome: String, id: String)] { (try await pedir("com.webos.applicationManager/listLaunchPoints")["launchPoints"] as? [[String: Any]] ?? []).compactMap { a in (a["title"] as? String).flatMap { t in (a["id"] as? String).map { (t, $0) } } } }
    func abrir(_ s: String) async throws -> String { let a = try escolher(s, try await lista()); try await pedir("system.launcher/launch", ["id": a.id]); return a.nome }
    func apps() async throws -> [String] { try await lista().map(\.nome) }
    func naTela() async -> String? { guard let id = try? await pedir("com.webos.applicationManager/getForegroundAppInfo")["appId"] as? String, !id.isEmpty else { return nil }; return (try? await lista())?.first { $0.id == id }?.nome }
    func digitar(_ t: String) async throws { try await pedir("com.webos.service.ime/insertText", ["text": t, "replace": 0]) }
    func acesa() async throws -> Bool { do { _ = try await conectar() } catch ErroTV.naoAchei { return false } catch ErroTV.demorou { return false } catch ErroTV.depuracao { return false }; guard let p = try? await pedir("com.webos.service.tvpower/power/getPowerState")["state"] as? String else { return true }; return !["suspend", "standby", "power off"].contains { p.lowercased().contains($0) } }
    func energia(_ ligar: Bool) async throws {
        guard try await acesa() != ligar else { return }; if !ligar { try await pedir("system/turnOff"); fechar(); return }
        fechar(); try await Despertador.tocar(s.mac, ip); for _ in 0..<20 { if try await acesa() { return }; try await Task.sleep(for: .milliseconds(500)) }; throw ErroTV.recusou("Chamei a TV pela rede e ela não acordou. Nela, ative Ligar via Wi-Fi")
    }
}
private extension Optional where Wrapped == String { var orVazio: String { self ?? "" } }
