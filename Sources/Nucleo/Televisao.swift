import Foundation
import ImageIO
import Network
import Security

/// Um aparelho que se anuncia na rede de casa.
public struct Aparelho: Codable, Equatable, Identifiable, Sendable { public var id: String, nome: String, ip: String; public var modelo = "", imagem = true
    /// nil: Fire TV, a única que as versões até a 0.35 conheciam.
    public var marca: FamiliaTV?
    public init(id: String, nome: String, ip: String, modelo: String = "", imagem: Bool = true, marca: FamiliaTV? = nil) { self.id = id; self.nome = nome; self.ip = ip; self.modelo = modelo; self.imagem = imagem; self.marca = marca }
    /// Uma TV pode se apresentar por dois caminhos, cada um com um número próprio: marca e nome iguais também são ela.
    public func mesma(_ b: Aparelho) -> Bool { id == b.id || (marca ?? .fireTV) != .fireTV && marca == b.marca && nome == b.nome } }

/// Procura aparelhos por Bonjour, sem varrer a rede.
@MainActor public final class Radar {
    public enum Tipo: String { case fireTV = "_amzn-wplay._tcp", cast = "_googlecast._tcp" }
    public private(set) var achados: [Aparelho] = []
    /// O macOS está perguntando, ou já disse não, sobre a rede local.
    public private(set) var negado = false
    public var aoMudar: () -> Void = {}
    private var busca: NWBrowser?, vistos: Set<String> = []; private let tipo: Tipo
    public init(_ t: Tipo) { tipo = t }
    public func ligar() {
        parar(); let b = NWBrowser(for: .bonjourWithTXTRecord(type: tipo.rawValue, domain: "local."), using: .tcp); busca = b
        b.stateUpdateHandler = { [weak self] e in Task { @MainActor in guard let self else { return }; let n = if case .waiting = e { true } else { false }; if n != self.negado { self.negado = n; self.aoMudar() } } }
        b.browseResultsChangedHandler = { [weak self] rs, _ in Task { @MainActor in for r in rs { self?.ler(r) } } }
        b.start(queue: .main)
    }
    public func parar() { busca?.cancel(); busca = nil; vistos = [] }
    private func ler(_ r: NWBrowser.Result) {
        guard case .service(let servico, _, _, _) = r.endpoint, case .bonjour(let t) = r.metadata, vistos.insert(servico).inserted else { return }
        let cast = tipo == .cast, id = t[cast ? "id" : "u"] ?? servico, nome = t[cast ? "fn" : "n"] ?? "", modelo = t["md"] ?? "", imagem = !cast || (Int(t["ca"] ?? "") ?? 1) & 1 == 1
        Task { // o endereço vem de abrir e fechar a porta que ele mesmo anunciou
            let f = Fio(r.endpoint); defer { f.fechar() }
            guard (try? await f.abrir(3)) != nil, let ip = f.ip else { vistos.remove(servico); return }
            achados.removeAll { $0.id == id }; achados.append(Aparelho(id: id, nome: nome.isEmpty ? cast ? "Televisor" : "Fire TV" : nome, ip: ip, modelo: modelo, imagem: imagem)); achados.sort { ($0.imagem ? 0 : 1, $0.nome) < ($1.imagem ? 0 : 1, $1.nome) }; aoMudar()
        }
    }
    /// O aparelho mudou de endereço: procura o mesmo, nunca outro.
    static func achar(_ id: String, _ t: Tipo, _ s: Double = 4) async -> Aparelho? {
        let r = Radar(t), fim = Date().addingTimeInterval(s); r.ligar(); defer { r.parar() }
        while Date() < fim, !Task.isCancelled { if let a = r.achados.first(where: { $0.id == id }) { return a }; try? await Task.sleep(for: .milliseconds(80)) }; return nil
    }
}

