const por = (t, s) => { document.getElementById('t').textContent = t; document.getElementById('s').textContent = s }
const ws = new WebSocket('ws://127.0.0.1:47863')
ws.onopen = () => ws.send(JSON.stringify({ tipo: 'ola', versao: chrome.runtime.getManifest().version }))
ws.onmessage = e => { const m = JSON.parse(e.data); ws.close(); por('Conectado ao Paraquedas', m.ligado ? 'Nas ligações, escolha a câmera Paraquedas. Se ela não aparecer, recarregue a página.' : 'Para usar a câmera dele nas ligações, ligue um efeito em Efeitos visuais, no menu do Paraquedas.') }
ws.onerror = () => por('Abra o Paraquedas', 'A extensão funciona junto com o app no Mac.')
