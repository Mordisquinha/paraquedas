import AppKit
import AVFoundation
import SwiftUI
import Nucleo

/// Tudo de que ele precisa neste Mac, na ordem em que é pedido. A Gravação de Tela fica por último: o macOS só a aplica depois de reabrir o app.
enum Permissao: String, CaseIterable, Identifiable {
    case claude, idioma, microfone, som, camera, pastas, acessibilidade, tela
    var id: String { rawValue }
    var nome: String { switch self { case .claude: "Claude"; case .idioma: "Português no ditado"; case .microfone: "Microfone"; case .som: "Som do Mac"; case .camera: "Câmera"; case .pastas: "Mesa, Documentos e Downloads"; case .acessibilidade: "Acessibilidade"; case .tela: "Gravação de Tela" } }
    var motivo: String { switch self {
        case .claude: "É quem entende e faz, com a sua conta."
        case .idioma: "A Apple baixa uma vez. A transcrição acontece neste Mac."
        case .microfone: "Para ouvir você."
        case .som: "Para separar a sua voz da dos outros e registrar quem falou nas ligações."
        case .camera: "Só abre com “olha isso”, com os efeitos da câmera ou com os gestos."
        case .pastas: "Para trabalhar nos seus arquivos e projetos."
        case .acessibilidade: "Para clicar e digitar por você."
        case .tela: "Para ver a janela em que você está." } }
    var icone: String { switch self { case .claude: "sparkles"; case .idioma: "character.bubble"; case .microfone: "mic"; case .som: "speaker.wave.2"; case .camera: "camera"; case .pastas: "folder"; case .acessibilidade: "cursorarrow.click"; case .tela: "rectangle.dashed" } }
    /// Sem estas ele não funciona; as outras só tiram uma função.
    var essencial: Bool { ![.som, .camera, .pastas].contains(self) }
    /// Só o dono liga, na lista dos Ajustes do Sistema.
    var naLista: Bool { self == .acessibilidade || self == .tela }
}
enum Situacao: Equatable { case ok, falta, negada, semLogin, semCodigo }

/// O que o macOS responde. Separado para o autoteste passar por todos os casos sem pedir nada.
@MainActor struct Porteiro {
    var ver: (Permissao) async -> Situacao, pedir: (Permissao) async -> Void

