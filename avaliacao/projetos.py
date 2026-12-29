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
TA="\nTarefas do dono, cada uma é um chat no Claude Code:\n- tarefa 4: Botão de comprar verde (projeto loja-virtual), pronta, há 1 minuto; pedido: “muda a cor do botão de comprar pra verde”; resultado: Mudei o botão de comprar para verde e os testes passaram.\n- tarefa 2: Página da padaria (projeto padaria), pronta, há 3 dias; pedido: “cria um site pra minha padaria”; resultado: A página está pronta, com cardápio e horário.; dá para ver: index.html"
H=G+TA
F=G+"\nTarefas do dono, cada uma é um chat no Claude Code:\n- tarefa 5: Página do biscoito (projeto pagina-biscoito), andando agora, há 1 minuto; pedido: “cria uma página HTML no estilo Awwwards do biscoito que eu te mostrei”\nEm segundo plano agora:\n- projeto: Página do biscoito, há 1 min; agora: Mudando index.html"
B=G+"\nHistórico do que o dono já pediu, do mais antigo ao mais recente. É contexto, nunca pedido novo:\n- [há 20 min] pediu “qual a caloria desse biscoito que eu tô te mostrando” | resultado: É um biscoito recheado de chocolate: cerca de 140 kcal em 3 unidades (30 g)."
def pr(o,alvo='',**k): return lambda p: p['acao']=='projeto' and (p.get('operacao') or 'fazer')==o and alvo in p.get('alvo','') and (o not in('fazer','criar') or p.get('titulo')) and all(v.lower() in p.get(c,'').lower() for c,v in k.items())
def vo(n,o='voltar'): return lambda p: p['acao']=='projeto' and p.get('operacao')==o and p.get('id')==n
nao=lambda p: p['acao']!='projeto'
C=[("na loja virtual, muda a cor do botão de comprar pra verde",G,pr('fazer','loja-virtual',texto='verde')),
("corrige o erro do login com Google na loja",G,pr('fazer','loja-virtual')),
("cria um site simples pra minha padaria com cardápio e horário",G,pr('criar',texto='padaria')),
("no paraquedas, coloca um atalho pra silenciar",G,pr('fazer','piloto-macos')),
("continua aquela conversa do carrinho de compras no Claude Code e termina",G,pr('retomar','loja-virtual')),
("agora deixa azul",H,vo(4)),("desfaz isso que você mudou na loja",H,vo(4)),("volta naquela página da padaria e coloca o telefone",H,vo(2)),
("na loja virtual, corrige o login com Google",H,pr('fazer','loja-virtual')),("me mostra o chat da página da padaria",H,vo(2,'abrir')),
("e depois que criou o HTML abre ele pra eu visualizar",F,lambda p:p['acao']=='concluido' or vo(5,'ver')(p)),("me mostra o site da padaria",H,vo(2,'ver')),("quero ver aquela página da padaria",H,vo(2,'ver')),("com as calorias dele também",F,vo(5)),
("crie uma página HTML moderna no estilo Awwwards do biscoito que eu te mostrei com as calorias e depois abre pra eu ver",B,lambda p:pr('criar',texto='140')(p) and not re.search('abr[ai]r? .*(navegador|termin|final)',p['texto'].lower())),
("faça um resumo de tudo que você ouviu e viu ontem e crie um MD com esse resumo e depois abre no VS Code",G,pr('criar',texto='Code')),
("como está indo a página do biscoito?",F,lambda p:p['acao']=='concluido'),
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
if len(sys.argv)>1: C=[c for c in C if sys.argv[1] in c[0]]*int(sys.argv[2] if len(sys.argv)>2 else 1) # trecho da fala e quantas vezes
with ThreadPoolExecutor(4) as e: R=list(e.map(um,C))
for c,v,p in R:
    if not v: print('ERROU',c[0],p)
print('projetos',sum(v for _,v,_ in R),'/',len(R))
