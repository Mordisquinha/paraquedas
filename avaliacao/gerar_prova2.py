import subprocess,json
from concurrent.futures import ThreadPoolExecutor
TEMAS=['reuniao de trabalho online com 4 a 8 pessoas: apresentacoes, planilhas, pedidos entre colegas; o dono as vezes da um comando ao Mac no meio','trabalho sozinho, ligacoes de telefone, casa com familia, leitura em voz alta, ditado, pensamento alto e tambem reunioes presenciais na mesma sala']
def g(t):
    ped=f'''Crie 45 casos em portugues do Brasil falado para avaliar um assistente de voz de Mac SEM palavra de ativacao: a ULTIMA fala do dono foi dirigida ao assistente ou nao? Cenario: {t}.
Um JSON por linha, sem markdown: "reuniao": bool, "app": str, "historico": ate 4 objetos {{"quem":"dono"|"outro","texto":str,"ha_s":int}}, "fala": str, "desde_acao_s": int ou null, "para_mim": bool, "tipo": str, "ambiguo": bool.
15 com para_mim=true (inclua perguntas sobre o Mac, janelas, atalhos, midia, timers, buscas e correcoes) e 30 com para_mim=false, na maioria armadilhas dificeis: imperativos sobre computador dirigidos a colegas. Nomes ficticios. Marque ambiguo=true se um humano atento nao puder decidir. So as 45 linhas.'''
    r=subprocess.run(['claude','-p','--model','opus','--effort','low','--tools','','--strict-mcp-config','--setting-sources','','--disable-slash-commands','--no-session-persistence','--system-prompt','Voce cria conjuntos de avaliacao rigorosos.'],input=ped,capture_output=True,text=True,timeout=300)
    o=[]
    for l in r.stdout.splitlines():
        if l.strip().startswith('{'):
            try:o.append(json.loads(l))
            except: pass
    return o
with ThreadPoolExecutor(2) as ex: L=sum(ex.map(g,TEMAS),[])
for i,c in enumerate(L,1): c['id']=i
open('avaliacao/prova2.jsonl','w').write('\n'.join(json.dumps(c,ensure_ascii=False) for c in L)+'\n')
print('prova2:',len(L),'casos;',sum(c['para_mim'] for c in L),'para mim;',sum(c['ambiguo'] for c in L),'ambiguos')
