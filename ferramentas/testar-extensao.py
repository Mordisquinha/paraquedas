#!/usr/bin/env python3
"""Testa a extensão num Chrome à parte: sem janela, perfil vazio, câmera de mentira e a imagem inventada de `piloto ponteprova`.
Uso: ferramentas/testar-extensao.py [endereço] [--atualizacao]. Não usa a sua câmera, a sua conta nem o seu Chrome."""
import base64, fcntl, json, os, re, select, shutil, signal, socket, subprocess, sys, tempfile, time
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Porta própria: na do app de verdade, o teste abriria a câmera de quem usa o Mac.
PORTA = 47865 if '--atualizacao' in sys.argv else 47864
ENDERECOS = [a for a in sys.argv[1:] if a.startswith('http')]; URL = ENDERECOS[0] if ENDERECOS else 'https://meet.google.com/aaa-aaaa-aaa'
ID = re.search(r'extensao = "(\w+)"', open(RAIZ + '/Sources/Nucleo/Ponte.swift').read()).group(1); falhas = 0
VERSAO = json.load(open(RAIZ + '/extensao/manifest.json'))['version']

def ver(ok, nome):
    global falhas; falhas += not ok; print('ok  ' if ok else 'FALHA', nome, flush=True)

def copia(pasta):
    """A extensão como ela é, trocando só a porta."""
    d = pasta + '/e'; shutil.copytree(RAIZ + '/extensao', d); trocas = 0
    for n in os.listdir(d):
        if n.endswith('.js'):
            x = open(f'{d}/{n}').read(); trocas += x.count('127.0.0.1:47863'); open(f'{d}/{n}', 'w').write(x.replace('127.0.0.1:47863', f'127.0.0.1:{PORTA}'))
    assert trocas == 3, 'a porta mudou de lugar na extensão'; return d

def bater(origem):
    """O que um programa qualquer deste Mac recebe ao tentar a porta."""
    s = socket.create_connection(('127.0.0.1', PORTA), 3); s.settimeout(2)
    s.sendall(('GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ' + base64.b64encode(os.urandom(16)).decode() + '\r\n' + (f'Origin: {origem}\r\n' if origem else '') + '\r\n').encode())
    m = b'{"tipo":"video"}'; k = os.urandom(4)
    try:
        r = s.recv(4096); s.sendall(bytes([0x81, 0x80 | len(m)]) + k + bytes(c ^ k[i % 4] for i, c in enumerate(m))); d = b''
        while len(d) < 3000:
            x = s.recv(65536)
            if not x: break
            d += x
        return r.split(b'\r\n')[0].decode(), len(d)
    except (socket.timeout, OSError): return 'fechou', 0

