import AppKit
import SwiftUI
import Nucleo

/// O que se escolhe uma vez e se esquece. Fica fora do menu para o menu ficar curto.
@MainActor struct Ajustes {
    enum Acao { case agir, voz, gravar, passo, rapida, eco, testar, errou, instrucoes, permitir, atalho, vivo }
    var versao: String, agir: Bool, voz: Bool, gravar: Bool, passo: Bool, rapida: Bool, eco: Bool, vivo = false, erros: Int, falta: String?
    /// O que o botão do atalho mostra, e a explicação embaixo.
    var atalho = Tecla.ouvir.texto, gravando = false, recado: String?
    /// Faz a mudança e devolve como ficou.
    var fazer: (Acao) -> Ajustes?
}

struct VistaAjustes: View {
    @State var a: Ajustes
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp?.applicationIconImage ?? NSImage()).resizable().frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) { Text(Marca.nome).font(.system(size: 20, weight: .semibold)); Text("Versão \(a.versao)").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)) }
            }.accessibilityElement(children: .combine)
            if let f = a.falta { HStack { Text("Falta permitir \(f) para ele mexer na tela.").font(.system(size: 13)); Spacer(); botao("Permitir…", .permitir) }.padding(14).background(Tinta.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            grupo("Como ele age") {
                chave("Fazer o que você pede", "Desligado, ele só mostra o que faria.", a.agir, .agir); risco
                chave("Responder em voz alta", "Em reunião a resposta fica só na tela.", a.voz, .voz); risco
                chave("Ir passo a passo", "Mais devagar, para você acompanhar.", a.passo, .passo); risco
                chave("Pensar menos e responder antes", "Usa o Sonnet no lugar do Opus.", a.rapida, .rapida); risco
                chave("Mostrar o chat das tarefas no Claude", "Aparece ao vivo. A conversa fica também na sua conta do claude.ai.", a.vivo, .vivo); risco
                acao("Permissões", "O que este Mac já liberou, e o que falta.", "Ver…", .permitir); risco
                acao("Suas instruções", "Preferências que valem para todo pedido.", "Escrever…", .instrucoes)
            }
            grupo("Microfone e Histórico") {
                HStack { textos("Atalho para ligar e desligar a escuta", a.gravando ? "Aperte as teclas. Esc desiste; ⌫ deixa sem atalho." : a.recado ?? "Vale em qualquer app. Desligar fecha o microfone."); Spacer(); botao(a.gravando ? "Aperte…" : a.atalho, .atalho).accessibilityLabel(a.gravando ? "Aperte as teclas do novo atalho" : "Atalho da escuta: \(a.atalho). Trocar") }.padding(.horizontal, 14).padding(.vertical, 10); risco
                chave("Ignorar o som do próprio Mac", "Tira do microfone os vídeos, a música e os colegas.", a.eco, .eco); risco
                chave("Guardar conversas, áudios e telas", "Ficam só neste Mac.", a.gravar, .gravar); risco
                acao("Testar o microfone", "Mostra na tela o que ele escuta por 20 segundos.", "Testar", .testar); risco
                acao("Ele se intrometeu?", a.erros == 0 ? "Marque quando ele responder sem ser chamado." : "Marcado \(a.erros) \(a.erros == 1 ? "vez" : "vezes") até agora.", "Marcar", .errou)
            }
            Text("Para escrever um pedido em vez de falar, aperte ⌃⌥Espaço ou clique na cápsula no alto da tela.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 26).frame(width: 520).foregroundStyle(.white)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
        .tint(Tinta.lilas)
    }
    private var risco: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14) }
    private func grupo(_ t: String, @ViewBuilder _ c: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tinta.nevoa).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: c).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
    private func textos(_ t: String, _ s: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.system(size: 14)); Text(s).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)) } }
    private func chave(_ t: String, _ s: String, _ v: Bool, _ x: Ajustes.Acao) -> some View {
        Toggle(isOn: Binding(get: { v }, set: { _ in if let n = a.fazer(x) { a = n } })) { textos(t, s).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.switch).padding(.horizontal, 14).padding(.vertical, 10)
    }
    private func acao(_ t: String, _ s: String, _ b: String, _ x: Ajustes.Acao) -> some View { HStack { textos(t, s); Spacer(); botao(b, x).accessibilityLabel("\(t): \(b)") }.padding(.horizontal, 14).padding(.vertical, 10) }
    private func botao(_ b: String, _ x: Ajustes.Acao) -> some View { Button(b) { if let n = a.fazer(x) { a = n } } }
}

@MainActor final class JanelaAjustes: NSObject, NSWindowDelegate {
    private var janela: NSWindow?
    /// A janela perdeu o foco ou fechou: quem estava trocando o atalho desistiu.
    var aoSair: () -> Void = {}
    func atualizar(_ a: Ajustes) { guard let w = janela, w.isVisible else { return }; let v = NSHostingView(rootView: VistaAjustes(a: a)); w.contentView = v; w.setContentSize(v.fittingSize) }
    func abrir(_ a: Ajustes) {
        let w = janela ?? NSWindow(contentRect: .init(x: 0, y: 0, width: 520, height: 600), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false), nova = janela == nil
        if nova { w.title = "Ajustes"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true; janela = w }
        let v = NSHostingView(rootView: VistaAjustes(a: a)); w.contentView = v; w.setContentSize(v.fittingSize); if nova { w.center() }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowDidResignKey(_ n: Notification) { aoSair() }
    func windowWillClose(_ n: Notification) { aoSair(); janela?.contentView = nil }
}
