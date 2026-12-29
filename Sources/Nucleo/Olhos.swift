import AppKit
import ApplicationServices
import ScreenCaptureKit

public struct Elemento { public let id: Int, papel: String, nome: String, valor: String, quadro: CGRect; let ax: AXUIElement }
public struct Tela { public let app: String, titulo: String, pid: pid_t, janela: CGRect, escala: CGFloat, jpeg: Data, elementos: [Elemento]
    /// Texto que acompanha a imagem. Senhas nunca entram.
    public var lista: String {
        elementos.map { e in "\(e.id) \(e.papel) \"\(e.nome.prefix(80))\"" + (e.valor.isEmpty ? "" : " valor=\"\(e.valor.prefix(80))\"")
            + " (\(Int((e.quadro.midX - janela.minX) * escala)),\(Int((e.quadro.midY - janela.minY) * escala)))" }.joined(separator: "\n")
    }
}

@MainActor public enum Olhos {
    public enum Erro: LocalizedError { case semJanela, semTela
        public var errorDescription: String? { self == .semJanela ? "Não há janela aberta em foco" : "Falta a permissão de Gravação de Tela" } }
    static let papeis: [String: String] = ["AXButton": "botão", "AXTextField": "campo", "AXTextArea": "área de texto", "AXCheckBox": "caixa", "AXRadioButton": "opção",
        "AXPopUpButton": "menu", "AXMenuButton": "menu", "AXLink": "link", "AXComboBox": "campo", "AXSlider": "controle", "AXRow": "linha", "AXCell": "célula",
        "AXTab": "aba", "AXImage": "imagem", "AXStaticText": "texto", "AXDisclosureTriangle": "expandir", "AXSearchField": "busca", "AXSwitch": "chave"]

    public static func olhar(pid: pid_t, janela fixa: AXUIElement? = nil) async throws -> Tela {
        guard CGPreflightScreenCaptureAccess() else { throw Erro.semTela }
        let raiz = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(raiz, 0.4)
        AXUIElementSetAttributeValue(raiz, "AXManualAccessibility" as CFString, kCFBooleanTrue) // apps Electron só expõem elementos assim
        guard let j = fixa ?? Maos.attr(raiz, kAXFocusedWindowAttribute) ?? Maos.attr(raiz, kAXMainWindowAttribute) ?? (Maos.attr(raiz, kAXWindowsAttribute) as? [AXUIElement])?.first else { throw Erro.semJanela }
        let janela = j as! AXUIElement
        guard let q = quadro(janela) else { throw Erro.semJanela }
        async let foto = fotografar(pid: pid, quadro: q, painel: Alcance.doSistema(pid), escondida: fixa != nil)
        let els = elementos(janela, dentro: q)
        let (jpeg, escala) = try await foto
        return Tela(app: NSRunningApplication(processIdentifier: pid)?.localizedName ?? "", titulo: Maos.attr(janela, kAXTitleAttribute) as? String ?? "",
                    pid: pid, janela: q, escala: escala, jpeg: jpeg, elementos: els)
    }

    static func janelaEmFoco(_ pid: pid_t) -> AXUIElement? { Maos.attr(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute).map { $0 as! AXUIElement } }

    nonisolated static func fotografar(pid: pid_t, quadro: CGRect, painel: Bool = false, escondida: Bool = false) async throws -> (Data, CGFloat) {
        let c = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: !escondida)
        guard let w = c.windows.filter({ $0.owningApplication?.processID == pid && ($0.windowLayer == 0 || painel) })
            .min(by: { dif($0.frame, quadro) < dif($1.frame, quadro) }), dif(w.frame, quadro) < 40 else { throw Erro.semJanela }
        let escala = min(1, 1280 / max(w.frame.width, w.frame.height))
        let conf = SCStreamConfiguration(); conf.width = Int(w.frame.width * escala); conf.height = Int(w.frame.height * escala); conf.showsCursor = false; conf.ignoreShadowsSingleWindow = true
        let img = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: conf)
        guard let d = NSBitmapImageRep(cgImage: img).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { throw Erro.semJanela }
        return (d, escala)
    }
    nonisolated static func dif(_ a: CGRect, _ b: CGRect) -> CGFloat { abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height) }

    static func quadro(_ e: AXUIElement) -> CGRect? {
        guard let p = Maos.attr(e, kAXPositionAttribute), let t = Maos.attr(e, kAXSizeAttribute) else { return nil }
        return ret(p, t)
    }
    static func ret(_ p: CFTypeRef, _ t: CFTypeRef) -> CGRect? {
        guard CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(t) == AXValueGetTypeID() else { return nil }
        var o = CGPoint.zero, s = CGSize.zero
        return AXValueGetValue(p as! AXValue, .cgPoint, &o) && AXValueGetValue(t as! AXValue, .cgSize, &s) ? CGRect(origin: o, size: s) : nil
    }

    static func elementos(_ janela: AXUIElement, dentro: CGRect) -> [Elemento] {
        let attrs = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute, kAXSubroleAttribute, kAXPlaceholderValueAttribute, kAXHelpAttribute] as CFArray
        var fila = [janela], i = 0, r: [Elemento] = []; let fim = Date().addingTimeInterval(0.9)
        while i < fila.count, r.count < 180, Date() < fim {
            let e = fila[i]; i += 1
            var vs: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(e, attrs, [], &vs) == .success, let v = vs as? [AnyObject], v.count == 10 else { continue }
            func s(_ k: Int) -> String { (v[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            let q = ret(v[4], v[5])
            if let q, i > 1, !q.intersects(dentro), q.width > 0 { continue }
            fila += v[6] as? [AXUIElement] ?? []
            guard let papel = papeis[s(0)], let q, q.width > 2, q.height > 2 else { continue }
            let senha = s(7) == kAXSecureTextFieldSubrole
            var nome = [s(1), s(2), s(8), s(9)].first { !$0.isEmpty } ?? ""
            var valor = senha ? "(senha)" : (v[3] as? String ?? (v[3] as? NSNumber).map { "\($0)" } ?? "")
            if papel == "texto" { nome = valor; valor = "" }
            if nome.isEmpty, ["texto", "célula", "linha", "imagem"].contains(papel) { continue }
            r.append(Elemento(id: r.count + 1, papel: papel, nome: nome, valor: valor, quadro: q, ax: e))
        }
        return r
    }
}
