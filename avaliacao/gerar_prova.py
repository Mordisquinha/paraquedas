"""Gera a prova final com um modelo que nunca ve o prompt do detector."""
import subprocess,json,sys
PED='''Crie 60 casos em portugues do Brasil falado (com hesitacao, giria e erros leves de transcricao) para avaliar um assistente de voz de Mac SEM palavra de ativacao. O assistente ouve o microfone e precisa saber se a ULTIMA fala do dono do Mac foi dirigida a ele ou a outra pessoa, ou se e pensamento alto, leitura, ditado, conversa sobre tecnologia.
Formato: um JSON por linha, sem markdown, com chaves:
"id": int, "reuniao": bool (o Mac esta numa chamada), "app": app em foco, "historico": lista de ate 4 objetos {"quem":"dono"|"outro","texto":str,"ha_s":int} antes da ultima fala, "fala": ultima fala do dono, "desde_acao_s": segundos desde a ultima acao do assistente ou null, "para_mim": bool, "tipo": rotulo curto, "ambiguo": bool (true se duas pessoas razoaveis discordariam do rotulo).
Distribuicao: 24 com para_mim=true, 36 com para_mim=false. Pelo menos 32 em reuniao, com varias pessoas. Inclua muitos casos dificeis: pedir a um colega "abre a planilha ai" ou "compartilha a tela"; pedir ao assistente no meio da reuniao logo depois de falar com colegas; falar SOBRE abrir apps; correcao de um pedido anterior ("nao, o outro"); resposta "isso" a um colega; pedido que so faz sentido para um computador; colega chamado por nome. Use nomes ficticios. O contexto dado precisa bastar para um humano atento decidir; quando nao bastar, marque ambiguo=true.
Responda somente com as 60 linhas.'''
r=subprocess.run(['claude','-p','--model','opus','--effort','medium','--tools','','--strict-mcp-config','--setting-sources','','--disable-slash-commands','--no-session-persistence','--system-prompt','Voce cria conjuntos de avaliacao rigorosos.'],input=PED,capture_output=True,text=True,timeout=500)
ok=[]
for l in r.stdout.splitlines():
    l=l.strip()
    if l.startswith('{'):
        try: ok.append(json.loads(l))
        except Exception as e: print('linha invalida',e)
open('avaliacao/prova.jsonl','w').write('\n'.join(json.dumps(c,ensure_ascii=False) for c in ok)+'\n')
print(len(ok),'casos;',sum(c['para_mim'] for c in ok),'para mim;',sum(c['reuniao'] for c in ok),'em reuniao;',sum(c['ambiguo'] for c in ok),'ambiguos')
