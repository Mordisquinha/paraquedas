import AppKit
import Nucleo
import SwiftUI

/// Põe a vista na janela, e a janela acompanha a altura da vista.
/// Quem mede é a vista, e a janela só muda depois do desenho. Deixar o SwiftUI e o AppKit acertarem a altura entre si entrou em laço e derrubou o app três vezes.
@MainActor func encaixar<V: View>(_ v: V, em w: NSWindow) {
    func medir(_ s: CGSize) {
        let n = NSSize(width: ceil(s.width), height: ceil(s.height)); guard n.width > 1, n.height > 1, let a = w.contentView?.frame.size, abs(a.width - n.width) > 0.5 || abs(a.height - n.height) > 0.5 else { return }
        let topo = w.frame.maxY; w.setContentSize(n); w.setFrameOrigin(.init(x: w.frame.minX, y: topo - w.frame.height))
    }
    let h = NSHostingView(rootView: v.fixedSize(horizontal: true, vertical: true).onGeometryChange(for: CGSize.self) { $0.size } action: { [weak w] s in DispatchQueue.main.async { if w != nil { medir(s) } } })
    h.safeAreaRegions = []; let s = h.fittingSize; h.sizingOptions = []; w.contentView = h; medir(s)
}

/// As três janelas que mudam de altura passam por todas as etapas, invisíveis, sem câmera e sem falar com a TV. Com a montagem antiga, o app cai aqui.
@MainActor func provarJanelas(antiga: Bool = false, _ ver: (Bool, String) -> Void) async {
    func prova<V: View>(_ nome: String, _ v: V, _ etapas: [() -> Void]) async {
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 560), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.alphaValue = 0; w.ignoresMouseEvents = true
        if antiga { let h = NSHostingController(rootView: v); h.sizingOptions = .preferredContentSize; w.contentViewController = h } else { encaixar(v, em: w) }
        w.center(); w.orderFrontRegardless(); let topo = w.frame.maxY; var mudou = 0, certa = true, alturas: [Int] = []
        let o = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: w, queue: nil) { _ in MainActor.assumeIsolated { mudou += 1 } }
        for e in etapas { e(); try? await Task.sleep(for: .milliseconds(250)); alturas.append(Int(w.frame.height)); let m = NSHostingView(rootView: v.fixedSize()); m.appearance = w.appearance; m.safeAreaRegions = []; certa = certa && abs(m.fittingSize.height - w.frame.height) <= 1.5 && abs(w.frame.maxY - topo) <= 1 }
        NotificationCenter.default.removeObserver(o); w.contentView = nil; w.close(); ver(certa && mudou <= etapas.count * 2, "janela \(nome): acompanha a altura sem entrar em laço (\(alturas), \(mudou) mudanças)")
    }
    let b = Bando(); await prova("dos corvos", VistaCorvos(e: b, ligado: true), [0, 1, 2, 1, 2].map { x in { b.extensao = x == 2; b.instalando = x == 1; b.maos = x == 2 ? "Vejo uma mão" : "" } })
    let q = Preparo(Porteiro(ver: { _ in .falta }, pedir: { _ in })); for x in Permissao.allCases { q.estados[x] = .falta }; await prova("do setup", VistaPreparo(e: q), [{}, { q.instalando = true }, { q.instalando = false; q.extensao = true }, { q.estados[.claude] = .semCodigo; q.atual = .tela }, { for x in Permissao.allCases { q.estados[x] = .ok } }])
    let g = EstadoGuia(); await prova("do guia", VistaGuia(e: g), Medidor.Passo.allCases.map { p in { g.m = Medidor(foto: p) } })
    let mu = telasMuse(), vm = EstadoMuse(nil); await prova("do agente pessoal", VistaMuse(e: vm), mu.map { x in { vm.pedido = x.1.pedido; vm.abrirSaber = x.1.abrirSaber; vm.config = x.1.config; vm.etapa = x.1.etapa } })
    let no = EstadoNovidades(Novidade.todas); await prova("das novidades", VistaNovidades(e: no), [{ no.instalando = true }, { no.prontas = [.extensao] }, { no.instalando = false; no.prontas = [] }, { no.instalando = true }])
    let t = EstadoTV(Televisao(guardar: UserDefaults(suiteName: "ensaio-janelas") ?? .standard, pasta: FileManager.default.temporaryDirectory.appendingPathComponent("ensaio-janelas")))
    await prova("da TV", VistaTV(e: t), [EstadoTV.Etapa.procurando, .depuracao, .aceite, .codigo, .liberar, .som, .procurando].map { x in { t.etapa = x } })
}