class Chrome:
    def __init__(self):
        self.perfil = tempfile.mkdtemp(prefix='paraquedas-chrome-'); a, self.w = os.pipe(); self.r, b = os.pipe(); self.n = 0; self.buf = b''; self.eventos = []
        # O Chrome lê ordens no fio 3 e responde no 4.
        a2, b2 = fcntl.fcntl(a, fcntl.F_DUPFD, 20), fcntl.fcntl(b, fcntl.F_DUPFD, 20)
        self.p = subprocess.Popen(['/bin/bash', '-c', f'exec "$@" 3<&{a2} 4>&{b2}', 'x', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '--headless=new', '--remote-debugging-pipe', '--enable-unsafe-extension-debugging', f'--user-data-dir={self.perfil}', '--no-first-run', '--no-default-browser-check', '--disable-sync', '--use-mock-keychain', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--mute-audio', 'about:blank'], pass_fds=(a2, b2), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for f in (a, b, a2, b2): os.close(f)
    def pedir(self, m, sessao=None, prazo=25, **p):
        self.n += 1; n = self.n; d = {'id': n, 'method': m, 'params': p}
        if sessao: d['sessionId'] = sessao
        os.write(self.w, json.dumps(d).encode() + b'\0'); t = time.time()
        while time.time() - t < prazo:
            while b'\0' in self.buf:
                x, self.buf = self.buf.split(b'\0', 1); x = json.loads(x)
                if x.get('id') == n:
                    if 'error' in x: raise RuntimeError(f"{m}: {x['error']}")
                    return x['result']
                self.eventos.append(x)
            if select.select([self.r], [], [], 0.3)[0]: self.buf += os.read(self.r, 1 << 20)
        raise TimeoutError(m)
    def js(self, s, c, prazo=25):
        r = self.pedir('Runtime.evaluate', s, prazo, expression=f'(async()=>{{{c}}})()', awaitPromise=True, returnByValue=True)
        if 'exceptionDetails' in r: return {'erro': r['exceptionDetails'].get('exception', {}).get('description', '?')[:300]}
        return r['result'].get('value')
    def fechar(self):
        self.p.terminate()
        try: self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.kill()
        shutil.rmtree(self.perfil, ignore_errors=True); shutil.rmtree(self.perfil + '-ext', ignore_errors=True)

def ponte(s): p = subprocess.Popen([RAIZ + '/.build/debug/piloto', 'ponteprova', str(s), str(PORTA)], stdout=subprocess.PIPE, text=True); time.sleep(1.5); return p
PEGAR = "window.ID=(await navigator.mediaDevices.enumerateDevices()).find(d=>d.label.startsWith('Paraquedas'))?.deviceId;window.s=await navigator.mediaDevices.getUserMedia({audio:true,video:{deviceId:{exact:ID},width:{ideal:1280}}});window.v=document.createElement('video');v.muted=true;v.srcObject=s;await v.play();"
COR = "window.cor=()=>{const c=new OffscreenCanvas(64,36),x=c.getContext('2d');x.drawImage(v,0,0,64,36);const d=x.getImageData(2,30,1,1).data;return d[1]>90?'vista':d[2]>70&&d[0]<80&&d[1]<80?'fora':'outra'};"


def atualizacao():
    """O app traz uma extensão mais nova: ela se atualiza sozinha, mas nunca no meio de uma ligação."""
    pasta = tempfile.mkdtemp(prefix='paraquedas-ext-'); d = copia(pasta); novo = open(d + '/manifest.json').read(); open(d + '/manifest.json', 'w').write(novo.replace(f'"version": "{VERSAO}"', '"version": "0.9"'))
    saida = open(pasta + '/app.txt', 'w+'); app = subprocess.Popen([RAIZ + '/.build/debug/piloto', 'ponteprova', '45', str(PORTA)], stdout=saida); time.sleep(1.5); disse = lambda: open(pasta + '/app.txt').read(); c = Chrome()
    def ola():
        w = [x for x in c.pedir('Target.getTargets')['targetInfos'] if x['type'] == 'service_worker' and ID in x['url']][0]['targetId']; s = c.pedir('Target.attachToTarget', targetId=w, flatten=True)['sessionId']
        try: c.pedir('Runtime.evaluate', s, 3, expression='ola()')
        except (TimeoutError, RuntimeError): pass
        time.sleep(3)
    try:
        # Como na instalação de verdade: sem o Modo do desenvolvedor, o Chrome desativa a extensão quando ela se recarrega.
        e = c.pedir('Target.createTarget', url='chrome://extensions/')['targetId']; x = c.pedir('Target.attachToTarget', targetId=e, flatten=True)['sessionId']; time.sleep(2); c.js(x, 'await chrome.developerPrivate.updateProfileConfiguration({inDeveloperMode:true})')
        c.pedir('Extensions.loadUnpacked', path=d); time.sleep(3); ver(disse().count('extensão 0.9') == 1 and f'extensão {VERSAO}' not in disse(), 'pasta ainda antiga: não fica recarregando')
        for n in ('camera', 'microphone'): c.pedir('Browser.setPermission', permission={'name': n}, setting='granted', origin='/'.join(URL.split('/')[:3]))
        a = c.pedir('Target.createTarget', url='about:blank')['targetId']; t = c.pedir('Target.attachToTarget', targetId=a, flatten=True)['sessionId']; c.pedir('Page.navigate', t, url=URL); time.sleep(4)
        c.js(t, 'await navigator.mediaDevices.getUserMedia({video:true});' + PEGAR); open(d + '/manifest.json', 'w').write(novo); ola()
        r = c.js(t, "let n=0;const f=()=>{n++;v.requestVideoFrameCallback(f)};v.requestVideoFrameCallback(f);await new Promise(r=>setTimeout(r,2000));return n"); ver(isinstance(r, int) and r > 40 and f'extensão {VERSAO}' not in disse(), f'em ligação, não se atualiza e a imagem segue ({r} quadros em 2 s)')
        c.js(t, 's.getTracks().forEach(x=>x.stop());await new Promise(r=>setTimeout(r,800))'); ola(); ver(f'extensão {VERSAO}' in disse(), 'fora da ligação, passa sozinha para a versão nova')
        r = c.js(t, "const s=await navigator.mediaDevices.getUserMedia({video:{deviceId:{exact:ID}}});return [s.getVideoTracks()[0].label,[...document.querySelectorAll('div[role=status]')].map(x=>x.textContent)]"); ver(isinstance(r, list) and 'Paraquedas' not in r[0] and any('Recarregue' in x for x in r[1]), f'página aberta antes da atualização avisa para recarregar: {r}')
        c.pedir('Page.reload', t); time.sleep(4); r = c.js(t, 'await navigator.mediaDevices.getUserMedia({video:true});' + PEGAR + 'return s.getVideoTracks()[0].label'); ver(r == 'Paraquedas', f'recarregou a página: a câmera volta: {r}')
    finally: c.fechar(); app.kill(); shutil.rmtree(pasta, ignore_errors=True)
    print('TUDO OK' if not falhas else f'{falhas} FALHAS'); sys.exit(falhas > 0)

s = socket.socket(); ocupada = s.connect_ex(('127.0.0.1', PORTA)) == 0; s.close()
if ocupada: sys.exit('a porta está em uso: espere o outro teste acabar')
if '--atualizacao' in sys.argv: atualizacao()

app = ponte(50); c = Chrome()
try:
    ver(bater('https://meet.google.com')[1] == 0, 'um site não entra'); ver(bater(None)[1] == 0, 'sem origem não entra')
    ver(bater(f'chrome-extension://{ID}')[1] < 50, 'um programa fingindo ser a extensão não recebe imagem')
    e = c.pedir('Extensions.loadUnpacked', path=copia(c.perfil + '-ext')); ver(e['id'] == ID, 'a extensão tem o endereço que o app espera')
    a = c.pedir('Target.createTarget', url='about:blank')['targetId']; t = c.pedir('Target.attachToTarget', targetId=a, flatten=True)['sessionId']; c.pedir('Page.enable', t); c.pedir('Page.navigate', t, url=URL); time.sleep(4)
    print('    página:', c.js(t, 'return location.href.slice(0,60)+" | "+document.title.slice(0,40)'))
    def camera(v):
        for n in ('camera', 'microphone'): c.pedir('Browser.setPermission', permission={'name': n}, setting=v, origin='/'.join(URL.split('/')[:3]))
    camera('prompt')
    r = c.js(t, "const k=new MessageChannel(),l=[];k.port1.onmessage=e=>l.push(e.data.tipo);window.postMessage('paraquedas:abrir',location.origin,[k.port2]);await new Promise(r=>setTimeout(r,2000));return l"); ver(r == ['erro'], f'página sem permissão de câmera que chama o canal não recebe imagem: {r}')
    r = c.js(t, f"const l=[],k=new MessageChannel(),z=new MessageChannel(),q=document.createElement('iframe');let abriu=0;k.port1.onmessage=e=>l.push(e.data.tipo);q.src='chrome-extension://{ID}/ponte.html';q.onload=()=>{{abriu++;q.contentWindow.postMessage({{senha:'x'}},'*',[k.port2,z.port2])}};document.documentElement.append(q);await new Promise(r=>setTimeout(r,2500));q.remove();return [abriu,l]"); ver(r == [1, []], f'página que abre o quadro da extensão por conta própria não recebe imagem: {r}')
    camera('granted')
    l = c.js(t, "await navigator.mediaDevices.getUserMedia({audio:true,video:true});return (await navigator.mediaDevices.enumerateDevices()).filter(d=>d.kind=='videoinput').map(d=>d.label)"); ver(isinstance(l, list) and l[-1:] == ['Paraquedas'] and len(l) > 1, f'a câmera aparece na lista, ao lado das outras: {l}')
    r = c.js(t, PEGAR + COR + "return [s.getVideoTracks()[0].label,s.getAudioTracks().length,v.videoWidth,v.videoHeight,s.getVideoTracks()[0].getSettings().deviceId===ID]"); ver(r == ['Paraquedas', 1, 1280, 720, True], f'a página recebe a câmera e o som: {r}')
    r = c.js(t, "let n=0,a=performance.now(),viu=new Set();const f=()=>{n++;viu.add(cor());v.requestVideoFrameCallback(f)};v.requestVideoFrameCallback(f);await new Promise(r=>setTimeout(r,9000));return [Math.round(n/9),[...viu].sort()]"); ver(isinstance(r, list) and r[0] >= 24 and 'vista' in r[1] and 'fora' in r[1], f'quadros por segundo e cenas vistas: {r}')
    r = c.js(t, "const a=new RTCPeerConnection(),b=new RTCPeerConnection();a.onicecandidate=e=>e.candidate&&b.addIceCandidate(e.candidate);b.onicecandidate=e=>e.candidate&&a.addIceCandidate(e.candidate);const o=new Promise(r=>b.ontrack=r);const k=s.getVideoTracks()[0].clone();a.addTrack(k,s);await a.setLocalDescription();await b.setRemoteDescription(a.localDescription);await b.setLocalDescription();await a.setRemoteDescription(b.localDescription);await o;await new Promise(r=>setTimeout(r,4000));let q=0,w=0;(await b.getStats()).forEach(x=>{if(x.type=='inbound-rtp'&&x.kind=='video'){q=x.framesDecoded;w=x.frameWidth}});a.close();b.close();k.stop();return [q,w]", 25); ver(isinstance(r, list) and r[0] > 40, f'o outro lado de uma chamada recebe: {r}')
    # O app cai com a pessoa fora da imagem: a cena vazia tem de ficar.
    c.js(t, "while(cor()!='fora')await new Promise(r=>setTimeout(r,50))"); app.send_signal(signal.SIGKILL); app.wait(); antes = app.stdout.read(); ver(f'extensão {VERSAO}' in antes.split('pedindo True')[0], 'ao ser instalada, a extensão se apresenta ao app')
    r = c.js(t, "const viu=new Set();const a=performance.now();while(performance.now()-a<5000){viu.add(cor());await new Promise(r=>setTimeout(r,60))}return [[...viu],[...document.querySelectorAll('div[role=status]')].map(x=>x.textContent)]"); ver(isinstance(r, list) and r[0] == ['fora'] and any('continua fora' in x for x in r[1]), f'app caiu com a pessoa fora: ela não reaparece: {r}')
    app = ponte(25); r = c.js(t, "const viu=new Set();const a=performance.now();while(performance.now()-a<3000){viu.add(cor());await new Promise(r=>setTimeout(r,60))}return [...viu]"); ver(r == ['fora'], f'app voltou: continua fora até decidir: {r}')
    r = c.js(t, "while(cor()!='vista')await new Promise(r=>setTimeout(r,50));return 1", 12); ver(r == 1, 'depois do gesto, volta ao normal')
    r = c.js(t, "s.getTracks().forEach(x=>x.stop());await new Promise(r=>setTimeout(r,800));return document.querySelectorAll('iframe[src^=chrome-extension]').length"); ver(r == 0, f'parar a câmera desliga a ponte (quadros restantes: {r})')
    app.terminate(); saida = app.stdout.read(); ver(saida.strip().splitlines()[-1:] == ['pedindo false'], 'o app soube que ninguém mais pede a câmera')
    r = c.js(t, "const s=await navigator.mediaDevices.getUserMedia({video:{deviceId:{exact:ID}}});const l=s.getVideoTracks()[0].label;s.getTracks().forEach(x=>x.stop());return [l,[...document.querySelectorAll('div[role=status]')].map(x=>x.textContent)]"); ver(isinstance(r, list) and 'Paraquedas' not in r[0] and any('Abra o Paraquedas' in x for x in r[1]), f'app fechado: usa a câmera normal e avisa: {r}')
finally: c.fechar(); app.kill()
print('TUDO OK' if not falhas else f'{falhas} FALHAS'); sys.exit(falhas > 0)
