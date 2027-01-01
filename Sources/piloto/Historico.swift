import AVKit
import AVFoundation
import AppKit
import ImageIO
import Nucleo
import SwiftUI

/// Toca um áudio do Histórico. Enquanto toca, o Paraquedas não obedece ao que sai do alto-falante.
@MainActor final class Tocador: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let um = Tocador()
    @Published private(set) var tocando: String?
    private var p: AVAudioPlayer?, fim = Date.distantPast
    var ativo: Bool { tocando != nil || Date().timeIntervalSince(fim) < 1.5 }
    func alternar(_ id: String, _ u: URL, em ponto: Double) {
        if tocando == id { parar(); return }; parar()
        guard let n = try? AVAudioPlayer(contentsOf: u) else { NSSound.beep(); return }
        n.delegate = self; n.currentTime = min(max(0, ponto), max(0, n.duration - 0.2)); if n.play() { p = n; tocando = id }
    }
    func parar() { if tocando != nil { fim = Date() }; p?.stop(); p = nil; tocando = nil }
    nonisolated func audioPlayerDidFinishPlaying(_ x: AVAudioPlayer, successfully f: Bool) { Task { @MainActor in self.parar() } }
}

/// Tudo o que ele ouviu, viu e fez, um dia por vez, com busca, exportação e opção de apagar.
@MainActor final class JanelaHistorico: NSObject, NSWindowDelegate {
    private var janela: NSWindow?
    var aoApagar: () -> Void = {}
    func abrir(_ m: Memoria, _ d: Diario) {
        let w = janela ?? NSWindow(contentRect: .init(x: 0, y: 0, width: 980, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        if janela == nil { w.title = "Histórico"; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.minSize = .init(width: 760, height: 460); w.sharingType = .none; w.delegate = self; w.center(); janela = w }
        w.contentView = NSHostingView(rootView: VistaHistorico(diario: d, memoria: m, exportar: { [weak self] in self?.exportar($0, m, d) }, apagar: { [weak self] in self?.apagar($0, m, d) }))
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ n: Notification) { Tocador.um.parar(); janela?.contentView = nil }
    static func dias(_ m: Memoria, _ d: Diario) -> [String] { Array(Set(d.dias()).union(m.registros.map { Diario.chave($0.em) })).sorted(by: >) }

    private func apagar(_ dia: String?, _ m: Memoria, _ d: Diario) {
        let a = NSAlert(); a.alertStyle = .warning; a.messageText = dia.map { "Apagar \(Exportar.titulo($0).lowercased())?" } ?? "Apagar todo o Histórico?"
        a.informativeText = "Pedidos, conversas, áudios, telas e fotos \(dia == nil ? "de todos os dias" : "deste dia") serão apagados deste Mac. Não dá para desfazer."
        a.addButton(withTitle: "Cancelar"); a.addButton(withTitle: "Apagar"); guard a.runModal() == .alertSecondButtonReturn else { return }
        Tocador.um.parar()
        do { if let dia { try d.apagar(dia); m.apagar(dia) } else { try d.apagarTudo(); try m.apagarTudo() }; d.mudou(); aoApagar() } catch { NSAlert(error: error).runModal() }
    }
    private func exportar(_ dia: String?, _ m: Memoria, _ d: Diario) {
        d.fecharAudio()
        let p = NSSavePanel(); p.nameFieldStringValue = "Paraquedas \(dia ?? "historico completo").zip"; p.allowedContentTypes = [.zip]; p.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        p.message = "O arquivo leva os textos, os áudios e as imagens. Quem o abrir vê tudo."
        guard p.runModal() == .OK, let u = p.url else { return }
        let ds = Self.pacote(dia.map { [$0] } ?? Self.dias(m, d), m, d), pasta = d.pasta
        Task.detached { do { try Exportar.zip(ds, pasta: pasta, para: u); await MainActor.run { NSWorkspace.shared.activateFileViewerSelecting([u]) } } catch { await MainActor.run { _ = NSAlert(error: error).runModal() } } }
    }
    static func pacote(_ dias: [String], _ m: Memoria, _ d: Diario) -> [Exportar.Dia] { dias.map { k in .init(chave: k, registros: m.registros.filter { Diario.chave($0.em) == k }, momentos: d.momentos(k)) } }

    static func retrato(_ m: Memoria, _ d: Diario, _ arq: String) async throws {
        let v = NSHostingView(rootView: VistaHistorico(diario: d, memoria: m, exportar: { _ in }, apagar: { _ in }).frame(width: 980, height: 700)); v.appearance = NSAppearance(named: .darkAqua)
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 980, height: 700), styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = v; v.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(1.5))
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        try r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arq))
    }
}

