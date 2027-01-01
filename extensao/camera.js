// Acrescenta a câmera "Paraquedas" à lista da página. As outras câmeras continuam como são.
(() => {
  const P = window.MediaDevices?.prototype; if (!P || !window.MediaStreamTrackGenerator) return
  const ID = 'c0705'.padEnd(64, '0'), NOME = 'Paraquedas'
  const pedir = P.getUserMedia, listar = P.enumerateDevices

  P.enumerateDevices = async function () {
    const l = await listar.call(this); if (!l.some(d => d.kind === 'videoinput' && d.label)) return l // sem permissão, a página não vê nomes
    const v = { deviceId: ID, groupId: ID, kind: 'videoinput', label: NOME }, d = Object.create((window.InputDeviceInfo ?? MediaDeviceInfo).prototype)
    for (const k in v) Object.defineProperty(d, k, { value: v[k], enumerable: true })
    Object.defineProperty(d, 'toJSON', { value: () => ({ ...v }) }); Object.defineProperty(d, 'getCapabilities', { value: () => capacidades() }); return [...l, d]
  }
  const capacidades = () => ({ deviceId: ID, groupId: ID, width: { min: 1, max: 1280 }, height: { min: 1, max: 720 }, frameRate: { min: 0, max: 30 }, aspectRatio: { min: 0.1, max: 10 }, facingMode: [], resizeMode: ['none'] })
  const ids = v => { const d = v?.deviceId; return [d, d?.exact, d?.ideal].flat().filter(x => typeof x === 'string') }
  const semId = v => { if (typeof v !== 'object') return v; const { deviceId, groupId, ...r } = v; return Object.keys(r).length ? r : true }

  P.getUserMedia = async function (c) {
    if (!ids(c?.video).includes(ID)) return pedir.call(this, c)
    // A permissão de câmera do site continua mandando.
    const p = await navigator.permissions.query({ name: 'camera' }).catch(() => null)
    if (p?.state !== 'granted') (await pedir.call(this, { video: true })).getTracks().forEach(t => t.stop())
    const som = c.audio ? pedir.call(this, { audio: c.audio }) : Promise.resolve(null); som.catch(() => {})
    const normal = async () => (await pedir.call(this, { video: semId(c.video) })).getVideoTracks()[0]
    let v; try { v = await doApp(normal) } catch (e) { avisar(e.message); v = await normal() }
    try { return new MediaStream([...((await som)?.getAudioTracks() ?? []), v]) } catch (e) { v.stop(); throw e }
  }

  /// A imagem vem do app. Se ele cair com a pessoa sumida, a cena vazia fica: nunca mostra quem pediu para sumir.
  function doApp(normal) {
    return new Promise((certo, errado) => {
      const g = new MediaStreamTrackGenerator({ kind: 'video' }), w = g.writable.getWriter(), { port1: canal, port2 } = new MessageChannel(), vivas = new Set()
      let pronta = false, acabou = false, sumida = false, presa = false, ultimo = null, visto = 0, real = null
      const por = f => { if (acabou) { f.close(); return } w.write(f).catch(() => fim()) }
      const guardar = q => { ultimo?.close(); ultimo = q }
      const fim = () => { if (acabou) return; acabou = true; clearInterval(ronda); canal.postMessage('fim'); ultimo?.close(); ultimo = null; real?.stop(); w.close().catch(() => {}); avisar('') }
      const vestir = t => {
        vivas.add(t); const s = { stop: t.stop.bind(t), clone: t.clone.bind(t), getSettings: t.getSettings.bind(t) }
        Object.defineProperties(t, {
          label: { get: () => NOME }, getCapabilities: { value: capacidades }, applyConstraints: { value: async () => {} }, getConstraints: { value: () => ({ deviceId: { exact: ID } }) },
          getSettings: { value: () => ({ width: 1280, height: 720, frameRate: 30, aspectRatio: 16 / 9, resizeMode: 'none', ...s.getSettings(), deviceId: ID, groupId: ID }) },
          stop: { value: () => { s.stop(); vivas.delete(t); if (!vivas.size) fim() } }, clone: { value: () => vestir(s.clone()) },
        }); return t
      }
      const pegarReal = async () => {
        real = {stop() {}}; try { real = await normal() } catch { real = null; return }
        if (acabou || Date.now() - visto < 1000) { real.stop(); real = null; return }
        const l = new MediaStreamTrackProcessor({ track: real }).readable.getReader(), eu = real
        for (;;) { const { value: f, done } = await l.read(); if (done) break; if (real !== eu) { f.close(); break } por(f) }
      }
      canal.onmessage = ({ data: m }) => {
        if (m.tipo === 'quadro') {
          // O app voltou, mas esqueceu que a pessoa estava fora: espera ela decidir.
          if (presa && !m.sumida) { m.q.close(); visto = Date.now(); return }
          if (presa) { presa = false; avisar('') }
          if (real) { real.stop(); real = null; avisar('') }
          sumida = m.sumida; visto = Date.now(); guardar(m.q); por(new VideoFrame(m.q, { timestamp: performance.now() * 1000 }))
          if (!pronta) { pronta = true; certo(vestir(g)) }
        } else if (!pronta) { if (m.tipo === 'fechado') falhar('Abra o Paraquedas para usar os efeitos dele. Por enquanto, usei a câmera normal.'); else if (m.tipo === 'desligado') falhar('Nenhum efeito de câmera está ligado no Paraquedas. Usei a câmera normal.'); else if (m.tipo === 'velha') falhar('O Paraquedas foi atualizado. Recarregue a página para usar os efeitos dele.'); else if (m.tipo === 'erro') falhar('O Paraquedas não conseguiu abrir a câmera. Usei a câmera normal.') }
      }
      const falhar = t => { clearTimeout(prazo); fim(); errado(new Error(t)) }
      const prazo = setTimeout(() => { if (!pronta) falhar('O Paraquedas demorou para responder. Usei a câmera normal.') }, 8000)
      const ronda = setInterval(() => {
        if (!pronta || Date.now() - visto < 1500 && !presa) return
        if (sumida || presa) { if (!presa) { presa = true; avisar('O Paraquedas parou. Você continua fora da imagem.', 'Voltar para a imagem', () => { presa = false; sumida = false; avisar('') }) } if (ultimo) por(new VideoFrame(ultimo, { timestamp: performance.now() * 1000 })) }
        else if (!real && Date.now() - visto > 2500) { avisar('O Paraquedas parou. Usei a câmera normal.'); pegarReal() }
        else if (!real && ultimo) por(new VideoFrame(ultimo, { timestamp: performance.now() * 1000 }))
      }, 200)
      window.postMessage('paraquedas:abrir', location.origin, [port2])
    })
  }

  let caixa, apagar
  function avisar(t, botao, f) {
    clearTimeout(apagar); caixa?.remove(); caixa = null; if (!t) return
    caixa = document.createElement('div'); caixa.setAttribute('role', 'status'); caixa.style.cssText = 'position:fixed;z-index:2147483647;left:50%;top:16px;transform:translateX(-50%);display:flex;gap:14px;align-items:center;max-width:90vw;padding:12px 18px;border-radius:14px;background:#0b0714;color:#fff;border:1px solid #b794f6;font:14px/1.4 -apple-system,system-ui,sans-serif'
    const s = document.createElement('span'); s.textContent = t; caixa.append(s)
    if (botao) { const b = document.createElement('button'); b.textContent = botao; b.style.cssText = 'font:inherit;font-weight:600;padding:7px 14px;border:0;border-radius:10px;background:#b794f6;color:#0b0714;cursor:pointer;white-space:nowrap'; b.onclick = f; caixa.append(b) } else apagar = setTimeout(() => avisar(''), 7000)
    document.documentElement.append(caixa)
  }
})()
