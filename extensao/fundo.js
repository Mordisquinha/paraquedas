// Avisa o app que a extensão está instalada e se recarrega quando ele traz uma versão mais nova.
// Assim um recurso novo chega com a atualização do app, sem cadastrar a extensão de novo.
function ola() {
  const ws = new WebSocket('ws://127.0.0.1:47863'), minha = chrome.runtime.getManifest().version
  ws.onopen = () => ws.send(JSON.stringify({ tipo: 'ola', versao: minha }))
  // Com uma ligação usando a câmera, o app não informa a versão: recarregar agora cortaria a imagem.
  ws.onmessage = e => { const m = JSON.parse(e.data); ws.close(); if (m.versao && m.versao !== minha) recarregar(m.versao) }
  ws.onerror = () => {}
}
// Só recarrega se os arquivos novos já estiverem na pasta; senão ficaria recarregando sem parar.
async function recarregar(nova) { const m = await (await fetch(chrome.runtime.getURL('manifest.json'), { cache: 'no-store' })).json(); if (m.version === nova) chrome.runtime.reload() }
const marcar = () => chrome.alarms.create('ola', { periodInMinutes: 15 })
chrome.runtime.onInstalled.addListener(() => { ola(); marcar() })
chrome.runtime.onStartup.addListener(() => { ola(); marcar() })
chrome.alarms.onAlarm.addListener(ola)
