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
    private var pagina: WKWebView?, calado = false, anexos: [Anexo] = [], folga: Task<Void, Never>?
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
        let w = janela ?? criar(); janela = w; discreta = false; w.alphaValue = 1; w.ignoresMouseEvents = false; w.orderFrontRegardless(); if chave { NSApp.activate(ignoringOtherApps: true); w.makeKey() }; folga?.cancel(); ligar()
    }
    private var discreta = false
    /// A página só desenha o campo de mensagem quando está à vista. Para enviar sem mostrar nada, a janela fica transparente e deixa o clique passar.
    private func prepararDiscreta() {
        guard !aberto else { return }; let w = janela ?? criar(); janela = w; discreta = true; w.alphaValue = 0.02; w.ignoresMouseEvents = true; w.orderFrontRegardless()
    }
    private func ligar() {
        guard vigia == nil else { return }
        vigia = Task { [weak self] in while !Task.isCancelled { await Task { await self?.passo() }.value; try? await Task.sleep(for: .milliseconds(400)) } }
    }
    func esconder() { vigia?.cancel(); vigia = nil; espera = nil; acabou(.falhou); janela?.orderOut(nil); soltar(600) }
    /// Escondida, a página ocupa memória à toa: depois de um tempo ela é descartada, se a pessoa não deixou um texto no campo.
    var carregada: Bool { pagina != nil }
    func soltar(_ s: Double) {
        // Com arquivos, a página fica ativa mais um pouco: o envio continua depois que o campo esvazia.
        folga?.cancel(); folga = Task { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled, discreta { janela?.orderOut(nil); discreta = false }; guard !Task.isCancelled, !aberto, espera == nil, let p = pagina else { return }; if await js("return !!(t&&ler(t))") as? Bool == true { return }
            guard !Task.isCancelled, !aberto, espera == nil else { return }; janela?.contentView = nil; janela = nil; p.stopLoading(); pagina = nil; estado = .abrindo }
    }
    func windowWillClose(_ n: Notification) { if n.object as? NSWindow === janela { esconder() } else { popups.removeAll { $0 === n.object as? NSWindow } } }
    var aberto: Bool { janela?.isVisible == true && !discreta }
    /// Escreve e envia. Volta quando a página aceitou, ou com o que falta.
    func levar(_ t: String) async -> (texto: String, bem: Bool) {
        for _ in 0..<150 where calado { try? await Task.sleep(for: .milliseconds(100)) } // o envio silencioso termina antes
        let n = Self.nome; guard espera == nil else { return ("Ainda estou passando o pedido anterior ao \(n)", false) }
        mostrar(); espera = t; desde = Date(); let f = await withCheckedContinuation { c in depois = { c.resume(returning: $0) } }
        switch f { case .enviado: return ("Passei para o \(n)", true); case .entrar: return ("Entre na sua conta do Muse, no painel, e eu envio em seguida", true); case .rascunho: return ("Há um texto seu no campo do \(n). Envie ou apague, e eu continuo", true); case .falhou: return ("Não consegui enviar ao \(n). Veja o painel", false) }
    }
    /// O mesmo, sem mostrar nada. Se a pessoa não entrou na conta ou deixou um texto no campo, desiste e tenta outra hora.
    func levarCalado(_ t: String, _ a: [Anexo] = []) async -> Bool {
        guard espera == nil, !calado else { return false }; calado = true; anexos = a; folga?.cancel(); prepararDiscreta(); espera = t; desde = Date(); ligar()
        let f = await withCheckedContinuation { c in depois = { c.resume(returning: $0) } }; anexos = []; if f != .enviado { espera = nil; estado = .abrindo }; calado = false
        if !aberto { vigia?.cancel(); vigia = nil; if a.isEmpty || f != .enviado { janela?.orderOut(nil); discreta = false; soltar(60) } else { soltar(300) } }; return f == .enviado
    }

    // MARK: o histórico, sozinho
    static let intervalo = 3 * 3600.0
    static var aPar: Bool { get { UserDefaults.standard.bool(forKey: "museAPar") } set { UserDefaults.standard.set(newValue, forKey: "museAPar") } }
    /// As imagens e os áudios dos pedidos; e, à parte, as ligações e o que se falou por perto.
    static var midia: Bool { get { UserDefaults.standard.bool(forKey: "museMidia") } set { UserDefaults.standard.set(newValue, forKey: "museMidia") } }
    static var tudo: Bool { get { UserDefaults.standard.bool(forKey: "museTudo") } set { UserDefaults.standard.set(newValue, forKey: "museTudo") } }
    private var tentou = Date.distantPast
    static var telaPresa: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] != nil || CGDisplayIsAsleep(CGMainDisplayID()) != 0 }
    /// De três em três horas, só o que é novo. Na primeira vez, os últimos sete dias, em partes, uma a cada dez minutos.
    func porAPar(_ d: UserDefaults = .standard, agora: Date = Date(), diario pasta: URL? = nil) async {
        guard agora.timeIntervalSince(tentou) > 600, agora >= (d.object(forKey: "museProximo") as? Date ?? .distantPast) else { return }
        let inicio = agora.addingTimeInterval(-7 * 86400), r = historico(), h = Muse.novidades(r, desde: d.object(forKey: "museAte") as? Date ?? inicio); var p: PacoteMuse?
        if let pasta, d.bool(forKey: "museMidia") { let de = d.object(forKey: "museMidiaAte") as? Date ?? inicio, tudo = d.bool(forKey: "museTudo"); p = await Task.detached(priority: .utility) { try? PacoteMuse.montar(pasta, desde: de, agora: agora, tudo: tudo, pedidos: r) }.value }
        guard h != nil || p != nil, !Self.telaPresa else { return }; tentou = agora; // bloqueada, a página não funciona: espera
        var t = h?.texto ?? Muse.semTexto, a: [Anexo] = []
        if let p { t += "\n\nAnexos: \(p.resumo). O zip traz tudo, com a hora e a descrição de cada arquivo em indice.txt."; a = p.soltas.map { Anexo(nome: $0.nome, tipo: "image/jpeg", dados: $0.dados) } + [Anexo(nome: "Paraquedas \(Diario.chave(p.ate)).zip", tipo: "application/zip", dados: p.zip)] }
        let bem = await levarCalado(t, a); Logger(subsystem: "local.piloto.macos", category: "muse").notice("histórico: \(h?.quantos ?? 0, privacy: .public) pedidos, \(p?.imagens ?? 0, privacy: .public) imagens, \(p?.audios ?? 0, privacy: .public) áudios, \(p?.barrados ?? 0, privacy: .public) barrados, \((p?.zip.count ?? 0) / 1_000_000, privacy: .public) MB, foi=\(bem, privacy: .public), fim=\(self.ultimoFim, privacy: .public), resta=\(h?.resta == true || p?.resta == true, privacy: .public)")
        if !bem, p != nil { // o anexo não passou: o texto não espera por ele. Os arquivos voltam em dez minutos e, se seguir falhando, cada vez mais espaçado, até uma hora
            if let h, await levarCalado(h.texto) { d.set(h.ate, forKey: "museAte") }; let n = d.integer(forKey: "museFalhas") + 1; d.set(n, forKey: "museFalhas"); d.set(agora.addingTimeInterval(min(3600, 600 * Double(n))), forKey: "museProximo"); return
        }
        guard bem else { return }; d.removeObject(forKey: "museFalhas"); if let h { d.set(h.ate, forKey: "museAte") }; if let p { d.set(p.ate, forKey: "museMidiaAte") }; d.set(agora.addingTimeInterval(h?.resta == true || p?.resta == true ? 600 : Self.intervalo), forKey: "museProximo")
    }

    func mandarHistorico() { guard let h = Muse.historico(historico()) else { return }; Task { if await levar(h.texto).bem { historicoFoi = true } } }
    /// Como terminou o último envio: vai no registro, para saber por que falhou.
    private var ultimoFim = ""
    private func acabou(_ f: Fim) { ultimoFim = "\(f)"; let d = depois; depois = nil; d?(f) }

    private func criar() -> NSPanel {
        let w = PainelDigitavel(contentRect: .init(x: 0, y: 0, width: 400, height: 640), styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.web = web; w.title = "Muse"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isFloatingPanel = true; w.hidesOnDeactivate = false; w.isReleasedWhenClosed = false; w.becomesKeyOnlyIfNeeded = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; w.appearance = NSAppearance(named: .darkAqua); w.backgroundColor = NSColor(Tinta.fundo); w.minSize = .init(width: 360, height: 420); w.delegate = self
        for b in [NSWindow.ButtonType.miniaturizeButton, .zoomButton, .closeButton] { w.standardWindowButton(b)?.isHidden = true }
        w.contentView = NSHostingView(rootView: VistaMuseAqui(e: self)); w.setContentSize(.init(width: 400, height: 640))
        if let t = NSScreen.main?.visibleFrame { w.setFrameOrigin(.init(x: t.maxX - 416, y: t.minY + 16)) }; return w
    }

    /// Só olha se existe um campo de mensagem e o que há nele; o texto das conversas nunca é pedido.
    private static let procurar = "const fichas=()=>[...document.querySelectorAll('button')].filter(e=>e.getClientRects().length&&/^(remover|remove|quitar|eliminar)\\b.*(anexo|attachment|file|adjunto)/i.test(e.getAttribute('aria-label')||''));const c=[...document.querySelectorAll('textarea,[contenteditable=true],[contenteditable=plaintext-only]')].filter(e=>e.getClientRects().length&&!e.disabled&&!e.readOnly);const t=c[c.length-1];const ler=e=>('value' in e?e.value:e.innerText).trim();"
    private func js(_ s: String, _ a: [String: Any] = [:]) async -> Any? { (try? await web.callAsyncJavaScript(Self.procurar + s, arguments: a, contentWorld: .defaultClient)) ?? nil }
    struct Anexo: Sendable { var nome: String, tipo: String, dados: Data }
    /// Entrega os arquivos ao campo de anexo da página, como se a pessoa os tivesse escolhido.
    private func anexar(_ v: [Anexo]) async -> Bool {
        await js("const i=[...document.querySelectorAll('input[type=file]')].filter(e=>!e.disabled).pop();if(!i)return false;const d=new DataTransfer();for(const a of arquivos){const b=atob(a.dados),u=new Uint8Array(b.length);for(let k=0;k<b.length;k++)u[k]=b.charCodeAt(k);d.items.add(new File([u],a.nome,{type:a.tipo}))}i.files=d.files;i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));return true", ["arquivos": v.map { ["nome": $0.nome, "tipo": $0.tipo, "dados": $0.dados.base64EncodedString()] }]) as? Bool == true
    }
    private func limparAnexos() async { _ = await js("for(let k=0;k<20&&fichas().length;k++){fichas()[0].click();await new Promise(r=>setTimeout(r,60))}") }
    private func passo() async {
        guard !ocupado else { return }; ocupado = true; defer { ocupado = false }; let passou = Date().timeIntervalSince(desde)
        if espera != nil, passou > 600 { espera = nil; mudar(.aviso("O pedido esperou demais e eu desisti dele")); return }
        guard naCasa, await js("return !!t") as? Bool == true else { let jaEntrou = guardar && UserDefaults.standard.bool(forKey: "museEntrou"); if calado ? passou > 25 : passou > 12 || !jaEntrou && !web.isLoading { if case .aviso = estado, espera == nil { return }; mudar(.entrar); if espera != nil { acabou(.entrar) } }; return }
        if guardar, !UserDefaults.standard.bool(forKey: "museEntrou") { UserDefaults.standard.set(true, forKey: "museEntrou") }
        guard let p = espera else { if case .aviso = estado { return }; mudar(.pronto); return }
        // Com um rascunho da pessoa no campo, espera: nunca escreve por cima.
        let r = await js("return ler(t)||fichas().length?'rascunho':'livre'") as? String
        if r == "rascunho" { mudar(.aviso("Envie ou apague o seu texto, e eu continuo")); acabou(.rascunho); return }
        espera = nil; let va = anexos; anexos = []; var pronto = r == "livre"
        if pronto, !va.isEmpty { // só segue quando todos os arquivos aparecem no campo
            pronto = await anexar(va); var k = 0; while pronto, k < 60, await js("return fichas().length") as? Int != va.count { k += 1; try? await Task.sleep(for: .milliseconds(250)) }; if k == 60 { pronto = false; await limparAnexos() }
        }
        if pronto { pronto = await js("t.focus();document.execCommand('insertText',false,texto);return !!ler(t)", ["texto": p]) as? Bool == true }
        guard pronto else { mudar(.aviso("Não consegui escrever no campo")); acabou(.falhou); return }
        mudar(.escrevendo); try? await Task.sleep(for: .milliseconds(200))
        _ = await js("t.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true}))")
        for i in 0..<(va.isEmpty ? 20 : 300) { try? await Task.sleep(for: .milliseconds(100))
            if i % 12 == 11 { _ = await js("const b=[...document.querySelectorAll('button')].filter(e=>e.getClientRects().length&&!e.disabled&&/^(enviar|send)\\b/i.test(e.getAttribute('aria-label')||'')).pop();if(b&&ler(t))b.click()") } // se o Enter não bastou
            if await js("return !t||!ler(t)&&!fichas().length") as? Bool == true { ultimoEnvio = Date().timeIntervalSince(desde); Logger(subsystem: "local.piloto.macos", category: "muse").notice("enviado em \(self.ultimoEnvio!, privacy: .public) s"); mudar(.pronto); acabou(.enviado); return } }
        if calado { await limparAnexos(); _ = await js("if(t){t.focus();document.execCommand('selectAll');document.execCommand('delete')}") } // o campo estava vazio: só sai o que eu escrevi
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
/// Um painel que aceita digitação e os atalhos de uma página: recarregar, voltar e aumentar o texto.
final class PainelDigitavel: NSPanel {
    override var canBecomeKey: Bool { true }
    weak var web: WKWebView?
    @objc func reler(_ s: Any?) { web?.reload() }
    @objc func voltar(_ s: Any?) { web?.goBack() }
    @objc func avancar(_ s: Any?) { web?.goForward() }
    @objc func maior(_ s: Any?) { if let web { web.pageZoom = min(2, web.pageZoom + 0.1) } }
    @objc func menor(_ s: Any?) { if let web { web.pageZoom = max(0.6, web.pageZoom - 0.1) } }
    @objc func normal(_ s: Any?) { web?.pageZoom = 1 }
}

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
    let pd = FileManager.default.temporaryDirectory.appendingPathComponent("muse-teste-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: pd) }; try? diarioDeMentira(pd, h)
    func dentro(_ p: PacoteMuse?) -> Set<String> { guard let p else { return [] }; let z = pd.appendingPathComponent("z.zip"); try? p.zip.write(to: z); let q = Process(), o = Pipe(); q.executableURL = URL(fileURLWithPath: "/usr/bin/zipinfo"); q.arguments = ["-1", z.path]; q.standardOutput = o; try? q.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); q.waitUntilExit(); return Set(String(decoding: d, as: UTF8.self).split(separator: "\n").filter { !$0.hasSuffix("/") }.map { String($0.split(separator: "/").last ?? "") }) }
    let pr = [Registro(em: h.addingTimeInterval(3), pedido: "abre a planilha", resultado: "Abri", feito: true)], antes = h.addingTimeInterval(-10), cedo = h.addingTimeInterval(600), tarde = h.addingTimeInterval(8000)
    let so = try? PacoteMuse.montar(pd, desde: antes, agora: tarde, tudo: false, pedidos: pr), tudo = try? PacoteMuse.montar(pd, desde: antes, agora: tarde, tudo: true, pedidos: pr), ja = try? PacoteMuse.montar(pd, desde: antes, agora: cedo, tudo: true, pedidos: pr)
    ver(dentro(so) == ["indice.txt", "pedido.jpg", "foto.jpg", "video.mp4", "pedido.m4a"], "Muse: sem ligar o resto, só vão os arquivos dos pedidos: \(dentro(so).sorted())")
    ver(dentro(tudo) == ["indice.txt", "pedido.jpg", "foto.jpg", "video.mp4", "pedido.m4a", "solta.jpg", "ligacao.m4a", "perto.m4a", "depois.jpg"], "Muse: senha, documento e imagem que ninguém leu não vão: \(dentro(tudo).sorted())")
    ver(ja.map { !dentro($0).contains("depois.jpg") && $0.ate < h.addingTimeInterval(120) } == true, "Muse: imagem ainda não lida espera, e nada passa na frente dela")
    var de = antes, juntos: [String] = [], np = 0; while let x = try? PacoteMuse.montar(pd, desde: de, agora: tarde, tudo: true, pedidos: pr, limite: 4500), np < 20 { juntos += dentro(x).filter { $0 != "indice.txt" }; de = x.ate; np += 1; if !x.resta { break } }
    ver(juntos.count == 8 && Set(juntos).count == 8 && np > 2, "Muse: em \(np) partes, cada arquivo vai uma vez só")
    let n = "local.piloto.ensaio.muse", d = UserDefaults(suiteName: n)!; defer { d.removePersistentDomain(forName: n) }; d.set(true, forKey: "museLigado"); d.set("Aurora", forKey: "museNome"); MuseAqui.limparPonte(d)
    ver(d.object(forKey: "museLigado") == nil && d.string(forKey: "museNome") == "Aurora", "Muse: a configuração antiga sai, e o nome fica")
}
