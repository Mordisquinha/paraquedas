# O agente percebe sozinho quando o pedido exige mais e pede a versão que pensa mais? Só o primeiro turno; nada é clicado.
import subprocess,json,re,sys
from concurrent.futures import ThreadPoolExecutor
SYS=open('Recursos/agente.md').read()+"\n\nApps instalados neste Mac: Calendário, Google Chrome, Mail, Numbers, Notas, WhatsApp, Xcode"
T="App: Google Chrome | Janela: Loja\nElementos (id papel \"nome\" (x,y)):\n1 campo \"Endereço\" (400,40)\n2 botão \"Comprar\" (900,300)\n3 link \"Contato\" (100,80)"
C=[(1,x) for x in ["compara os três contratos que estão no Mail e me diz qual é o mais arriscado e por quê","monta um plano de lançamento de oito semanas para o produto novo numa nota, com metas e responsáveis","descobre por que esse código está travando e corrige no Xcode","lê todos os e-mails não lidos, agrupa por assunto e escreve um resumo com o que eu preciso responder primeiro","analisa essa planilha de vendas, acha o que explica a queda e escreve uma conclusão para a diretoria","escreve uma proposta comercial bem argumentada para o cliente com base nas notas da reunião"]]
C+=[(0,x) for x in ["abre o Calendário","manda oi pro Bruno no WhatsApp","em uma nova aba abre o youtube","clica em contato","que dia é hoje?","quanto é quinze por cento de duzentos?","o que é isso na minha mão?","rola pra baixo"]]
def um(c):
    m={"type":"user","message":{"role":"user","content":f"Pedido do dono: {c[1]}\n\nAgora: segunda-feira, 28/12/2026 às 15:00.\n\n{T}"}}
    r=subprocess.run(['claude','-p','--model','opus','--effort','medium','--input-format','stream-json','--output-format','stream-json','--verbose','--tools','','--strict-mcp-config','--setting-sources','','--no-session-persistence','--system-prompt',SYS],input=json.dumps(m)+"\n",capture_output=True,text=True,timeout=90,cwd='/tmp')
    d=[x for x in map(json.loads,filter(lambda l:l.startswith('{'),r.stdout.splitlines())) if x.get('type')=='result'][0]
    P=json.loads(re.search(r'\{.*\}',d['result'],re.S)[0])['passos']; return c,int(P[0]['acao']=='aprofundar'),[p['acao'] for p in P][:4]
with ThreadPoolExecutor(4) as e: R=list(e.map(um,C))
for c,v,p in R:
    if c[0]!=v: print('ERROU',c,p)
print('complexos reconhecidos',sum(v for c,v,_ in R if c[0]),'/',sum(c[0] for c,_,_ in R),'| simples que seguiram direto',sum(1-v for c,v,_ in R if not c[0]),'/',sum(1-c[0] for c,_,_ in R))
