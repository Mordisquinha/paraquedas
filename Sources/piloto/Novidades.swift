import AppKit
import SwiftUI
import Nucleo

/// Um recurso que só funciona depois de a pessoa configurar algo.
/// Recurso novo assim entra em `todas`, com a versão em que foi publicado: quem atualizar por cima dela vê o item ao abrir.
struct Novidade: Identifiable, Equatable {
    enum Qual: String { case tv, gestos, extensao, muse }
    let qual: Qual, versao: String, icone: String, titulo: String, texto: String, acao: String
    var id: String { qual.rawValue }
    static let todas = [
        Novidade(qual: .tv, versao: "0.36", icone: "tv", titulo: "Controle a TV falando", texto: "“Abre a Netflix na TV.”", acao: "Conectar"),
        Novidade(qual: .gestos, versao: "0.39", icone: "hand.raised", titulo: "Use a mão como mouse", texto: "Um guia curto ajusta os gestos a você. Usa a câmera.", acao: "Começar"),
        Novidade(qual: .extensao, versao: "0.43", icone: "puzzlepiece.extension", titulo: "Leve o Paraquedas ao Chrome", texto: "Cria a câmera dele para as suas ligações.", acao: "Cadastrar"),
        Novidade(qual: .muse, versao: "0.45", icone: "paperplane", titulo: "Fale com o seu Muse por aqui", texto: "Entre uma vez na sua conta e peça por voz.", acao: "Entrar"),
    ]
    /// O que entrou depois de `antes` e a pessoa ainda não configurou.
    static func para(antes: String, prontas: Set<Qual>) -> [Novidade] { todas.filter { Atualizador.maior($0.versao, que: antes) && !prontas.contains($0.qual) } }

    private static let chave = "novidadesAte"
    /// De que versão a pessoa vem. `nil` numa instalação nova (a primeira abertura já apresenta o app) ou quando ela já viu esta.
    /// Quem trocou o app à mão, a partir de uma versão que ainda não anotava, vê tudo o que falta configurar.
    static func deOnde(_ d: UserDefaults, agora: String, atualizador: String?) -> String? {
        guard let a = d.string(forKey: chave) ?? atualizador ?? (d.string(forKey: "preparo") == "feito" ? "0" : nil) else { viu(d, agora); return nil }
        return Atualizador.maior(agora, que: a) ? a : nil
    }
    /// Só depois de a pessoa fechar a tela: se o app sair antes, ela volta na próxima abertura.
    static func viu(_ d: UserDefaults, _ v: String) { d.set(v, forKey: chave) }
}

@MainActor final class EstadoNovidades: ObservableObject {
    let itens: [Novidade]
    @Published var prontas: Set<Novidade.Qual> = []
    @Published var instalando = false
    init(_ i: [Novidade]) { itens = i }
    var tudo: Bool { itens.allSatisfy { prontas.contains($0.qual) } }
}

struct VistaNovidades: View {
    @ObservedObject var e: EstadoNovidades
    var versao = Painel.versao, agir: (Novidade.Qual) -> Void = { _ in }, fechar: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text(e.tudo ? "Tudo ligado" : e.itens.count == 1 ? "Um recurso novo espera você" : "\(e.itens.count) recursos novos esperam você").font(.system(size: 26, weight: .semibold, design: .serif)).accessibilityAddTraits(.isHeader)
                Text("Ligue agora o que quiser. O resto continua em Ajustes.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
            }
            VStack(spacing: 0) {
                ForEach(e.itens) { i in
                    if i != e.itens.first { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 50) }
                    if i.qual == .extensao, e.instalando, !e.prontas.contains(.extensao) { PassoExtensao(instalando: true) { agir(.extensao) }.padding(12) } else { linha(i) }
                }
            }.background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack {
                Button { NSWorkspace.shared.open(Atualizador.pagina) } label: { Text("O que mudou na \(versao)").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).frame(height: 34).contentShape(Rectangle()) }.buttonStyle(.plain)
                Spacer()
                Button(action: fechar) { Text(e.prontas.isEmpty ? "Agora não" : "Pronto").font(.system(size: 13, weight: .semibold)).foregroundStyle(e.prontas.isEmpty ? .white : .black).padding(.horizontal, 18).frame(height: 34).background(e.prontas.isEmpty ? AnyShapeStyle(.white.opacity(0.12)) : AnyShapeStyle(Tinta.lilas), in: Capsule()) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 32).padding(.top, 44).padding(.bottom, 24).frame(width: 460, alignment: .leading).foregroundStyle(.white).tint(Tinta.lilas)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
    }
    private func linha(_ i: Novidade) -> some View {
        let semChrome = i.qual == .extensao && Extensao.chrome == nil
        return HStack(spacing: 12) {
            Image(systemName: i.icone).font(.system(size: 15)).foregroundStyle(Tinta.lilas).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(i.titulo).font(.system(size: 14)); Text(semChrome ? "Precisa do Chrome, que não achei neste Mac." : i.texto).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
            if e.prontas.contains(i.qual) { Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Tinta.lilas).accessibilityLabel("Pronto") }
            else { let t = semChrome ? "Baixar" : i.acao; Button { agir(i.qual) } label: { Text(t).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 13).frame(height: 28).background(.white.opacity(0.12), in: Capsule()) }.buttonStyle(.plain).accessibilityLabel("\(t): \(i.titulo)") }
        }.padding(.horizontal, 14).padding(.vertical, 11)
    }
}