/// A TV conectada, de qualquer marca, e o som dela, obedecendo a frases curtas: "abrir netflix", "volume 10", "direita 3".
@MainActor public final class Televisao {
    public struct Conexao: Codable, Equatable { public var tv: Aparelho, som: Aparelho?; public init(tv: Aparelho, som: Aparelho?) { self.tv = tv; self.som = som } }
    public struct Feito: Equatable { public let texto: String; /// Ele perguntou algo: a resposta aparece e é falada.
        public var resposta = false }
    public static let uma = Televisao(guardar: UserDefaults.standard, pasta: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Piloto"))
    public private(set) var conexao: Conexao? { didSet { if let d = try? JSONEncoder().encode(conexao) { lugar.set(d, forKey: "tv") }; if let c = conexao { conhecidas.removeAll { $0.tv.id == c.tv.id }; conhecidas.append(c) }; aoMudar() } }
    /// As TVs que já autorizaram este Mac: em casa, no trabalho. Voltou para a rede de uma delas, ele troca sozinho.
    public private(set) var conhecidas: [Conexao] = [] { didSet { if let d = try? JSONEncoder().encode(conhecidas) { lugar.set(d, forKey: "tvs") } } }
    private var outra: Controle?
    public var aoMudar: () -> Void = {}
    private let lugar: UserDefaults, pasta: URL; private var adb: Adb?, teclas: Adb?, dorme: Task<Void, Never>?, tem: (em: Date, nomes: Set<String>)?, telas: [String: String] = [:]
    /// No ensaio, a TV pode ser outra porta deste Mac.
    private let porta = UInt16(ProcessInfo.processInfo.environment["PILOTO_TV_PORTA"] ?? "") ?? 5555
    public init(guardar: UserDefaults, pasta: URL) { lugar = guardar; self.pasta = pasta; conexao = guardar.data(forKey: "tv").flatMap { try? JSONDecoder().decode(Conexao?.self, from: $0) }
        conhecidas = guardar.data(forKey: "tvs").flatMap { try? JSONDecoder().decode([Conexao].self, from: $0) } ?? []; if let c = conexao, !conhecidas.contains(where: { $0.tv.id == c.tv.id }) { conhecidas.append(c) } }

    // MARK: conectar
    /// Espera o dono fazer a parte dele na TV e segue sozinho. `aoPrecisar` diz o que falta.
    public func parear(_ a: Aparelho, codigo: @escaping @MainActor () async throws -> String = { throw ErroTV.recusou("Falta o código que apareceu na TV") }, aoPrecisar: @escaping @MainActor (PedidoTV) -> Void) async throws {
        if let m = a.marca, m != .fireTV {
            do { let c = try await Fabrica.parear(a, pasta, precisa: aoPrecisar, codigo: codigo); soltar(); outra = c; conexao = Conexao(tv: a, som: nil); adiarSono(); return }
            catch ErroTV.depuracao { throw ErroTV.recusou("A \(m.nome) recusou a conexão. O controle pela rede está ligado nela?") } catch ErroTV.esqueceu { throw ErroTV.recusou("A \(m.nome) não autorizou este Mac. Tente de novo") }
        }
        let novo = Adb(a.ip, porta: porta, chave: try ChaveTV.daqui(pasta))
        while true {
            do { try await novo.entrar(aceite: 90) { Task { @MainActor in aoPrecisar(.aceite) } }; break }
            catch ErroTV.depuracao { aoPrecisar(.depuracao); try await Task.sleep(for: .seconds(1.5)) }
            catch ErroTV.faltaAceitar { aoPrecisar(.aceite); try await Task.sleep(for: .seconds(1)) } // recusou ou deixou passar: a TV pergunta de novo
        }
        var b = a; b.modelo = (try? await novo.rodar("getprop ro.product.model")) ?? ""
        soltar(); adb = novo; tem = nil; telas = [:]; conexao = Conexao(tv: b, som: conexao?.tv.id == a.id ? conexao?.som : nil); aquecer()
    }
    public func som(de a: Aparelho?) { conexao?.som = a }
    public func esquecer() { soltar(); if let c = conexao { if let m = c.tv.marca, m != .fireTV { Cofre(pasta).guardar(c.tv.id, nil) }; conhecidas.removeAll { $0.tv.id == c.tv.id } }; conexao = nil }
    /// Volta para uma TV já autorizada, com o endereço que ela tem hoje.
    public func usar(_ a: Aparelho) -> Bool { guard var c = conhecidas.first(where: { $0.tv.mesma(a) }) else { return false }; if conexao?.tv.id == c.tv.id, conexao?.tv.ip == a.ip { return true }; soltar(); tem = nil; telas = [:]; c.tv.ip = a.ip; conexao = c; return true }
    /// O controle das marcas que não são Fire TV.
    private func pelaMarca() throws -> Controle? { guard let c = conexao, let m = c.tv.marca, m != .fireTV else { return nil }; if let outra { return outra }; let n = try Fabrica.controle(c.tv, pasta); outra = n; return n }
    private func soltar() { outra?.fechar(); outra = nil; let x = [adb, teclas]; adb = nil; teclas = nil; Task { for a in x { await a?.fechar() } } }

    private func ligada() throws -> Adb { guard let c = conexao else { throw ErroTV.semConexao }; if let adb { return adb }; let a = Adb(c.tv.ip, porta: porta, chave: try ChaveTV.daqui(pasta)); adb = a; return a }
    private func teclado() throws -> Adb { guard let c = conexao else { throw ErroTV.semConexao }; if let teclas { return teclas }; let a = Adb(c.tv.ip, porta: porta, chave: try ChaveTV.daqui(pasta)); teclas = a; return a }
    /// Deixa o ajudante de teclas pronto; três minutos sem uso e ele sai da TV.
    public func aquecer() { if let c = try? pelaMarca() { adiarSono(); Task { await c.aquecer() }; return }; guard conexao != nil, let t = try? teclado() else { return }; adiarSono(); Task { try? await t.tecla("keyevent 0") } }
    private func adiarSono() { dorme?.cancel(); dorme = Task { try? await Task.sleep(for: .seconds(180)); if !Task.isCancelled { soltar() } } }
    /// O endereço pode ter mudado: procura a mesma TV e tenta mais uma vez. Só vale para quem nem chegou a abrir a conexão.
    private func comTV<T>(_ f: (Televisao) async throws -> T) async throws -> T {
        adiarSono()
        do { return try await f(self) } catch ErroTV.naoAchei {
            guard let c = conexao, let a = (c.tv.marca ?? .fireTV) == .fireTV ? await Radar.achar(c.tv.id, .fireTV) : await Varredura.achar(c.tv), a.ip != c.tv.ip, conexao?.tv.id == c.tv.id else { throw ErroTV.naoAchei }
            soltar(); conexao?.tv.ip = a.ip; return try await f(self)
        } catch ErroTV.depuracao where (conexao?.tv.marca ?? .fireTV) != .fireTV { throw ErroTV.recusou("A \(conexao?.tv.marca?.nome ?? "TV") recusou a conexão. Ela está ligada?") }
    }
    private func comMarca<T>(_ f: @escaping (Controle) async throws -> T) async throws -> T { try await comTV { t in guard let c = try t.pelaMarca() else { throw ErroTV.semConexao }; let t0 = Date()
        do { return try await f(c) } catch ErroTV.naoAchei where Date().timeIntervalSince(t0) < 1.5 { c.fechar(); return try await f(c) } // a TV derruba conversa parada: refaz na hora, antes de sair procurando
    } }
    private var daMarca: Bool { conexao.map { ($0.tv.marca ?? .fireTV) != .fireTV } ?? false }
    @discardableResult private func rodar(_ c: String, limite: Double = 15) async throws -> String { try await comTV { try await $0.ligada().rodar(c, limite: limite) } }

    // MARK: teclas
    static let codigos: [String: Int] = ["home": 3, "voltar": 4, "menu": 82, "cima": 19, "baixo": 20, "esquerda": 21, "direita": 22, "ok": 23, "apagar": 89, "play": 126, "pause": 127, "playpause": 85, "avancar": 90, "retroceder": 89, "proximo": 87, "anterior": 88]
    static let sinonimos = ["liga": "ligar", "acordar": "ligar", "desliga": "desligar", "dormir": "desligar", "inicio": "home", "volta": "voltar", "sobe": "cima", "subir": "cima", "desce": "baixo", "descer": "baixo", "enter": "ok", "selecionar": "ok", "confirmar": "ok",
                            "tocar": "play", "continuar": "play", "pausa": "pause", "pausar": "pause", "parar": "pause", "proxima": "proximo", "abre": "abrir", "buscar": "buscar", "procurar": "buscar", "pesquisar": "buscar", "escrever": "digitar", "silenciar": "mudo", "estado": "status", "print": "foto", "captura": "foto"]
    /// Uma tecla do controle na tela: vai na hora.
    public func apertar(_ nome: String, vezes: Int = 1) async throws {
        if daMarca { for i in 0..<max(1, min(20, vezes)) { if i > 0 { try await Task.sleep(for: .milliseconds(220)) }; try await comMarca { try await $0.tecla(nome) } }; return }
        guard let c = Self.codigos[nome] else { throw ErroTV.naoEntendi(nome) }
        for i in 0..<max(1, min(20, vezes)) { if i > 0 { try await Task.sleep(for: .milliseconds(280)) } // mais junto do que isso a tela inicial engole
            try await comTV { try await $0.teclado().tecla("keyevent \(c)") } }
    }

    // MARK: a imagem
    /// Enquanto o controle estiver visível. Não grava nem repassa os quadros ao histórico.
    public func transmitir(_ exibir: @MainActor (Foto) async throws -> Void) async throws {
        guard let tv = conexao?.tv, !daMarca else { throw ErroTV.semConexao }
        let canal = Adb(tv.ip, porta: porta, chave: try ChaveTV.daqui(pasta))
        var proximaConsulta = ContinuousClock.now, nome: String?
        try await canal.transmitir { jpeg, preta in
            try Task.checkCancellation()
            guard conexao?.tv.id == tv.id else { throw ErroTV.semConexao }
            if preta && ContinuousClock.now >= proximaConsulta {
                let pacote = try await naFrente()
                nome = Self.apps.first { $0.pacotes.contains(pacote) }?.nome
                proximaConsulta = .now.advanced(by: .seconds(4))
            } else if !preta { proximaConsulta = .now; nome = nil }
            try await exibir(Foto(jpeg: jpeg, app: nome, preta: preta))
        }
    }

    /// A tela da TV neste instante. `preta`: o app esconde o vídeo de quem captura, ou a TV está apagada.
    public struct Foto: Sendable { public let jpeg: Data, app: String?, preta: Bool }
    /// `nitida`: em resolução cheia, para virar print. Sem ela vem menor e meio segundo antes, o bastante para ler a tela.
    public func foto(nitida: Bool = false) async throws -> Foto {
        guard let c = conexao else { throw ErroTV.semConexao }; if daMarca { throw ErroTV.recusou("A \(c.tv.marca?.nome ?? "TV") não entrega a imagem da tela pela rede. Hoje só consigo ver a tela da Fire TV") }
        let rapido = "test -s \(Self.fotografo) || { echo \(Self.lente) | base64 -d > \(Self.fotografo); chmod 600 \(Self.fotografo); }; CLASSPATH=\(Self.fotografo) exec app_process /system/bin Foto \(nitida ? "1920 1080" : "1280 720") 2>/dev/null"
        var r = Self.revelar(try await comTV { try await $0.ligada().baixar(rapido, limite: 8) })
        if r == nil { r = Self.revelar(try await comTV { try await $0.ligada().baixar("screencap -p", limite: 14) }) } // Android mais novo: caminho lento, que existe em todos
        guard let (j, preta) = r else { throw ErroTV.recusou("A TV não entregou a imagem da tela") }
        if preta, try await !acesa() { throw ErroTV.recusou("A TV está em repouso, sem imagem na tela") }
        let p = (try? await naFrente()) ?? ""; return Foto(jpeg: j, app: Self.apps.first { $0.pacotes.contains(p) }?.nome, preta: preta)
    }
    static let fotografo = "/data/local/tmp/paraquedas-foto1.dex"
    /// Tira a "foto" do meio das ordens: ela é vista pelo Mac, não feita pela TV.
    public nonisolated static func separar(_ s: String) -> (ordens: String, foto: Bool) {
        let v = s.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }, o = v.filter { !["foto", "print", "captura"].contains(normal($0)) }; return (o.joined(separator: "; "), o.count < v.count)
    }
    /// Citou a televisão dele.
    public nonisolated static func citada(_ s: String) -> Bool { (" " + normal(s) + " ").contains(#/ (tv|televisao|fire ?tv|firestick|fire stick) /#) }
    /// "Mostra um print do que está aparecendo na TV": ele quer a imagem, não uma explicação.
    public nonisolated static func querFoto(_ s: String) -> Bool {
        let t = " " + normal(s) + " "; guard citada(s), t.count < 120, !t.contains(#/ (envi\w*|mand\w*|encaminh\w*|compartilh\w*|coloc\w*|abr[aei]r?|bot\w*|apag\w*) /#) else { return false }
        if t.contains(#/ (print|printscreen|screenshot|captura\w*) /#) { return !t.contains(#/ (ontem|ultim[ao]s?|aquel[ae]s?|ficou|de novo o print) /#) }
        return t.contains(#/ (mostr\w*|quero ver|deixa eu ver|me ve|exib\w*) /#) && t.contains(#/ (tela|imagem|foto|passando|aparec\w*|rolando) /#) && !t.contains(#/ (ontem|antes|mostrei) /#)
    }
    /// Pergunta que só se responde olhando a tela da TV.
    public nonisolated static func querVer(_ s: String) -> Bool {
        let t = " " + normal(s) + " "; guard citada(s) else { return false }
        return t.contains(#/ (aparec\w*|escrit[oa]|sinopse|legenda|na tela|esta vendo|ta vendo|voce ve|olh[ae]|leia|ler|le o|le a|descrev\w*|quem (?:e|sao)|que (?:cena|tela|imagem)) /#)
    }
    /// A imagem da TV em JPEG, e se veio tudo preta. Legenda ou barra por cima de um vídeo escondido também conta como preto.
    public nonisolated static func revelar(_ d: Data) -> (jpeg: Data, preta: Bool)? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return nil }
        let l = 64, a = 36; var b = [UInt8](repeating: 0, count: l * a); guard let m = CGContext(data: &b, width: l, height: a, bitsPerComponent: 8, bytesPerRow: l, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        m.interpolationQuality = .medium; m.draw(i, in: CGRect(x: 0, y: 0, width: l, height: a))
        let preta = b.filter { $0 < 6 }.count * 100 >= b.count * 96; if d.starts(with: [0xFF, 0xD8]) { return (d, preta) }
        let o = NSMutableData(); guard let e = CGImageDestinationCreateWithData(o, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(e, i, [kCGImageDestinationLossyCompressionQuality: 0.85, kCGImageDestinationImageMaxPixelSize: 1920] as CFDictionary); guard CGImageDestinationFinalize(e) else { return nil }
        return (o as Data, preta)
    }
    /// O título do que está tocando, quando o app da TV conta. Muitos não contam: aí volta só o app.
    /// TV desligada ou lenta não segura a resposta.
    public func passando(limite: Double = 1.8) async -> String? {
        guard conexao != nil else { return nil }; var r: String?, pronto = false; let t0 = Date()
        Task { r = await lerMidia(); pronto = true }
        while !pronto, Date().timeIntervalSince(t0) < limite { try? await Task.sleep(for: .milliseconds(40)) }
        return r
    }
    private func lerMidia() async -> String? {
        if daMarca { return await (try? pelaMarca())?.naTela() }
        guard let d = try? await rodar("dumpsys media_session", limite: 1.5) else { return nil }
        let t = Self.tocando(d); var app = t?.pacote ?? ""; if app.isEmpty { app = (try? await naFrente()) ?? "" }; let nome = Self.apps.first { $0.pacotes.contains(app) }?.nome
        return [nome, t.map { ($0.parado ? "pausado" : "tocando") + ($0.titulo.isEmpty ? "" : ": “\($0.titulo)”") }].compactMap { $0 }.joined(separator: ", ")
    }
    public struct Reproducao: Sendable {
        public let pacote: String, titulo: String, parado: Bool
        public let segundos: Double?
        let velocidade: Double
        public let medida = Date()

        /// Entre leituras só o relógio avança. Sem informação de posição, omite o contador.
        public func tempo(em data: Date) -> String? {
            guard let segundos else { return nil }
            let total = segundos + max(0, data.timeIntervalSince(medida)) * velocidade
            guard total.isFinite, total < 1e10 else { return nil }
            let n = Int(max(0, total))
            return n < 3600 ? String(format: "%02d:%02d", n / 60, n % 60)
                            : String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
        }
    }

    /// O Android informa a posição no instante de "updated", no relógio da TV.
    public func reproducao() async throws -> Reproducao? {
        guard conexao != nil, !daMarca else { return nil }
        let dados = try await rodar("cat /proc/uptime; dumpsys media_session", limite: 2)
        return Self.tocando(dados)
    }

    public static func tocando(_ d: String) -> Reproducao? {
        let agora = Double(d.prefix { !$0.isWhitespace })
        var pausada: Reproducao?
        for b in d.components(separatedBy: "package=").dropFirst() {
            guard let e = b.firstMatch(of: #/state=PlaybackState \{state=(?:[A-Z_]+\()?(\d+)/#), ["2", "3"].contains(String(e.1)), !b.contains("active=false") else { continue }
            let t = b.firstMatch(of: #/description=([^\n]*)/#).map { String($0.1).components(separatedBy: ", ").filter { !$0.isEmpty && $0 != "null" }.joined(separator: ", ") } ?? ""
            let estado = b[e.range.upperBound...].prefix { $0 != "}" && $0 != "\n" }
            let pausado = e.1 == "2"
            let ms = estado.firstMatch(of: #/,\s*position=(-?\d+)/#).flatMap { Double($0.1) }
            let velocidade = estado.firstMatch(of: #/,\s*speed=(-?[\d.]+)/#).flatMap { Double($0.1) }
            let atualizado = estado.firstMatch(of: #/,\s*updated=(\d+)/#).flatMap { Double($0.1) }
            var segundos: Double?
            if let ms, ms >= 0, ms.isFinite {
                if pausado { segundos = ms / 1000 }
                else if let agora, let atualizado, atualizado > 0, atualizado <= agora * 1000 + 1000,
                        let velocidade, velocidade.isFinite {
                    segundos = ms / 1000 + max(0, agora - atualizado / 1000) * velocidade
                }
            }
            let item = Reproducao(pacote: String(b.prefix { !$0.isWhitespace }), titulo: Memoria.uma(t, 200),
                                   parado: pausado, segundos: segundos, velocidade: pausado ? 0 : velocidade ?? 0)
            if !pausado { return item }
            if pausada == nil { pausada = item }
        }
        return pausada
    }
    /// "Voltar 10 segundos" são 10 segundos, não 10 toques, mesmo que a ordem tenha vindo sem o "s".
    public static func comTempo(_ ordem: String, _ fala: String) -> String {
        guard let m = (" " + normal(fala) + " ").firstMatch(of: #/ (segundos?|minutos?) /#) else { return ordem }
        let k = m.1.hasPrefix("m") ? 60 : 1
        return ordem.replacing(#/\b(avancar|retroceder) (\d+)(?=\s*(?:;|$))/#) { "\($0.1) \((Int($0.2) ?? 1) * k)s" }
    }

    /// Vários pedidos numa frase vêm separados por ";".
    public func fazer(_ linha: String, confirmar: (Confirmacao) async -> Bool) async throws -> Feito {
        guard conexao != nil else { throw ErroTV.semConexao }; var ditos: [String] = [], resposta = false
        for p in linha.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) where !p.isEmpty { try Task.checkCancellation(); let f = try await um(p, confirmar); ditos.append(f.texto); resposta = resposta || f.resposta }
        guard !ditos.isEmpty else { throw ErroTV.naoEntendi(linha) }
        return Feito(texto: resposta ? ditos.joined(separator: ". ") : "Na TV: " + ditos.joined(separator: ", "), resposta: resposta)
    }
    private func um(_ s: String, _ confirmar: (Confirmacao) async -> Bool) async throws -> Feito {
        let p = s.split(separator: " ").map(String.init), a = normal(p[0]), v = Self.sinonimos[a] ?? a, resto = p.dropFirst().joined(separator: " "), n = p.dropFirst().compactMap { Int($0) }.first
        // Um toque pula 10 segundos na maioria dos apps.
        if ["avancar", "retroceder"].contains(v), let q = p.dropFirst().first, q.hasSuffix("s"), let seg = Int(q.dropLast()) { let k = max(1, min(20, Int((Double(seg) / 10).rounded()))); try await apertar(v, vezes: k); return Feito(texto: "\(v == "avancar" ? "avancei" : "voltei") uns \(k * 10) segundos") }
        if daMarca { return try await umDaMarca(s, v, resto, n, confirmar) }
        switch v {
        case "volume": let q = normal(p.dropFirst().first ?? "")
            if let n, Int(q) == n { return Feito(texto: "volume em \(try await volume(["level": Double(max(0, min(100, n))) / 100]).nivel)") }
            guard ["mais", "menos"].contains(q) else { return Feito(texto: "O volume da TV está em \(try await volume().nivel)", resposta: true) }
            let agora = try await volume().nivel, quer = max(0, min(100, agora + (q == "mais" ? 1 : -1) * 3 * (n ?? 1))); return Feito(texto: "volume em \(try await volume(["level": Double(quer) / 100]).nivel)")
        case "mudo": let m = resto.isEmpty ? try await !volume().mudo : !["nao", "tirar", "desligar"].contains(normal(resto)); return Feito(texto: try await volume(["muted": m]).mudo ? "no mudo" : "som de volta")
        case "ligar", "desligar": let quer = v == "ligar"
            if try await acesa() != quer { try await comTV { try await $0.teclado().tecla("keyevent \(quer ? 224 : 223)") }; var foi = false; for _ in 0..<12 where !foi { try await Task.sleep(for: .milliseconds(300)); foi = try await acesa() == quer }; guard foi else { throw ErroTV.recusou("Mandei \(v), mas a Fire TV não mudou") } }
            return Feito(texto: quer ? "ligada" : "em repouso")
        case "abrir": guard !resto.isEmpty else { throw ErroTV.naoEntendi(s) }; return Feito(texto: "abri \(try await abrir(resto))")
        case "buscar": guard !resto.isEmpty else { throw ErroTV.naoEntendi(s) }; try await buscar(resto); return Feito(texto: "busquei \(resto)")
        case "digitar": let t = Self.ascii(resto); guard !t.isEmpty else { throw ErroTV.naoEntendi(s) }; try await rodar("input text " + Self.aspas(t.replacingOccurrences(of: " ", with: "%s")), limite: 30); return Feito(texto: "digitei \(t)")
        case "apps": let i = try await instalados(), c = Self.apps.filter { $0.pacotes.contains(where: i.contains) }.map(\.nome); return Feito(texto: c.isEmpty ? "Não reconheci nenhum app da sua TV" : "Na TV eu abro pelo nome: " + c.joined(separator: ", "), resposta: true)
        case "status": let f = try await naFrente(), app = Self.apps.first { $0.pacotes.contains(f) }?.nome; return Feito(texto: try await acesa() ? app.map { "A TV está ligada, com \($0) aberto" } ?? "A TV está ligada" : "A Fire TV está em repouso", resposta: true)
        case "ok":
            // Só as telas da Amazon vendem coisas; nelas ele lê o botão antes de apertar.
            if try await naFrente().hasPrefix("com.amazon"), Self.compra(try await emFoco()), await !confirmar(Confirmacao(texto: "Isso compra ou assina algo na TV. Posso apertar OK?", envio: true, pagamento: true)) { throw ErroTV.recusou("Não apertei OK") }
            try await apertar("ok", vezes: 1); return Feito(texto: "ok")
        default: guard Self.codigos[v] != nil else { throw ErroTV.naoEntendi(s) }; try await apertar(v, vezes: n ?? 1); return Feito(texto: (n ?? 1) > 1 ? "\(v) \(n!) vezes" : v) }
    }
    /// As mesmas ordens, para as outras marcas. A resposta conta o que a TV confirmou.
    private func umDaMarca(_ s: String, _ v: String, _ resto: String, _ n: Int?, _ confirmar: (Confirmacao) async -> Bool) async throws -> Feito {
        func vale(_ x: String) throws -> String { guard !x.isEmpty else { throw ErroTV.naoEntendi(s) }; return x }
        switch v {
        case "volume": let q = normal(resto.split(separator: " ").first.map(String.init) ?? "")
            if let n, Int(q) == n { try await comMarca { try await $0.porVolume(n) }; return Feito(texto: "volume em \((try? await comMarca { try await $0.volume().nivel }) ?? n)") }
            guard ["mais", "menos"].contains(q) else { return Feito(texto: "O volume da TV está em \(try await comMarca { try await $0.volume().nivel })", resposta: true) }
            try await apertar(q, vezes: 3 * (n ?? 1)); return Feito(texto: q == "mais" ? "mais alto" : "mais baixo")
        case "mudo": let m = resto.isEmpty ? try await !((try? comMarca { try await $0.volume().mudo }) ?? false) : !["nao", "tirar", "desligar"].contains(normal(resto)); try await comMarca { try await $0.mudo(m) }; return Feito(texto: m ? "no mudo" : "som de volta")
        case "ligar", "desligar": let quer = v == "ligar"; do { try await pelaMarca()?.energia(quer) } catch ErroTV.depuracao { throw ErroTV.recusou("A TV não respondeu ao pedido de \(v)") }; return Feito(texto: quer ? "ligada" : "desligada")
        case "abrir": let q = try vale(resto); return Feito(texto: "abri \(try await comMarca { try await $0.abrir(q) })")
        case "buscar": let q = try vale(resto); try await comMarca { try await $0.buscar(q) }; return Feito(texto: "busquei \(q)")
        case "digitar": let q = try vale(resto); try await comMarca { try await $0.digitar(q) }; return Feito(texto: "digitei \(q)")
        case "apps": let a = try await comMarca { try await $0.apps() }; return Feito(texto: a.isEmpty ? "Não reconheci nenhum app da sua TV" : "Na TV tem: " + a.prefix(20).joined(separator: ", "), resposta: true)
        case "status": let c = try pelaMarca(), liga = try await c?.acesa() ?? false, app = liga ? await c?.naTela() : nil; return Feito(texto: liga ? app.map { "A TV está ligada, com \($0) aberto" } ?? "A TV está ligada" : "A TV está desligada", resposta: true)
        case "ok": // fora da Fire TV não dá para ler o botão; dentro de uma loja, pergunta antes
            if try pelaMarca()?.naLoja == true, await !confirmar(Confirmacao(texto: "A TV está na loja. Posso apertar OK?", envio: true, pagamento: true)) { throw ErroTV.recusou("Não apertei OK") }
            try await apertar("ok"); return Feito(texto: "ok")
        default: guard Self.codigos[v] != nil else { throw ErroTV.naoEntendi(s) }; try await apertar(v, vezes: n ?? 1); return Feito(texto: (n ?? 1) > 1 ? "\(v) \(n!) vezes" : v) }
    }
    /// "Abre no perfil de casal" não é apertar OK no que estiver marcado: OK só quando ele pediu para apertar.
    public static func okSolto(_ ordem: String, _ fala: String) -> Bool {
        ordem.split(separator: ";").contains { ["ok", "enter", "selecionar", "confirmar"].contains(normal(String($0))) } && !(" " + normal(fala) + " ").contains(#/ (ok|okay|oquei|enter|apert\w*|confirm\w*|selecion\w*|clica\w*|clique|escolh\w*|entra|entre|esse|essa|este|esta) /#)
    }
    /// Todas as ordens são das que ele conhece: "abrir youtube; volume 8".
    public static func entende(_ s: String) -> Bool {
        let v = s.split(separator: ";").map { normal($0.split(separator: " ").first.map(String.init) ?? "") }
        return !v.isEmpty && v.allSatisfy { let x = sinonimos[$0] ?? $0; return codigos[x] != nil || ["volume", "mudo", "ligar", "desligar", "abrir", "buscar", "digitar", "apps", "status", "foto"].contains(x) }
    }
    static func compra(_ s: String) -> Bool { s.contains("R$") || normal(s).split(separator: " ").contains { p in ["compr", "alug", "assin", "pagar", "buy", "rent", "subscri", "purchase"].contains { p.hasPrefix($0) } } }

    // MARK: o que a TV responde
    private func acesa() async throws -> Bool { try await rodar("dumpsys power | grep -m1 mWakefulness=").contains("Awake") }
    private func naFrente() async throws -> String { let r = try await rodar("dumpsys window | grep mCurrentFocus"); return r.firstMatch(of: #/\s([\w.]+)\//#).map { String($0.1) } ?? "" }
    private func emFoco() async throws -> String { // o texto do que está selecionado
        let x = try await rodar("uiautomator dump /sdcard/pq.xml >/dev/null 2>&1; cat /sdcard/pq.xml; rm -f /sdcard/pq.xml", limite: 20)
        guard let i = x.range(of: "focused=\"true\"", options: .backwards), let a = x[..<i.lowerBound].range(of: "<node", options: .backwards) else { return "" }
        return x[a.lowerBound...].prefix(2500).matches(of: #/(?:text|content-desc)="([^"]+)"/#).map { String($0.1) }.joined(separator: " ")
    }
    private func instalados() async throws -> Set<String> {
        if let a = tem, Date().timeIntervalSince(a.em) < 600 { return a.nomes }
        let n = Set(try await rodar("pm list packages").split(separator: "\n").compactMap { $0.hasPrefix("package:") ? String($0.dropFirst(8)) : nil }); tem = (Date(), n); return n
    }
    static let apps: [(nome: String, outros: [String], pacotes: [String])] = [
        ("Netflix", [], ["com.netflix.ninja"]), ("YouTube", ["you tube"], ["com.amazon.firetv.youtube", "com.google.android.youtube.tv"]), ("Prime Video", ["prime", "primevideo", "amazon prime"], ["com.amazon.firebat", "com.amazon.avod", "com.amazon.avod.thirdpartyclient"]),
        ("Disney+", ["disney", "disney plus"], ["com.disney.disneyplus"]), ("Max", ["hbo", "hbo max"], ["com.wbd.stream", "com.hbo.hbonow"]), ("Globoplay", ["globo", "globo play"], ["com.globo.globotv"]), ("Spotify", [], ["com.spotify.tv.android"]),
        ("Apple TV", ["appletv"], ["com.apple.atve.amazon.appletv"]), ("Twitch", [], ["tv.twitch.android.viewer"]), ("Plex", [], ["com.plexapp.android"]), ("Silk", ["navegador", "internet"], ["com.amazon.cloud9"])]
    static func app(_ s: String) -> (nome: String, outros: [String], pacotes: [String])? { let q = normal(s); return apps.first { normal($0.nome) == q || $0.outros.contains(q) } }
    private func achar(_ s: String) async throws -> (nome: String, pacote: String) {
        let i = try await instalados()
        if let a = Self.app(s) { guard let p = a.pacotes.first(where: i.contains) else { throw ErroTV.recusou("\(a.nome) não está instalado na TV") }; return (a.nome, p) }
        let q = normal(s).replacingOccurrences(of: " ", with: ""), v = q.count > 2 ? i.filter { $0.replacingOccurrences(of: ".", with: "").lowercased().contains(q) }.sorted() : []
        guard v.count == 1 else { throw ErroTV.recusou(v.isEmpty ? "Não achei \(s) entre os apps da TV" : "Mais de um app da TV combina com \(s)") }; return (s, v[0])
    }
    private func abrir(_ s: String) async throws -> String {
        let (nome, p) = try await achar(s)
        if telas[p] == nil { for c in ["LEANBACK_LAUNCHER", "LAUNCHER"] where telas[p] == nil { telas[p] = try await rodar("cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.\(c) \(p) | tail -n 1").split(separator: "\n").last.map(String.init).flatMap { $0.hasPrefix(p + "/") ? $0 : nil } } }
        guard let t = telas[p] else { throw ErroTV.recusou("\(nome) não tem uma tela para abrir") }; try await iniciar("-n " + Self.aspas(t)); return nome
    }
    private func iniciar(_ a: String) async throws { let r = try await rodar("am start " + a); if r.contains("Error") || r.contains("Exception") || r.contains("unable to resolve") { telas = [:]; tem = nil; throw ErroTV.recusou("A TV não abriu") } }
    private func buscar(_ s: String) async throws {
        if let m = s.firstMatch(of: #/(?i)^(.+?)\s+(?:em|no|na)\s+you ?tube$/#) { // os links https são ignorados pelo YouTube da TV; este é o endereço do app
            let q = String(m.1).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""; try await iniciar("-a android.intent.action.VIEW -d \(Self.aspas("youtube://search?query=" + q)) \(try await achar("youtube").pacote)"); return
        }
        // Busca geral: início, aba Pesquisar à esquerda, desce ao teclado, digita e atravessa as 6 colunas até a sugestão, que é o próprio texto.
        let t = Self.ascii(s); guard !t.isEmpty else { throw ErroTV.naoEntendi(s) }
        try await rodar("input keyevent 3; sleep 2; input keyevent 21; sleep 1; input keyevent 20; sleep 0.3; input text \(Self.aspas(t.replacingOccurrences(of: " ", with: "%s"))); sleep 1; for i in $(seq 6); do input keyevent 22 & sleep 0.35; done; wait", limite: 40)
        guard try await emFoco().lowercased().contains(t.lowercased()) else { throw ErroTV.recusou("Tentei buscar \(s), mas a tela da TV não ficou como eu esperava") } // nunca aperta OK às cegas
        try await apertar("ok")
    }
    static func ascii(_ s: String) -> String { String(s.folding(options: .diacriticInsensitive, locale: nil).unicodeScalars.filter { (32..<127).contains($0.value) }.map(Character.init)).trimmingCharacters(in: .whitespaces) }
    static func aspas(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    public func volume(_ mudar: [String: Any]? = nil) async throws -> (nivel: Int, mudo: Bool) {
        if daMarca, conexao?.som == nil {
            if let l = mudar?["level"] as? Double { let n = Int((l * 100).rounded()); try await comMarca { try await $0.porVolume(n) } }; if let m = mudar?["muted"] as? Bool { try await comMarca { try await $0.mudo(m) } }
            return try await comMarca { try await $0.volume() }
        }
        guard let s = conexao?.som else { throw conexao == nil ? ErroTV.semConexao : .semSom }
        do { return try await Cast.volume(s.ip, mudar) } catch is CancellationError { throw CancellationError() } catch {
            guard let a = await Radar.achar(s.id, .cast), a.ip != s.ip else { throw ErroTV.recusou("\(s.nome) não respondeu ao volume. Ele está ligado?") }; conexao?.som?.ip = a.ip; return try await Cast.volume(a.ip, mudar)
        }
    }

    // MARK: ensaio
    /// As outras marcas, sem TV: o código da Google TV, o certificado, as mensagens e as respostas.
    public static func provaDasMarcas() -> [(Bool, String)] {
        var r: [(Bool, String)] = []; func ver(_ b: Bool, _ s: String) { r.append((b, "TV: " + s)) }
        let hex = { (d: Data) in d.map { String(format: "%02x", $0) }.joined() }, quadro = { (d: Data) in hex(Proto.v(d.count) + d) }
        ver(quadro(Proto.n(1, 2) + Proto.n(2, 200) + Proto.d(10, Proto.t(1, "atvremote") + Proto.t(2, "Paraquedas"))) == "1e080210c80152170a0961747672656d6f7465120a50617261717565646173", "o pedido de conexão da Google TV sai igual ao da referência")
        ver(quadro(Proto.d(10, Proto.n(1, 164) + Proto.n(2, 3))) == "07520508a4011003" && quadro(Proto.d(90, Proto.t(1, "netflix://"))) == "0fd2050c0a0a6e6574666c69783a2f2f", "tecla e app da Google TV saem iguais aos da referência")
        let l = Proto.ler(Proto.d(50, Proto.n(6, 100) + Proto.n(7, 23) + Proto.n(8, 1))).dentro(50); ver(l?.n[7] == 23 && l?.n[6] == 100 && l?.n[8] == 1, "lê o volume da Google TV")
        if let a = try? ChaveTV.nova().chave, let b = try? ChaveTV.nova().chave, let pa = SecKeyCopyPublicKey(a), let pb = SecKeyCopyPublicKey(b), let d = try? Identidade.certificado(a), let c = SecCertificateCreateWithData(nil, d as CFData) {
            ver(SecIdentityCreate(nil, c, a) != nil && SecCertificateCopyKey(c).flatMap { Identidade.numeros($0)?.n } == Identidade.numeros(pa)?.n, "o macOS aceita o certificado que ele cria")
            let certos = (0..<256).filter { TVGoogle.segredo(String(format: "%02X", $0) + "B2C3", meu: pa, dela: pb) != nil }; ver(certos.count == 1 && TVGoogle.segredo("12", meu: pa, dela: pb) == nil && TVGoogle.segredo("zzzzzz", meu: pa, dela: pb) == nil, "código digitado errado é percebido antes de ir para a TV")
        } else { ver(false, "certificado da Google TV") }
        ver(Http.ler(Data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n4\r\nabcd\r\n2\r\nef\r\n0\r\n\r\n".utf8), fim: false)?.texto == "abcdef" && Http.ler(Data("HTTP/1.1 200 OK\r\nContent-Length: 9\r\n\r\nabc".utf8), fim: false) == nil, "lê a resposta da TV mesmo em pedaços")
        ver(TVPhilips.digest("Digest realm=\"testrealm@host.com\", qop=\"auth,auth-int\", nonce=\"dcd98b7102dd2f0e8b11d0f600bfb0c093\", opaque=\"5ccc069c403ebaf9f0171e9517f40e41\"", "GET", "/dir/index.html", "Mufasa", "Circle Of Life", cnonce: "0a4f113b").contains("response=\"6629fae49393a05397450978507c4ef1\""), "a senha da Philips confere com o exemplo da norma")
        ver(Despertador.pacote("01:23:45:67:89:ab")?.count == 102 && Despertador.pacote("0:1") == nil, "monta o pacote que acorda a TV")
        ver(Varredura.ler("HTTP/1.1 200 OK\r\nST: roku:ecp\r\nLOCATION: http://10.0.0.9:8060/\r\n\r\n")?.marca == .roku && Varredura.ler("HTTP/1.1 200 OK\r\nST: upnp:rootdevice\r\nLOCATION: http://10.0.0.9/\r\n\r\n") == nil, "reconhece a marca e ignora quem não é TV")
        return r
    }
    public func nula() async throws { try await comTV { try await $0.teclado().tecla("keyevent 0") } }
    public static func compras(_ s: String) -> Bool { compra(s) }
    /// n × (-1/n) = -1 e 2⁴⁰⁹⁶ mod n menor que n; e a TV aceitaria a assinatura.
    public static func provaDaChave() -> Bool {
        guard let c = try? ChaveTV.nova(), let p = try? c.publica(), p.count == 524, let pub = SecKeyCopyPublicKey(c.chave) else { return false }
        func w(_ i: Int) -> UInt32 { p.subdata(in: i * 4..<i * 4 + 4).enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) } }
        let d = Data((0..<20).map { UInt8($0) }); guard let a = try? c.assinar(d) else { return false }
        return w(0) == 64 && w(2) &* w(1) == .max && w(130) == 65537 && SecKeyVerifySignature(pub, .rsaSignatureDigestPKCS1v15SHA1, d as CFData, a as CFData, nil)
    }
    public static func provaDaMidia() -> Bool {
        let d = "Sessions Stack - have 2 sessions:\n  a\n    package=com.spotify.tv.android\n    active=true\n    state=PlaybackState {state=2, position=0}\n    metadata:size=3, description=Canção, Banda, null\n  b\n    package=com.google.android.youtube.tv\n    active=true\n    state=PlaybackState {state=PLAYING(3), position=9}\n    metadata: size=5, description=Vídeo, Canal, null\n"
        let t = tocando(d); return t?.pacote == "com.google.android.youtube.tv" && t?.titulo == "Vídeo, Canal" && t?.parado == false && tocando("package=a\n active=true\n state=PlaybackState {state=1}") == nil && tocando("") == nil
    }
    /// Para conferir com o adbkey.pub que o adb criou neste Mac.
    public static func publicaDaqui() throws -> String { try ChaveTV.daqui(FileManager.default.temporaryDirectory).publica().base64EncodedString() }

    // MARK: a frase inteira, sem ir ao Claude
    /// Pedido que termina ou começa citando a TV e não deixa dúvida: "abre a Netflix na TV", "volume da TV em 10". O resto o Claude decide.
    public static func atalho(_ fala: String) -> Decisao? {
        if querFoto(fala) { return Decisao(confianca: 100, acao: "tv", alvo: "foto") }
        var t = " " + normal(fala) + " "; guard !fala.contains("?"), t.count < 90, let m = t.firstMatch(of: #/ (?:(?:n?d?[ao]|em|pra|pela) )?(?:minha )?(?:fire ?tv|televisao|tv) /#) else { return nil }
        t.replaceSubrange(m.range, with: " "); guard !t.contains(" tv "), !t.contains(" apple ") else { return nil }
        t = t.trimmingCharacters(in: .whitespaces); for x in ["por favor", "ai", "agora", "pra mim"] where t.hasSuffix(" " + x) { t = String(t.dropLast(x.count + 1)) }
        for x in ["por favor ", "pode "] where t.hasPrefix(x) { t = String(t.dropFirst(x.count)) }
        func d(_ a: String) -> Decisao { Decisao(confianca: 100, acao: "tv", alvo: a) }
        if let m = t.wholeMatch(of: #/(?:(?:coloc|poe|ponh|bot|deix|mud|abaix|aument|diminu|sob)\w* )?(?:o )?(?:volume|som) (?:em|para|pra|no|a) (\d{1,3})/#), let n = Int(m.1), n <= 100 { return d("volume \(n)") }
        if t.wholeMatch(of: #/(?:aument|sob)\w* (?:o )?(?:volume|som)/#) != nil { return d("volume mais 2") }
        if t.wholeMatch(of: #/(?:abaix|diminu|baix)\w* (?:o )?(?:volume|som)/#) != nil { return d("volume menos 2") }
        if let m = t.wholeMatch(of: #/(?:abr[aei]r?|coloc\w*|entr\w*) (?:n?[oa] )?(.+)/#), let a = app(String(m.1)) { return d("abrir \(a.nome)") }
        if let m = t.wholeMatch(of: #/(paus\w*|desliga\w*|liga\w*|volt\w*|continu\w*|silenci\w*)/#) { let v = String(m.1); for (p, c) in [("paus", "pause"), ("desliga", "desligar"), ("liga", "ligar"), ("volt", "voltar"), ("continu", "play"), ("silenci", "mudo sim")] where v.hasPrefix(p) { return d(c) } }
        return nil
    }
    /// Gerado por ferramentas/foto.py.
    static let lente = "ZGV4CjAzNQAOrMn2Rqf7Udf4LLjuDZg9YF+IYXiKp7NMBAAAcAAAAHhWNBIAAAAAAAAAALgDAAAbAAAAcAAAAA8AAADcAAAABQAAABgBAAACAAAAVAEAAAYAAABkAQAAAQAAAJQBAACYAgAAtAEAADYCAAA+AgAAQQIAAEUCAABLAgAAUwIAAFoCAACEAgAAnwIAALgCAADXAgAA7wIAAAYDAAAbAwAALwMAAEMDAABXAwAAWgMAAF4DAABhAwAAZwMAAHwDAACGAwAAjQMAAJMDAACYAwAAogMAAAEAAAAEAAAABgAAAAcAAAAIAAAACQAAAAoAAAALAAAADAAAAA0AAAAOAAAADwAAABAAAAASAAAAFAAAAAIAAAAAAAAAEAIAAAUAAAADAAAAGAIAABAAAAAMAAAAAAAAABEAAAAMAAAAJAIAABMAAAANAAAALAIAAAIAAgADAAAACwAHABgAAAABAAMAFwAAAAMABAAVAAAABAACAAAAAAAFAAEAGgAAAAcAAgAWAAAACAAAABkAAAABAAAAAQAAAAkAAAAAAAAA/////wAAAACuAwAAAAAAAAYAAQAEAAAAAAAAACUAAAAiAAQAcBACAAAAEgRGAQUEcRAFAAEACgESFEYCBQRxEAUAAgAKAhIDcUADABAyDABiAQAAEwJQAGIDAQBuQAEAEDJuEAQAAwAOAAAAAQAAAAoAAAAEAAAABAAAAAAAAAABAAAADgAAAAMAAAACAAAABgAGPGluaXQ+AAFJAAJJTAAESlBFRwAGTEZvdG87AAVMTElJSQAoTGFuZHJvaWQvZ3JhcGhpY3MvQml0bWFwJENvbXByZXNzRm9ybWF0OwAZTGFuZHJvaWQvZ3JhcGhpY3MvQml0bWFwOwAXTGFuZHJvaWQvZ3JhcGhpY3MvUmVjdDsAHUxhbmRyb2lkL3ZpZXcvU3VyZmFjZUNvbnRyb2w7ABZMamF2YS9pby9PdXRwdXRTdHJlYW07ABVMamF2YS9pby9QcmludFN0cmVhbTsAE0xqYXZhL2xhbmcvSW50ZWdlcjsAEkxqYXZhL2xhbmcvT2JqZWN0OwASTGphdmEvbGFuZy9TdHJpbmc7ABJMamF2YS9sYW5nL1N5c3RlbTsAAVYAAlZMAAFaAARaTElMABNbTGphdmEvbGFuZy9TdHJpbmc7AAhjb21wcmVzcwAFZmx1c2gABG1haW4AA291dAAIcGFyc2VJbnQACnNjcmVlbnNob3QAAAABAAAJtAMAAAwAAAAAAAAAAQAAAAAAAAABAAAAGwAAAHAAAAACAAAADwAAANwAAAADAAAABQAAABgBAAAEAAAAAgAAAFQBAAAFAAAABgAAAGQBAAAGAAAAAQAAAJQBAAABIAAAAQAAALQBAAABEAAABAAAABACAAACIAAAGwAAADYCAAAAIAAAAQAAAK4DAAAAEAAAAQAAALgDAAA="
    /// Gerado por ferramentas/teclado.py, onde está o que ele faz.
    static let teclado = "ZGV4CjAzNQC0ko22dXrOpmY8x2C90aV5Py/Vqh9UIk/4AwAAcAAAAHhWNBIAAAAAAAAAAGQDAAAXAAAAcAAAAAwAAADMAAAABgAAAPwAAAACAAAARAEAAAcAAABUAQAAAQAAAIwBAABMAgAArAEAAB4CAAAhAgAAKQIAACwCAAAwAgAAPgIAAGICAAB8AgAAkwIAALACAADHAgAA2QIAAO0CAAABAwAAFQMAABgDAAAcAwAAMQMAADUDAAA7AwAAQAMAAEkDAABTAwAABAAAAAUAAAAGAAAABwAAAAgAAAAJAAAACgAAAAsAAAAMAAAADQAAAA4AAAAQAAAAAgAAAAgAAAAAAAAADwAAAAoAAAAAAgAADwAAAAoAAAAIAgAADwAAAAoAAAAQAgAADwAAAAoAAAAYAgAAAwAAAAsAAAAQAgAACQADABEAAAAJAAUAEwAAAAAABAASAAAAAQAEABIAAAACAAIAAQAAAAIAAAAVAAAABAABAAEAAAAFAAMAFAAAAAgABQAWAAAAAAAAAAEAAAAHAAAAAAAAAP////8AAAAAWgMAAAAAAAAFAAEAAgAAAAAAAAAiAAAAYgEAACICBABwIAQAEgAiAAIAcCACACAAGgMAAG4QAwAAAAwBOAEPAG4gBgAxAAwCcRABAAIAYgIBAG4gBQASACjuDgABAAAAAwAAAAEAAAAGAAAAAQAAAAgAAAABAAAACwABIAAGPGluaXQ+AAFMAAJMTAAMTFBhcmFxdWVkYXM7ACJMY29tL2FuZHJvaWQvY29tbWFuZHMvaW5wdXQvSW5wdXQ7ABhMamF2YS9pby9CdWZmZXJlZFJlYWRlcjsAFUxqYXZhL2lvL0lucHV0U3RyZWFtOwAbTGphdmEvaW8vSW5wdXRTdHJlYW1SZWFkZXI7ABVMamF2YS9pby9QcmludFN0cmVhbTsAEExqYXZhL2lvL1JlYWRlcjsAEkxqYXZhL2xhbmcvT2JqZWN0OwASTGphdmEvbGFuZy9TdHJpbmc7ABJMamF2YS9sYW5nL1N5c3RlbTsAAVYAAlZMABNbTGphdmEvbGFuZy9TdHJpbmc7AAJpbgAEbWFpbgADb3V0AAdwcmludGxuAAhyZWFkTGluZQAFc3BsaXQAAAABAAAJrAMAAAwAAAAAAAAAAQAAAAAAAAABAAAAFwAAAHAAAAACAAAADAAAAMwAAAADAAAABgAAAPwAAAAEAAAAAgAAAEQBAAAFAAAABwAAAFQBAAAGAAAAAQAAAIwBAAABIAAAAQAAAKwBAAABEAAABAAAAAACAAACIAAAFwAAAB4CAAAAIAAAAQAAAFoDAAAAEAAAAQAAAGQDAAA="
}