    /// O macOS disse sim nesta execução, mesmo que a consulta ainda responda o que valia antes.
    private(set) static var somDado = false
    /// Falso enquanto a permissão não veio: abrir o som do Mac assim mesmo faria a pergunta e congelaria o app.
    static var podeAbrirSom: Bool { let s = somDoMac(); return somDado || s == nil || s == .ok }
    static func deVerdade() -> Porteiro {
        func midia(_ t: AVMediaType) -> Situacao { switch AVCaptureDevice.authorizationStatus(for: t) { case .authorized: .ok; case .notDetermined: .falta; default: .negada } }
        let d = UserDefaults.standard
        return Porteiro(ver: { p in
            switch p {
            case .claude: await claude()
            case .idioma: await Ouvido.idiomaPronto() ? .ok : .falta
            case .microfone: midia(.audio)
            case .camera: midia(.video)
            case .som: somDado ? .ok : somDoMac() ?? (d.bool(forKey: "somPedido") ? .ok : .falta)
            case .pastas: d.bool(forKey: "pastasPedidas") ? await lerPastas() ? .ok : .negada : .falta
            case .acessibilidade: AXIsProcessTrusted() ? .ok : .falta
            case .tela: CGPreflightScreenCaptureAccess() ? .ok : .falta
            }
        }, pedir: { p in
            switch p {
            case .claude:
                switch await claude() { case .ok: break
                case .semLogin: abrirLogin()
                case .semCodigo: if let a = appDoClaude { NSWorkspace.shared.open(a) }
                default: NSWorkspace.shared.open(URL(string: "https://claude.com/download")!) }
            case .idioma: do { try await Ouvido.baixarIdioma() } catch { NSLog("Idioma do ditado: \(error)") }
            case .microfone: if midia(.audio) == .negada { ajustes("Privacy_Microphone") } else { _ = await AVCaptureDevice.requestAccess(for: .audio) }
            case .camera: if midia(.video) == .negada { ajustes("Privacy_Camera") } else { _ = await AVCaptureDevice.requestAccess(for: .video) }
            case .som:
                if somDoMac() == .negada { ajustes("Privacy_AudioCapture"); return }
                // Nunca abrindo o som para ver se ele pergunta: isso congela o app inteiro até a janela do macOS ser respondida.
                if await pedirSom(limite: 120) == true { somDado = true }
                d.set(true, forKey: "somPedido")
            case .pastas: if d.bool(forKey: "pastasPedidas") { ajustes("Privacy_FilesAndFolders") } else { _ = await lerPastas(); d.set(true, forKey: "pastasPedidas") }
            // O pedido põe o Paraquedas na lista; a janela do macOS só aparece na primeira vez, por isso a lista abre junto.
            case .acessibilidade: AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary); if d.bool(forKey: "axPedida") { ajustes("Privacy_Accessibility") }; d.set(true, forKey: "axPedida")
            case .tela: CGRequestScreenCaptureAccess(); if d.bool(forKey: "telaPedida") { ajustes("Privacy_ScreenCapture") }; d.set(true, forKey: "telaPedida")
            }
        })
    }
    static func ajustes(_ painel: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(painel)")!) }
    /// A primeira leitura de cada pasta é o que faz o macOS perguntar. Só lista os nomes, e não guarda nada.
    private nonisolated static func lerPastas() async -> Bool {
        await Task.detached { ["Desktop", "Documents", "Downloads"].map { (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/" + $0)) != nil }.allSatisfy { $0 } }.value
    }
    /// O macOS não oferece consulta pública para esta permissão. Se a consulta interna sumir, vale o que já foi pedido.
    /// Pede do mesmo jeito que o macOS pede as outras: com resposta. Só abrir o som não garante que a pergunta apareça. `nil`: sem resposta a tempo, ou sem como pedir.
    static func pedirSom(limite: Double) async -> Bool? {
        typealias F = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void
        guard let h = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_LAZY), let s = dlsym(h, "TCCAccessRequest") else { return nil }
        let r = Resposta(); unsafeBitCast(s, to: F.self)("kTCCServiceAudioCapture" as CFString, nil) { v in Task { @MainActor in r.v = v } }
        let t = Date(); while r.v == nil, Date().timeIntervalSince(t) < limite, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }; return r.v
    }
    private final class Resposta { var v: Bool? }
    static func somDoMac() -> Situacao? {
        typealias F = @convention(c) (CFString, CFDictionary?) -> Int32
        guard let h = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_LAZY), let s = dlsym(h, "TCCAccessPreflight") else { return nil }
        switch unsafeBitCast(s, to: F.self)("kTCCServiceAudioCapture" as CFString, nil) { case 0: return .ok; case 1: return .negada; default: return .falta }
    }
    static func abrirLogin() {
        let t = "com.apple.Terminal", aberto = !NSRunningApplication.runningApplications(withBundleIdentifier: t).isEmpty
        guard let u = Cerebro.roteiroDeLogin(sair: !aberto), let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: t) else { return }
        NSWorkspace.shared.open([u], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
    static var appDoClaude: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") }
    static func claude() async -> Situacao { switch await Cerebro.situacao(app: appDoClaude != nil) { case .pronto: .ok; case .semLogin: .semLogin; case .semCodigo: .semCodigo; case .ausente: .falta } }
}

@MainActor final class Preparo: ObservableObject {
    @Published var estados: [Permissao: Situacao] = [:]
    @Published var atual: Permissao?
    /// O macOS está esperando uma resposta há um tempo: a janela dele pode estar escondida.
    @Published var demora = false
    /// A TV que já está conectada. É um extra: nunca segura a tela.
    @Published var tv: String?
    /// A extensão do Chrome: também é um extra.
    @Published var extensao = false
    @Published var instalando = false
    /// Aberto direto de Downloads, o macOS roda o app de um lugar provisório.
    let foraDoLugar: Bool
    private let porteiro: Porteiro, passo: Duration; private var pulou = false, pediuTela = false, trabalho: Task<Void, Never>?
    init(_ p: Porteiro, foraDoLugar: Bool = Bundle.main.bundlePath.contains("/AppTranslocation/"), passo: Duration = .milliseconds(700)) { porteiro = p; self.foraDoLugar = foraDoLugar; self.passo = passo }

    var faltam: [Permissao] { Permissao.allCases.filter { estados[$0] != .ok } }
    var pronto: Bool { !estados.isEmpty && faltam.isEmpty }
    var basta: Bool { !estados.isEmpty && !faltam.contains(where: \.essencial) }
    /// A Gravação de Tela foi pedida e este processo ainda não a enxerga: reabrir resolve.
    var reabrir: Bool { pediuTela && estados[.tela] != .ok }
    /// O Claude só é consultado até responder que está pronto: cada consulta abre um processo.
    func olhar() async { for p in Permissao.allCases where !(p == .claude && (estados[p] == .ok || atual == p)) { let s = await porteiro.ver(p); if estados[p] != s { estados[p] = s } } }

    /// Instalar o Claude é com a pessoa; entrar na conta já faz parte do "Permitir tudo".
    func tudo() { trabalho?.cancel(); trabalho = Task { for p in Permissao.allCases where estados[p] != .ok && (p != .claude || estados[p] == .semLogin) { await uma(p); if Task.isCancelled { return } }; atual = nil } }
    func so(_ p: Permissao) { trabalho?.cancel(); trabalho = Task { await uma(p); if !Task.isCancelled { atual = nil } } }
    func pular() { pulou = true }
    func parar() { trabalho?.cancel(); atual = nil }
    private final class Fim { var veio = false }
    private static let pergunta: Set<Permissao> = [.microfone, .som, .camera, .pastas]
    /// Uma por vez: a próxima só é pedida depois da resposta a esta, para as janelas do macOS não se empilharem.
    func uma(_ p: Permissao) async {
        atual = p; pulou = false; demora = false; defer { demora = false }
        // Nenhum pedido segura a tela: dá para pular qualquer um, mesmo que o macOS nunca responda.
        let fim = Fim(), t0 = Date(), pedido = Task { await porteiro.pedir(p); fim.veio = true }
        while !fim.veio, !pulou, !Task.isCancelled { try? await Task.sleep(for: min(passo, .milliseconds(100))); if !demora, Self.pergunta.contains(p), Date().timeIntervalSince(t0) > 5 { demora = true } }
        if !fim.veio { pedido.cancel() }; if Task.isCancelled { return }; if p == .tela { pediuTela = true }
        estados[p] = await porteiro.ver(p)
        while p.naLista || p == .claude, estados[p] != .ok, !pulou, !Task.isCancelled { try? await Task.sleep(for: p == .claude ? passo * 4 : passo); estados[p] = await porteiro.ver(p) }
    }
}

struct VistaPreparo: View {
    @ObservedObject var e: Preparo
    var comecar: () -> Void = {}, reabrir: () -> Void = {}, conectarTV: () -> Void = {}, cadastrar: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(e.foraDoLugar ? "Leve para Aplicativos primeiro" : e.pronto ? "Tudo pronto" : "Permita uma vez e comece a falar").font(.system(size: 26, weight: .semibold, design: .serif))
                if !e.foraDoLugar { Text(e.pronto ? "Ele não precisa pedir mais nada para trabalhar." : "O macOS pergunta uma por uma. As duas últimas você liga numa lista.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.68)).fixedSize(horizontal: false, vertical: true) }
            }.accessibilityElement(children: .combine)
            if e.foraDoLugar { Text("Feche, arraste o Paraquedas para a pasta Aplicativos e abra de lá. Aberto daqui, o macOS o roda de um lugar provisório e as permissões se perdem.").font(.system(size: 13)).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Tinta.coral.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            if !e.foraDoLugar {
            VStack(spacing: 0) { ForEach(Permissao.allCases) { p in linha(p); if p != .tela { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 50) } } }
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            // Extras: nunca seguram a tela. Enquanto a extensão é cadastrada, o passo a passo toma o lugar dos dois.
            VStack(spacing: 0) {
                if e.instalando, !e.extensao { PassoExtensao(instalando: true, agir: cadastrar).padding(12) }
                else {
                    extra("puzzlepiece.extension", e.extensao ? "O Paraquedas já está no Chrome" : "Leve o Paraquedas ao Chrome", e.extensao ? "Nas ligações, escolha a câmera Paraquedas." : Extensao.chrome == nil ? "Opcional. Precisa do Chrome, que não achei neste Mac." : "Opcional. A extensão leva os efeitos dele às ligações.", e.extensao, Extensao.chrome == nil ? "Baixar o Chrome" : "Cadastrar", cadastrar)
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 50)
                    extra("tv", e.tv == nil ? "Tem uma TV conectada? Controle falando" : "Sua TV já obedece", e.tv == nil ? "Opcional. Dá para conectar depois, pelo menu." : "Diga “abre a Netflix na TV”.", e.tv != nil, "Conectar", conectarTV)
                }
            }.background(LinearGradient(colors: [Tinta.lilas.opacity(0.24), Tinta.lilas.opacity(0.07)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("Ele faz o que você pede, e Esc interrompe. Projetos viram chats no app do Claude e ficam na sua conta; dá para desligar em Ajustes.\nO áudio não sai deste Mac. O texto do que o microfone capta vai ao Claude enquanto ele ouve, e a imagem da janela vai junto dos pedidos.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if !e.pronto, !e.foraDoLugar { botao(e.basta ? "Começar sem o resto" : "Agora não", false, comecar) }
                Spacer()
                if e.foraDoLugar { botao("Fechar", true) { NSApp.terminate(nil) } }
                else if e.pronto { botao("Começar", true, comecar) }
                else if e.reabrir { botao("Já liguei, reabrir", true, reabrir) }
                else if e.atual != nil { botao("Pular", false) { e.pular() }; ProgressView().controlSize(.small) }
                else { botao("Permitir tudo", true) { e.tudo() }.disabled(e.estados.isEmpty) }
            }
        }
        .padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 20).frame(width: 540).foregroundStyle(.white).tint(Tinta.lilas)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
    }
    private func extra(_ icone: String, _ t: String, _ sub: String, _ feito: Bool, _ acao: String, _ f: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icone).font(.system(size: 15)).foregroundStyle(Tinta.lilas).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.system(size: 14)); Text(sub).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)) }.frame(maxWidth: .infinity, alignment: .leading)
            if feito { Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Tinta.lilas).accessibilityLabel("Pronto") } else { Button(acao, action: f).accessibilityLabel("\(acao): \(t)") }
        }.padding(.horizontal, 14).padding(.vertical, 7)
    }
    private func linha(_ p: Permissao) -> some View {
        let s = e.estados[p], agora = e.atual == p
        return HStack(spacing: 12) {
            Image(systemName: p.icone).font(.system(size: 15)).foregroundStyle(Tinta.lilas).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.nome).font(.system(size: 14, weight: agora ? .semibold : .regular))
                Text(aviso(p, s) ?? p.motivo).font(.system(size: 12)).foregroundStyle(aviso(p, s) == nil ? .white.opacity(0.62) : Tinta.nevoa).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if s == .ok { Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Tinta.lilas).accessibilityLabel("Pronto") }
            else if agora, !p.naLista, p != .claude { ProgressView().controlSize(.small) }
            else if s != nil { Button(rotulo(p, s)) { e.so(p) }.accessibilityLabel("\(p.nome): \(rotulo(p, s))") }
        }.padding(.horizontal, 14).padding(.vertical, 6)
    }
    private static let administrador: Bool = { var g = [gid_t](repeating: 0, count: 64); let n = getgroups(64, &g); return n <= 0 || g.prefix(Int(n)).contains(80) }()
    private func rotulo(_ p: Permissao, _ s: Situacao?) -> String { switch (p, s) { case (.claude, .semLogin): "Entrar"; case (.claude, .semCodigo): "Abrir Claude"; case (.claude, _): "Baixar"; case (.idioma, _): "Baixar"; case (_, .negada): "Abrir Ajustes"; default: "Permitir" } }
    private func aviso(_ p: Permissao, _ s: Situacao?) -> String? {
        switch (p, s) {
        case (_, .ok), (_, nil): nil
        case (.claude, .semLogin): "Falta entrar na sua conta."
        case (.claude, .semCodigo): "O app está aqui. Abra a aba Code nele e comece um chat."
        case (.claude, _): "Não achei neste Mac, e sem ele não funciona. Baixe e entre."
        case (_, _) where e.atual == p && e.demora: "Responda à janela do macOS. Ela pode estar atrás das outras. Se não achar, clique em Pular."
        case (.tela, _) where e.reabrir: "Ligou o Paraquedas na lista? Reabra para valer."
        case (_, _) where e.atual == p && p.naLista: "Ligue o Paraquedas na lista dos Ajustes do Sistema." + (Self.administrador ? "" : " Esta conta não é administradora: o macOS pede a senha de quem administra o Mac.")
        case (_, .negada): "Foi recusada. Só dá para ligar nos Ajustes do Sistema."
        default: nil }
    }
    private func botao(_ t: String, _ forte: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(forte ? .black : .white).padding(.horizontal, 18).frame(height: 34).background(forte ? AnyShapeStyle(Tinta.lilas) : AnyShapeStyle(.white.opacity(0.12)), in: Capsule()) }.buttonStyle(.plain)
    }
}

