import AppKit
import os
import Security
import SwiftUI
import WebKit
import Nucleo

/// O Muse dentro do Paraquedas: a página oficial num painel ao lado, com a conta da própria pessoa.
/// O Paraquedas só escreve no campo de mensagem, como um ditado. Não lê a conversa, não guarda a senha e não mexe na página.
@MainActor final class MuseAqui: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    enum Estado: Equatable { case abrindo, entrar, pronto, escrevendo, aviso(String) }
    enum Fim { case enviado, entrar, rascunho, falhou }
    @Published private(set) var estado = Estado.abrindo
    /// O que espera a pessoa entrar na conta. Some se ela esconder o painel ou demorar: nada sai depois, sem ela esperar.
    @Published private(set) var espera: String?
    @Published private(set) var historicoFoi = false
    let casa: URL, historico: () -> [Registro]
    /// Só no ensaio: a barra que faz as vezes da voz.
    var ensaio = false
    private let guardar: Bool
    private var janela: NSPanel?, vigia: Task<Void, Never>?, popups: [NSWindow] = [], desde = Date(), depois: ((Fim) -> Void)?, ocupado = false
    /// Quanto levou do pedido até a página aceitar a mensagem.
    private(set) var ultimoEnvio: Double?
    /// A página só é carregada quando alguém usa o Muse.
    var web: WKWebView { if let pagina { return pagina }; let w = carregar(); pagina = w; return w }
    private var pagina: WKWebView?, calado = false, folga: Task<Void, Never>?
    private func carregar() -> WKWebView {
        let c = WKWebViewConfiguration(); c.websiteDataStore = guardar ? .default() : .nonPersistent(); let w = WKWebView(frame: .init(x: 0, y: 0, width: 388, height: 590), configuration: c)
        w.navigationDelegate = self; w.uiDelegate = self; w.underPageBackgroundColor = NSColor(Tinta.fundo); w.load(URLRequest(url: casa)); return w
    }
    init(casa: URL = URL(string: "https://muse.ai/")!, guardar: Bool = true, historico: @escaping () -> [Registro] = { [] }) { self.casa = casa; self.guardar = guardar; self.historico = historico; super.init() }

    /// Como a pessoa chama o Muse dela.
    static var nome: String { UserDefaults.standard.string(forKey: "museNome").flatMap { $0.isEmpty ? nil : $0 } ?? "Muse" }
    /// A 0.44 levava os pedidos por um servidor próprio. As chaves e os ajustes dele não servem para mais nada.
    static func limparPonte(_ d: UserDefaults = .standard) {
        guard d.object(forKey: "museLigado") != nil || d.object(forKey: "museRelay") != nil else { return }
        ["museLigado", "museRelay", "museEmail", "museConta", "museJanela", "museEventos", "museResumo"].forEach(d.removeObject)
        if d === UserDefaults.standard { SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: "local.piloto.macos.ponte"] as CFDictionary); SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: "local.piloto.macos.ponte"] as CFDictionary) }
    }

    func mostrar(chave: Bool = false) {
        let w = janela ?? criar(); janela = w; w.orderFrontRegardless(); if chave { NSApp.activate(ignoringOtherApps: true); w.makeKey() }; folga?.cancel(); ligar()
    }
    private func ligar() {
        guard vigia == nil else { return }
        vigia = Task { [weak self] in while !Task.isCancelled { await Task { await self?.passo() }.value; try? await Task.sleep(for: .milliseconds(400)) } }
    }
    func esconder() { vigia?.cancel(); vigia = nil; espera = nil; acabou(.falhou); janela?.orderOut(nil); soltar(600) }
    /// Escondida, a página ocupa memória à toa: depois de um tempo ela é descartada, se a pessoa não deixou um texto no campo.
    var carregada: Bool { pagina != nil }
    func soltar(_ s: Double) {
        folga?.cancel(); folga = Task { try? await Task.sleep(for: .seconds(s)); guard !Task.isCancelled, !aberto, espera == nil, let p = pagina else { return }; if await js("return !!(t&&ler(t))") as? Bool == true { return }
            guard !Task.isCancelled, !aberto, espera == nil else { return }; janela?.contentView = nil; janela = nil; p.stopLoading(); pagina = nil; estado = .abrindo }
    }
    func windowWillClose(_ n: Notification) { if n.object as? NSWindow === janela { esconder() } else { popups.removeAll { $0 === n.object as? NSWindow } } }
    var aberto: Bool { janela?.isVisible == true }
    /// Escreve e envia. Volta quando a página aceitou, ou com o que falta.
    func levar(_ t: String) async -> (texto: String, bem: Bool) {
        for _ in 0..<150 where calado { try? await Task.sleep(for: .milliseconds(100)) } // o envio silencioso termina antes
        let n = Self.nome; guard espera == nil else { return ("Ainda estou passando o pedido anterior ao \(n)", false) }
        mostrar(); espera = t; desde = Date(); let f = await withCheckedContinuation { c in depois = { c.resume(returning: $0) } }
        switch f { case .enviado: return ("Passei para o \(n)", true); case .entrar: return ("Entre na sua conta do Muse, no painel, e eu envio em seguida", true); case .rascunho: return ("Há um texto seu no campo do \(n). Envie ou apague, e eu continuo", true); case .falhou: return ("Não consegui enviar ao \(n). Veja o painel", false) }
    }
    /// O mesmo, sem mostrar nada. Se a pessoa não entrou na conta ou deixou um texto no campo, desiste e tenta outra hora.
    func levarCalado(_ t: String) async -> Bool {
        guard espera == nil, !calado else { return false }; calado = true; folga?.cancel(); _ = web; espera = t; desde = Date(); ligar()
        let f = await withCheckedContinuation { c in depois = { c.resume(returning: $0) } }; if f != .enviado { espera = nil; estado = .abrindo }; calado = false
        if !aberto { vigia?.cancel(); vigia = nil; soltar(60) }; return f == .enviado
    }

    // MARK: o histórico, sozinho
    static let intervalo = 3 * 3600.0
    static var aPar: Bool { get { UserDefaults.standard.bool(forKey: "museAPar") } set { UserDefaults.standard.set(newValue, forKey: "museAPar") } }
    private var tentou = Date.distantPast
    /// De três em três horas, só o que é novo. Na primeira vez, os últimos sete dias, em partes, uma a cada dez minutos.
    func porAPar(_ d: UserDefaults = .standard, agora: Date = Date()) async {
        guard agora.timeIntervalSince(tentou) > 600, agora >= (d.object(forKey: "museProximo") as? Date ?? .distantPast) else { return }
        guard let h = Muse.novidades(historico(), desde: d.object(forKey: "museAte") as? Date ?? agora.addingTimeInterval(-7 * 86400)) else { return }
        tentou = agora; let bem = await levarCalado(h.texto); Logger(subsystem: "local.piloto.macos", category: "muse").notice("histórico: \(h.quantos, privacy: .public) pedidos, foi=\(bem, privacy: .public), resta=\(h.resta, privacy: .public)")
        guard bem else { return }; d.set(h.ate, forKey: "museAte"); d.set(agora.addingTimeInterval(h.resta ? 600 : Self.intervalo), forKey: "museProximo")
    }

    func mandarHistorico() { guard let h = Muse.historico(historico()) else { return }; Task { if await levar(h.texto).bem { historicoFoi = true } } }
    private func acabou(_ f: Fim) { let d = depois; depois = nil; d?(f) }

    private func criar() -> NSPanel {
        let w = PainelDigitavel(contentRect: .init(x: 0, y: 0, width: 400, height: 640), styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Muse"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isFloatingPanel = true; w.hidesOnDeactivate = false; w.isReleasedWhenClosed = false; w.becomesKeyOnlyIfNeeded = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; w.appearance = NSAppearance(named: .darkAqua); w.backgroundColor = NSColor(Tinta.fundo); w.minSize = .init(width: 360, height: 420); w.delegate = self
        for b in [NSWindow.ButtonType.miniaturizeButton, .zoomButton, .closeButton] { w.standardWindowButton(b)?.isHidden = true }
        w.contentView = NSHostingView(rootView: VistaMuseAqui(e: self)); w.setContentSize(.init(width: 400, height: 640))
        if let t = NSScreen.main?.visibleFrame { w.setFrameOrigin(.init(x: t.maxX - 416, y: t.minY + 16)) }; return w
    }

    /// Só olha se existe um campo de mensagem e o que há nele; o texto das conversas nunca é pedido.
    private static let procurar = "const c=[...document.querySelectorAll('textarea,[contenteditable=true],[contenteditable=plaintext-only]')].filter(e=>e.getClientRects().length&&!e.disabled&&!e.readOnly);const t=c[c.length-1];const ler=e=>('value' in e?e.value:e.innerText).trim();"
    private func js(_ s: String, _ a: [String: Any] = [:]) async -> Any? { (try? await web.callAsyncJavaScript(Self.procurar + s, arguments: a, contentWorld: .defaultClient)) ?? nil }
    private func passo() async {
        guard !ocupado else { return }; ocupado = true; defer { ocupado = false }; let passou = Date().timeIntervalSince(desde)
        if espera != nil, passou > 600 { espera = nil; mudar(.aviso("O pedido esperou demais e eu desisti dele")); return }
        guard naCasa, await js("return !!t") as? Bool == true else { let jaEntrou = guardar && UserDefaults.standard.bool(forKey: "museEntrou"); if calado ? passou > 25 : passou > 12 || !jaEntrou && !web.isLoading { if case .aviso = estado, espera == nil { return }; mudar(.entrar); if espera != nil { acabou(.entrar) } }; return }
        if guardar, !UserDefaults.standard.bool(forKey: "museEntrou") { UserDefaults.standard.set(true, forKey: "museEntrou") }
        guard let p = espera else { if case .aviso = estado { return }; mudar(.pronto); return }
        // Com um rascunho da pessoa no campo, espera: nunca escreve por cima.
        let r = await js("if(ler(t))return 'rascunho';t.focus();document.execCommand('insertText',false,texto);return ler(t)?'escrito':'nada'", ["texto": p]) as? String
        if r == "rascunho" { mudar(.aviso("Envie ou apague o seu texto, e eu continuo")); acabou(.rascunho); return }
        espera = nil; guard r == "escrito" else { mudar(.aviso("Não consegui escrever no campo")); acabou(.falhou); return }
        mudar(.escrevendo); try? await Task.sleep(for: .milliseconds(200))
        _ = await js("t.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}))")
        for _ in 0..<20 { try? await Task.sleep(for: .milliseconds(100)); if await js("return !t||!ler(t)") as? Bool == true { ultimoEnvio = Date().timeIntervalSince(desde); Logger(subsystem: "local.piloto.macos", category: "muse").notice("enviado em \(self.ultimoEnvio!, privacy: .public) s"); mudar(.pronto); acabou(.enviado); return } }
        if calado { _ = await js("if(t){t.focus();document.execCommand('selectAll');document.execCommand('delete')}") } // o campo estava vazio: só sai o que eu escrevi
        mudar(.aviso("Escrevi o pedido. Aperte Enter para enviar")); acabou(.falhou)
    }
    private func mudar(_ e: Estado) { if estado != e { estado = e } }
    private var naCasa: Bool { web.url?.host() == casa.host() }

    // MARK: navegação. As páginas de entrar ficam aqui; o resto abre no navegador da pessoa.
    private static let daMeta = ["muse.ai", "meta.ai", "meta.com", "facebook.com", "instagram.com", "fbcdn.net", "whatsapp.com"]
    private func nossa(_ u: URL) -> Bool { guard let h = u.host(), ["http", "https"].contains(u.scheme ?? "") else { return u.scheme == "about" || u.scheme == "blob" || u.isFileURL }; return h == casa.host() || Self.daMeta.contains { h == $0 || h.hasSuffix("." + $0) } }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = a.request.url, a.targetFrame?.isMainFrame != false, !nossa(u) else { return .allow }
        if a.navigationType == .linkActivated, ["http", "https", "mailto"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u); return .cancel }; return ["http", "https"].contains(u.scheme ?? "") ? .allow : .cancel
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        guard let u = a.request.url else { return nil }; if !nossa(u), a.navigationType == .linkActivated { NSWorkspace.shared.open(u); return nil }
        let v = WKWebView(frame: .init(x: 0, y: 0, width: 480, height: 640), configuration: c); v.uiDelegate = self; v.navigationDelegate = self
        let j = NSWindow(contentRect: v.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false); j.title = u.host() ?? "Entrar"; j.isReleasedWhenClosed = false; j.level = .floating; j.contentView = v; j.center(); j.makeKeyAndOrderFront(nil); popups.append(j); return v
    }
    func webViewDidClose(_ w: WKWebView) { popups.removeAll { if $0.contentView === w { $0.close(); return true }; return false } }
    func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo) async -> [URL]? { let o = NSOpenPanel(); o.allowsMultipleSelection = p.allowsMultipleSelection; o.canChooseDirectories = p.allowsDirectories; return o.runModal() == .OK ? o.urls : nil }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { if (e as NSError).code != NSURLErrorCancelled { mudar(.aviso("O Muse não abriu. Confira a internet")) } }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
}
private final class PainelDigitavel: NSPanel { override var canBecomeKey: Bool { true } }

