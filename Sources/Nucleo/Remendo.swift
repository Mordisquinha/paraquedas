import simd

/// Completa o pedaço do fundo que a pessoa sempre tapou.
/// Cada linha que chega ao corpo de um lado (rodapé, cabeceira, prateleira) é procurada do outro lado, e as duas são ligadas por trás dele.
/// O que sobrar de diferença com a borda é diluído sem emenda.
enum Remendo {
    /// `v`: cor em xyz, w ≥ 0,5 onde o fundo é conhecido. Devolve tudo preenchido.
    static func completar(_ v: inout [SIMD4<Float>], _ l: Int, _ a: Int) {
        let falta = (0..<l * a).filter { v[$0].w < 0.5 }; guard !falta.isEmpty, falta.count < l * a * 97 / 100 else { return }
        var chute = [SIMD4<Float>](repeating: .zero, count: l * a) // w: peso
        // Trechos de linhas seguidas com buraco; em cada linha vale do primeiro ao último ponto tapado.
        var esq = [Int](repeating: -1, count: a), dir = esq
        for i in falta { let y = i / l, x = i % l; if esq[y] < 0 { esq[y] = x }; dir[y] = x }
        var y = 0; while y < a { guard esq[y] >= 0 else { y += 1; continue }; var f = y; while f + 1 < a, esq[f + 1] >= 0 { f += 1 }; ligar(v, l, a, y, f, esq, dir, &chute); y = f + 1 }
        // Onde nenhuma linha passou, usa a mais próxima na vertical.
        for i in falta where chute[i].w > 0 { chute[i] /= chute[i].w }
        for x in 0..<l { var ult = -1; for y in 0..<a where v[y * l + x].w < 0.5 && chute[y * l + x].w > 0 { if ult >= 0, y - ult > 1 { let p = chute[ult * l + x], q = chute[y * l + x]; for k in ult + 1..<y where v[k * l + x].w < 0.5 { chute[k * l + x] = p + (q - p) * (Float(k - ult) / Float(y - ult)) } }; ult = y } }
        var dif = [SIMD4<Float>](repeating: .zero, count: l * a); let oco = falta.filter { chute[$0].w == 0 }
        if !oco.isEmpty { var soma = SIMD4<Float>.zero; for i in 0..<l * a where v[i].w >= 0.5 { soma += v[i] }; soma /= max(1, soma.w); for i in oco { chute[i] = soma } }
        for _ in 0..<140 { for i in falta { let x = i % l, y = i / l, c = chute[i]; var s = SIMD4<Float>.zero, n: Float = 0
            func viz(_ j: Int) { s += v[j].w >= 0.5 ? v[j] - c : dif[j]; n += 1 }
            if x > 0 { viz(i - 1) }; if x < l - 1 { viz(i + 1) }; if y > 0 { viz(i - l) }; if y < a - 1 { viz(i + l) }; dif[i] += (s / n - dif[i]) * 1.75 } }
        for i in falta { var c = simd_clamp(chute[i] + dif[i], .zero, .one); c.w = 0; v[i] = c }
    }