@MainActor final class JanelaPreparo: NSObject, NSWindowDelegate {
    private var janela: NSWindow?, e: Preparo?, vigia: Task<Void, Never>?, fim: () -> Void = {}
    var aberta: Bool { janela?.isVisible == true }
    var aoTV: () -> Void = {}, bando: Bando?
    func abrir(_ e: Preparo, sozinha: Bool = false, _ fim: @escaping () -> Void) {
        if aberta { NSApp.activate(ignoringOtherApps: true); janela?.makeKeyAndOrderFront(nil); return }
        self.e = e; self.fim = fim
        e.extensao = bando?.extensao ?? false
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 540, height: 700), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Preparar o Paraquedas"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true
        encaixar(VistaPreparo(e: e, comecar: { [weak self] in self?.janela?.close() }, reabrir: { Self.reabrir() }, conectarTV: { [weak self] in self?.aoTV() }, cadastrar: { [weak self] in self?.bando?.instalar(); self?.e?.instalando = self?.bando?.instalando ?? false }), em: w); w.center(); janela = w
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        // Quem liga na lista dos Ajustes volta e já vê a marca, sem apertar nada; e a janela volta para a frente.
        vigia = Task { [weak self] in var antes = 99
            while !Task.isCancelled { await e.olhar(); if let x = self?.bando?.extensao, x != e.extensao { e.extensao = x; e.instalando = false }; if e.tv != Televisao.uma.conexao?.tv.nome { e.tv = Televisao.uma.conexao?.tv.nome }; let n = e.faltam.count; if n < antes, antes != 99, self?.janela?.isKeyWindow == false, NSApp.keyWindow == nil { NSApp.activate(ignoringOtherApps: true) }; antes = n
                if sozinha, e.pronto { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { self?.janela?.close() }; return }
                try? await Task.sleep(for: .seconds(e.estados[.claude] == .ok ? 2 : 4)) } }
    }
    func windowWillClose(_ n: Notification) { vigia?.cancel(); e?.parar(); janela?.contentView = nil; e = nil; fim() }
    static func reabrir() { guard (try? Reabertura.agendar(Bundle.main.bundleURL)) != nil else { return }; NSApp.terminate(nil) }
}
