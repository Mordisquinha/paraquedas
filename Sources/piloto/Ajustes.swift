import AppKit
import SwiftUI
import Nucleo

/// O que se escolhe uma vez e se esquece. Fica fora do menu para o menu ficar curto.
@MainActor struct Ajustes {
    enum Acao { case voz, gravar, passo, eco, testar, errou, instrucoes, permitir, atalho, vivo, versao, tv, memoria, extensao, muse, aPar, midia, tudo }
    var versao: String, voz: Bool, gravar: Bool, passo: Bool, eco: Bool, vivo = false, erros: Int, falta: String?
    var nome = Nome.padrao
    /// A TV conectada, se houver.
    var aPar = MuseAqui.aPar, midia = MuseAqui.midia, tudo = MuseAqui.tudo
    var tv: String?
    /// Quantas coisas ele guarda sobre o dono.
    var sabe = 0
    /// A versão da extensão do Chrome, se já foi cadastrada.
    var extensao: String?, cadastrando = false
    /// O que o botão do atalho mostra, e a explicação embaixo.
    var atalho = Tecla.ouvir.texto, gravando = false, recado: String?
    /// Faz a mudança e devolve como ficou.
    var fazer: (Acao) -> Ajustes?
    /// Guarda o nome novo; devolve o motivo quando não serve.
    var nomear: (String) -> String? = { _ in nil }
}

struct VistaAjustes: View {
    @State var a: Ajustes
    @State private var nome: String
    @State private var recadoNome: String?
    init(a: Ajustes) { _a = State(initialValue: a); _nome = State(initialValue: a.nome) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp?.applicationIconImage ?? NSImage()).resizable().frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) { Text(Marca.nome).font(.system(size: 20, weight: .semibold)); Text("Versão \(a.versao)").font(.system(size: 13)).foregroundStyle(.white.opacity(0.62)) }.accessibilityElement(children: .combine)
                Spacer(); botao("Procurar atualização", .versao)
            }
            if let f = a.falta { HStack { Text("Falta permitir \(f) para ele mexer na tela.").font(.system(size: 13)); Spacer(); botao("Permitir…", .permitir) }.padding(14).background(Tinta.coral.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            grupo("Como ele age") {
                HStack {
                    textos("Nome dele", recadoNome ?? "Chame por ele e ele sabe que é com ele. Sem o nome também funciona."); Spacer()
                    TextField("Paraquedas", text: $nome).textFieldStyle(.roundedBorder).font(.system(size: 14)).frame(width: 130).onSubmit(nomear).accessibilityLabel("Nome dele")
                    if nome.trimmingCharacters(in: .whitespaces) != a.nome { Button("Salvar", action: nomear) }
                }.padding(.horizontal, 14).padding(.vertical, 6); risco
                chave("Responder em voz alta", "Em reunião a resposta fica só na tela.", a.voz, .voz); risco
                chave("Ir passo a passo", "Mais devagar, para você acompanhar.", a.passo, .passo); risco
                chave("Mostrar o chat das tarefas no Claude", "Ao vivo. A conversa fica também na sua conta.", a.vivo, .vivo); risco
                acao("Controle da TV", a.tv == nil ? "Conecte uma Fire TV e fale com ela." : "Conectada. Fale, ou use o controle na tela.", a.tv == nil ? "Conectar…" : "Abrir", .tv); risco
                acao("Extensão do Chrome", a.extensao != nil ? "Cadastrada. Leva os recursos dele ao navegador." : a.cadastrando ? "No Chrome, ligue Modo do desenvolvedor e arraste a pasta." : "Leva os recursos dele ao navegador.", a.extensao != nil ? "Ver…" : a.cadastrando ? "Abrir de novo" : "Cadastrar…", .extensao); risco
                acao("Muse", "Peça por voz e acompanhe num painel ao lado.", "Abrir", .muse); risco
                chave("Mandar o meu histórico ao Muse", "De 3 em 3 horas, os seus pedidos e os resultados, em texto. Ficam com a Meta.", a.aPar, .aPar); risco
                if a.aPar { chave("Incluir imagens e áudios dos pedidos", "As telas, a câmera e a sua voz.", a.midia, .midia); risco }
                if a.aPar, a.midia { chave("Incluir ligações e conversas à volta", "Leva a voz e a tela de outras pessoas. Combine com elas antes.", a.tudo, .tudo); risco }
                acao("O que ele sabe sobre você", a.sabe == 0 ? "Diga “lembra que…” e ele guarda." : "\(a.sabe) \(a.sabe == 1 ? "coisa guardada" : "coisas guardadas"). Veja, corrija ou apague.", "Ver…", .memoria); risco
                acao("Permissões", "O que este Mac já liberou, e o que falta.", "Ver…", .permitir); risco
                acao("Suas instruções", "Preferências que valem para todo pedido.", "Escrever…", .instrucoes)
            }
            grupo("Microfone e Histórico") {
                HStack { textos("Atalho para ligar e desligar a escuta", a.gravando ? "Aperte as teclas. Esc desiste; ⌫ deixa sem atalho." : a.recado ?? "Vale em qualquer app. Desligar fecha o microfone."); Spacer(); botao(a.gravando ? "Aperte…" : a.atalho, .atalho).accessibilityLabel(a.gravando ? "Aperte as teclas do novo atalho" : "Atalho da escuta: \(a.atalho). Trocar") }.padding(.horizontal, 14).padding(.vertical, 6); risco
                chave("Ignorar o som do próprio Mac", "Tira do microfone os vídeos, a música e os colegas.", a.eco, .eco); risco
                chave("Guardar conversas, áudios e telas", a.aPar && a.midia ? (a.tudo ? "Com os participantes das ligações. Vão também ao Muse." : "Com os participantes das ligações. Os dos pedidos vão ao Muse.") : "Com os participantes das ligações. Ficam só neste Mac.", a.gravar, .gravar); risco
                acao("Testar o microfone", "Mostra na tela o que ele escuta por 20 segundos.", "Testar", .testar); risco
                acao("Ele se intrometeu?", a.erros == 0 ? "Marque quando ele responder sem ser chamado." : "Marcado \(a.erros) \(a.erros == 1 ? "vez" : "vezes") até agora.", "Marcar", .errou)
            }
        }
        .padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 26).frame(width: 520).foregroundStyle(.white)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
        .tint(Tinta.lilas)
    }
    private func nomear() {
        if let erro = a.nomear(nome) { recadoNome = erro } else { nome = nome.split(separator: " ").joined(separator: " "); a.nome = nome; recadoNome = "Pronto. Diga “\(nome), abre o YouTube”." }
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
        Toggle(isOn: Binding(get: { v }, set: { _ in if let n = a.fazer(x) { a = n } })) { textos(t, s).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.switch).padding(.horizontal, 14).padding(.vertical, 6)
    }
    private func acao(_ t: String, _ s: String, _ b: String, _ x: Ajustes.Acao) -> some View { HStack { textos(t, s); Spacer(); botao(b, x).accessibilityLabel("\(t): \(b)") }.padding(.horizontal, 14).padding(.vertical, 6) }
    private func botao(_ b: String, _ x: Ajustes.Acao) -> some View { Button(b) { if let n = a.fazer(x) { a = n } } }
}

