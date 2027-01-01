import AppKit
import SwiftUI
import Nucleo

/// Tudo o que ele sabe sobre o dono, com a origem de cada coisa. Muda na própria linha; apagar tem volta.
@MainActor final class EstadoMemoria: ObservableObject {
    @Published var itens: [Fato] = []
    @Published var apagado: Fato?
    @Published var erro: String?
    @Published var aprende = true
    let fatos: Fatos; private var some: Task<Void, Never>?
    init(_ f: Fatos) { fatos = f; itens = f.itens; aprende = UserDefaults.standard.object(forKey: "aprender") as? Bool ?? true }
    func olhar() { fatos.reler(); if itens != fatos.itens { itens = fatos.itens } }
    private func tentar(_ f: () throws -> Void) { do { try f(); erro = nil } catch { erro = error.localizedDescription }; itens = fatos.itens }
    func mudar(_ f: Fato, _ s: String) { let t = s.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { apagar(f) } else { tentar { try fatos.mudar(f.id, t) } } }
    func apagar(_ f: Fato) { tentar { try fatos.apagar([f.id]) }; apagado = f; some?.cancel(); some = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { apagado = nil } } }
    func devolver() { guard let f = apagado else { return }; apagado = nil; tentar { try fatos.devolver(f) } }
    func escrever(_ s: String, _ t: String) -> Bool { tentar { try fatos.escrever(s, tema: t) }; return erro == nil }
    func trocarAprender(_ v: Bool) { aprende = v; UserDefaults.standard.set(v, forKey: "aprender") }
    func abrirPasta() { try? FileManager.default.createDirectory(at: fatos.pasta, withIntermediateDirectories: true); NSWorkspace.shared.open(fatos.pasta) }
}

private struct LinhaFato: View {
    let f: Fato; @ObservedObject var e: EstadoMemoria
    @State private var texto: String
    @FocusState private var foco: Bool
    init(_ f: Fato, _ e: EstadoMemoria) { self.f = f; self.e = e; _texto = State(initialValue: f.texto) }
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                TextField("", text: $texto, axis: .vertical).textFieldStyle(.plain).font(.system(size: 14)).focused($foco).onSubmit { foco = false }.accessibilityLabel("Fato").accessibilityHint("Edite e tecle Return para guardar")
                Text("\(f.em.formatted(Date.FormatStyle(locale: Locale(identifier: "pt_BR")).day().month(.abbreviated).year())), \(f.origem)").font(.system(size: 12)).foregroundStyle(f.deduzido ? Tinta.orquidea : .white.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { e.apagar(f) } label: { Image(systemName: "trash").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).help("Esquecer").accessibilityLabel("Esquecer: \(f.texto)")
        }
        .padding(.horizontal, 14).padding(.vertical, 9).background(foco ? Tinta.lilas.opacity(0.16) : .clear)
        .onChange(of: foco) { _, dentro in if !dentro, texto != f.texto { e.mudar(f, texto) } }
        .onChange(of: f.texto) { _, t in if !foco { texto = t } }
    }
}

