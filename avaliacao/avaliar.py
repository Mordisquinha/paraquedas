import subprocess,json,time,sys,re,os
from concurrent.futures import ThreadPoolExecutor
arq,modelo=sys.argv[1],sys.argv[2]; SYS=subprocess.run(['.build/debug/piloto','prompt'],capture_output=True,text=True,check=True).stdout
CMD=['claude','-p','--model',modelo,'--effort','low','--input-format','stream-json','--output-format','stream-json','--verbose','--tools','','--strict-mcp-config','--setting-sources','','--disable-slash-commands','--no-session-persistence','--system-prompt',SYS]
def um(c):
    ent={k:c[k] for k in('reuniao','app','historico','fala','desde_acao_s','ultimas_acoes') if k in c}
    t=time.time()
    try:
        r=subprocess.run(CMD,input=json.dumps({'type':'user','message':{'role':'user','content':json.dumps(ent,ensure_ascii=False)}})+'\n',capture_output=True,text=True,timeout=40)
        res=[json.loads(l) for l in r.stdout.splitlines() if l.startswith('{')]; res=[d for d in res if d.get('type')=='result'][0]
        d=json.loads(re.search(r'\{.*\}',res['result'],re.S)[0]); return c,d,res.get('duration_ms',0)/1000,time.time()-t
    except Exception as e: return c,None,0,time.time()-t
cs=[json.loads(l) for l in open(arq)]
with ThreadPoolExecutor(3) as ex: R=list(ex.map(um,cs))
falhas=[r for r in R if r[1] is None]; R=[r for r in R if r[1]]
claros=[r for r in R if not r[0].get('ambiguo')]
print(f"{modelo}: {len(R)} respostas, {len(falhas)} falhas, mediana {sorted(r[2] for r in R)[len(R)//2]:.2f}s")
for lim in(50,70,80,90):
    vp=sum(c['para_mim'] and d['confianca']>=lim for c,d,_,_ in claros); fp=sum(not c['para_mim'] and d['confianca']>=lim for c,d,_,_ in claros)
    p=sum(c['para_mim'] for c,*_ in claros); print(f"  limiar {lim}: atendeu {vp}/{p}; intrometeu {fp}/{len(claros)-p}")
os.makedirs('avaliacao/resultados',exist_ok=True)
json.dump([{'id':c['id'],'para_mim':c['para_mim'],'ambiguo':c.get('ambiguo'),'d':d,'s':s} for c,d,s,_ in R],open(f"avaliacao/resultados/{os.path.basename(arq)}-{modelo}.json",'w'),ensure_ascii=False)
if 'treino' in arq:
    for c,d,*_ in R:
        if (d['confianca']>=70)!=c['para_mim']: print('   erro',c['id'],c['tipo'],c['fala'],d)