@MainActor final class JanelaNovidades: NSObject, NSWindowDelegate {
    private var janela: NSWindow?, vigia: Task<Void, Never>?, fim: () -> Void = {}
    /// `estado` diz o que já está configurado e se a extensão está sendo cadastrada: a marca aparece sozinha quando a pessoa termina.
    func abrir(_ itens: [Novidade], estado: @escaping () -> (Set<Novidade.Qual>, Bool), agir: @escaping (Novidade.Qual) -> Void, _ fim: @escaping () -> Void) {
        let e = EstadoNovidades(itens); self.fim = fim
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 460, height: 400), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Novidades do Paraquedas"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true
        encaixar(VistaNovidades(e: e, agir: { q in agir(q); e.instalando = estado().1 }, fechar: { [weak self] in self?.janela?.close() }), em: w); janela = w; w.center(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        vigia = Task { while !Task.isCancelled { let (p, i) = estado(); if p != e.prontas { e.prontas = p }; if i != e.instalando { e.instalando = i }; try? await Task.sleep(for: .seconds(1)) } }
    }
    func windowWillClose(_ n: Notification) { vigia?.cancel(); janela?.contentView = nil; janela = nil; fim() }
}

extension Painel {
    var configuradas: Set<Novidade.Qual> {
        var s: Set<Novidade.Qual> = []; if Televisao.uma.conexao != nil { s.insert(.tv) }; if gestos.ligado || Calibragem.guardada != nil || UserDefaults.standard.bool(forKey: "gestosGuiaVisto") { s.insert(.gestos) }; if bando.extensao { s.insert(.extensao) }; if UserDefaults.standard.bool(forKey: "museEntrou") { s.insert(.muse) }; return s
    }
    /// Aparece assim que dá: depois da tela de permissões e nunca por cima de uma reunião. Devolve se há o que mostrar.
    func mostrarNovidades(de antes: String) -> Bool {
        let itens = Novidade.para(antes: antes, prontas: configuradas); guard !itens.isEmpty else { Novidade.viu(.standard, Self.versao); return false }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1)); while let s = self, s.preparando || Reuniao.emCurso() { try? await Task.sleep(for: .seconds(3)) }; guard let self else { return }
            janelaNovidades.abrir(itens, estado: { [weak self] in (self?.configuradas ?? [], self?.bando.instalando ?? false) }, agir: { [weak self] q in switch q { case .tv: self?.abrirTV(); case .gestos: self?.abrirGuia(); case .extensao: self?.bando.instalar(); case .muse: self?.abrirMuse() } }) { [weak self] in if self?.encerrando == false { Novidade.viu(.standard, Self.versao) } }
        }
        return true
    }
}

@MainActor func testarNovidades(_ ver: (Bool, String) -> Void) {
    func ids(_ a: String, _ p: Set<Novidade.Qual> = []) -> [String] { Novidade.para(antes: a, prontas: p).map(\.id) }
    ver(ids("0.30") == ["tv", "gestos", "extensao", "muse"], "novidades: quem vem de longe vê todas as que faltam")
    ver(ids("0.44") == ["muse"] && ids("0.45").isEmpty, "novidades: quem vem da última vê só a desta versão")
    ver(ids("0.30", [.tv, .extensao]) == ["gestos", "muse"], "novidades: o que já está configurado não aparece")
    let n = "local.piloto.ensaio.novidades", d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); defer { d.removePersistentDomain(forName: n) }
    ver(Novidade.deOnde(d, agora: "0.44", atualizador: nil) == nil && Novidade.deOnde(d, agora: "0.45", atualizador: nil) == "0.44", "novidades: instalação nova não mostra, e anota")
    d.removePersistentDomain(forName: n); d.set("feito", forKey: "preparo")
    ver(Novidade.deOnde(d, agora: "0.44", atualizador: "0.35") == "0.35", "novidades: pelo botão de atualizar, conta da versão antiga")
    ver(Novidade.deOnde(d, agora: "0.44", atualizador: nil) == "0", "novidades: trocado à mão, mostra o que falta")
    ver(Novidade.deOnde(d, agora: "0.44", atualizador: nil) == "0", "novidades: fechar o app antes não perde a tela"); Novidade.viu(d, "0.44")
    ver(Novidade.deOnde(d, agora: "0.44", atualizador: "0.43") == nil, "novidades: depois de vista, não volta")
}
