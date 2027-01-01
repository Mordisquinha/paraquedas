// Recebe a imagem pronta do app, neste Mac, e passa à página. Nada vai para a internet por aqui.
let canal, fim, ws, acabou = false, pedido
const senhas = new Set()
chrome.runtime.onMessage.addListener((m, de) => { if (de.id === chrome.runtime.id && typeof m?.senha === 'string') { senhas.add(m.senha); conferir() } })
addEventListener('message', e => { if (e.source === parent && typeof e.data?.senha === 'string' && e.ports.length === 2 && !pedido) { pedido = e; conferir() } })
// Só abre para quem passou por rele.js, que já conferiu a permissão de câmera do site.
function conferir() {
  if (canal || !pedido || !senhas.has(pedido.data.senha)) return
  [canal, fim] = pedido.ports; canal.onmessage = m => { if (m.data === 'fim') { acabou = true; ws?.close(); setTimeout(() => fim.postMessage(0), 50) } }; ligar()
}
function ligar() {
  if (acabou) return
  let abriu = false; ws = new WebSocket('ws://127.0.0.1:47863'); ws.binaryType = 'arraybuffer'
  ws.onopen = () => { abriu = true; ws.send(JSON.stringify({ tipo: 'video', versao: chrome.runtime.getManifest().version })) }
  ws.onmessage = async e => {
    if (typeof e.data === 'string') { canal.postMessage(JSON.parse(e.data)); return }
    const sumida = new Uint8Array(e.data, 0, 1)[0] === 1
    try { const q = await createImageBitmap(new Blob([new Uint8Array(e.data, 1)], { type: 'image/jpeg' })); canal.postMessage({ tipo: 'quadro', q, sumida }, [q]) } catch {}
    if (ws?.readyState === 1) ws.send('q') // só então vem o próximo: atrasado não se acumula
  }
  ws.onclose = () => { canal.postMessage({ tipo: abriu ? 'caiu' : 'fechado' }); if (!acabou) setTimeout(ligar, 1000) }
}
