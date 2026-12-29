# Pedido partido por pausas: quantas falas anteriores fazem parte dele (junta). E pedidos novos, que não podem herdar nada.
import subprocess,json,re
from concurrent.futures import ThreadPoolExecutor
SYS=subprocess.run(['.build/debug/piloto','prompt'],capture_output=True,text=True,check=True).stdout
def c(fala,antes,junta,mim=True,**k): return dict(fala=fala,junta=junta,mim=mim,ctx=dict(reuniao=False,app=k.pop('app','Google Chrome'),historico=[dict(quem=q,texto=t,ha_s=s) for q,t,s in antes],fala=fala,desde_acao_s=None,**k))
d='dono'; feito=lambda p,r,s:[dict(pedido=p,resultado=r,ha_s=s)]
C=[c("com esse resumo.",[(d,"Faça um resumo de tudo que você ouviu e viu ontem e crie um MD",7)],1,em_andamento="Faça um resumo de tudo que você ouviu e viu ontem e crie um MD"),
c("Depois baixe e visualize o MD gerado com o vs code",[(d,"Faça um resumo de tudo que você ouviu e viu ontem e crie um MD",48),(d,"com esse resumo.",40)],2,em_andamento="Faça um resumo de tudo que você ouviu e viu ontem e crie um MD com esse resumo."),
c("muito bonita no estilo Awards",[(d,"Crie uma página HTML moderna e",6)],1),
c("do biscoito que eu te falei com as calorias etc e depois que criou esse HTML abre ele pra eu conseguir ver.",[(d,"Crie uma página HTML moderna e",13),(d,"muito bonita no estilo Awards",7)],2,em_andamento="Crie uma página HTML moderna e muito bonita no estilo Awards"),
c("E depois que criou o HTML abre ele pra eu visualizar.",[(d,"Cria uma página HTML no estilo Awwwards do biscoito que eu te mencionei mais cedo",7)],1,em_andamento="Cria uma página HTML no estilo Awwwards do biscoito que eu te mencionei mais cedo"),
c("dizendo que eu chego às oito",[(d,"manda uma mensagem pra Ana no WhatsApp",4)],1,em_andamento="manda uma mensagem pra Ana no WhatsApp"),
c("e coloca em ordem alfabética",[(d,"abre a planilha de clientes",5)],1,em_andamento="abre a planilha de clientes"),
c("para sexta-feira às três da tarde",[(d,"marca uma reunião com o Bruno",5)],1,em_andamento="marca uma reunião com o Bruno"),
# novos: junta = 0
c("abre o Spotify",[(d,"cria um site pra minha padaria",30)],0,em_andamento="cria um site pra minha padaria"),
c("que horas são?",[(d,"pesquisa o preço do dólar",20)],0,ultimas_acoes=feito("pesquisa o preço do dólar","O dólar está em R$ 5,40",15)),
c("e pro Bruno também",[(d,"manda oi pra Ana no WhatsApp",15)],0,ultimas_acoes=feito("manda oi pra Ana no WhatsApp","Mensagem enviada para Ana",9)),
c("abre o YouTube em uma nova aba",[(d,"fecha o Mail",25)],0,ultimas_acoes=feito("fecha o Mail","Fechei Mail",24)),
c("Remova todos os prints da mesa",[(d,"faça um resumo de ontem em um MD",60),(d,"e abre no VS Code",52)],0,em_andamento="faça um resumo de ontem em um MD e abre no VS Code"),
# conversa: não é com ele
c("e aí ela falou que não ia mais",[(d,"encontrei a Marina ontem no mercado",6)],0,False),
c("com arroz e feijão mesmo",[(d,"acho que vou fazer um frango hoje",5)],0,False)]
def um(x):
    r=subprocess.run(['claude','-p','--model','sonnet','--effort','low','--input-format','stream-json','--output-format','stream-json','--verbose','--tools','','--strict-mcp-config','--setting-sources','','--disable-slash-commands','--no-session-persistence','--system-prompt',SYS],input=json.dumps({'type':'user','message':{'role':'user','content':json.dumps(x['ctx'],ensure_ascii=False)}})+'\n',capture_output=True,text=True,timeout=60,cwd='/tmp')
    o=[y for y in map(json.loads,filter(lambda l:l.startswith('{'),r.stdout.splitlines())) if y.get('type')=='result'][0]; return x,json.loads(re.search(r'\{.*\}',o['result'],re.S)[0])
with ThreadPoolExecutor(4) as e: R=list(e.map(um,C))
bom=0
for x,v in R:
    ok=((v['confianca']>=70)==x['mim']) and (not x['mim'] or v.get('junta',0)==x['junta']); bom+=ok
    if not ok: print('ERROU',x['fala'],'| esperado',x['junta'],x['mim'],'| veio',v)
print('pausas',bom,'/',len(R))
