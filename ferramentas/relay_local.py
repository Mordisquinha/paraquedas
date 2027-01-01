#!/usr/bin/env python3
"""Roda o relay de verdade (ponte/src/index.js) neste Mac, sem Cloudflare: o código no Chrome sem janela, o banco em SQLite.
Uso: ferramentas/relay-local.py [porta] [segundos]. Serve de módulo para testar-relay.py."""
import json, os, queue, shutil, sqlite3, subprocess, sys, tempfile, threading, time, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); MAC, MUSE = 'mac-' + 'a' * 40, 'muse-' + 'b' * 40
PAGINA = """<script type=module>
import relay from '/__src/index.js'
const sql = async l => { const r = await (await fetch('/__sql', { method: 'POST', body: JSON.stringify(l) })).json(); if (r.erro) throw new Error(r.erro); return r }
const st = (q, v = []) => ({ q, v, bind: (...v) => st(q, v), run: async () => (await sql([[q, v]]))[0], all: async () => (await sql([[q, v]]))[0], first: async () => (await sql([[q, v]]))[0].results[0] ?? null })
const DB = { prepare: q => st(q), batch: l => sql(l.map(s => [s.q, s.v])) }
const um = async p => { const env = { DB, ...p.env }; if (p.agenda) { await relay.scheduled({}, env); return fetch('/__fim/' + p.id, { method: 'POST', body: '{"s":200,"b":""}' }) }
  const r = await relay.fetch(new Request('https://relay.test' + p.url, { method: p.m, headers: p.h, body: p.b || undefined }), env); fetch('/__fim/' + p.id, { method: 'POST', body: JSON.stringify({ s: r.status, b: await r.text() }) }) }
for (;;) { try { const r = await fetch('/__prox'); if (r.status === 200) um(await r.json()) } catch { await new Promise(r => setTimeout(r, 200)) } }
</script>"""

class Relay:
    def __init__(self, porta=47870, mac=MAC, muse=MUSE):
        self.porta, self.env, self.fora = porta, {'CHAVE_MAC': mac, 'CHAVE_MUSE': muse}, False; self.fila, self.esperas = queue.Queue(), {}
        self.pasta = tempfile.mkdtemp(prefix='paraquedas-relay-'); self.db = sqlite3.connect(self.pasta + '/d1.sqlite', check_same_thread=False, isolation_level=None); self.trava = threading.Lock(); eu = self
        class H(BaseHTTPRequestHandler):
            protocol_version = 'HTTP/1.1'
            def log_message(self, *a): pass
            def dizer(self, s, b=b'', t='application/json'):
                try: self.send_response(s); self.send_header('content-type', t); self.send_header('content-length', str(len(b))); self.end_headers(); self.wfile.write(b)
                except OSError: pass
            def tudo(self):
                b = self.rfile.read(int(self.headers.get('content-length') or 0))
                if self.path == '/__w': return self.dizer(200, PAGINA.encode(), 'text/html')
                if self.path == '/__src/index.js': return self.dizer(200, open(RAIZ + '/ponte/src/index.js', 'rb').read(), 'text/javascript')
                if self.path == '/__prox':
                    try: return self.dizer(200, json.dumps(eu.fila.get(timeout=5)).encode())
                    except queue.Empty: return self.dizer(204)
                if self.path == '/__sql': return self.dizer(200, json.dumps(eu.sql(json.loads(b))).encode())
                if self.path.startswith('/__fim/'): eu.esperas.pop(self.path[7:]).put(json.loads(b)); return self.dizer(200)
                if eu.fora: self.close_connection = True; return self.connection.close()
                r = eu.pedir({'m': self.command, 'url': self.path, 'h': {k: v for k, v in self.headers.items() if k.lower() in ('authorization', 'content-type', 'accept')}, 'b': b.decode()}); self.dizer(r['s'], r['b'].encode())
            do_GET = do_POST = do_DELETE = do_PUT = tudo
        self.srv = ThreadingHTTPServer(('127.0.0.1', porta), H); self.srv.daemon_threads = True; self.srv.handle_error = lambda *a: None; threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        self.chrome = subprocess.Popen(['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '--headless=new', f'--user-data-dir={self.pasta}/chrome', '--no-first-run', '--use-mock-keychain', '--disable-sync', '--disable-background-timer-throttling', f'http://127.0.0.1:{porta}/__w'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    def sql(self, l):
        with self.trava:
            try:
                self.db.execute('BEGIN'); r = []
                for q, v in l: c = self.db.execute(q, v); n = [d[0] for d in c.description or []]; r.append({'results': [dict(zip(n, x)) for x in c.fetchall()], 'meta': {'changes': max(c.rowcount, 0)}})
                self.db.execute('COMMIT'); return r
            except sqlite3.Error as e: self.db.execute('ROLLBACK'); return {'erro': str(e)}
    def pedir(self, p):
        i = uuid.uuid4().hex; q = self.esperas[i] = queue.Queue(); self.fila.put({**p, 'id': i, 'env': self.env})
        try: return q.get(timeout=40)
        except queue.Empty: return {'s': 504, 'b': '{"erro":"o relay local não respondeu"}'}
    def chamar(self, m, url, corpo=None, chave=MAC):
        r = self.pedir({'m': m, 'url': url, 'h': {'authorization': 'Bearer ' + chave} if chave else {}, 'b': json.dumps(corpo) if corpo is not None else ''}); return r['s'], json.loads(r['b'] or 'null')
    def mcp(self, metodo, params=None, chave=MUSE): return self.chamar('POST', '/mcp', {'jsonrpc': '2.0', 'id': 1, 'method': metodo, 'params': params or {}}, chave)
    def usar(self, nome, **a): r = self.mcp('tools/call', {'name': nome, 'arguments': a})[1]['result']; t = r['content'][0]['text']; return (False, t) if r.get('isError') else (True, json.loads(t))
    def fechar(self):
        self.chrome.terminate()
        try: self.chrome.wait(5)
        except subprocess.TimeoutExpired: self.chrome.kill()
        self.srv.shutdown(); shutil.rmtree(self.pasta, ignore_errors=True)

if __name__ == '__main__':
    r = Relay(int(sys.argv[1]) if len(sys.argv) > 1 else 47870); print('no ar', r.porta, flush=True)
    try: time.sleep(float(sys.argv[2]) if len(sys.argv) > 2 else 60)
    finally: r.fechar()
