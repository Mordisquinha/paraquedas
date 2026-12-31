#!/usr/bin/env python3
"""TVs de mentira, para ensaiar o controle sem ter o aparelho. Cada uma recusa o que a de verdade recusaria.

Uso: tvs_simuladas.py <pasta do ensaio> [marca que responde na busca] ; portas reais + 10000, só neste Mac.
O código que "apareceria na tela" vai para <pasta>/<marca>/codigo.txt; no app, use `piloto tvmarca <pasta>/<marca> <marca> <ordem>...`. Não prova que uma TV real aceita: prova que as
mensagens saem no formato publicado e que o app trata aceite, recusa, código errado e desligada."""
import base64, hashlib, hmac, http.server, json, os, re, socket, ssl, struct, subprocess, sys, threading, time, urllib.parse
P, ANUNCIA, D = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else '', 10000
os.makedirs(P, exist_ok=True); trava = threading.Lock()
def diz(*a):
    with trava: print(*a, flush=True)
def codigo(m, c): os.makedirs(P + '/' + m, exist_ok=True); open(P + '/' + m + '/codigo.txt', 'w').write(c)
CERT = P + '/tv-falsa.pem'
if not os.path.exists(CERT) or 'BEGIN CERTIFICATE' not in open(CERT).read():
    subprocess.run(['/usr/bin/openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '9', '-subj', '/CN=ensaio', '-keyout', CERT, '-out', CERT + '.crt'], check=True, capture_output=True)
    open(CERT, 'a').write(open(CERT + '.crt').read())
def tls(cliente=None):
    c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(CERT)
    if cliente: c.verify_mode = ssl.CERT_OPTIONAL; c.load_verify_locations(cliente)
    return c
def servir(porta, f, ctx=None):
    L = socket.socket(); L.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); L.bind(('127.0.0.1', porta + D)); L.listen(16)
    def um(s):
        try:
            if ctx: s = ctx().wrap_socket(s, server_side=True)
            f(s)
        except (EOFError, OSError, ssl.SSLError) as e:
            if isinstance(e, ssl.SSLError): diz('tls', porta, e)
        finally: s.close()
    def laco():
        while True: s, _ = L.accept(); threading.Thread(target=um, args=(s,), daemon=True).start()
    threading.Thread(target=laco, daemon=True).start()
def ler(s, n):
    d = b''
    while len(d) < n:
        x = s.recv(n - len(d))
        if not x: raise EOFError
        d += x
    return d

# --- protobuf
def vi(n):
    r = b''
    while True:
        b = n & 127; n >>= 7
        if n: r += bytes([b | 128])
        else: return r + bytes([b])
def cn(c, n): return vi(c << 3) + vi(n)
def cd(c, d): return vi(c << 3 | 2) + vi(len(d)) + (d.encode() if isinstance(d, str) else d)
def proto(d):
    r, i = {}, 0
    def v():
        nonlocal i; n = s = 0
        while True:
            b = d[i]; i += 1; n |= (b & 127) << s; s += 7
            if b < 128: return n
    while i < len(d):
        k = v()
        if k & 7 == 0: r[k >> 3] = v()
        elif k & 7 == 2: t = v(); r[k >> 3] = d[i:i + t]; i += t
        else: raise ValueError('tipo %d' % (k & 7))
    return r
def lp(s):
    n = t = 0
    while True:
        b = ler(s, 1)[0]; n |= (b & 127) << t; t += 7
        if b < 128: return proto(ler(s, n))
def mp(s, d): s.sendall(vi(len(d)) + d)

# --- Google TV
MEU = P + '/tv.google.pem'
def cliente():
    for _ in range(50):
        if os.path.exists(P + '/google/tv.google.cert'): break
        time.sleep(.1)
    subprocess.run(['/usr/bin/openssl', 'x509', '-inform', 'DER', '-in', P + '/google/tv.google.cert', '-out', MEU], check=True, capture_output=True); return tls(MEU)
def modulo(pem): return bytes.fromhex(subprocess.run(['/usr/bin/openssl', 'x509', '-noout', '-modulus', '-in', pem], capture_output=True, text=True).stdout.strip().split('=')[1])
g = dict(pareado=False, ligada=True, vol=12, mudo=0, app='com.google.android.apps.tv.launcherx', n=0, texto='')
def gpar(s):
    assert s.getpeercert(True), 'sem certificado do cliente'
    ok = lambda d: mp(s, cn(1, 2) + cn(2, 200) + d)
    m = lp(s); q = proto(m[10]); assert m[1] == 2 and q[1] == b'atvremote' and q[2]; ok(cd(11, cd(1, 'TV')))
    m = lp(s); o = proto(m[20]); assert o[3] == 1 and proto(o[1]) == {1: 3, 2: 6}; ok(cd(20, cd(2, cn(1, 3) + cn(2, 6)) + cn(3, 2)))
    m = lp(s); c = proto(m[30]); assert c[2] == 1 and proto(c[1]) == {1: 3, 2: 6}
    resto = os.urandom(2); h = hashlib.sha256(modulo(MEU) + b'\1\0\1' + modulo(CERT) + b'\1\0\1' + resto).digest(); cod = (h[:1] + resto).hex().upper(); ok(cd(31, b'')); codigo('google', cod); diz('google: código na tela')
    m = lp(s)
    if proto(m[40])[1] != h: mp(s, cn(1, 2) + cn(2, 402)); diz('google: segredo errado'); return
    ok(cd(41, cd(1, h))); g['pareado'] = True; diz('google: pareada')
def gcon(s):
    if not g['pareado']: return
    mp(s, cd(1, cn(1, 639) + cd(2, cd(1, 'Mi Box') + cd(2, 'Xiaomi')))); c = proto(lp(s)[1]); assert c[1] == 615 and proto(c[2])[5] == b'atvremote'
    mp(s, cd(2, b'')); assert proto(lp(s)[2])[1] == 615
    est = lambda: mp(s, cd(50, cn(6, 25) + cn(7, g['vol']) + cn(8, g['mudo']))); ap = lambda: mp(s, cd(20, cd(1, cn(1, 5) + cd(12, g['app']))))
    mp(s, cd(40, cn(1, int(g['ligada'])))); ap(); est(); mp(s, cd(8, cn(1, 77) + cn(2, 1)))
    while True:
        m = lp(s)
        if 9 in m: assert proto(m[9])[1] == 77; diz('google: ping respondido')
        if 10 in m:
            k = proto(m[10]); assert k[2] == 3; k = k[1]
            if k in (24, 25): g['vol'] = max(0, min(25, g['vol'] + (1 if k == 24 else -1))); est()
            elif k == 164: g['mudo'] ^= 1; est(); diz('google: tecla', k)
            elif k == 26: g['ligada'] = not g['ligada']; mp(s, cd(40, cn(1, int(g['ligada'])))); diz('google: energia', g['ligada'])
            elif k == 84: mp(s, cd(22, cd(2, cn(1, 31) + cd(2, '')))); diz('google: busca aberta')
            else: diz('google: tecla', k)
        if 21 in m:
            b = proto(m[21]); e = proto(b[3]); o = proto(e[2]); assert (b[1], b[2]) == (5, 31), 'contadores errados'; assert e[1] == 1 and o[1] == o[2] == len(o[3].decode()) - 1; diz('google: texto', o[3].decode())
        if 90 in m:
            l = proto(m[90])[1].decode(); diz('google: link', l); novo = {'netflix://': 'com.netflix.ninja', 'https://www.youtube.com': 'com.google.android.youtube.tv'}.get(l)
            if novo: g['app'] = novo; ap()

# --- WebSocket
def wabre(s):
    d = b''
    while b'\r\n\r\n' not in d: d += ler(s, 1)
    c = d.decode().split('\r\n')[0].split(' ')[1]; k = re.search(r'(?i)sec-websocket-key: (\S+)', d.decode()).group(1)
    s.sendall(b'HTTP/1.1 101 X\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + base64.b64encode(hashlib.sha1((k + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()) + b'\r\n\r\n'); return c
def wler(s):
    while True:
        a, b = ler(s, 2); n = b & 127
        if n == 126: n = struct.unpack('>H', ler(s, 2))[0]
        elif n == 127: n = struct.unpack('>Q', ler(s, 8))[0]
        assert b & 128; k = ler(s, 4); d = bytes(x ^ k[i % 4] for i, x in enumerate(ler(s, n)))
        if a & 15 == 8: raise EOFError
        if a & 15 == 1: return d.decode()
def wmanda(s, j):
    d = json.dumps(j).encode(); s.sendall(bytes([0x81]) + (bytes([len(d)]) if len(d) < 126 else b'\x7e' + struct.pack('>H', len(d))) + d)

# --- Samsung
sa = dict(aceita=False, vol=9, mudo=0, ligada=True, app=None)
def samsung(s):
    u = urllib.parse.urlparse(wabre(s)); q = urllib.parse.parse_qs(u.query); assert u.path == '/api/v2/channels/samsung.remote.control' and base64.b64decode(q['name'][0]) == b'Paraquedas'
    if q.get('token') != ['987']:
        diz('samsung: pergunta na tela'); wmanda(s, {'event': 'ed.edenTV.update'}); time.sleep(1); sa['aceita'] = True
    wmanda(s, {'event': 'ms.channel.connect', 'data': {'id': 'x', 'token': '987'}})
    while True:
        j = json.loads(wler(s)); p = j['params']; assert j['method'] == 'ms.remote.control'
        if p['TypeOfRemote'] == 'SendRemoteKey':
            assert p['Cmd'] in ('Click', 'Press', 'Release') and p['Option'] == 'false'; k = p['DataOfCmd']
            if k == 'KEY_POWER': sa['ligada'] = not sa['ligada']
            if k in ('KEY_VOLUP', 'KEY_VOLDOWN'): sa['vol'] += 1 if k == 'KEY_VOLUP' else -1
            else: diz('samsung:', k)
        elif p['TypeOfRemote'] == 'SendInputString': diz('samsung: texto', base64.b64decode(p['Cmd']).decode())

# --- LG
lg = dict(chave=None, vol=7, mudo=False, novo=True)
def lgtv(s):
    if '/botoes' in wabre(s):
        while True:
            t = wler(s); assert re.fullmatch(r'type:button\nname:[A-Z]+\n\n', t), repr(t); k = t.split('name:')[1].strip(); lg['vol'] += {'VOLUMEUP': 1, 'VOLUMEDOWN': -1}.get(k, 0)
            if not k.startswith('VOLUME'): diz('lg:', k)
    dentro = False
    while True:
        j = json.loads(wler(s)); i = j['id']
        if j['type'] == 'register':
            m = j['payload']['manifest']
            if 'signed' in m and lg['novo']: wmanda(s, {'type': 'error', 'id': i, 'error': '500 signature rejected'}); diz('lg: recusou a assinatura antiga'); continue
            assert 'CONTROL_MOUSE_AND_KEYBOARD' in m['permissions']
            if j['payload'].get('client-key') != 'chave-lg': wmanda(s, {'type': 'response', 'id': i, 'payload': {'pairingType': 'PROMPT', 'returnValue': True}}); diz('lg: pergunta na tela'); time.sleep(1)
            dentro = True; wmanda(s, {'type': 'registered', 'id': i, 'payload': {'client-key': 'chave-lg'}}); continue
        assert dentro; u, p = j['uri'].replace('ssap://', ''), j['payload']; r = {'returnValue': True}
        if u.endswith('getPointerInputSocket'): r['socketPath'] = 'wss://127.0.0.1:13001/botoes'
        elif u.endswith('getinfo'): r['wiredInfo'] = {'macAddress': '02:00:00:00:00:01'}
        elif u == 'audio/getVolume': r['volumeStatus'] = {'volume': lg['vol'], 'muteStatus': lg['mudo']}
        elif u == 'audio/setVolume': lg['vol'] = p['volume']
        elif u == 'audio/setMute': lg['mudo'] = p['mute']
        elif u.endswith('listLaunchPoints'): r['launchPoints'] = [{'id': 'netflix', 'title': 'Netflix'}, {'id': 'youtube.leanback.v4', 'title': 'YouTube'}, {'id': 'com.globo.globoplay', 'title': 'Globoplay'}]
        elif u.endswith('launch'): diz('lg: abriu', p['id'])
        elif u.endswith('getForegroundAppInfo'): r['appId'] = 'netflix'
        elif u.endswith('getPowerState'): r['state'] = 'Active'
        elif u.endswith('insertText'): diz('lg: texto', p['text'])
        elif u.endswith('turnOff'): diz('lg: desligou')
        else: r = {'returnValue': False, 'errorText': 'no such service'}
        wmanda(s, {'type': 'response', 'id': i, 'payload': r})

# --- as que falam HTTP
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def volta(self, c, d=b'', h={}):
        d = json.dumps(d).encode() if isinstance(d, (dict, list)) else d.encode() if isinstance(d, str) else d
        self.send_response(c); [self.send_header(k, v) for k, v in h.items()]; self.send_header('Content-Length', str(len(d))); self.end_headers(); self.wfile.write(d)
    def tudo(self):
        n = int(self.headers.get('Content-Length') or 0); self.b = self.rfile.read(n); self.u = urllib.parse.urlparse(self.path); self.m = self.command; self.t = self.b.decode(errors='replace')
        try: self.tv()
        except AssertionError as e: diz('RECUSOU', type(self).__name__, self.path, e, self.t[:200]); self.volta(400)
    do_GET = do_POST = do_PUT = do_DELETE = tudo
    def j(self): return json.loads(self.b)
    def soap(self, urn, v):
        a = self.headers['SOAPACTION'].strip('"'); assert a.startswith('urn:' + urn + '#'); a = a.split('#')[1]; assert '<u:%s xmlns:u="urn:%s">' % (a, urn) in self.t and '<InstanceID>0</InstanceID><Channel>Master</Channel>' in self.t
        r = {'GetVolume': '<CurrentVolume>%d</CurrentVolume>' % v['vol'], 'GetMute': '<CurrentMute>%d</CurrentMute>' % v['mudo']}.get(a, '')
        if a == 'SetVolume': v['vol'] = int(re.search(r'<DesiredVolume>(\d+)<', self.t).group(1))
        if a == 'SetMute': v['mudo'] = int(re.search(r'<DesiredMute>(\d)<', self.t).group(1))
        self.volta(200, '<s:Envelope xmlns:s="x"><s:Body><u:%sResponse xmlns:u="y">%s</u:%sResponse></s:Body></s:Envelope>' % (a, r, a))
class Samsung(H):
    def tv(self):
        if self.u.path == '/api/v2/': return self.volta(200, {'device': {'name': 'TV', 'wifiMac': '02:00:00:00:00:02', 'PowerState': 'on' if sa['ligada'] else 'standby'}})
        i = self.u.path.split('/')[-1]
        if i not in ('11101200001', '111299001912'): return self.volta(404, {})
        if self.m == 'POST': sa['app'] = i; diz('samsung: abriu', i)
        self.volta(200, {'id': i, 'visible': sa['app'] == i})
class SamsungSom(H):
    def tv(self): self.soap('schemas-upnp-org:service:RenderingControl:1', sa)
ro = dict(liberada=False, modo='PowerOn', desde=time.time(), play='play')
class Roku(H):
    def tv(self):
        p = self.u.path
        if p in ('/', '/dial/dd.xml'): return self.volta(200, '<root><device><friendlyName>TV Roku de ensaio</friendlyName><modelName>Roku TV</modelName><UDN>uuid:roku-1</UDN></device></root>')
        if p == '/query/device-info': return self.volta(200, '<device-info><power-mode>%s</power-mode><wifi-mac>02:00:00:00:00:03</wifi-mac></device-info>' % ro['modo'])
        if p == '/query/apps': return self.volta(200, '<apps><app id="12" type="appl" version="1">Netflix</app><app id="837" type="appl">YouTube</app><app id="999" type="appl">Globoplay &amp; mais</app></apps>')
        if p == '/query/active-app': return self.volta(200, '<active-app><app id="12">Netflix</app></active-app>')
        if p == '/query/media-player': return self.volta(200, '<player error="false" state="%s"></player>' % ro['play'])
        assert self.m == 'POST' and not self.b
        if not ro['liberada']: ro['liberada'] = True; diz('roku: bloqueou uma vez'); return self.volta(403)
        k = p.split('/')[-1]
        if k in ('PowerOn', 'PowerOff'): ro['modo'] = {'PowerOn': 'PowerOn', 'PowerOff': 'Ready'}[k]
        if k == 'Play': ro['play'] = 'pause' if ro['play'] == 'play' else 'play'
        if k != 'Lit_': diz('roku:', urllib.parse.unquote(self.path))
        self.volta(200)
so = dict(vol=20, mudo=False, status='active')
class Sony(H):
    def tv(self):
        s = self.u.path.replace('/sony/', '')
        if s == 'accessControl':
            j = self.j(); assert j['method'] == 'actRegister' and j['params'][0]['clientid'] and j['params'][1][0]['function'] == 'WOL'; a = self.headers.get('Authorization')
            if a == 'Basic ' + base64.b64encode(b':4821').decode(): return self.volta(200, {'result': [], 'id': 8}, {'Set-Cookie': 'auth=segredo; Path=/sony/; Max-Age=1209600'})
            codigo('sony', '4821'); diz('sony: PIN na tela'); return self.volta(401, {'error': [401, 'Unauthorized'], 'id': 8})
        if self.headers.get('Cookie') != 'auth=segredo': return self.volta(403)
        if s == 'ircc':
            assert 'IRCC:1#X_SendIRCC' in self.headers['SOAPACTION']; k = re.search('<IRCCCode>(.+)</IRCCCode>', self.t).group(1); assert len(base64.b64decode(k)) == 13; diz('sony: ircc', k); return self.volta(200, '<x/>')
        j = self.j(); m, p = j['method'], j['params']; assert j['version'] == '1.0' and isinstance(p, list); r = []
        if m == 'getVolumeInformation': r = [[{'target': 'speaker', 'volume': so['vol'], 'mute': so['mudo']}]]
        elif m == 'setAudioVolume': assert p[0]['target'] == 'speaker'; so['vol'] = int(p[0]['volume'])
        elif m == 'setAudioMute': so['mudo'] = p[0]['status']
        elif m == 'getPowerStatus': r = [{'status': so['status']}]
        elif m == 'setPowerStatus': so['status'] = 'active' if p[0]['status'] else 'standby'
        elif m == 'getSystemInformation': r = [{'macAddr': '02:00:00:00:00:04'}]
        elif m == 'getApplicationList': r = [[{'title': 'Netflix', 'uri': 'com.sony.dtv.netflix'}, {'title': 'Disney+', 'uri': 'com.sony.dtv.disney'}]]
        elif m == 'setActiveApp': diz('sony: abriu', p[0]['uri'])
        elif m == 'setTextForm': diz('sony: texto', p[0])
        elif m == 'getRemoteControllerInfo': r = [{'bundled': True}, [{'name': 'Forward', 'value': 'AAAAAgAAAJcAAAAcAw=='}, {'name': 'Rewind', 'value': 'AAAAAgAAAJcAAAAbAw=='}]]
        else: return self.volta(200, {'error': [12, m], 'id': 1})
        self.volta(200, {'result': r, 'id': 1})
ph = dict(vol=14, mudo=False, ts=1234, senha='abc123', id=None, ok=False)
class Philips(H):
    def tv(self):
        p = self.u.path; md = lambda x: hashlib.md5(x.encode()).hexdigest()
        if p == '/6/system': return self.volta(200, {'api_version': {'Major': 6}, 'featuring': {'systemfeatures': {'pairing_type': 'digest_auth_pairing'}}})
        if p == '/6/pair/request':
            j = self.j(); assert j['access']['scope'] == ['read', 'write', 'control'] and len(j['device']['id']) == 32 and j['device']['type'] == 'native'; ph['id'] = j['device']['id']; codigo('philips', '7305'); diz('philips: PIN na tela'); return self.volta(200, {'error_id': 'SUCCESS', 'auth_key': ph['senha'], 'timestamp': ph['ts'], 'timeout': 60})
        a = self.headers.get('Authorization', '')
        if not a: return self.volta(401, b'', {'WWW-Authenticate': 'Digest realm="XTV", nonce="n1", opaque="", stale=false, algorithm="MD5", qop="auth"'})
        q = dict(re.findall(r'(\w+)="?([^",]+)"?', a)); r = md(':'.join([md('%s:XTV:%s' % (ph['id'], ph['senha'])), 'n1', q['nc'], q['cnonce'], q['qop'], md('%s:%s' % (self.m, self.path))]))
        if q['username'] != ph['id'] or q['response'] != r: return self.volta(401, b'', {'WWW-Authenticate': 'Digest realm="XTV", nonce="n1", qop="auth"'})
        if p == '/6/pair/grant':
            x = self.j()['auth']; k = base64.b64decode('ZmVay1EQVFOaZhwQ4Kv81ypLAZNczV9sG4KkseXWn1NEk6cXmPKO/MCa9sryslvLCFMnNe4Z4CPXzToowvhHvA=='); bom = x['pin'] == '7305' and x['auth_signature'] == base64.b64encode(hmac.new(k, b'12347305', hashlib.sha1).digest()).decode(); ph['ok'] = bom; return self.volta(200, {'error_id': 'SUCCESS' if bom else 'INVALID_PIN'})
        assert ph['ok']
        if p == '/6/audio/volume':
            if self.m == 'POST': j = self.j(); ph['vol'], ph['mudo'] = j['current'], j['muted']
            return self.volta(200, {'current': ph['vol'], 'muted': ph['mudo'], 'min': 0, 'max': 60})
        if p == '/6/powerstate': return self.volta(200, {'powerstate': 'On'})
        if p == '/6/applications': return self.volta(200, {'applications': [{'label': 'Netflix', 'intent': {'component': {'packageName': 'com.netflix.ninja'}}}]})
        diz('philips:', p, json.dumps(self.j())); self.volta(200)
vz = dict(vol=11, h=555)
class Vizio(H):
    def tv(self):
        p, ok = self.u.path, lambda **k: self.volta(200, dict({'STATUS': {'RESULT': 'SUCCESS'}}, **k))
        if p == '/pairing/start': j = self.j(); assert j['DEVICE_ID'] and j['DEVICE_NAME']; codigo('vizio', '9134'); diz('vizio: PIN na tela'); return ok(ITEM={'CHALLENGE_TYPE': 1, 'PAIRING_REQ_TOKEN': 77})
        if p == '/pairing/cancel': return ok()
        if p == '/pairing/pair':
            j = self.j(); assert j['CHALLENGE_TYPE'] == 1 and j['PAIRING_REQ_TOKEN'] == 77
            return ok(ITEM={'AUTH_TOKEN': 'vz1'}) if j['RESPONSE_VALUE'] == '9134' else self.volta(200, {'STATUS': {'RESULT': 'CHALLENGE_INCORRECT'}})
        if self.headers.get('AUTH') != 'vz1': return self.volta(200, {'STATUS': {'RESULT': 'REQUIRES_PAIRING'}})
        if p.endswith('/audio/volume'):
            if self.m == 'PUT': j = self.j(); assert j['REQUEST'] == 'MODIFY' and j['HASHVAL'] == vz['h']; vz['vol'] = j['VALUE']; vz['h'] += 1
            return ok(ITEMS=[{'VALUE': vz['vol'], 'HASHVAL': vz['h']}])
        if p.endswith('/audio/mute'): return ok(ITEMS=[{'VALUE': 'Off', 'HASHVAL': 1}])
        if p.endswith('power_mode'): return ok(ITEMS=[{'VALUE': 1}])
        j = self.j(); diz('vizio:', p, json.dumps(j)); ok()
pa = dict(vol=5, mudo=0)
class Panasonic(H):
    def tv(self):
        if self.u.path == '/nrc/sdd_0.xml': return self.volta(200, '<scpd><action><name>X_SendKey</name></action></scpd>')
        if self.u.path == '/dmr/control_0': return self.soap('schemas-upnp-org:service:RenderingControl:1', pa)
        assert self.u.path == '/nrc/control_0' and 'panasonic-com:service:p00NetworkControl:1#' in self.headers['SOAPACTION']; diz('panasonic:', re.search(r'<X_(?:KeyEvent|LaunchKeyword)>([^<]+)', self.t).group(1)); self.volta(200, '<x/>')
def web(porta, classe, seguro=False):
    class S(http.server.ThreadingHTTPServer): allow_reuse_address = True; daemon_threads = True
    s = S(('127.0.0.1', porta + D), classe)
    if seguro: s.socket = tls().wrap_socket(s.socket, server_side=True)
    threading.Thread(target=s.serve_forever, daemon=True).start()
def acorda():
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(('127.0.0.1', 9 + D))
    while True:
        d = u.recv(200); m = d[6:12]; assert d == b'\xff' * 6 + m * 16
        if m == bytes.fromhex('020000000002') and not sa['ligada']: sa['ligada'] = True; diz('samsung: acordou pela rede')
threading.Thread(target=acorda, daemon=True).start()
servir(6467, gpar, cliente); servir(6466, gcon, cliente); servir(8002, samsung, tls); servir(3001, lgtv, tls)
for x in [(8001, Samsung), (9197, SamsungSom), (8060, Roku), (80, Sony), (1926, Philips, True), (7345, Vizio, True), (55000, Panasonic)]: web(*x)
if ANUNCIA:
    def ssdp():
        u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(('127.0.0.1', 1900 + D))
        while True:
            d, de = u.recvfrom(2048); t = d.decode(); assert t.startswith('M-SEARCH * HTTP/1.1\r\n') and 'MAN: "ssdp:discover"' in t and t.endswith('\r\n\r\n')
            if 'ST: ' + ANUNCIA in t: u.sendto(('HTTP/1.1 200 OK\r\nCache-Control: max-age=3600\r\nST: %s\r\nLOCATION: http://127.0.0.1:18060/\r\nUSN: uuid:roku-1\r\n\r\n' % ANUNCIA).encode(), de)
            u.sendto(b'HTTP/1.1 200 OK\r\nST: upnp:rootdevice\r\nLOCATION: http://127.0.0.1:1/\r\n\r\n', de)
    threading.Thread(target=ssdp, daemon=True).start()
diz('prontas'); time.sleep(float(os.environ.get('DURA', '90')))
