import AppKit
import WebKit
import Nucleo

struct ErroDados: LocalizedError { let errorDescription: String? }

/// Os dados soltos na tela: uma camada transparente por cima de tudo, que deixa o clique passar.
/// A página é o projeto "Rolador de dados" (ferramentas/dados.py): física, sorteio, sons e dragão rodam nela, sem internet.
@MainActor final class MesaDados: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    struct Lance { let dados: [(lados: Int, n: Int)], soma: Int, faixa: Int, titulo: String, frase: String }
    private(set) var ultima: Mao?, ultimaVez = Date.distantPast
    private var janela: NSPanel?, pagina: WKWebView?, pronta = false, fim: CheckedContinuation<Lance, Error>?
    private var sumir: Task<Void, Never>?, largar: Task<Void, Never>?, vez = 0
    /// Rolou sem desenho: "de novo" continua valendo.
    func lembrar(_ m: Mao) { ultima = m; ultimaVez = Date() }
    var recente: Bool { Date().timeIntervalSince(ultimaVez) < 180 }

    /// Carrega a página enquanto a frase ainda está vindo. Parada, ela some da memória depois de cinco minutos.
    func aquecer() {
        largar?.cancel(); largar = Task { try? await Task.sleep(for: .seconds(300)); if !Task.isCancelled { soltar() } }
        guard pagina == nil, let u = Bundle.main.url(forResource: "dados", withExtension: "html") ?? recursoSolto("dados.html") else { return }
        let c = WKWebViewConfiguration(); c.mediaTypesRequiringUserActionForPlayback = []; c.websiteDataStore = .nonPersistent(); c.userContentController.add(self, name: "dados")
        let quadro = NSScreen.main?.frame ?? .init(x: 0, y: 0, width: 1440, height: 900)
        let p = WKWebView(frame: .init(origin: .zero, size: quadro.size), configuration: c); p.setValue(false, forKey: "drawsBackground"); p.navigationDelegate = self
        let j = NSPanel(contentRect: quadro, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        j.level = .init(NSWindow.Level.statusBar.rawValue - 1); j.isOpaque = false; j.backgroundColor = .clear; j.hasShadow = false; j.ignoresMouseEvents = true; j.hidesOnDeactivate = false
        j.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; j.sharingType = .readOnly; j.isReleasedWhenClosed = false; j.contentView = p
        j.setAccessibilityElement(false)
        janela = j; pagina = p; pronta = false
        p.loadFileURL(u, allowingReadAccessTo: u.deletingLastPathComponent())
    }
    private func soltar() { guard fim == nil else { return }; pagina?.configuration.userContentController.removeAllScriptMessageHandlers(); janela?.orderOut(nil); janela?.contentView = nil; janela = nil; pagina = nil; pronta = false }

    func rolar(_ mao: Mao, mudo: Bool) async throws -> Lance {
        fim?.resume(throwing: CancellationError()); fim = nil; aquecer(); sumir?.cancel(); vez += 1; let v = vez
        guard let pagina, let janela else { throw ErroDados(errorDescription: "Os dados não vieram nesta instalação") }
        for _ in 0..<160 where !pronta { try await Task.sleep(for: .milliseconds(50)) }
        guard pronta else { soltar(); throw ErroDados(errorDescription: "Os dados não abriram. Peça de novo") }
        if let t = NSScreen.main?.frame, janela.frame != t { janela.setFrame(t, display: true) }
        if ProcessInfo.processInfo.environment["PILOTO_MUDO"] != nil { janela.alphaValue = 0.01 } // ensaio sem aparecer na tela
        janela.orderFrontRegardless(); ultima = mao; ultimaVez = Date()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { k in
                fim = k
                let q = Dictionary(uniqueKeysWithValues: mao.qtd.map { ("\($0.key)", $0.value) })
                Task {
                    // um lance que ainda estivesse no ar termina antes; o resultado dele já não interessa
                    for _ in 0..<80 { let foi: Bool?; do { foi = try await pagina.callAsyncJavaScript("document.body.classList.remove('indo');document.documentElement.className='aqui';return Jogo.lancar(mao,modo,mudo)", arguments: ["mao": q, "modo": mao.modo.rawValue, "mudo": mudo], contentWorld: .page) as? Bool } catch { if v == vez { falhar("Os dados não rolaram: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error.localizedDescription)") }; return }; if foi == true || v != vez { break }; try? await Task.sleep(for: .milliseconds(100)) }
                    try? await Task.sleep(for: .seconds(14)); if v == vez, fim != nil { if CommandLine.arguments.contains("dados") { print("visível:", janela.occlusionState.contains(.visible), (try? await pagina.evaluateJavaScript("document.visibilityState+' lance='+!!Jogo.lance+' t='+performance.now()+' dados='+Jogo.est.dados.length")) ?? "", await medidas()) }; falhar("Os dados não pararam. Peça de novo") }
                }
            }
        } onCancel: { Task { @MainActor in if v == self.vez { self.fim?.resume(throwing: CancellationError()); self.fim = nil; self.esconder() } } }
    }
    /// Ensaio: o que está na camada agora, com fundo transparente.
    func retrato(_ u: URL) async {
        guard let pagina, let s = try? await pagina.callAsyncJavaScript("return await new Promise(r=>requestAnimationFrame(()=>r(Cena.tela.toDataURL('image/png'))))", contentWorld: .page) as? String, let d = Data(base64Encoded: String(s.dropFirst(22))) else { return }
        try? d.write(to: u)
    }
    func medidas() async -> String {
        (try? await pagina?.callAsyncJavaScript("const t0=performance.now();let n=0;await new Promise(r=>{const f=()=>{n++;performance.now()-t0>2000?r():requestAnimationFrame(f)};f()});return Math.round(n/2)+' quadros/s, tela '+Cena.tela.width+'x'+Cena.tela.height+', som '+(Som.mesaViva?Som.mesaViva.ctx.state:'nenhum')", contentWorld: .page) as? String) ?? "sem página"
    }
    /// Ensaio: a força de cada um dos seis sons, medida antes do botão de mudo, sem tocar no alto-falante.
    func sons() async -> String {
        (try? await pagina?.callAsyncJavaScript("const m=Som.mesaViva;if(!m)return 'sem som';Som.calar(true);const a=m.ctx.createAnalyser(),b=new Float32Array(a.fftSize=2048),r=[];m.entrada.connect(a);for(let i=0;i<6;i++){Som.FAIXAS[i](m,m.entrada,m.ctx.currentTime+.03,2);let p=0;const t=performance.now();while(performance.now()-t<900){a.getFloatTimeDomainData(b);for(const x of b)p=Math.max(p,Math.abs(x));await new Promise(k=>setTimeout(k,15))}r.push(p.toFixed(2));await new Promise(k=>setTimeout(k,1500))}const z=m.saida.gain.value;Som.calar(false);const v=m.saida.gain.value;Som.calar(true);return r.join(' ')+' | mudo '+z+' | ligado '+v.toFixed(2)", contentWorld: .page) as? String) ?? "sem página"
    }
    private func falhar(_ s: String) { fim?.resume(throwing: ErroDados(errorDescription: s)); fim = nil; esconder(); soltar() }
    /// Somem aos poucos. `apos`: quanto tempo o resultado fica à vista.
    func esconder(apos s: Double = 0) {
        sumir?.cancel(); guard janela?.isVisible == true else { return }
        sumir = Task {
            if s > 0 { try? await Task.sleep(for: .seconds(s)) }; guard !Task.isCancelled else { return }
            _ = try? await pagina?.evaluateJavaScript("document.documentElement.className='indo';Som.calar(true);1")
            try? await Task.sleep(for: .milliseconds(650)); if !Task.isCancelled { janela?.orderOut(nil) }
        }
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let o = m.body as? [String: Any] else { return }
        if o["pronto"] != nil { pronta = true; return }
        guard let ds = o["dados"] as? [[String: Any]], let k = fim else { return }; fim = nil; ultimaVez = Date()
        k.resume(returning: Lance(dados: ds.compactMap { d in (d["lados"] as? Int).flatMap { l in (d["n"] as? Int).map { (l, $0) } } }, soma: o["soma"] as? Int ?? 0, faixa: o["faixa"] as? Int ?? 2, titulo: o["titulo"] as? String ?? "", frase: o["frase"] as? String ?? ""))
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { falhar("Os dados caíram da mesa. Peça de novo") }
    // A página é uma só e vem de dentro do app: não abre mais nada.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy { a.request.url?.isFileURL == true ? .allow : .cancel }
}
