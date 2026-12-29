import SwiftUI
import AppKit
import Nucleo

/// Tudo o que foi pedido ao Paraquedas, com busca e opção de apagar.
@MainActor final class JanelaHistorico {
    private var janela: NSWindow?
    func abrir(_ m: Memoria, aoApagar: @escaping () -> Void) {
        let v = NSHostingView(rootView: VistaHistorico(registros: m.registros.reversed()) { [weak self] in
            let a = NSAlert(); a.alertStyle = .warning; a.messageText = "Apagar todo o histórico?"
            a.informativeText = "\(m.registros.count) pedidos serão apagados deste Mac. Não dá para desfazer."
            a.addButton(withTitle: "Cancelar"); a.addButton(withTitle: "Apagar")
            guard a.runModal() == .alertSecondButtonReturn else { return }
            do { try m.apagarTudo(); aoApagar(); self?.janela?.close() } catch { NSAlert(error: error).runModal() }
        })
        let w = janela ?? NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 620), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        if janela == nil { w.title = "Histórico"; w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.minSize = .init(width: 420, height: 320); w.center(); janela = w }
        w.contentView = v; NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    static func retrato(_ m: Memoria, _ arq: String) throws {
        let v = NSHostingView(rootView: VistaHistorico(registros: m.registros.reversed()) {}.frame(width: 560, height: 520)); v.appearance = NSAppearance(named: .darkAqua)
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 520), styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = v; v.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        try r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arq))
    }
}
struct VistaHistorico: View {
    let registros: [Registro], apagar: () -> Void
    private static let hora: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    @State private var busca = ""
    private var dias: [(dia: Date, itens: [Registro])] {
        let q = normal(busca), v = q.isEmpty ? registros : registros.filter { normal($0.pedido + " " + $0.resultado + " " + $0.app).contains(q) }
        return Dictionary(grouping: v) { Calendar.current.startOfDay(for: $0.em) }.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }
    private func titulo(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "Hoje" }; if Calendar.current.isDateInYesterday(d) { return "Ontem" }
        return d.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: "pt_BR")))
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                TextField("Buscar no histórico", text: $busca).textFieldStyle(.plain).font(.system(size: 14)).padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Button("Apagar tudo…", action: apagar).buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(Tinta.coral).disabled(registros.isEmpty).opacity(registros.isEmpty ? 0.4 : 1)
            }.padding(.horizontal, 20).padding(.top, 40).padding(.bottom, 12)
            if dias.isEmpty {
                Spacer(); Text(registros.isEmpty ? "Seus pedidos vão aparecer aqui." : "Nenhum pedido com “\(busca)”.").font(.system(size: 14)).foregroundStyle(.white.opacity(0.6)); Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(dias, id: \.dia) { g in
                            Text(titulo(g.dia)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tinta.lilas).padding(.top, 12)
                            ForEach(g.itens) { r in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(Self.hora.string(from: r.em)).font(.system(size: 13).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(r.pedido).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                                        Text(r.resultado).font(.system(size: 13)).foregroundStyle(r.feito ? Color.white.opacity(0.7) : Tinta.coral)
                                    }.textSelection(.enabled); Spacer(minLength: 0)
                                }.padding(12).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
        }.background { Tinta.fundo.overlay(Image(nsImage: Marca.fundo).resizable().scaledToFill().opacity(0.35)).clipped().ignoresSafeArea() }.ignoresSafeArea()
    }
}