@MainActor final class JanelaAjustes: NSObject, NSWindowDelegate {
    private var janela: NSWindow?
    /// A janela perdeu o foco ou fechou: quem estava trocando o atalho desistiu.
    var aoSair: () -> Void = {}
    /// Da altura do conteúdo, até onde a tela deixa; o resto rola.
    static func encher(_ w: NSWindow, _ a: Ajustes, teto: CGFloat? = nil) {
        let v = NSHostingView(rootView: VistaAjustes(a: a)), t = v.fittingSize, h = min(t.height, teto ?? ((w.screen ?? NSScreen.main)?.visibleFrame.height ?? 800) - 24), r = NSHostingView(rootView: ScrollView { VistaAjustes(a: a) }.frame(minWidth: t.width, maxWidth: t.width, minHeight: 200, maxHeight: .infinity).background(Tinta.fundo).ignoresSafeArea())
        r.sizingOptions = []; w.contentView = r; w.setContentSize(.init(width: t.width, height: h))
    }
    func atualizar(_ a: Ajustes) { guard let w = janela, w.isVisible else { return }; Self.encher(w, a) }
    func abrir(_ a: Ajustes) {
        let w = janela ?? NSWindow(contentRect: .init(x: 0, y: 0, width: 520, height: 600), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false), nova = janela == nil
        if nova { w.title = "Ajustes"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true; janela = w }
        Self.encher(w, a); if nova { w.center() }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowDidResignKey(_ n: Notification) { aoSair() }
    func windowWillClose(_ n: Notification) { aoSair(); janela?.contentView = nil }
}