struct VistaHistorico: View {
    @ObservedObject var diario: Diario
    let memoria: Memoria, exportar: (String?) -> Void, apagar: (String?) -> Void
    enum Filtro: String, CaseIterable { case tudo = "Tudo", pedidos = "Pedidos", conversas = "Conversas", imagens = "Imagens" }
    struct Resumo: Identifiable { let id: String, texto: String }
    @State private var dia: String?
    @State private var filtro = Filtro.tudo
    @State private var busca = ""
    @FocusState private var buscando: Bool
    @State private var dias: [Resumo] = []
    @State private var cenas: [Cena] = []
    @State private var peso = ""
    @State private var ampliada: URL?

    var body: some View {
        HStack(spacing: 0) {
            lateral.frame(width: 236).background(.black.opacity(0.28))
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
            conteudo.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Tinta.fundo.overlay(alignment: .topTrailing) { Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.32) }.clipped() }
        .overlay { if let u = ampliada { Ampliada(url: u) { ampliada = nil } } }
        .ignoresSafeArea()
        .onAppear(perform: refazer).onChange(of: diario.versao) { refazer() }.onChange(of: dia) { refazer() }.onChange(of: busca) { refazer() }.onChange(of: filtro) { refazer() }
    }

    private func refazer() {
        let q = normal(busca), porDia = Dictionary(grouping: memoria.registros) { Diario.chave($0.em) }
        func bate(_ c: Cena) -> Bool { q.isEmpty || normal(c.texto).contains(q) }
        let todos = JanelaHistorico.dias(memoria, diario)
        let visiveis = q.isEmpty ? todos : todos.filter { LinhaDoTempo.montar(porDia[$0] ?? [], diario.momentos($0)).contains(where: bate) }
        dias = visiveis.map { Resumo(id: $0, texto: Exportar.resumo(porDia[$0] ?? [], diario.momentos($0))) }
        if dia == nil || !visiveis.contains(dia!) { dia = visiveis.first }
        guard let d = dia else { cenas = []; peso = ""; return }
        cenas = LinhaDoTempo.montar(porDia[d] ?? [], diario.momentos(d)).filter { c in
            bate(c) && (filtro == .tudo || filtro == .pedidos && c.tipo == .pedido || filtro == .conversas && c.tipo == .conversa || filtro == .imagens && !c.imagens.isEmpty) }.reversed()
        let x = diario; Task { let n = await Task.detached { x.tamanho(d) }.value; if dia == d { peso = n == 0 ? "" : ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) } }
    }

    // MARK: dias
    private var lateral: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                TextField("Buscar em todos os dias", text: $busca).textFieldStyle(.plain).font(.system(size: 13)).focused($buscando)
                    .background { Button("") { buscando = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
            }.padding(.horizontal, 10).frame(height: 32).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).padding(.horizontal, 14).padding(.top, 46).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(dias) { d in
                        Button { dia = d.id } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Self.curto(d.id)).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                Text(d.texto).font(.system(size: 12)).foregroundStyle(.white.opacity(0.58)).lineLimit(1)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 9)
                                .background(dia == d.id ? Tinta.lilas.opacity(0.20) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(dia == d.id ? .isSelected : [])
                    }
                }.padding(.horizontal, 10)
            }
            Toggle(isOn: Binding(get: { diario.ligado }, set: { diario.ligado = $0 })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Gravar tudo").font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                    Text(diario.ligado ? "Falas, áudio, telas e fotos" : "Só os pedidos").font(.system(size: 12)).foregroundStyle(.white.opacity(0.58))
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.toggleStyle(.switch).controlSize(.small).tint(Tinta.lilas).padding(14).overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
        }
    }
    static func curto(_ k: String) -> String {
        guard let d = Diario.data(k) else { return k }
        if Calendar.current.isDateInToday(d) { return "Hoje" }; if Calendar.current.isDateInYesterday(d) { return "Ontem" }
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "EEEE, d 'de' MMM" : "d 'de' MMM 'de' yyyy"
        let s = f.string(from: d).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "-feira", with: ""); return s.prefix(1).uppercased() + s.dropFirst()
    }

    // MARK: o dia
    private var conteudo: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let d = dia {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Exportar.titulo(d)).font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        Text([dias.first { $0.id == d }?.texto, peso.isEmpty ? nil : peso].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(Tinta.lilas)
                    }
                    Spacer(minLength: 0)
                    Button { exportar(d) } label: { Label("Exportar dia", systemImage: "square.and.arrow.up").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 32).background(Tinta.lilas, in: Capsule()) }.buttonStyle(.plain)
                    Menu {
                        Button("Exportar todos os dias…") { exportar(nil) }
                        Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.fileExists(atPath: diario.pastaDo(d).path) ? diario.pastaDo(d) : diario.pasta]) }
                        Divider(); Button("Apagar este dia…", role: .destructive) { apagar(d) }; Button("Apagar tudo…", role: .destructive) { apagar(nil) }
                    } label: { Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).frame(width: 32, height: 32).background(.white.opacity(0.10), in: Circle()).accessibilityLabel("Mais opções")
                }.padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 16)
                HStack(spacing: 6) {
                    ForEach(Filtro.allCases, id: \.self) { f in
                        Button { filtro = f } label: { Text(f.rawValue).font(.system(size: 13, weight: .medium)).foregroundStyle(filtro == f ? .white : .white.opacity(0.62)).padding(.horizontal, 12).frame(height: 28).background(filtro == f ? .white.opacity(0.16) : .clear, in: Capsule()).contentShape(Capsule()) }
                            .buttonStyle(.plain).accessibilityAddTraits(filtro == f ? .isSelected : [])
                    }
                }.padding(.horizontal, 22).padding(.bottom, 10)
                if cenas.isEmpty { vazio("Nada deste tipo neste dia.") } else {
                    ScrollView { LazyVStack(alignment: .leading, spacing: 10) { ForEach(cenas) { c in VistaCena(c: c, pasta: diario.pastaDo(d)) { ampliada = $0 } } }.padding(.horizontal, 28).padding(.bottom, 28) }.id(d)
                }
            } else { vazio(busca.isEmpty ? "O que ele ouvir, vir e fizer vai aparecer aqui, separado por dia." : "Nada com “\(busca)”.") }
        }
    }
    private func vazio(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity).padding(40) }
}

