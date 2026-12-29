import AppKit
import AVFoundation
import OSLog
import Nucleo

private let diario = Logger(subsystem: "local.piloto.macos", category: "uso") // só números, nunca o que foi dito

/// Barra de menus + visor. Começa em modo Observar: mostra o que faria, sem fazer.
@MainActor final class Painel: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var ouvido = Ouvido()
    private let outros = SinalDosOutros(), cerebro = Cerebro(prompt: promptDecisor()), agente = Agente(prompt: promptAgente(), modelo: modeloAgente()), dono = Dono(), fundo = Fundo(prompt: promptPesquisa, modelo: modeloAgente)
    private var sons: Sons?, ultimoDito: (dito: String, em: Date)?
    /// O que já foi feito enquanto o dono ainda falava.
    private var adiantado: (feito: Maos.Adianto, nota: String, em: Date)?
    private var tarefa: Task<Void, Never>?, resposta: CheckedContinuation<Bool, Never>?, exigeFrase = false, antesDaPergunta = "", ultimoFinal = true
    private var historico: [(texto: String, em: Date)] = [], ultimaAcao: Date?, parcial = "", espera: Task<Void, Never>?, geracao = 0
    private var ouvindo = false, agir = UserDefaults.standard.bool(forKey: "agir"), pendente: Decisao?
    private let visor = Visor(), anel = Anel(), memoria = Memoria(arquivoHistorico), janelaHistorico = JanelaHistorico(), diario_ = Diario(pastaDiario), voz = Voz(modelo: pastaVoz), gatilhos = Gatilhos(arquivoGatilhos), projetos = Projetos(arquivoProjetos, raiz: ProcessInfo.processInfo.environment["PILOTO_CASA"].map { URL(fileURLWithPath: $0 + "/registros") }, casa: ProcessInfo.processInfo.environment["PILOTO_CASA"] ?? NSHomeDirectory())
    private var emCurso: (fala: String, passos: [String], inicio: Date)?
    /// Ele terminou com uma pergunta; a próxima fala pode ser a resposta.
    private var duvida: (dito: String, em: Date)?
    private var esperandoResposta: Bool { duvida.map { Date().timeIntervalSince($0.em) < 60 } ?? false }
    private var sumir: Task<Void, Never>?

    static let versao = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    private let pidTeste = ProcessInfo.processInfo.environment["PILOTO_PID"].flatMap { pid_t($0) }
    private let roteiro = ProcessInfo.processInfo.environment["PILOTO_TESTE"]?.split(separator: "|").map(String.init)

    func applicationDidFinishLaunching(_ n: Notification) {
        Maos.prepararCatalogo()
        visor.aoAgir = { [weak self] in self?.confirmar() }; visor.aoParar = { [weak self] in self?.interromper() }; visor.aoEnviar = { [weak self] in self?.pedir($0) }
        Maos.aoClicar = { [weak self] in self?.visor.atravessar($0) }
        agente.aoMirar = { [weak self] ds, fica in self?.marcar(); self?.anel.marcar(ds, fica: fica) }
        agente.projetos = projetos; Task { await projetos.atualizar() }
        agente.gatilhos = gatilhos; gatilhos.aoMudar = { [weak self] in if self?.roteiro == nil { self?.menu(); self?.ouvirSons() } }
        agente.fundo = fundo; agente.vez = { [weak self] em in try await self?.darVez(em) ?? false }; agente.folga = passoAPasso ? 0.8 : 0
        fundo.aoMudar = { [weak self] in if self?.roteiro == nil { self?.menu() } }
        fundo.aoTerminar = { [weak self] i, t, bem in self?.chegouDoFundo(i, t, bem) }
        diario_.ligado = gravarTudo
        diario_.aoLigar = { [weak self] v in UserDefaults.standard.set(v, forKey: "gravarTudo"); self?.menu() }
        diario_.aoFalhar = { [weak self] s in diario.error("diario falhou"); self?.mostrar(s, dura: 10, fase: .erro) }
        janelaHistorico.aoApagar = { [weak self] in self?.duvida = nil }
        Testemunho.aoVer = { [weak self] tipo, d, app, t in
            self?.diario_.ver(tipo, d, app: app, titulo: t)
            if tipo == .camera, let i = NSImage(data: d) { self?.visor.e.foto = i; self?.visor.ajustar() } // o dono vê o que ele viu
        }
        if let roteiro { agir = true; Task { await ensaiar(roteiro) }; return }
        // Só um Piloto por vez: a versão que acabou de abrir encerra a anterior.
        for a in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "") where a.processIdentifier != getpid() {
            a.terminate(); Task { try? await Task.sleep(for: .seconds(2)); if !a.isTerminated { a.forceTerminate() } } }
        // Trocar de versão ou desligar o Mac encerra por sinal: fecha o áudio antes, para o arquivo não ficar cortado.
        signal(SIGTERM, SIG_IGN); let f = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main); f.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.diario_.fecharAudio(); self?.agente.encerrar() }; exit(0) }; f.resume(); fimPorSinal = f
        menu(); visor.recolher(ouvindo: false); alternar()
        if !Atalho.ligar({ [weak self] in self?.visor.escrever() }) { diario.notice("atalho de teclado ocupado") }
        if agir { agente.aquecer(); pedirPermissoes(); avisarFalta() }
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.keyCode == 53 { Task { @MainActor in self?.interromper() } } } // Esc
    }

    private var fimPorSinal: DispatchSourceSignal?
    func applicationWillTerminate(_ n: Notification) { diario_.fecharAudio() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { mostrar("Já estou aberto, versão \(Self.versao). Procure o paraquedas na barra de menus", dura: 5); return false }

    /// Passa frases pelo mesmo caminho da voz, sem abrir o microfone, e recusa toda confirmação.
    private func ensaiar(_ frases: [String]) async {
        ouvindo = true; await cerebro.aquecer(); agente.aquecer(); try? await Task.sleep(for: .seconds(1))
        for f in frases {
            let par = f.components(separatedBy: ">>"), cont = f.components(separatedBy: "++"), t0 = Date(); var dita = false; parcial = ""; marca = nil
            if f.hasPrefix("perg:") { // perg:[$]pergunta>>fala que já estava na transcrição>>resposta. "$" é pagamento
                let q = String(f.dropFirst(5)).components(separatedBy: ">>"), paga = q[0].hasPrefix("$"); parcial = q[1]; ultimoFinal = q[1].isEmpty
                let r = Task { await perguntar(Confirmacao(texto: q[0], envio: false, pagamento: paga)) }; try? await Task.sleep(for: .milliseconds(300))
                chegou(.init(texto: q[2], final: false)); try? await Task.sleep(for: .milliseconds(1200)); let abriu = resposta != nil; if abriu { responder(false) }
                print("» \(f) =>", abriu ? "sem resposta" : await r.value ? "FEZ" : "RECUSOU"); continue
            }
            if f.hasPrefix("som:") { // som:<vezes>: estalos seguidos, com 1,1 s entre eles
                for _ in 0..<(Int(f.dropFirst(4)) ?? 1) { ouviuSom("finger_snapping", 0.55); try? await Task.sleep(for: .milliseconds(1100)) }
                for _ in 0..<600 where tarefa != nil { try? await Task.sleep(for: .milliseconds(100)) }
                print("» \(f) => pedidos feitos:", gatilhos.itens.map(\.vezes), "na fila:", gatilhos.fila.count); continue
            }
            if f.hasPrefix("txt:") { pedir(String(f.dropFirst(4))) } else { chegou(.init(texto: cont.count > 1 ? cont[0] : par[0], final: false)) }
            if cont.count > 1 { try? await Task.sleep(for: .seconds(2)); chegou(.init(texto: cont[0] + cont[1], final: false)) } // pausa no meio do ditado
            for _ in 0..<250 { try? await Task.sleep(for: .milliseconds(100)); if resposta != nil, !dita { dita = true; if par.count > 1 { try? await Task.sleep(for: .milliseconds(300)); chegou(.init(texto: par[1], final: false)) } else { responder(false) } }; if Date().timeIntervalSince(t0) > 4, tarefa == nil { break } }
            for _ in 0..<900 where !fundo.itens.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }; if !fundo.itens.isEmpty { print("   segundo plano não terminou"); fundo.parar() }; try? await Task.sleep(for: .milliseconds(600))
            print("» \(f) | fala até 1ª ação:", marca.map { String(format: "%.2fs", $0.timeIntervalSince(t0)) } ?? "não agiu")
        }
        await cerebro.encerrar(); agente.encerrar(); exit(0)
    }

    private var marca: Date? // primeira ação desde a última fala, só para medir
    private func marcar() { if marca == nil { marca = Date() } }
    private var pedindoPermissao = false
    private var falta: String? { !AXIsProcessTrusted() ? "Acessibilidade" : !CGPreflightScreenCaptureAccess() ? "Gravação de Tela" : nil }
    @discardableResult private func avisarFalta() -> Bool {
        guard let f = falta else { return false }
        diario.notice("bloqueado: falta \(f, privacy: .public)")
        mostrar("Falta permitir \(f) para eu mexer na tela", dura: 600, fase: .erro, acao: "Permitir"); pedindoPermissao = true;
        return true
    }
    /// O pedido é o que faz o Piloto aparecer nas listas dos Ajustes.
    private func pedirPermissoes() {
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        if !AXIsProcessTrusted() { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    }
    @objc private func abrirPermissao() {
        pedirPermissoes()
        let p = falta == "Gravação de Tela" ? "Privacy_ScreenCapture" : "Privacy_Accessibility"
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(p)")!)
    }

    private func menu() {
        item.button?.image = Marca.barra(ouvindo: ouvindo); item.button?.setAccessibilityLabel(ouvindo ? "Paraquedas ouvindo" : "Paraquedas parado")
        let m = NSMenu(); m.delegate = self
        m.addItem(withTitle: "\(Marca.nome) \(Self.versao)", action: nil, keyEquivalent: "")
        if agir, let f = falta { let i = NSMenuItem(title: "⚠️ Permitir \(f)…", action: #selector(abrirPermissao), keyEquivalent: ""); i.target = self; m.addItem(i) }
        for f in fundo.itens { let i = NSMenuItem(title: "Parar: \(f.titulo.prefix(48))" + (f.etapa.isEmpty ? "" : " (\(f.etapa.prefix(40)))"), action: #selector(pararFundo(_:)), keyEquivalent: ""); i.target = self; i.representedObject = f.id; m.addItem(i) }
        if !fundo.itens.isEmpty { m.addItem(.separator()) }
        let g = NSMenuItem(title: gatilhos.itens.isEmpty ? "Gatilhos" : "Gatilhos (\(gatilhos.itens.filter(\.ligado).count) ligados)", action: nil, keyEquivalent: ""), sub = NSMenu(); g.submenu = sub; m.addItem(g)
        for x in gatilhos.itens {
            let i = NSMenuItem(title: "\(x.quando): \(x.faca.prefix(60))", action: nil, keyEquivalent: ""), o = NSMenu(); i.state = x.ligado ? .on : .off; i.submenu = o; sub.addItem(i)
            for (t, a) in [(x.ligado ? "Pausar" : "Ligar", #selector(alternarGatilho(_:))), ("Alterar…", #selector(alterarGatilho(_:))), ("Apagar", #selector(apagarGatilho(_:)))] { let k = NSMenuItem(title: t, action: a, keyEquivalent: ""); k.target = self; k.representedObject = x.id; o.addItem(k) }
        }
        if !gatilhos.itens.isEmpty { sub.addItem(.separator()) }
        let novo = NSMenuItem(title: "Novo gatilho…", action: #selector(novoGatilho), keyEquivalent: ""); novo.target = self; sub.addItem(novo)
        for (t, s) in [(ouvindo ? "Parar de ouvir" : "Ouvir", #selector(alternar)), (agir ? "Modo: Agir (mudar para Observar)" : "Modo: Observar (mudar para Agir)", #selector(trocarModo)), ("Testar microfone (20 s)", #selector(testar)), ("Ele se intrometeu (\(erros) até agora)", #selector(errou)), ("Escrever um pedido (⌃⌥Espaço)", #selector(escrever)), (modeloAgente() == .forte ? "Inteligência: máxima (mudar para rápida)" : "Inteligência: rápida (mudar para máxima)", #selector(trocarInteligencia)), (passoAPasso ? "Ritmo: passo a passo (mudar para normal)" : "Ritmo: normal (mudar para passo a passo)", #selector(trocarRitmo)), (responderVoz ? "Responder em voz alta: ligado" : "Responder em voz alta: desligado", #selector(trocarVoz)), (gravarTudo ? "Gravar tudo no Histórico: ligado" : "Gravar tudo no Histórico: desligado", #selector(trocarGravacao)), ("Histórico…", #selector(abrirHistorico)), ("Minhas instruções…", #selector(abrirInstrucoes)), (semEco ? "Cancelar eco: ligado" : "Cancelar eco: desligado", #selector(trocarEco)), ("Sair", #selector(sair))] {
            let i = NSMenuItem(title: t, action: s, keyEquivalent: ""); i.target = self; m.addItem(i) }
        item.menu = m
    }
    func menuDidClose(_ m: NSMenu) { DispatchQueue.main.async { self.menu() } } // permissões podem ter mudado
    @objc private func trocarModo() {
        agir.toggle(); UserDefaults.standard.set(agir, forKey: "agir"); menu()
        if agir { agente.aquecer(); pedirPermissoes() }
    }
    @objc private func abrirHistorico() { janelaHistorico.abrir(memoria, diario_) }
    private var gravarTudo: Bool { UserDefaults.standard.object(forKey: "gravarTudo") as? Bool ?? true }
    private var responderVoz: Bool { UserDefaults.standard.object(forKey: "responderVoz") as? Bool ?? true }
    @objc private func trocarGravacao() { diario_.ligado.toggle() }
    @objc private func trocarVoz() { UserDefaults.standard.set(!responderVoz, forKey: "responderVoz"); if !responderVoz { voz.calar() }; menu() }
    /// Pergunta direta tem resposta falada. Em reunião fica só o texto, para os outros não ouvirem.
    private func dizer(_ t: String) { guard responderVoz, !Reuniao.emCurso() else { return }; diario.notice("falou a resposta"); if roteiro != nil { print("   [voz] \(Voz.falavel(t))"); return }; voz.falar(t) }
    private var passoAPasso: Bool { UserDefaults.standard.bool(forKey: "passoAPasso") }
    @objc private func trocarInteligencia() { UserDefaults.standard.set(modeloAgente() == .forte ? "rapida" : "maxima", forKey: "inteligencia"); agente.ajustar(promptAgente(), modeloAgente()); menu() }
    @objc private func trocarRitmo() { UserDefaults.standard.set(!passoAPasso, forKey: "passoAPasso"); agente.folga = passoAPasso ? 0.8 : 0; menu() }
    @objc private func pararFundo(_ i: NSMenuItem) { if let id = i.representedObject as? UUID { fundo.parar(id) } }
    /// Estalo e palma só existem para os gatilhos: sem um gatilho desses ligado, este microfone nem abre.
    private func ouvirSons() {
        guard ouvindo, roteiro == nil, gatilhos.tem("estalo") || gatilhos.tem("palma") else { sons?.parar(); sons = nil; return }
        guard sons == nil else { return }; let s = Sons()
        do { try s.ouvir { nome, k in Task { @MainActor [weak self] in self?.ouviuSom(nome, k) } }; sons = s } catch { diario.error("sem reconhecer sons"); mostrar("Não consegui abrir o microfone para os gatilhos de estalo e palma", dura: 6, fase: .erro) }
    }
    @objc private func alternarGatilho(_ i: NSMenuItem) { if let id = i.representedObject as? UUID { gatilhos.alternar(id) } }
    @objc private func apagarGatilho(_ i: NSMenuItem) { if let id = i.representedObject as? UUID { gatilhos.apagar(id) } }
    @objc private func alterarGatilho(_ i: NSMenuItem) { if let id = i.representedObject as? UUID, let n = gatilhos.itens.firstIndex(where: { $0.id == id }) { visor.escrever("Altere o gatilho \(n + 1) para ") } }
    @objc private func novoGatilho() { visor.escrever("Toda vez que eu estalar os dedos, ") }
    /// O dono já autorizou quando criou: faz direto, mostrando o que é. Esc ou "para" interrompe.
    /// Se ele ainda está no meio de outro pedido, espera a vez em vez de se perder.
    private func disparar(_ evento: String, _ valor: String = "") {
        guard agir, !visor.e.escrevendo, let g = gatilhos.disparar(evento, valor) else { diario.notice("gatilho \(evento, privacy: .public) ignorado"); return }
        guard tarefa == nil, resposta == nil else { let n = gatilhos.enfileirar(g); visor.e.ouvi = "\(g.quando) (na fila: \(n))"; diario.notice("gatilho \(evento, privacy: .public) na fila=\(n, privacy: .public)"); return }
        iniciar(g)
    }
    private func iniciar(_ g: Gatilho) {
        espera?.cancel(); geracao += 1; duvida = nil; ultimoDito = nil; pendente = nil; diario.notice("gatilho \(g.evento, privacy: .public)")
        comecar(Decisao(confianca: 100, acao: "outra", texto: g.faca), g.faca, nil); visor.e.ouvi = g.quando
    }
    private var relogio: Task<Void, Never>?
    private func vigiarHora() {
        relogio?.cancel(); relogio = Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(15)); guard !Task.isCancelled else { return }
            if gatilhos.tem("hora") { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()); disparar("hora", String(format: "%02d:%02d", c.hour!, c.minute!)) } } }
    }
    private func ouviuSom(_ nome: String, _ k: Double) {
        let evento = nome == "clapping" ? "palma" : "estalo"; diario.notice("som \(nome, privacy: .public) confianca=\(k, privacy: .public)")
        guard ouvindo, gatilhos.tem(evento) else { return }
        // Estalo num vídeo ou aplauso numa música não é o dono.
        if let u = outros.ultimoSom, Date().timeIntervalSince(u) < 0.7 { diario.notice("som ignorado: o Mac estava tocando"); return }
        disparar(evento)
    }
    /// O Mac é do dono: se ele pegou o mouse ou o teclado depois da última olhada, espera e olha de novo.
    private func darVez(_ visto: Date) async throws -> Bool {
        guard dono.mexeu > visto else { return false }
        if !dono.quieto(1.2) {
            diario.notice("pausou: dono no mouse ou teclado"); mostrar("Pausei. Continuo quando você soltar o mouse", dura: 600, fase: .agindo)
            while !dono.quieto(1.2) { try await Task.sleep(for: .milliseconds(100)) }
            mostrar("Continuando", fase: .agindo)
        }
        return true
    }
    private func chegouDoFundo(_ i: Fundo.Item, _ t: String, _ bem: Bool) {
        guardar(Registro(pedido: "(\(i.tipo) em segundo plano) \(i.titulo)", resultado: t, feito: bem)); diario.notice("fundo \(i.tipo, privacy: .public) ok=\(bem, privacy: .public) segundos=\(Date().timeIntervalSince(i.inicio), privacy: .public)")
        // Terminou perguntando: a próxima fala é a resposta, e volta para o mesmo projeto.
        if i.tipo == "projeto", bem, t.hasSuffix("?") { duvida = ("projeto \(i.titulo)", Date()) }
        Task { // não atropela o que estiver em andamento
            while tarefa != nil || visor.e.escrevendo { try? await Task.sleep(for: .milliseconds(300)) }
            visor.e.ouvi = i.tipo == "projeto" ? "Projeto \(i.titulo)" : i.titulo; mostrar(t, dura: max(20, Double(t.count) / 10), fase: bem ? .pronto : .erro); ultimaAcao = Date(); if i.tipo != "vigia" { dizer(t) }
        }
    }
    /// "Abre o WhatsApp e…": abre enquanto o resto da frase ainda está vindo.
    private func adiantar(_ s: String) {
        if let a = adiantado, Date().timeIntervalSince(a.em) > 20 { adiantado = nil }
        guard agir, tarefa == nil, adiantado == nil, falta == nil, let a = Maos.adiantar(s), !Reuniao.emCurso() else { return }
        switch a {
        case .app(let u):
            let nome = u.deletingPathExtension().lastPathComponent; adiantado = (a, "Enquanto ele falava, já abri \(nome).", Date())
            Task { _ = try? await Maos.fazer(Decisao(confianca: 100, acao: "abrir_app", alvo: nome)) }
        case .aba:
            guard let p = pidTeste ?? Maos.navegadorNaFrente(), (try? Maos.abaNova(p)) != nil else { return }
            adiantado = (a, "Enquanto ele falava, já abri a aba nova; ela está em foco. Não abra outra.", Date())
        }
        marcar(); diario.notice("adiantou")
    }
    @objc private func escrever() { visor.escrever() }
    /// Preferências em texto livre, lidas a cada pedido.
    @objc private func abrirInstrucoes() {
        if !FileManager.default.fileExists(atPath: arquivoInstrucoes.path) {
            try? FileManager.default.createDirectory(at: arquivoInstrucoes.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? "# Escreva uma preferência por linha e salve. Linhas com # são ignoradas.\n# Exemplo: Para e-mail, use o Gmail no Chrome.\n".write(to: arquivoInstrucoes, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open([arquivoInstrucoes], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }
    /// Pedido escrito: já é para o Piloto, então não passa pelo detector.
    private func pedir(_ t: String) {
        guard agir else { mostrar("Estou em modo Observar. Mude para Agir no paraquedas da barra de menus", fase: .erro); return }
        historico.append((t, Date())); diario.notice("pedido escrito")
        if let d = Maos.atalho(t) { comecar(d, t, nil); return }
        let pid = pidTeste ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
        comecar(Decisao(confianca: 100, acao: "outra", texto: t), t, falta == nil && Maos.appInicial(t) == nil ? pid.map { p in Task { try? await Olhos.olhar(pid: p) } } : nil)
    }
    private var erros: Int { UserDefaults.standard.integer(forKey: "intromissoes") }
    @objc private func errou() { UserDefaults.standard.set(erros + 1, forKey: "intromissoes"); diario.notice("intromissão marcada"); interromper(); menu() }
    private func interromper() { gatilhos.esvaziar(); anel.apagar(); if voz.calar(), tarefa == nil { visor.recolher(ouvindo: ouvindo) }; guard tarefa != nil else { return }; tarefa?.cancel(); tarefa = nil; largar("Interrompido pelo dono antes de terminar"); responder(false); mostrar("Parei", fase: .pronto) }
    /// O que ficou pela metade também é contexto: "continua", "desfaz".
    private func largar(_ motivo: String) { guard let e = emCurso else { return }; emCurso = nil; guardar(Registro(pedido: e.fala, resultado: motivo, feito: false, app: appDaFrente, passos: e.passos, inicio: e.inicio)) }
    private func guardar(_ r: Registro) { if !memoria.guardar(r) { diario.error("não gravei o histórico") }; diario_.mudou() }
    private var appDaFrente: String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "" }
    private func responder(_ v: Bool) { let r = resposta; resposta = nil; pergunta = nil; exigeFrase = false; r?.resume(returning: v) }
    @objc private func sair() { tarefa?.cancel(); fundo.parar(); sons?.parar(); agente.encerrar(); outros.parar(); Task { await ouvido.parar(); await cerebro.encerrar(); NSApp.terminate(nil) } }
    @objc private func alternar() {
        if ouvindo { ouvindo = false; espera?.cancel(); geracao += 1; outros.parar(); sons?.parar(); sons = nil; visor.recolher(ouvindo: false); let o = ouvido; ouvido = Ouvido(); diario_.fecharAudio(); diario_.gravador.limpar(); Task { await o.parar() }; menu(); return }
        Task {
            guard await AVCaptureDevice.requestAccess(for: .audio) else { mostrar("Falta a permissão do Microfone"); return }
            do {
                await cerebro.aquecer(); try await abrirMicrofone()
                ouvindo = true; ouvirSons(); vigiarHora(); menu(); mostrar(agir ? "Ouvindo" : "Ouvindo. Só observo, não mexo em nada")
                do { try outros.iniciar() } catch { mostrar("Sem o sinal dos colegas: em reunião, só vou sugerir") ; semSinal = true }
            } catch { mostrar("Não consegui ouvir: \(error.localizedDescription)") }
        }
    }
    private func abrirMicrofone() async throws {
        let g = diario_.gravador; ouvido.aoSom = { g.receber($0) }
        try await ouvido.ouvir(limpo: semEco) { [weak self] t in Task { @MainActor in self?.chegou(t) } }
    }
    private var doMac: (texto: String, em: Date)?
    /// Com o cancelador dando conta, o que sobra é gente. Se ele ainda não aprendeu a sala, o que chega junto com som do Mac não é o dono.
    private func somDoMac(_ s: String) -> Bool {
        guard Limpeza.uma.reducao < 8 || !semEco else { return false }; let t = Date()
        if let u = outros.ultimoSom, t.timeIntervalSince(u) < 2, !voz.falando, u > voz.calou.addingTimeInterval(1), !Reuniao.deFone() { doMac = (s, t); return true }
        if let d = doMac, t.timeIntervalSince(d.em) < 10, Diario.mesma(d.texto, s) { return true }; return false
    }
    private var semSinal = false, testeAte: Date?, semEco = UserDefaults.standard.object(forKey: "semEco") as? Bool ?? true

    /// Mostra na tela o que o microfone entrega. Durante o teste nada vai ao Claude.
    @objc private func testar() {
        guard ouvindo else { mostrar("Clique em Ouvir primeiro"); return }
        testeAte = Date().addingTimeInterval(20); parcial = ""; mostrar("Fale alguma coisa…", dura: 20)
        let antes = ouvido.medida.blocos
        Task {
            try? await Task.sleep(for: .seconds(20)); testeAte = nil
            if ouvido.medida.blocos == antes { mostrar("O microfone não entregou som", dura: 8) }
            else if parcial.isEmpty { mostrar("Chegou som, mas nenhuma palavra. Troque “Cancelar eco” e repita", dura: 10) }
            else { mostrar("Teste terminou: estou te ouvindo", dura: 5) }
        }
    }
    @objc private func trocarEco() {
        semEco.toggle(); UserDefaults.standard.set(semEco, forKey: "semEco"); menu()
        if ouvindo { alternar(); Task { try? await Task.sleep(for: .seconds(1)); if !ouvindo { alternar() } } }
    }

    /// Uma fala termina quando o texto fica parado por um instante. Texto novo cancela a decisão em curso.
    private func chegou(_ t: Ouvido.Trecho) {
        guard ouvindo else { return }
        let bruto = t.texto.trimmingCharacters(in: .whitespacesAndNewlines); guard !bruto.isEmpty, !Tocador.um.ativo else { return } // áudio antigo tocando não é ordem
        // Ele ouve enquanto responde: separa a própria voz da sua e se cala quando você fala por cima.
        let (s, porCima) = voz.doDono(bruto, final: t.final); guard !s.isEmpty else { return }
        if porCima, Politica.ordemDeParar(s) { espera?.cancel(); parcial = s; geracao += 1; interromper(); return }
        if porCima { diario.notice("falou por cima da resposta"); voz.calar() }
        guard !voz.falando else { return }
        visor.captou()
        let alheio = somDoMac(s)
        if testeAte == nil { diario_.ouvir(s, final: t.final, app: appDaFrente, doMac: alheio, reuniao: Reuniao.emCurso()) }
        if alheio, testeAte == nil, !(tarefa != nil && Politica.ordemDeParar(s)) { return }
        guard s != parcial || resposta != nil || pendente != nil else { return }
        ultimoFinal = t.final
        parcial = s; ultimoSom = Date(); geracao += 1; let g = geracao
        if testeAte != nil { espera?.cancel(); mostrar("Ouvi: \(s)", dura: 20); return }
        if tarefa != nil, Politica.ordemDeParar(s) { espera?.cancel(); interromper(); return }
        if anel.fixo, ["limpa a tela", "limpa isso", "apaga as marcas", "tira as marcas", "pode tirar"].contains(normal(s)) { espera?.cancel(); anel.apagar(); return }
        if tarefa == nil, !fundo.itens.isEmpty, normal(s) == "para tudo" { espera?.cancel(); fundo.parar(); mostrar("Parei o que estava em segundo plano", fase: .pronto); return }
        if tarefa == nil, resposta == nil, gatilhos.temFrase(s), !Reuniao.emCurso() {
            espera?.cancel(); espera = Task { try? await Task.sleep(for: .milliseconds(t.final ? 250 : 700)); if !Task.isCancelled, g == geracao { disparar("frase", s) } }; return
        }
        espera?.cancel(); adiantar(s)
        // Ele perguntou: "sim", "pode fazer" e "não" respondem, sem clique. Em reunião, um "sim" pode ser para outra pessoa.
        let r = Politica.soResposta(s, antes: antesDaPergunta); if t.final { antesDaPergunta = "" }
        if resposta != nil || pendente != nil, r.isEmpty { return }
        if resposta != nil || pendente != nil, Politica.confirma(r, pagamento: exigeFrase) || Politica.recusa(r) {
            // Espera a fala assentar: "pode enviar" pode ser só o começo de outra frase.
            espera = Task {
                try? await Task.sleep(for: .milliseconds(t.final ? 250 : 700)); guard !Task.isCancelled, g == geracao, resposta != nil || pendente != nil else { return }
                if Politica.recusa(r) { if resposta != nil { responder(false) } else { pendente = nil; mostrar("Tudo bem", fase: .pronto) } }
                else if !Reuniao.emCurso() { diario.notice("confirmado por voz"); confirmar() }
                else { mostrar(visor.e.titulo + " Em reunião, clique em Fazer", pendente, falaPendente, dura: 12, fase: .pergunta, acao: "Fazer") }
            }
            return
        }
        if tarefa == nil, !visor.e.aberto { visor.e.fase = .voz; calar?.cancel(); calar = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled, visor.e.fase == .voz { visor.e.fase = .ouvindo } } }
        // Decide cedo, age só quando a fala assentou. Texto novo cancela tudo antes de qualquer ação.
        let assentar = Date().addingTimeInterval(t.final ? 0.25 : 0.6)
        espera = Task { try? await Task.sleep(for: .milliseconds(200)); if !Task.isCancelled, g == geracao { await decidir(s, g, assentar) } }
    }
    private func decidir(_ fala: String, _ g: Int, _ assentar: Date) async {
        // Uma palavra só vale como resposta ao que ele perguntou ("Carla", "sim").
        let respondendo = esperandoResposta && !Reuniao.emCurso()
        if respondendo, Politica.recusa(fala) { duvida = nil; mostrar("Tudo bem", fase: .pronto); return }
        guard fala.split(separator: " ").count > 1 || respondendo else { return }
        // Parcial e final da mesma fala: igual não decide de novo; continuação substitui a anterior.
        if let u = historico.last, Date().timeIntervalSince(u.em) < 4 {
            if normal(u.texto) == normal(fala) { return }
            if normal(fala).hasPrefix(normal(u.texto)) { historico.removeLast() }
        }
        let agora = Date(), reuniao = Reuniao.emCurso()
        func assentou() async -> Bool { try? await Task.sleep(for: .seconds(max(0, assentar.timeIntervalSinceNow))); return !Task.isCancelled && g == geracao && ouvindo }
        var h = historico.suffix(3).filter { agora.timeIntervalSince($0.em) < 90 }.map { Fala(quem: "dono", texto: $0.texto, ha_s: Int(agora.timeIntervalSince($0.em))) }
        // Fora de reunião, som saindo do Mac é música ou vídeo, não um colega.
        if reuniao, let o = outros.ultimaFala, agora.timeIntervalSince(o) < 30 { h.append(Fala(quem: "outro", texto: "(alguém falou; conteúdo oculto)", ha_s: Int(agora.timeIntervalSince(o)))) }
        historico.append((fala, agora)); if historico.count > 10 { historico.removeFirst() }
        let c = Contexto(reuniao: reuniao, app: NSWorkspace.shared.frontmostApplication?.localizedName ?? "", historico: h.sorted { $0.ha_s > $1.ha_s }, fala: fala, desde_acao_s: ultimaAcao.map { Int(agora.timeIntervalSince($0)) }, ultimas_acoes: memoria.trocas(agora: agora))
        if !reuniao, agir, let d = Maos.atalho(fala) { if await assentou() { diario.notice("atalho local"); comecar(d, fala, nil) }; return }
        // A foto fica no Mac; só vai ao Claude se o pedido for mesmo para o Piloto.
        let pid = pidTeste ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
        let foto = agir && falta == nil && Maos.appInicial(fala) == nil ? pid.map { p in Task { try? await Olhos.olhar(pid: p) } } : nil
        // O que ele viu entra no Histórico mesmo se a fala não era para ele, no máximo uma imagem a cada 10 s.
        if gravarTudo, let foto, agora.timeIntervalSince(ultimaVista) > 10 { ultimaVista = agora; Task { if let t = await foto.value { Testemunho.aoVer(.tela, t.jpeg, t.app, t.titulo) } } }
        guard var d = try? await cerebro.decidir(c), await assentou() else { foto?.cancel(); return }
        diario.notice("decisao confianca=\(d.confianca, privacy: .public) acao=\(d.acao, privacy: .public) simples=\(d.simples == true, privacy: .public) segundos=\(Date().timeIntervalSince(agora), privacy: .public) reuniao=\(reuniao, privacy: .public)")
        var v = Politica.julgar(d); if semSinal, reuniao, v == .agir { v = .sugerir }
        // Em reunião, dúvida sobre quem falou pesa mais quando a ação não tem volta.
        if reuniao, v == .agir, d.confianca < 85, d.acao == "digitar" || Politica.arriscada(fala) { v = .sugerir }
        // "A do cliente" numa reunião pode ser para outra pessoa; não completa sozinha um pedido de apagar ou enviar.
        if reuniao, v == .agir, esperandoResposta, Politica.arriscada(duvida!.dito + " " + fala) { v = .sugerir }
        switch v {
        case .ignorar: return
        case .agir where agir: comecar(d, fala, foto)
        case .agir: mostrar("Eu faria: \(resumo(d))")
        case .sugerir where resposta != nil: return
        case .sugerir: antesDaPergunta = ultimoFinal ? "" : parcial; mostrar("É comigo? \(resumo(d))" + (reuniao ? "" : " Diga “sim” ou “não”"), d, fala, dura: 10)
        }
    }
    private var calar: Task<Void, Never>?, ultimaVista = Date.distantPast
    private func resumo(_ d: Decisao) -> String { [d.acao.replacingOccurrences(of: "_", with: " "), d.alvo, d.texto].filter { !$0.isEmpty }.joined(separator: " · ") }
    /// Um pedido novo dirigido ao Piloto substitui o que estiver em andamento.
    private func comecar(_ d: Decisao, _ fala: String, _ foto: Task<Tela?, Never>?) {
        tarefa?.cancel(); responder(false); anel.apagar(); voz.calar(); visor.e.foto = nil; diario_.comigo(fala); agente.ajustar(promptAgente(), modeloAgente())
        if let e = emCurso { if normal(fala).hasPrefix(normal(e.fala)) { emCurso = nil } else { largar("Trocado por outro pedido antes de terminar") } } // ditado que continuou é o mesmo pedido
        // Quem autoriza é a fala de agora. A exceção é a resposta a uma dúvida, que completa o pedido original.
        // O mesmo vale para uma correção dita logo em seguida ("não, a da Carla").
        var dito = fala
        if esperandoResposta, Politica.completa(fala) { dito = "\(duvida!.dito). \(fala)" } else if let u = ultimoDito, Date().timeIntervalSince(u.em) < 45, Politica.corrige(fala) { dito = "\(u.dito). \(fala)" }
        ultimoDito = (dito, Date())
        let adiantou = adiantado.flatMap { Date().timeIntervalSince($0.em) < 20 ? $0 : nil }; adiantado = nil
        duvida = nil; let contexto = memoria.contexto(fala) + gatilhos.resumo + projetos.resumo + fundo.resumo + (adiantou.map { "\n" + $0.nota } ?? ""); emCurso = (fala, [], Date())
        tarefa = Task {
            let t0 = Date(); var fim = "", bem = true, falada = false
            visor.e.ouvi = fala; mostrar("Entendi", fase: .agindo)
            do {
                if Politica.rapida(d) { fim = try await Maos.fazer(d); marcar() } else {
                    guard !avisarFalta() else { tarefa = nil; emCurso = nil; return }
                    var tela = await foto?.value
                    dono.ligar(); if adiantou?.feito == .aba { tela = nil }
                    // "Abre X e faz Y": abre já, sem mandar ao Claude a janela que estava na frente.
                    if let u = Maos.appInicial(fala) ?? (d.acao == "abrir_app" ? Maos.acharApp(d.alvo) : nil) {
                        mostrar(try await Maos.fazer(Decisao(confianca: 100, acao: "abrir_app", alvo: u.deletingPathExtension().lastPathComponent)), fase: .agindo)
                        tela = nil; marcar()
                        for _ in 0..<30 where NSWorkspace.shared.frontmostApplication?.bundleURL?.standardizedFileURL != u.standardizedFileURL { try await Task.sleep(for: .milliseconds(50)) }
                        try await Task.sleep(for: .milliseconds(300))
                    }
                    let r = try await agente.cumprir("\(fala)\n\n\(contexto)\n", dito: dito, pidFixo: pidTeste, telaPronta: tela, aviso: { self.marcar(); self.emCurso?.passos.append($0); self.mostrar($0 + "…", fase: .agindo) }, antesDeEnviar: { await self.silencio(desde: t0) }, confirmar: perguntar)
                    fim = r.texto; bem = r.feito; falada = Politica.pergunta(fala) || r.feito && r.primeiraAcao == nil
                    diario.notice("tarefa feito=\(r.feito, privacy: .public) fundo=\(r.fundo, privacy: .public) turnos=\(r.turnos, privacy: .public) primeira=\(r.primeiraAcao ?? -1, privacy: .public) total=\(r.total, privacy: .public)")
                }
            } catch is CancellationError { return } catch { fim = error.localizedDescription; bem = false }
            guard !Task.isCancelled else { return }
            dono.desligar()
            diario.notice("fim em \(Date().timeIntervalSince(t0), privacy: .public)s")
            guardar(Registro(pedido: fala, resultado: fim, feito: bem, app: appDaFrente, passos: emCurso?.passos ?? [], inicio: emCurso?.inicio ?? t0)); emCurso = nil
            let perguntou = fim.hasSuffix("?"); if perguntou { duvida = (dito, Date()) }
            ultimaAcao = Date(); tarefa = nil; mostrar(fim, dura: max(perguntou ? 12 : visor.e.foto != nil ? 10 : 4, Double(fim.count) / (falada ? 11 : 13) + (falada ? 2 : 0)), fase: perguntou ? .pergunta : bem ? .pronto : .erro); Task { await projetos.atualizar() }
            if !bem || perguntou { gatilhos.esvaziar() } // deu errado: não repete o erro
            if let g = gatilhos.proximo() { iniciar(g) } else if falada { dizer(fim) }
        }
    }
    private func perguntar(_ c: Confirmacao) async -> Bool {
        let voz = !Reuniao.emCurso()
        return await withCheckedContinuation { k in
            responder(false); diario.notice("perguntou envio=\(c.envio, privacy: .public)"); resposta = k; exigeFrase = c.pagamento; antesDaPergunta = ultimoFinal ? "" : parcial; let g = UUID(); pergunta = g
            mostrar(c.texto + (!voz ? "" : c.pagamento ? " Diga “pode fazer” ou “não”" : " Diga “sim” ou “não”"), dura: 20, fase: .pergunta, acao: "Fazer")
            Task { try? await Task.sleep(for: .seconds(20)); if pergunta == g { responder(false) } }
        }
    }
    /// Fala nova depois do pedido pode ser a continuação do ditado: dá tempo de ela virar pedido e cancelar o envio.
    private var ultimoSom = Date.distantPast
    private func silencio(desde t0: Date) async {
        let limite = Date().addingTimeInterval(8)
        while !Task.isCancelled, ultimoSom > t0, Date().timeIntervalSince(ultimoSom) < 2.5, Date() < limite { try? await Task.sleep(for: .milliseconds(100)) }
    }
    private var pergunta: UUID?
    @objc private func confirmar() {
        if pedindoPermissao { visor.recolher(ouvindo: ouvindo); pedindoPermissao = false; abrirPermissao(); return }
        if resposta != nil { responder(true); return }
        guard let d = pendente else { return }; let f = falaPendente; pendente = nil; comecar(d, f, nil)
    }

    private var falaPendente = ""
    private func mostrar(_ s: String, _ d: Decisao? = nil, _ fala: String = "", dura: Double? = nil, fase: EstadoVisor.Fase? = nil, acao: String? = nil) {
        if roteiro != nil { print("   [aviso] \(s)") }
        pedindoPermissao = false; pendente = d; falaPendente = fala; if !fala.isEmpty { visor.e.ouvi = fala }
        let f = fase ?? (d != nil ? .pergunta : .pronto)
        visor.mostrar(s, fase: f, acao: acao ?? (d == nil ? nil : "Fazer")); sumir?.cancel()
        let tempo = dura ?? (d != nil ? 7 : f == .agindo ? 60 : 3)
        sumir = Task { try? await Task.sleep(for: .seconds(tempo)); if !Task.isCancelled { visor.recolher(ouvindo: ouvindo); pendente = nil } }
    }
}