struct VistaMemoria: View {
    @ObservedObject var e: EstadoMemoria
    @State private var novo = ""
    @State private var tema = "preferencias"
    var solta = false // no desenho em arquivo não há rolagem
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Diga uma vez, ele lembra").font(.system(size: 28, weight: .semibold, design: .serif))
                Text("Tudo o que ele sabe sobre você está aqui. Edite na própria linha ou apague.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
            }.accessibilityElement(children: .combine)
            if e.itens.isEmpty { vazio } else if solta { lista } else { ScrollView { lista }.frame(minHeight: 200) }
            HStack(spacing: 8) {
                TextField("Escreva algo para ele lembrar", text: $novo).textFieldStyle(.plain).font(.system(size: 14)).padding(.horizontal, 14).frame(height: 36).background(.white.opacity(0.09), in: Capsule()).onSubmit(guardar)
                Picker("Tema", selection: $tema) { ForEach(Fatos.temas, id: \.self) { Text(Fatos.titulo($0)).tag($0) } }.labelsHidden().frame(width: 130)
                Button(action: guardar) { Text("Guardar").font(.system(size: 13, weight: .semibold)).foregroundStyle(semTexto ? .white.opacity(0.7) : .black).padding(.horizontal, 16).frame(height: 34).background(semTexto ? AnyShapeStyle(.white.opacity(0.12)) : AnyShapeStyle(Tinta.lilas), in: Capsule()) }.buttonStyle(.plain).disabled(semTexto)
            }
            if let x = e.erro { Text(x.prefix(1).uppercased() + x.dropFirst()).font(.system(size: 13)).foregroundStyle(Tinta.coral) }
            if let f = e.apagado { HStack { Text("Esqueci: \(f.texto)").lineLimit(1); Spacer(); Button("Desfazer") { e.devolver() } }.font(.system(size: 13)).padding(.horizontal, 14).padding(.vertical, 8).background(Tinta.lilas.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
            HStack(alignment: .center) {
                Toggle(isOn: Binding(get: { e.aprende }, set: { e.trocarAprender($0) })) {
                    VStack(alignment: .leading, spacing: 2) { Text("Aprender com os meus pedidos").font(.system(size: 14)); Text("Uma vez por dia, o Claude relê o que você pediu. O que ele deduz aparece em rosa, com a sua frase.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true) }
                }.toggleStyle(.switch)
                Spacer(minLength: 16); Button("Abrir arquivos") { e.abrirPasta() }
            }
        }
        .padding(.horizontal, 28).padding(.top, 38).padding(.bottom, 24).frame(minWidth: 600, maxWidth: .infinity, maxHeight: solta ? nil : .infinity, alignment: .top).foregroundStyle(.white).tint(Tinta.lilas)
        .background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }
    }
    private var semTexto: Bool { novo.trimmingCharacters(in: .whitespaces).isEmpty }
    private func guardar() { if !novo.trimmingCharacters(in: .whitespaces).isEmpty, e.escrever(novo, tema) { novo = "" } }
    private var lista: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Fatos.temas.filter { t in e.itens.contains { $0.tema == t } }, id: \.self) { t in
                VStack(alignment: .leading, spacing: 7) {
                    Text(Fatos.titulo(t)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tinta.nevoa).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) { let v = e.itens.filter { $0.tema == t }; ForEach(v) { f in LinhaFato(f, e); if f.id != v.last?.id { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14) } } }.background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }
    private var vazio: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ele ainda não guardou nada. Diga, por exemplo:").font(.system(size: 14))
            ForEach(["“Lembra que a Bia é minha irmã”", "“Prefiro que você responda bem curto”", "“Perfil de casal é o da bandeira azul na Netflix”"], id: \.self) { Text($0).font(.system(size: 16, design: .serif)).italic().foregroundStyle(Tinta.nevoa) }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

@MainActor final class JanelaMemoria: NSObject, NSWindowDelegate {
    private var janela: NSWindow?, e: EstadoMemoria?
    func abrir(_ f: Fatos) {
        if let w = janela, w.isVisible { e?.olhar(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        f.reler(); let e = EstadoMemoria(f); self.e = e
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 620, height: f.itens.isEmpty ? 430 : 640), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "O que ele sabe sobre você"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.delegate = self; w.isMovableByWindowBackground = true
        w.contentView = NSHostingView(rootView: VistaMemoria(e: e)); w.contentMinSize = NSSize(width: 600, height: 420); janela = w; w.center(); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); w.makeFirstResponder(nil)
    }
    /// Voltou do editor de texto ou ele guardou algo por voz: mostra o que está no disco.
    func atualizar() { if janela?.isVisible == true { e?.olhar() } }
    func windowDidBecomeKey(_ n: Notification) { e?.olhar() }
    func windowWillClose(_ n: Notification) { janela?.makeFirstResponder(nil); janela?.contentView = nil; janela = nil; e = nil }
}