struct VistaCena: View {
    let c: Cena, pasta: URL, ampliar: (URL) -> Void
    @ObservedObject private var tocador = Tocador.um
    @State private var aberto = false
    private static let hora: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    private var rotulo: String {
        let app = c.pedido?.app ?? c.falas.first?.app ?? c.imagens.first?.app ?? "", t = c.tipo == .pedido ? "Pedido" : c.tipo == .imagens ? (c.imagens.contains { $0.tipo == .camera } ? "Câmera" : "Tela") : c.reuniao ? "Conversa em reunião" : "Conversa"
        return app.isEmpty ? t : "\(t) · \(app)"
    }
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(Self.hora.string(from: c.em)).font(.system(size: 13).monospacedDigit()).foregroundStyle(.white.opacity(0.55)).frame(width: 40, alignment: .leading).padding(.top, 14)
            VStack(alignment: .leading, spacing: 8) {
                Text(rotulo).font(.system(size: 12, weight: .medium)).foregroundStyle(c.tipo == .pedido ? Tinta.lilas : .white.opacity(0.55))
                if let p = c.pedido {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { if let f = c.falas.first { tocar(f) }; Text(p.pedido).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white) }
                    Text(p.resultado).font(.system(size: 14)).foregroundStyle(p.feito ? .white.opacity(0.78) : Tinta.coral)
                    if !p.passos.isEmpty {
                        Button { aberto.toggle() } label: { Label(aberto ? "Esconder passos" : p.passos.count == 1 ? "Ver 1 passo" : "Ver \(p.passos.count) passos", systemImage: aberto ? "chevron.down" : "chevron.right").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }.buttonStyle(.plain)
                        if aberto { ForEach(Array(p.passos.enumerated()), id: \.offset) { i, s in Text("\(i + 1). \(s)").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)) } }
                    }
                } else { ForEach(c.falas) { f in HStack(alignment: .firstTextBaseline, spacing: 8) { tocar(f); (Text(c.quem(f).map { $0 + "  " } ?? "").font(.system(size: 12, weight: .semibold)).foregroundStyle(f.doMac == true ? Tinta.lilas : Tinta.nevoa) + Text(f.texto).font(.system(size: 14)).foregroundStyle(.white.opacity(0.88)))
                        + Text(f.porque.map { "\n" + (f.entendi.map { "Entendi “\($0)”. " } ?? "") + $0 } ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)) } } }
                if !c.imagens.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 200), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(c.imagens) { m in if let a = m.arquivo { Miniatura(url: pasta.appendingPathComponent(a), nome: m.tipo == .video ? "Vídeo da câmera, \(Int(m.ponto ?? 0)) s" : m.tipo == .camera ? "Foto da câmera" : "Tela: \(m.app) \(m.texto)", ampliar: ampliar) } }
                    }
                }
            }.textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .background(c.tipo == .pedido ? Tinta.lilas.opacity(0.11) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
    @ViewBuilder private func tocar(_ f: Momento) -> some View {
        if let a = f.arquivo {
            let id = f.id.uuidString, on = tocador.tocando == id
            Button { tocador.alternar(id, pasta.appendingPathComponent(a), em: f.ponto ?? 0) } label: { Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: 9)).foregroundStyle(on ? .black : Tinta.lilas).frame(width: 22, height: 22).background(on ? Tinta.lilas : Tinta.lilas.opacity(0.16), in: Circle()) }
                .buttonStyle(.plain).accessibilityLabel(on ? "Parar o áudio" : "Ouvir esta fala")
        }
    }
}
struct Miniatura: View {
    let url: URL, nome: String, ampliar: (URL) -> Void
    @State private var img: NSImage?
    private static let cache = NSCache<NSURL, NSImage>()
    nonisolated static func ler(_ u: URL, _ lado: Int) -> CGImage? {
        Lembranca.miniatura(u, lado)
    }
    var body: some View {
        Button { ampliar(url) } label: {
            Rectangle().fill(.white.opacity(0.06)).frame(height: 88).overlay(alignment: .top) { if let img { Image(nsImage: img).resizable().scaledToFill() } }
                .overlay { if url.pathExtension == "mp4" { Image(systemName: "play.fill").font(.system(size: 15)).foregroundStyle(.white).frame(width: 38, height: 38).background(.black.opacity(0.55), in: Circle()) } }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.12))).contentShape(Rectangle())
        }.buttonStyle(.plain).help(nome).accessibilityLabel(nome).task(id: url) {
            if let c = Self.cache.object(forKey: url as NSURL) { img = c; return }
            let u = url; if let g = await Task.detached(operation: { Self.ler(u, 480) }).value { let n = NSImage(cgImage: g, size: .zero); Self.cache.setObject(n, forKey: url as NSURL); img = n }
        }
    }
}
struct Ampliada: View {
    let url: URL, fechar: () -> Void
    @State private var filme: AVPlayer?
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.82).onTapGesture(perform: fechar)
            if url.pathExtension == "mp4" { VideoPlayer(player: filme).aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(48).frame(maxWidth: .infinity, maxHeight: .infinity).onAppear { let p = AVPlayer(url: url); filme = p; p.play() }.onDisappear { filme?.pause() } }
            else if let i = NSImage(contentsOf: url) { Image(nsImage: i).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(48).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false) }
            HStack(spacing: 8) {
                Button(url.pathExtension == "mp4" ? "Abrir no QuickTime" : "Abrir no Pré-Visualização") { NSWorkspace.shared.open(url) }.buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 32).background(.white.opacity(0.14), in: Capsule())
                Button(action: fechar) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(width: 32, height: 32).background(.white.opacity(0.14), in: Circle()) }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Fechar imagem")
            }.padding(12)
        }
    }
}
