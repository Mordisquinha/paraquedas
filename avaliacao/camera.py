# "Olha isso" é a câmera ou a tela? Só o primeiro passo do agente, sem ligar nada.
import sys; sys.path.insert(0,'avaliacao'); import dificeis as d, json
from concurrent.futures import ThreadPoolExecutor
tela=d.els(('texto','Relatório trimestral'),('imagem','Gráfico de vendas por mês'),('botão','Compartilhar'))
cam=lambda P:P[0]['acao']=='olhar_camera'; nao=lambda P:not any(p['acao']=='olhar_camera' for p in P)
C=[(f,'Google Chrome',tela,'',cam) for f in ("olha isso","o que está na sua frente?","o que é isso na minha mão?","essa camisa combina com essa calça?","lê esse papel pra mim","olha isso aqui e me diz se tá maduro","que planta é essa?")]
C+=[(f,'Google Chrome',tela,'',nao) for f in ("o que esse gráfico mostra?","olha essa página e resume","olha isso aqui na tela","clica em compartilhar","o que está aberto aqui?")]
C+=[("e isso aqui?",'Google Chrome',tela,'pediu “o que eu tenho na mão?” | passos: Olhando pela câmera | resultado: É uma caneca azul.',cam),("e esse outro ali embaixo?",'Google Chrome',tela,'pediu “o que esse gráfico mostra?” | resultado: As vendas sobem até outubro.',nao)]
with ThreadPoolExecutor(4) as ex: R=list(ex.map(d.um,[(c,('opus','medium')) for c in C]))
print('câmera ou tela:',sum(r[3] for r in R),'/',len(R)); [print('   errou:',r[0],json.dumps(r[5],ensure_ascii=False)[:200]) for r in R if not r[3]]
