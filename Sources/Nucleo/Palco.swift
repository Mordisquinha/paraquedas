import AppKit
import AVFoundation
import CoreImage
import Vision

/// Câmera de verdade → corvos → quem quiser ver (o espelho, a extensão do navegador).
public final class Palco: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    public var aoVer: ((CVPixelBuffer) -> Void)?, aoContar: ((String) -> Void)?
    /// Aprendendo o gesto de quem usa: quanto falta (0 a 1) e, no fim, o que deu.
    public var aoEnsinar: ((Double, MaosJuntas.Licao?) -> Void)?
    private var aula: (desde: Double, vistas: [MaosJuntas.Vista])?, modelo = MaosJuntas.Modelo.guardado()
    /// Três segundos olhando o gesto. Enquanto aprende, nada some.
    public func ensinar() { fila.async { self.aula = (0, []) } }
    public func trocar(_ m: MaosJuntas.Modelo) { fila.async { self.modelo = m; self.maos = MaosJuntas() } }
    /// Sumiu (true) ou voltou (false).
    public var aoMudar: ((Bool) -> Void)?
    private let fila = DispatchQueue(label: "palco", qos: .userInteractive), corvos: Corvos, ci = CIContext()
    private var lupa = Lupa(), vidro: Vidro?, ultLupa = 0.0, ultLuz = 0.0, ultDito = 0.0, usaCorvos = true, usaLupa = false
    /// Cada efeito se liga à parte. Com os corvos desligados, o fundo nem é aprendido.
    public func usar(corvos c: Bool, lupa l: Bool) { fila.async { self.usaCorvos = c; if l, self.vidro == nil { self.vidro = Vidro() }; self.usaLupa = l && self.vidro != nil; if !l { self.lupa.fechar() } } }
    /// Por voz ou pelo menu: põe a lupa no meio da imagem, ou tira.
    public func porLupa(_ v: Bool) { fila.async { guard self.usaLupa, self.corvos.estado == .visivel else { return }; if v { if self.lupa.modo == .fora { self.lupa.criar(); self.mudouLupa("criada por pedido") } } else if self.lupa.modo != .fora { self.lupa.fechar(); self.mudouLupa("tirada por pedido") } } }
    /// A lupa entrou (true) ou saiu (false).
    public var aoLupa: ((Bool) -> Void)?
    private var temLupa = false
    private func mudouLupa(_ o: String) { aoContar?("lupa: \(o)"); let v = lupa.modo != .fora; if v != temLupa { temLupa = v; aoLupa?(v) } }
    /// As mãos e a lupa. Parada, olha dez vezes por segundo, num quadro em que o jutsu não está sendo lido; com a mão nela, quase todo quadro.
    private func olharLupa(_ q: CVPixelBuffer, _ s: Double) {
        guard corvos.estado == .visivel else { if lupa.modo != .fora { lupa.fechar(); mudouLupa("saiu com você") }; return }
        guard s - ultLupa > (lupa.ocupada ? 0.03 : 0.09), s != ultMao else { return }; ultLupa = s
        if !usaCorvos, s - ultLuz > 1 { ultLuz = s; luz = Double(Camera.medir(q)?.1 ?? 0) } // com os corvos, quem mede é o fundo
        var m = luz > 0 && luz < 0.2 ? nil : Lupa.ler(q)
        if m == nil { let l = CIImage(cvPixelBuffer: q), k = 640 / l.extent.width, i = l.transformed(by: .init(scaleX: k, y: k)).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: min(3, log2(0.4 / max(0.03, luz)))]); m = ci.createCGImage(i, from: i.extent.integral).map { Lupa.ler($0) } }
        for p in lupa.sumiu(m ?? [], s) { m = Lupa.juntar(m ?? [], Lupa.ler(q, em: p.onde, lado: p.lado)) }
        if let o = lupa.entrar(m ?? [], s) { mudouLupa(o) }
        // Sem isto, "não excluiu" na ligação não deixa pista. Só números, quatro vezes por segundo.
        if let l = lupa.leitura, s - ultDito > 0.25 { ultDito = s; aoContar?("mão na lupa: \(l)") }
    }
    private var busca = MaosJuntas.Busca(), placar = (nada: 0, mao: 0, jutsu: 0, perto: 9.0), recusas: [String: Int] = [:]
    private var sessao: AVCaptureSession?, maos = MaosJuntas(), rosto: CGRect?, ultRosto = 0.0, ultMao = 0.0, ultFundo = 0.0, pedido = false, tempos: [Double] = [], ultConta = 0.0, comeco = 0.0, luz = 0.0, vistoRosto = -9.0, ultLeitura = MaosJuntas.Leitura.nada, esperar: Double?, aprendidos = 0
    private let recorte: VNGeneratePersonSegmentationRequest = { let r = VNGeneratePersonSegmentationRequest(); r.qualityLevel = .balanced; r.outputPixelFormat = kCVPixelFormatType_OneComponent8; return r }(), seguida = VNSequenceRequestHandler()
    /// Compila o desenho dos corvos: leva um instante, chame fora da tela. Sem placa de vídeo compatível, devolve nil.
    public static func novo() -> Palco? { Corvos().map(Palco.init) }
    private init(_ c: Corvos) { corvos = c; super.init() }

    public func ligar() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw Camera.Erro.semPermissao }
        try fila.sync {
            CameraDividida.soltar?(); let s = AVCaptureSession(), o = AVCaptureVideoDataOutput(); o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]; o.alwaysDiscardsLateVideoFrames = true; o.setSampleBufferDelegate(self, queue: fila)
            guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) ?? AVCaptureDevice.default(for: .video), let e = try? AVCaptureDeviceInput(device: d), s.canAddInput(e), s.canAddOutput(o) else { throw Camera.Erro.semCamera }
            s.sessionPreset = .hd1280x720; s.addInput(e); s.addOutput(o); sessao = s; s.startRunning()
        }
    }
    public func desligar() { fila.sync { sessao?.stopRunning(); sessao = nil } }
    public func alternar() { fila.async { self.pedido = true } }
    /// Por voz ou pelo menu: some só se está à vista, volta só se sumiu.
    public func pedir(sumir: Bool) { fila.async { if self.corvos.estado == (sumir ? .visivel : .sumido), self.usaCorvos || !sumir { self.pedido = true } else if !sumir { self.esperar = nil } } }

    public func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) { if let q = b.imageBuffer { receber(q, ProcessInfo.processInfo.systemUptime) } }
    /// O fundo só vale com a luz da câmera assentada e com a máscara de fato em cima da pessoa.
    private func confiavel(_ m: CVPixelBuffer, _ q: CVPixelBuffer, _ s: Double) -> Bool {
        let antes = luz; luz = Double(Camera.medir(q)?.1 ?? 0); guard s - comeco > 1.5, antes > 0, abs(luz - antes) < 0.08 * antes + 0.004 else { return false }
        let c = Corvos.cobre(m, rosto: s - vistoRosto < 1.5 ? rosto : nil); return s - vistoRosto < 1.5 ? c.rosto : c.area > 0.05 || s - vistoRosto > 3
    }
    private func aprender(_ a: (desde: Double, vistas: [MaosJuntas.Vista]), _ v: MaosJuntas.Vista, _ s: Double) {
        let de = a.desde == 0 ? s : a.desde, t = a.vistas + [v]; guard s - de >= 3 else { aula = (de, t); aoEnsinar?((s - de) / 3, nil); return }
        aula = nil; maos = MaosJuntas(solto: false); let l = MaosJuntas.aprender(t); if case .aprendi(let m) = l { modelo = m; m.guardar() }; aoEnsinar?(1, l)
    }
    private func contar(_ v: MaosJuntas.Vista) {
        switch v.leitura { case .nada: placar.nada += 1; case .mao: placar.mao += 1; recusas[v.motivo, default: 0] += 1; case .jutsu: placar.jutsu += 1 }
        if let d = v.desenho { placar.perto = min(placar.perto, modelo.desenho.longe(d)) }
    }
    public private(set) var sabeFundo = false
    func receber(_ q: CVPixelBuffer, _ s: Double) {
        let t = Date(); if comeco == 0 { comeco = s }
        if usaCorvos, s - ultMao > 0.1, !corvos.emTransicao, !lupa.ocupada { ultMao = s // no meio do efeito, o processador é todo dele
            if s - ultRosto > 0.5 || rosto == nil { ultRosto = s; if let r = MaosJuntas.rosto(q) { rosto = r; vistoRosto = s } } // mãos no rosto podem escondê-lo: vale o último
            if let r = rosto { let v = busca.ler(q, rosto: r, luz: luz, modelo: modelo, ci); contar(v); if v.leitura != ultLeitura { ultLeitura = v.leitura; aoContar?("mãos: \(v.leitura)") }
                if let x = aula { aprender(x, v, s) } else if maos.entrar(v, s) { pedido = true; aoContar?("gesto reconhecido") } } else if let x = aula { aprender(x, .init(.nada), s) } }
        if usaLupa { olharLupa(q, s) }
        if !usaCorvos, corvos.estado == .sumido { pedido = true } // desligou os corvos fora da imagem: sem o gesto, não teria como voltar
        var vai = pedido && !corvos.emTransicao; pedido = false
        // Gesto antes de conhecer a parede: espera um instante em vez de sumir pela metade.
        if vai, corvos.estado == .visivel, !sabeFundo { vai = false; esperar = s }; if let e = esperar { if sabeFundo { vai = true; esperar = nil } else if s - e > 4 { esperar = nil; aoContar?("ainda não conheço o fundo") } }
        if vai || corvos.emTransicao || usaCorvos && s - ultFundo > 0.5 && corvos.estado == .visivel {
            if (try? seguida.perform([recorte], on: q)) != nil, let m = recorte.results?.first?.pixelBuffer { corvos.por(mascara: m)
                if s - ultFundo > 0.5, corvos.estado == .visivel { ultFundo = s; if confiavel(m, q, s) { corvos.aprender(q); aprendidos += 1; if corvos.mexeu { aoContar?("a câmera mudou de lugar"); aprendidos = 1; sabeFundo = false }; if aprendidos == 3, !sabeFundo { sabeFundo = true; aoContar?("fundo pronto") } } } } }
        if vai, corvos.alternar(s) { aoContar?(corvos.estado == .sumindo ? "sumindo" : "voltando"); aoMudar?(corvos.estado == .sumindo) }
        if let r = corvos.quadro(q, s) { if usaLupa, corvos.estado == .visivel, let v = lupa.andar(s), let vidro { aoVer?(vidro.por(r, v)) } else { aoVer?(r) } }
        tempos.append(Date().timeIntervalSince(t) * 1000); if s - ultConta > 5 { ultConta = s
            // Só números: sem isto, "não funcionou" na ligação não deixa pista nenhuma.
            if placar.mao + placar.jutsu > 0 || rosto == nil { aoContar?(String(format: "placar: jutsu %d, outra mão %d, sem mão %d, mais perto %.2f, recusas %@, rosto %.2f, luz %.2f, fundo %@", placar.jutsu, placar.mao, placar.nada, placar.perto, recusas.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " "), rosto?.height ?? 0, luz, sabeFundo ? "sim" : "não")) }; placar = (0, 0, 0, 9); recusas = [:]; let o = tempos.sorted(); aoContar?(String(format: "%d quadros, mediana %.0f ms, p95 %.0f ms", o.count, o[o.count / 2], o[o.count * 95 / 100])); tempos = [] }
    }
}
