import AppKit
import AVFoundation
import Nucleo
@MainActor enum Comandos {
    static func rodar(_ a: [String]) async throws {
        switch a[0] {
        case "autoteste": autoteste()
        case "arquivos":
            let c = Cerebro(prompt: promptDecisor()); await c.aquecer(); try await Task.sleep(for: .seconds(1.5))
            for f in a.dropFirst() {
                let t0 = Date(); let t = try await Ouvido.transcrever(arquivo: URL(fileURLWithPath: f)); let t1 = Date()
                let d = try await c.decidir(Contexto(reuniao: false, app: "Finder", historico: [], fala: t, desde_acao_s: nil)); let t2 = Date()
                print(String(format: "transcrição %.2fs decisão %.2fs", t1.timeIntervalSince(t0), t2.timeIntervalSince(t1)), "|", t, "|", d.confianca, d.acao, d.alvo, "|", Politica.julgar(d))
                try await Task.sleep(for: .seconds(1))
            }
            await c.encerrar()
        case "fazer": print(try await Maos.fazer(Decisao(confianca: 100, acao: a[1], alvo: a.count > 2 ? a[2] : "")))
        case "diagnostico": await Diagnostico.rodar(a[1])
        case "agente": // agente <bundle id> <pedido>; recusa toda confirmação
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: a[1]).first else { print("app fechado"); return }
            let r = try await Agente(prompt: promptAgente(), modelo: modeloAgente()).cumprir(a[2], pidFixo: app.processIdentifier, aviso: { print("  ", $0) }, confirmar: { print("   recusei:", $0.texto); return false })
            print(r.feito ? "feito" : "não feito", String(format: "1ª %.1fs total %.1fs turnos %d |", r.primeiraAcao ?? 0, r.total, r.turnos), r.texto)
        case "bancada": try await Bancada.medir(a.count > 1 ? a[1] : "sonnet", a.count > 2 ? a[2] : "", a.count > 3 ? Int(a[3]) ?? 1 : 1) // modelo:esforço, trecho do pedido, repetições
        case "icone": try Marca.gerar(a[1])
        case "visor": try Visor.retratos(a[1])
        case "contexto": print(Memoria(arquivoHistorico).contexto(a[1]))
        case "sons": for f in a.dropFirst() { let m = try Sons.medir(URL(fileURLWithPath: f)).sorted { $0.value > $1.value }.prefix(4); print((f as NSString).lastPathComponent, "|", m.map { "\($0.key) \(String(format: "%.2f", $0.value))" }.joined(separator: ", ")) }
        case "vivo": // filma a tela por alguns segundos e só conta quadros
            let v = AoVivo(); let t = Date(); await v.ligar(); while !v.ligado, Date().timeIntervalSince(t) < 3 { try await Task.sleep(for: .milliseconds(20)) }
            print(String(format: "primeiro quadro em %.2fs", Date().timeIntervalSince(t))); try await Task.sleep(for: .seconds(4))
            print("quadros em 4s:", v.quadros, "| JPEG:", (v.quadro()?.count ?? 0) / 1024, "KB"); let t1 = Date(); try await v.assentar(); print(String(format: "assentar %.2fs", Date().timeIntervalSince(t1))); v.desligar()
        case "microfone": // fala e estalo ao mesmo tempo, por 5 s; grava só contagens
            let o = Ouvido(), s = Sons(); var r = ""
            do { try await o.ouvir { _ in } ; try s.ouvir { _, _ in }; let a = o.medida.blocos; try await Task.sleep(for: .seconds(5)); r = "fala: \(o.medida.blocos - a) blocos, \(Int(o.medida.taxa)) Hz | sons: \(s.blocos) blocos" } catch { r = "erro \(error)" }
            s.parar(); await o.parar(); try r.write(toFile: a[1], atomically: true, encoding: .utf8)
        case "nivel": // o que outro app receberia do microfone: só o volume do som ambiente, em dB. nivel <saída> <sozinho|eco|semeco|econoagc>
            var r = ""; let o = Ouvido()
            do {
                if a[2] != "sozinho" { try await o.ouvir(semEco: a[2] != "semeco") { _ in }; try await Task.sleep(for: .seconds(1.5)) }
                let m = AVAudioEngine(), f = m.inputNode.outputFormat(forBus: 0), trava = NSLock(); var v: [Float] = []
                m.inputNode.installTap(onBus: 0, bufferSize: 4096, format: f) { b, _ in let n = Int(b.frameLength), p = b.floatChannelData![0]; var s: Float = 0; for i in 0..<n { s += p[i] * p[i] }; trava.withLock { v.append(10 * log10(s / Float(max(1, n)) + 1e-12)) } }
                m.prepare(); try m.start(); try await Task.sleep(for: .seconds(4)); m.stop(); let w = trava.withLock { v.dropFirst(5).sorted() }
                r = w.isEmpty ? "sem som" : String(format: "fundo %.1f dB | mediana %.1f | alto %.1f | %d canais %.0f Hz", w[w.count / 5], w[w.count / 2], w[w.count * 9 / 10], Int(f.channelCount), f.sampleRate)
            } catch { r = "erro \(error)" }
            if a[2] != "sozinho" { await o.parar() }; try "\(a[2]): \(r)".write(toFile: a[1], atomically: true, encoding: .utf8)
        case "pesquisar": let t = Date(); print(try await Fundo(prompt: promptPesquisa, modelo: modeloAgente).buscar(a[1]), String(format: "| %.1fs", Date().timeIntervalSince(t)))
        case "historico": try await JanelaHistorico.retrato(Memoria(arquivoHistorico), Diario(pastaDiario), a[1])
        case "exportar": let m = Memoria(arquivoHistorico), d = Diario(pastaDiario); try Exportar.zip(JanelaHistorico.pacote(JanelaHistorico.dias(m, d), m, d), pasta: d.pasta, para: URL(fileURLWithPath: a[1]))
        case "voz": let v = Voz(); print(Voz.melhor()?.name ?? "sem voz"); if a.count > 1 { let t = Date(); v.falar(a[1]); while v.falando || Date().timeIntervalSince(t) < 0.5 { try await Task.sleep(for: .milliseconds(100)) }; print(String(format: "%.1fs", Date().timeIntervalSince(t))) }
        case "gravar": // toca um arquivo de áudio para dentro do gravador, no mesmo formato do microfone, sem abrir o microfone
            let d = Diario(pastaDiario), f = try AVAudioFile(forReading: URL(fileURLWithPath: a[1]), commonFormat: .pcmFormatInt16, interleaved: true); var falou = false
            while f.framePosition < f.length { let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 1600)!; try f.read(into: b, frameCount: 1600); d.gravador.receber(b); if !falou, Double(f.framePosition) > 1.5 * f.processingFormat.sampleRate { falou = true; d.ouvir(a[2], final: false, app: "Teste", reuniao: false) } }
            d.ouvir(a[2], final: true, app: "Teste", reuniao: false); d.fecharAudio(); print(d.momentos(Diario.chave(Date())))
        case "prompt": print(promptDecisor())
        case "apps": // só mostra o que escolheria; não abre nada
            let c = Cerebro(prompt: promptDecisor()); await c.aquecer(); try await Task.sleep(for: .seconds(1))
            for f in a.dropFirst() {
                let t = Date(), d = try await c.decidir(Contexto(reuniao: false, app: "Finder", historico: [], fala: f, desde_acao_s: nil))
                print(String(format: "%.1fs", Date().timeIntervalSince(t)), "|", f, "|", d.confianca, d.acao, d.alvo, "| pediu:", d.texto, "| abre:", Maos.acharApp(d.alvo)?.lastPathComponent ?? "nada", "| simples:", d.simples == true)
            }
            await c.encerrar()
        case "reuniao": print(Reuniao.emCurso())
        default: print("uso: piloto [autoteste | arquivos <audio>... | fazer <acao> <alvo> | reuniao]")
        }
    }
    static func autoteste() {
        var falhas = 0
        func ver(_ ok: Bool, _ n: String) { if !ok { falhas += 1 }; print(ok ? "ok  " : "FALHA", n) }
        ver(Decisao.ler("lixo") == nil, "resposta sem JSON não vira ação")
        ver(Decisao.ler("{\"confianca\":90}") == nil, "JSON incompleto não vira ação")
        ver(Politica.julgar(.init(confianca: 49, acao: "abrir_app")) == .ignorar, "abaixo de 50 ignora")
        ver(Politica.julgar(.init(confianca: 60, acao: "abrir_app")) == .sugerir, "entre 50 e 69 só sugere")
        ver(Politica.julgar(.init(confianca: 85, acao: "abrir_app", alvo: "Notas")) == .agir, "acima de 70 age")
        for x in ["Enviar", "Apagar conversa", "Comprar agora", "Publicar"] { ver(!Politica.jaPediu("clica ali do lado", botao: x), "pergunta o que não foi pedido: \(x)") }
        ver(Politica.jaPediu("escreve ok e envia", botao: "Enviar", ditado: ["ok"]) && Politica.jaPediu("manda oi pro Bruno", botao: "Enviar", ditado: ["oi"]), "não pergunta envio já pedido")
        ver(Politica.jaPediu("apaga essa nota", botao: "Apagar") && !Politica.jaPediu("envia isso", botao: "Apagar"), "apagar só se pediu apagar")
        for x in ["escreve ok sem enviar", "escreve ok e não envia", "escreve ok"] { ver(!Politica.jaPediu(x, botao: "Enviar", ditado: ["ok"]), "não autoriza envio: \(x)") }
        ver(!Politica.jaPediu("escreve me envia o relatório", botao: "Enviar", ditado: ["Me envia o relatório"]) && !Politica.jaPediu("escreve me envia o relatório", botao: "Enviar", ditado: ["Me envie o relatório"]), "texto ditado não autoriza envio")
        ver(!Politica.jaPediu("compra esse livro", botao: "Comprar agora") && !Politica.jaPediu("manda o pix", botao: "Enviar pagamento"), "pagamento sempre pergunta")
        for x in ["escreve ok sem enviar", "escreve ok mas não envia", "só escreve ok", "escreve ok e deixa em rascunho"] { ver(Politica.negouEnvio(x, ditado: ["ok"]), "não envia: \(x)") }
        ver(!Politica.negouEnvio("escreve ok") && !Politica.negouEnvio("responde que não envio hoje", ditado: ["Não envio hoje"]), "escrever envia")
        for x in ["cmd+t", "cmd+shift+n", "cmd+v", "space", "cmd+k"] { ver(Politica.teclaLivre(x), "tecla sem pergunta: \(x)") }
        ver(Politica.jaPediu("tira o Muse do Dock", botao: "Remover do Dock") && Politica.jaPediu("remove o Muse do Dock", botao: "Remover do Dock") && !Politica.jaPediu("abre o Muse", botao: "Remover do Dock"), "tirar do Dock não pergunta")
        for x in ["Reiniciar…", "Desligar…", "Esvaziar Lixo"] { ver(!Politica.jaPediu("abre o menu da maçã", botao: x), "pergunta: \(x)") }
        ver(Politica.jaPediu("fecha essa aba", tecla: "cmd+w") && !Politica.jaPediu("abre outra aba", tecla: "cmd+w"), "tecla só se pediu")
        for x in ["Página 2", "Anexar", "Posterior"] { ver(Politica.julgar(.init(confianca: 99, acao: "clicar", alvo: x)) == .agir, "não pede confirmação à toa: \(x)") }
        for x in ["return", "cmd+return", "cmd+delete", "cmd+q", "cmd+w", "delete", "cmd+shift+return"] {  ver(!Politica.teclaLivre(x), "tecla pede confirmação: \(x)") }
        ver(Maos.appInicial("Abre o Dicionário e procura saudade")?.lastPathComponent == "Dictionary.app", "acha o app no começo do pedido")
        ver(Maos.appInicial("abre os ajustes do Xadrez pelo menu") == nil && Maos.appInicial("abre os ajustes") != nil, "ajustes de um app não abre os do sistema")
        ver(Maos.appInicial("abre a conversa do Bruno") == nil, "não confunde conversa com app")
        ver(Maos.atalho("Fecha o Dicionário.")?.acao == "fechar_app" && Maos.atalho("abre o calendário aí") != nil, "atalho local reconhece app exato")
        for x in ["abre a janela aí então", "fecha o navegador e abre de novo", "abre a porta", "abre o calendário na semana que vem", "Paula, abre o Dicionário", "fecha a janela, então"] { ver(Maos.atalho(x) == nil, "atalho ignora: \(x)") }
        for x in ["Sim.", "pode", "Pode fazer", "sim, pode fazer", "faz", "pode enviar", "ok, manda ver", "isso mesmo", "sim, por favor", "claro, pode apagar", "Pode fazer, Paraquedas"] { ver(Politica.confirma(x), "voz confirma: \(x)") }
        for x in ["pode enviar o relatório amanhã", "acho que pode enviar", "não pode enviar", "sim, mas troca o nome", "por favor", "pode ser que sim", "não"] { ver(!Politica.confirma(x), "voz não confirma com: \(x)") }
        ver(!Politica.confirma("sim", pagamento: true) && Politica.confirma("Pode fazer.", pagamento: true) && !Politica.confirma("não pode fazer", pagamento: true), "pagamento pede a frase completa")
        for x in ["não envia", "cancela", "Não.", "não precisa", "deixa pra lá", "melhor não"] { ver(Politica.recusa(x) && !Politica.confirma(x), "voz recusa: \(x)") }
        ver(Politica.soResposta("apaga a conversa do João sim", antes: "Apaga a conversa do João.") == "sim" && Politica.soResposta("Apaga a conversa do João.", antes: "apaga a conversa do João").isEmpty && Politica.soResposta("sim", antes: "apaga a conversa") == "sim", "separa a resposta da fala anterior")
        ver(Politica.soEnvio("Enviar") && !Politica.soEnvio("Enviar pagamento") && !Politica.soEnvio("Apagar") && !Politica.soEnvio("Enviar e excluir"), "só envio puro aceita voz")
        ver(Politica.ordemDeParar("Para!") && !Politica.ordemDeParar("para o Bruno"), "entende ordem de parar")
        ver(!Politica.rapida(.init(confianca: 99, acao: "abrir_app", alvo: "Notas", simples: false)), "pedido composto vai ao agente")
        ver(Politica.julgar(.init(confianca: 95, acao: "nenhuma")) == .ignorar, "nenhuma nunca age")
        ver(Maos.acharApp("calendario") != nil && Maos.acharApp("Calendário") != nil, "acha Calendário com e sem acento")
        let arq = FileManager.default.temporaryDirectory.appendingPathComponent("auto-\(UUID().uuidString).jsonl"), agora = Date()
        do {
            let m = Memoria(arq)
            m.guardar(Registro(em: agora.addingTimeInterval(-86400), pedido: "abre a planilha de orçamento", resultado: "Abri", feito: true, app: "Numbers"))
            for i in 0..<20 { m.guardar(Registro(em: agora.addingTimeInterval(Double(i) * 10 - 400), pedido: "pedido número \(i)", resultado: "linha um\nlinha dois", feito: i != 19)) }
            let n = Memoria(arq), perm = (try? FileManager.default.attributesOfItem(atPath: arq.path))?[.posixPermissions] as? Int
            ver(n.registros.count == 21 && n.registros.last?.feito == false, "histórico volta depois de reabrir")
            ver(perm == 0o600, "histórico só o dono lê")
            ver(n.contexto("abre aquele orçamento", agora: agora).contains("planilha") && !n.contexto("aumenta o volume", agora: agora).contains("planilha"), "antigo só volta se for do assunto")
            ver(n.contexto("o que eu te pedi ontem?", agora: agora).contains("planilha"), "ontem traz o dia de ontem")
            ver(n.contexto("oi", agora: agora).contains("número 19") && !n.contexto("oi", agora: agora).contains("número 3”"), "leva só os últimos")
            ver(n.trocas(agora: agora)?.count == 2 && n.trocas(agora: agora.addingTimeInterval(3600)) == nil, "detector vê só o recente")
            let c = Memoria(arq, limite: 5); ver(c.registros.count == 5 && Memoria(arq).registros.count == 5, "histórico tem teto")
            try? c.apagarTudo(); ver(!FileManager.default.fileExists(atPath: arq.path) && Memoria(arq).registros.isEmpty, "apagar apaga do disco")
        }
        for x in ["não, a da Carla", "na verdade no Bruno", "não, era a outra"] { ver(Politica.corrige(x), "corrige o pedido: \(x)") }
        for x in ["não", "não precisa", "não, deixa pra lá", "abre a da Carla", "não sei se a Paula vem hoje"] { ver(!Politica.corrige(x), "não é correção: \(x)") }
        ver({ if case .app(let u)? = Maos.adiantar("abre o calendário e marca") { return u.lastPathComponent == "Calendar.app" }; return false }(), "adianta abrir o app")
        ver(Maos.adiantar("em uma nova aba abra") == .aba, "adianta a aba nova")
        for x in ["abre o calendário", "abre a porta e entra logo", "eu abri o calendário e vi", "fecha o calendário e abre"] { ver(Maos.adiantar(x) == nil, "não adianta: \(x)") }
        do { let d = Dono(), t = Date(); d.notar(5, agora: t); d.notar(8, agora: t.addingTimeInterval(0.1)); let leve = d.mexeu; d.notar(60, agora: t.addingTimeInterval(0.2)); ver(leve == .distantPast && d.mexeu > t, "esbarrão não pausa, movimento pausa") }
        do { var e = Estouro(); let quieto = (0..<30).contains { _ in e.passou(0.006) }, estalo = e.passou(0.3); var f = Estouro(); for _ in 0..<30 { _ = f.passou(0.12) }; let fala = (0..<30).contains { f.passou($0 % 3 == 0 ? 0.16 : 0.1) }
            ver(!quieto && estalo && !fala, "estalo acorda o classificador; silêncio e fala contínua não") }
        do {
            let p = FileManager.default.temporaryDirectory.appendingPathComponent("diario-\(UUID().uuidString)"), d = Diario(p), t = Date(), k = Diario.chave(t), foto = Data("imagem".utf8); defer { try? FileManager.default.removeItem(at: p) }
            d.ouvir("oi", final: false, app: "Finder", reuniao: false, em: t); d.ouvir("oi Bruno tudo bem", final: false, app: "Finder", reuniao: false, em: t); d.ouvir("Oi, Bruno, tudo bem?", final: true, app: "Finder", reuniao: false, em: t)
            d.ouvir("abre o calendário", final: false, app: "Finder", reuniao: true, em: t.addingTimeInterval(5)); d.fecharAudio(); d.ouvir("Abre o Calendário.", final: true, app: "Finder", reuniao: true, em: t.addingTimeInterval(12)); d.comigo("abre o calendário")
            d.ver(.tela, foto, app: "Finder", titulo: "Mesa", em: t); d.ver(.tela, foto, app: "Finder", titulo: "Mesa", em: t); d.ver(.camera, Data("outra".utf8), app: "", titulo: "Foto", em: t.addingTimeInterval(86400))
            let n = Diario(p), m = n.momentos(k), falas = m.filter { $0.tipo == .fala }
            ver(falas.map(\.texto) == ["Oi, Bruno, tudo bem?", "Abre o Calendário."] && falas[1].comigo == true && falas[1].reuniao == true && falas[0].comigo == nil, "cada fala vira uma linha só, com o texto final")
            ver(m.filter { $0.tipo == .tela }.count == 1 && n.dias().count == 2, "imagem repetida não entra de novo; um dia por pasta")
            let perm = { (u: URL) in (try? FileManager.default.attributesOfItem(atPath: u.path))?[.posixPermissions] as? Int }
            ver(perm(p.appendingPathComponent(k + "/dia.jsonl")) == 0o600 && perm(p.appendingPathComponent(k + "/telas")) == 0o700 && perm(p.appendingPathComponent(k + "/" + m.first { $0.tipo == .tela }!.arquivo!)) == 0o600, "diário só o dono lê")
            let r = Registro(em: t.addingTimeInterval(15), pedido: "abre o calendário", resultado: "Abri <b>x</b>", feito: true, inicio: t.addingTimeInterval(12)), cs = LinhaDoTempo.montar([r], m)
            ver(cs.filter { $0.tipo == .pedido }.first?.falas.count == 1 && cs.filter { $0.tipo == .conversa }.count == 1, "pedido leva a própria fala; conversa fica à parte")
            let z = p.appendingPathComponent("s.zip"); try? Exportar.zip([.init(chave: k, registros: [r], momentos: m)], pasta: p, para: z); ver(FileManager.default.fileExists(atPath: z.path) && !Exportar.titulo(k).isEmpty, "exporta um dia")
            d.ligado = false; d.ouvir("não grava", final: true, app: "", reuniao: false); ver(d.momentos(k).count == m.count, "desligado não grava")
            try? n.apagar(k); ver(n.dias().count == 1 && !FileManager.default.fileExists(atPath: p.appendingPathComponent(k).path), "apagar um dia não toca nos outros"); try? n.apagar("../fora"); ver(FileManager.default.fileExists(atPath: p.path), "só apaga pastas de dia")
        }
        do {
            var e = Escuta(); let t = Date(); func q(_ s: Double, _ atual: Bool, _ outro: Bool, _ som: Bool) -> Bool { e.querEco(atual: atual, outroGravando: outro, som: som ? t.addingTimeInterval(s) : nil, agora: t.addingTimeInterval(s)) }
            ver(!q(0, false, false, false) && !q(1, false, false, true) && !q(1.3, false, false, true) && !q(4, false, false, false), "aviso sonoro curto não liga o cancelamento de eco")
            var ligou = false; for i in 0..<10 { ligou = q(10 + Double(i) * 0.3, false, false, true) }; ver(ligou && q(20, true, false, false) && !q(40, true, false, false), "música liga o cancelamento; silêncio desliga")
            for i in 0..<10 { ligou = q(50 + Double(i) * 0.3, true, true, true) }; ver(!ligou, "outro app gravando desliga o cancelamento na hora")
        }
        for x in ["que horas é a entrega", "qual a capital da Austrália", "o que é isso", "quanto está o dólar hoje?", "por que travou", "me explica essa tela"] { ver(Politica.pergunta(x), "resposta falada: \(x)") }
        for x in ["abre o calendário", "manda oi pro Bruno", "clica em enviar", "fecha tudo que está aberto"] { ver(!Politica.pergunta(x), "sem resposta falada: \(x)") }
        ver(Voz.falavel("São **R$ 5,10** ([BC](https://bcb.gov.br)). Fonte: https://bcb.gov.br") == "São R$ 5,10 (BC).", "voz não lê endereço nem marcação")
        do { let d: Set<String> = ["hoje", "e", "segunda", "feira", "28", "de", "dezembro"]; ver(Voz.repete("hoje é segunda-feira", d) && !Voz.repete("abre o calendário", d, 0.5), "separa a própria voz da fala do dono") }
        ver(Voz.melhor()?.language == "pt-BR", "tem voz em português")
        for x in ["a da Carla", "sim", "Bruno", "a segunda"] { ver(Politica.completa(x), "completa a dúvida: \(x)") }
        for x in ["abre a conversa do Bruno", "não", "não, deixa", "esquece", "cancela"] { ver(!Politica.completa(x), "não herda autorização: \(x)") }
        ver(Maos.acharApp("notas") != nil, "acha Notas")
        ver(Maos.acharApp("aplicativo inexistente") == nil, "não inventa app")
        print(falhas == 0 ? "TUDO OK" : "\(falhas) FALHAS"); if falhas > 0 { exit(1) }
    }
}
