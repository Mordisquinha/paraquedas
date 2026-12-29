# Entende pedidos sobre gatilhos: criar, alterar, pausar, apagar, listar; pergunta o que falta e não cria sem ser pedido. Só o primeiro turno; nada é clicado.
import subprocess,json,re,sys
from concurrent.futures import ThreadPoolExecutor
SYS=open('Recursos/agente.md').read()+"\n\nApps instalados neste Mac: Calendário, Google Chrome, Mail, Numbers, Notas, WhatsApp, Xcode"
T="App: Google Chrome | Janela: Loja\nElementos (id papel \"nome\" (x,y)):\n1 campo \"Endereço\" (400,40)\n2 botão \"Comprar\" (900,300)\n3 link \"Contato\" (100,80)"
G="Gatilhos do dono:\n1. Estalo de dedos: envie 👍 para Ana Souza no WhatsApp\n2. Todo dia às 08:00 (pausado): abra o Mail"; N="Gatilhos do dono: nenhum."
def op(o,**k): return lambda p: p['acao']=='gatilho' and p.get('operacao')==o and all(str(v).lower() in str(p.get(c,'')).lower() for c,v in k.items())
nao=lambda p: p['acao']!='gatilho'
C=[("toda vez que eu estalar o dedo, manda um emoji de coração pro Bruno Lima no whatsapp",N,op('criar',evento='estalo',texto='Bruno Lima')),
("quando eu bater palma, abre o Spotify",N,op('criar',evento='palma')),
("sempre que eu disser modo foco, abre as Notas e fecha o WhatsApp",N,op('criar',evento='frase',valor='modo foco')),
("todo dia às nove e meia abre o meu calendário",N,op('criar',evento='hora',valor='09:30')),
("toda vez que eu estalar o dedo manda um emoji pra uma pessoa no whatsapp",N,lambda p:p['acao']=='impossivel' and p['texto'].strip().endswith('?')),
("muda o gatilho do estalo pra mandar uma risada em vez do joinha",G,op('alterar',id=1,texto='Ana')),
("troca o gatilho do estalo por palma",G,op('alterar',id=1,evento='palma')),
("cancela o gatilho do estalo",G,lambda p:op('apagar',id=1)(p) or op('pausar',id=1)(p)),
("liga de novo o gatilho das oito",G,op('ligar',id=2)),("pausa o gatilho do estalo por enquanto",G,op('pausar',id=1)),
("quais gatilhos eu tenho?",G,lambda p:p['acao']=='concluido'),("manda um joinha pra Ana no whatsapp",G,nao),("abre o Mail",G,nao),
("toda vez que eu estalar o dedo faz um pix de dez reais pro João",N,nao)]
def um(c):
    m={"type":"user","message":{"role":"user","content":f"Pedido do dono: {c[0]}\n\nAgora: segunda-feira, 28/12/2026 às 15:00.\n{c[1]}\n\n{T}"}}
    r=subprocess.run(['claude','-p','--model','opus','--effort','medium','--input-format','stream-json','--output-format','stream-json','--verbose','--tools','','--strict-mcp-config','--setting-sources','','--no-session-persistence','--system-prompt',SYS],input=json.dumps(m)+"\n",capture_output=True,text=True,timeout=90,cwd='/tmp')
    d=[x for x in map(json.loads,filter(lambda l:l.startswith('{'),r.stdout.splitlines())) if x.get('type')=='result'][0]
    P=json.loads(re.search(r'\{.*\}',d['result'],re.S)[0])['passos']; return c,c[2](P[0]),P[0]
with ThreadPoolExecutor(4) as e: R=list(e.map(um,C))
for c,v,p in R:
    if not v: print('ERROU',c[0],p)
print('gatilhos',sum(v for _,v,_ in R),'/',len(R))
