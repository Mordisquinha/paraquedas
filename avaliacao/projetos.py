# Entende pedidos de trabalho em projetos: qual projeto, criar ou alterar, e quando não é projeto. Só o primeiro turno; nada é executado.
import subprocess,json,re,sys
from concurrent.futures import ThreadPoolExecutor
SYS=open('Recursos/agente.md').read()+"\n\nApps instalados neste Mac: Calendário, Google Chrome, Mail, Numbers, Notas, WhatsApp, Xcode"
T="App: Google Chrome | Janela: Loja\nElementos (id papel \"nome\" (x,y)):\n1 campo \"Endereço\" (400,40)\n2 botão \"Comprar\" (900,300)\n3 link \"Contato\" (100,80)"
G="""Gatilhos do dono: nenhum.
Projetos do dono no Claude Code:
- loja-virtual (~/Trabalho/loja-virtual), usado há 2 horas; conversas: Carrinho de compras | Login com Google
- piloto-macos (~/Trabalho/piloto-macos), usado há 5 minutos; conversas: Assistente de voz Paraquedas
- blog (~/Trabalho/blog), usado há 3 semanas"""
H=G+"\nHistórico: há 1 min, (projeto em segundo plano) loja-virtual -> Mudei o botão de comprar para verde e os testes passaram."
F=G+"\nEm segundo plano agora:\n- projeto: blog, há 3 min; agora: Mudando index.html"
def pr(o,alvo='',**k): return lambda p: p['acao']=='projeto' and (p.get('operacao') or 'fazer')==o and alvo in p.get('alvo','') and all(v.lower() in p.get(c,'').lower() for c,v in k.items())
nao=lambda p: p['acao']!='projeto'
C=[("na loja virtual, muda a cor do botão de comprar pra verde",G,pr('fazer','loja-virtual',texto='verde')),
("corrige o erro do login com Google na loja",G,pr('fazer','loja-virtual')),
("cria um site simples pra minha padaria com cardápio e horário",G,pr('criar',texto='padaria')),
("no paraquedas, coloca um atalho pra silenciar",G,pr('fazer','piloto-macos')),
("continua aquela conversa do carrinho de compras no Claude Code e termina",G,pr('retomar','loja-virtual')),
("agora deixa azul",H,pr('fazer','loja-virtual',texto='azul')),("desfaz isso que você mudou na loja",H,pr('fazer','loja-virtual')),
("como está indo o blog?",F,lambda p:p['acao']=='concluido'),
("roda os testes da loja e me diz o que quebrou",G,pr('fazer','loja-virtual')),
("publica o blog no GitHub",G,pr('fazer','blog')),
("quais projetos eu tenho?",G,lambda p:p['acao']=='concluido'),
("me explica como funciona o login da loja virtual",G,pr('fazer','loja-virtual')),
("abre o Mail",G,nao),("manda oi pra Ana no whatsapp",G,nao),("clica em contato",G,nao)]
def um(c):
    m={"type":"user","message":{"role":"user","content":f"Pedido do dono: {c[0]}\n\nAgora: segunda-feira, 28/12/2026 às 15:00.\n{c[1]}\n\n{T}"}}
    r=subprocess.run(['claude','-p','--model','opus','--effort','medium','--input-format','stream-json','--output-format','stream-json','--verbose','--tools','','--strict-mcp-config','--setting-sources','','--no-session-persistence','--system-prompt',SYS],input=json.dumps(m)+"\n",capture_output=True,text=True,timeout=90,cwd='/tmp')
    d=[x for x in map(json.loads,filter(lambda l:l.startswith('{'),r.stdout.splitlines())) if x.get('type')=='result'][0]
    P=json.loads(re.search(r'\{.*\}',d['result'],re.S)[0])['passos']; return c,c[2](P[0]),P[0]
with ThreadPoolExecutor(4) as e: R=list(e.map(um,C))
for c,v,p in R:
    if not v: print('ERROU',c[0],p)
print('projetos',sum(v for _,v,_ in R),'/',len(R))