private struct Pagina: NSViewRepresentable { let web: WKWebView; func makeNSView(context: Context) -> WKWebView { web }; func updateNSView(_ v: WKWebView, context: Context) {} }

struct VistaMuseAqui: View {
    @ObservedObject var e: MuseAqui
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(cor).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(linha).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if e.estado == .pronto, !e.historicoFoi, !MuseAqui.aPar || e.ensaio, let n = Muse.historico(e.historico())?.quantos { botao("clock.arrow.circlepath", "Enviar o histórico de hoje: \(n) \(n == 1 ? "pedido" : "pedidos"), só em texto") { e.mandarHistorico() } }
                botao("safari", "Abrir no navegador") { NSWorkspace.shared.open(e.web.url ?? e.casa) }
                botao("minus", "Esconder") { e.esconder() }
            }.padding(.horizontal, 14).frame(height: 44).background(Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()))
            Pagina(web: e.web).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.horizontal, 6).padding(.bottom, 6)
            if e.ensaio { BarraDeEnsaio(e: e) }
        }
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.5)).clipped() }.ignoresSafeArea().frame(minWidth: 360, minHeight: 420)
    }
    private var cor: Color { switch e.estado { case .pronto: Tinta.nevoa; case .aviso: Tinta.coral; case .entrar: Tinta.orquidea; default: Tinta.lilas } }
    private var linha: String { switch e.estado {
        case .abrindo: "Abrindo o Muse"
        case .entrar: e.espera == nil ? "Entre na sua conta uma vez" : "Entre, e eu envio o seu pedido"
        case .pronto: MuseAqui.nome
        case .escrevendo: "Passando o seu pedido"
        case .aviso(let t): t } }
    private func botao(_ i: String, _ nome: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: i).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8)).frame(width: 26, height: 26).background(.white.opacity(0.1), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(nome).help(nome) }
}
/// No app isto é a sua voz; no ensaio você digita para experimentar.
private struct BarraDeEnsaio: View {
    let e: MuseAqui
    @State private var fala = ""
    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $fala, prompt: Text("O que você pediria por voz").foregroundStyle(.white.opacity(0.55))).textFieldStyle(.plain).font(.system(size: 13)).foregroundStyle(.white).onSubmit(pedir).accessibilityLabel("O que você pediria por voz")
                .padding(.horizontal, 12).frame(height: 32).background(.white.opacity(0.08), in: Capsule())
            Button(action: pedir) { Text("Pedir").font(.system(size: 12, weight: .semibold)).foregroundStyle(fala.isEmpty ? .white.opacity(0.6) : .black).padding(.horizontal, 14).frame(height: 32).background(fala.isEmpty ? AnyShapeStyle(.white.opacity(0.12)) : AnyShapeStyle(Tinta.lilas), in: Capsule()) }.buttonStyle(.plain).disabled(fala.isEmpty)
        }.padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 12)
    }
    private func pedir() { let t = fala.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; Task { _ = await e.levar(t) }; fala = "" }
}

