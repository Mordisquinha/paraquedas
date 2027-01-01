// A página não alcança o app. Este script confere a permissão de câmera do site e só então entrega o canal dela ao quadro da extensão.
// A conferência mora aqui, e não em camera.js, porque a página pode chamar o canal por conta própria.
window.addEventListener('message', async e => {
  const porta = e.ports[0]; if (e.source !== window || e.data !== 'paraquedas:abrir' || !porta) return
  const p = await navigator.permissions.query({ name: 'camera' }).catch(() => null)
  if (p?.state !== 'granted') { porta.postMessage({ tipo: 'erro' }); return }
  // Depois de uma atualização, a página aberta fica com o script antigo, que já não alcança a extensão.
  if (!chrome.runtime?.id) { porta.postMessage({ tipo: 'velha' }); return }
  const casa = chrome.runtime.getURL('').slice(0, -1), senha = crypto.randomUUID(), q = document.createElement('iframe'), { port1, port2 } = new MessageChannel()
  q.hidden = true; q.src = chrome.runtime.getURL('ponte.html'); port1.onmessage = () => q.remove()
  // Bloquear a câmera no Chrome corta a imagem na hora.
  p.onchange = () => { if (p.state === 'denied') q.remove() }
  q.addEventListener('load', () => {
    // A senha vai por um caminho que só a extensão usa: um quadro aberto pela própria página nunca a recebe.
    chrome.runtime.sendMessage({ senha }).catch(() => {})
    q.contentWindow.postMessage({ senha }, casa, [porta, port2])
  }, { once: true })
  document.documentElement.append(q)
})