    private static func ligar(_ v: [SIMD4<Float>], _ l: Int, _ a: Int, _ y0: Int, _ y1: Int, _ esq: [Int], _ dir: [Int], _ chute: inout [SIMD4<Float>]) {
        // Um pouco acima do buraco também conta: uma linha inclinada pode entrar por ali.
        let t0 = max(0, y0 - a / 8), n = y1 - t0 + 1; guard n > 2 else { return }
        func borda(_ y: Int, _ lado: Int) -> (x: Int, cor: SIMD4<Float>)? {
            let x = lado < 0 ? esq[max(y, y0)] - 1 : dir[max(y, y0)] + 1; var s = SIMD4<Float>.zero; for k in 0..<4 { let p = x + lado * k; if p >= 0, p < l, v[y * l + p].w >= 0.5 { s += v[y * l + p] } }; return s.w > 0 ? (x, s / s.w) : nil }
        var e = (0..<n).map { borda(t0 + $0, -1) }, d = (0..<n).map { borda(t0 + $0, 1) }
        // Corpo encostado na borda do quadro: aquele lado não se vê, então vale a cor do outro, na mesma altura.
        // Se os dois lados vinham quase iguais, mantém a pequena diferença entre eles; se eram coisas distintas, não.
        func falta(_ de: inout [(x: Int, cor: SIMD4<Float>)?], _ outro: [(x: Int, cor: SIMD4<Float>)?], _ x: (Int) -> Int) {
            var ajuste = SIMD4<Float>.zero; for i in 0..<n { guard let o = outro[i] else { continue }
                if let c = de[i] { let z = c.cor - o.cor; ajuste = simd_length(z) < 0.18 * simd_length(o.cor) ? z : .zero } else { var c = simd_clamp(o.cor + ajuste, .zero, .one); c.w = 1; de[i] = (x(max(t0 + i, y0)), c) } } }
        let eu = e; falta(&e, d) { max(0, esq[$0] - 1) }; falta(&d, eu) { min(l - 1, dir[$0] + 1) }
        let bons = (0..<n).filter { e[$0] != nil && d[$0] != nil }; guard let p = bons.first, let u = bons.last, u - p > 2, bons.count == u - p + 1 else { return }
        let m = u - p + 1, E = (p...u).map { e[$0]! }, D = (p...u).map { d[$0]! }
        // Compara cor e, com mais peso, a mudança de cor: é ela que marca a linha. A escala segue o contraste da cena, para valer no escuro.
        func perfil(_ c: [SIMD4<Float>]) -> [(SIMD4<Float>, SIMD4<Float>)] { (0..<m).map { (c[$0], c[min(m - 1, $0 + 2)] - c[max(0, $0 - 2)]) } }
        let pe = perfil(E.map(\.cor)), pd = perfil(D.map(\.cor)); var media = SIMD4<Float>.zero; for c in E + D { media += c.cor }; media /= Float(2 * m); media.w = 0; var vari: Float = 0; for c in E + D { var z = c.cor - media; z.w = 0; vari += simd_dot(z, z) }; // Parede lisa não tem linha para achar: sem esse piso, o ruído viraria linha.
        let escala = 1 / max(vari / Float(2 * m), 0.02 * simd_dot(media, media) + 1e-5); 
        let faixa = max(6, a / 5), inf = Float.greatestFiniteMagnitude / 4; var custo = [Float](repeating: inf, count: m * m), veio = [UInt8](repeating: 0, count: m * m)
        for i in 0..<m { for j in max(0, i - faixa)...min(m - 1, i + faixa) {
            let c = pe[i].0 - pd[j].0, g = pe[i].1 - pd[j].1, aqui = (simd_dot(c, c) + 3 * simd_dot(g, g)) * escala + 0.004 * Float(abs(i - j))
            if i == 0 || j == 0 { custo[i * m + j] = aqui + 0.02 * Float(i + j); continue }
            let x = custo[(i - 1) * m + j - 1], y = custo[(i - 1) * m + j] + 0.03, z = custo[i * m + j - 1] + 0.03; let k = min(x, y, z); custo[i * m + j] = aqui + k; veio[i * m + j] = k == x ? 0 : k == y ? 1 : 2 } }
        var i = m - 1, j = m - 1
        while true {
            let (xa, ca) = E[i], (xb, cb) = D[j], ya = Float(t0 + p + i), yb = Float(t0 + p + j)
            if xb > xa { for x in max(0, xa)...min(l - 1, xb) { let f = Float(x - xa) / Float(xb - xa), y = ya + (yb - ya) * f, k0 = Int(y.rounded(.down)); var c = ca + (cb - ca) * f; c.w = 1; for k in [k0, k0 + 1] where k >= 0 && k < a && v[k * l + x].w < 0.5 { let w = 1 - abs(y - Float(k)); if w > 0 { chute[k * l + x] += c * w } } } }
            if i == 0 || j == 0 { break }
            switch veio[i * m + j] { case 0: i -= 1; j -= 1; case 1: i -= 1; default: j -= 1 }
        }
    }
}