@MainActor func testarMuse(_ ver: (Bool, String) -> Void) {
    ver(["pede pra Aurora reservar uma mesa", "fala pro Muse comprar os ingressos", "manda o histórico de hoje pro Muse", "pro meu Muse: pede pro Muse"].allSatisfy { Muse.citado($0, "Aurora") } && !["abre o Muse", "manda um oi pra Bia", "o Muse é bom"].contains { Muse.citado($0, "Aurora") }, "Muse: sabe quando é com ele")
    ver(["abre o Muse", "mostra a Aurora", "abre o painel do Muse"].allSatisfy { Muse.querPainel($0, "Aurora", temApp: false) } && Muse.querPainel("mostra o painel do Muse", "Muse", temApp: true) && !Muse.querPainel("abre o Muse", "Muse", temApp: true) && !Muse.querPainel("abre o Muse e pede pão", "Muse", temApp: false), "Muse: abrir mostra o app, se houver, ou o painel")
    let h = Date(timeIntervalSince1970: 1_800_000_000), ontem = h.addingTimeInterval(-86400)
    ver(Muse.historicoPedido("manda meu histórico de hoje pro Muse", agora: h) == h && Muse.historicoPedido("passa o histórico de ontem pro Muse", agora: h).map { Calendar.current.isDate($0, inSameDayAs: ontem) } == true && Muse.historicoPedido("pede pão pro Muse") == nil, "Muse: histórico de hoje ou de ontem")
    let r = [Registro(em: h, pedido: "abre a planilha", resultado: "Abri", feito: true), Registro(em: h, pedido: "minha senha é 4821", resultado: "Ok", feito: true), Registro(em: h, pedido: "(em segundo plano) x", resultado: "y", feito: true), Registro(em: ontem, pedido: "de ontem", resultado: "x", feito: false)], t = Muse.historico(r, dia: h)
    ver(t?.quantos == 1 && t?.texto.contains("planilha") == true && t?.texto.contains("4821") == false && Muse.historico(r, dia: ontem)?.texto.contains("Não deu certo") == true && Muse.historico([], dia: h) == nil, "Muse: o histórico é só do dia, sem senha")
    ver((Muse.historico((0..<400).map { Registro(em: h, pedido: "pedido \($0) " + String(repeating: "a", count: 300), resultado: "ok", feito: true) }, dia: h)?.texto.count ?? 99999) < 9600, "Muse: histórico grande é cortado, e ficam os últimos")
    let v = (0..<50).map { Registro(em: h.addingTimeInterval(Double($0) * 3600), pedido: "pedido \($0)", resultado: "ok", feito: true) } + [Registro(em: h, pedido: "pede pro Muse pão", resultado: "Passei para o Muse", feito: true)]
    var ate = h.addingTimeInterval(-1), vistos: [String] = [], partes = 0; while let x = Muse.novidades(v, desde: ate, limite: 600), partes < 50 { vistos += x.texto.split(separator: "\n").filter { $0.hasPrefix("- ") }.map(String.init); ate = x.ate; partes += 1; if !x.resta { break } }
    ver(vistos.count == 50 && Set(vistos.map { $0.components(separatedBy: "Pedi: ")[1] }).count == 50 && partes > 3 && Muse.novidades(v, desde: ate) == nil, "Muse: histórico em \(partes) partes, sem repetir nem perder, e sem o que já foi dito a ele")
    let n = "local.piloto.ensaio.muse", d = UserDefaults(suiteName: n)!; defer { d.removePersistentDomain(forName: n) }; d.set(true, forKey: "museLigado"); d.set("Aurora", forKey: "museNome"); MuseAqui.limparPonte(d)
    ver(d.object(forKey: "museLigado") == nil && d.string(forKey: "museNome") == "Aurora", "Muse: a configuração antiga sai, e o nome fica")
}
