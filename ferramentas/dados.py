#!/usr/bin/env python3
"""Gera Recursos/dados.html a partir do projeto "Rolador de dados" (um index.html só).

Uso: python3 ferramentas/dados.py [caminho do index.html]
A geometria, a física, o sorteio, os sons e as frases são os do projeto, sem cópia à mão. Aqui só muda o que é
do Paraquedas: as cores, a mesa que vira transparente e a conversa com o app. Cada troca exige achar o trecho
exatamente uma vez: se o projeto mudar ali, isto para em vez de gerar uma página quebrada."""
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
ORIGEM = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.home() / "Projetos/rolador-d20/index.html"
s = ORIGEM.read_text(encoding="utf-8")


def troca(a, b):
    global s
    n = s.count(a)
    if n != 1:
        sys.exit(f"o projeto mudou: achei {n} vezes: {a[:90]}")
    s = s.replace(a, b)


# ---- cores: resina roxa, metal claro e brasa lilás
troca("mix(vec3(.16,.006,.014),vec3(.50,.016,.032),f2);res=mix(res,vec3(.78,.10,.05),ve*.55)", "mix(vec3(.045,.012,.13),vec3(.20,.055,.52),f2);res=mix(res,vec3(.52,.24,.95),ve*.6)")
troca("vec3(1.,.70,.27)*(ceu(r)", "vec3(.90,.84,1.)*(ceu(r)")
troca("vec3 lz=vec3(1.,.76,.47)", "vec3 lz=vec3(.92,.86,1.)")
troca("mix(vec3(.30,.18,.10),vec3(.17,.12,.12),n.y*.5+.5)", "mix(vec3(.17,.11,.30),vec3(.15,.12,.22),n.y*.5+.5)")
troca("mix(vec3(.30,.17,.08),vec3(.035,.022,.03)", "mix(vec3(.17,.10,.32),vec3(.03,.02,.06)")
troca("c+=vec3(1.,.62,.3)*5.", "c+=vec3(.92,.84,1.)*5.")
troca("c+=vec3(1.,.5,.2)*1.6", "c+=vec3(.72,.42,1.)*1.6")
troca("vec3(1.,.55,.2)*.10", "vec3(.6,.4,1.)*.10")
troca("vec3 fogo=mix(vec3(1.,.36,.07),vec3(1.,.72,.25),critico);fogo=mix(fogo,vec3(1.,.04,.02),falha);", "vec3 fogo=mix(vec3(.50,.24,1.),vec3(.95,.60,1.),critico);fogo=mix(fogo,vec3(1.,.20,.28),falha);")

# ---- sem mesa: o chão só deixa passar a sombra dos dados, a do dragão e o círculo arcano
troca("alpha:false", "alpha:true")
troca("gl.clearColor(.03,.018,.012,1)", "gl.clearColor(0,0,0,0)")
troca("textura(mapa(grande),0)", 'textura(document.createElement("canvas"),0)')  # o mapa não aparece: não gasta memória com ele
troca(
    " o=vec4(tom(cor),1.);}`);\n\n  const pDado",
    """ // alfa pré-multiplicado: sombra escurece qualquer fundo; runa e contorno do dragão aparecem no claro e no escuro
 float brasa=clamp((arc-.1)/.9,0.,1.),borda=aura*(1.-dr);
 vec3 lil=mix(vec3(.56,.30,1.),vec3(.90,.52,1.),critico);lil=mix(lil,vec3(1.,.24,.32),falha);
 float ar=clamp((ru*.95+br*.55)*brasa*(1.-som*.7)*(.8+.2*ruido(vec3(P.xz*1.5,t*4.))),0.,.92);
 float ag=clamp(borda*1.1+dr*.10,0.,.6),sb=1.-(1.-clamp(som*.62+(1.-luzao)*.55,0.,.72))*(1.-dr*.46);
 float luzes=1.-(1.-ar)*(1.-ag);
 o=vec4(lil*luzes,luzes+sb*(1.-luzes));}`);

  const pDado""",
)
troca("vec3 c=mix(vec3(1.,.55,.16),vec3(1.,.08,.04),K.y);o=vec4(c*g*K.x,1.);", "vec3 c=mix(vec3(.70,.42,1.),vec3(1.,.30,.38),K.y);float f=min(1.,g*K.x*1.5);o=vec4(c*f,f);")
troca("gl.blendFunc(gl.ONE,gl.ONE)", "gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA)")
# o WebKit não desfoca o desenho do dragão: a borda macia e a aura saem das versões menores da textura
troca("texture(drag,uv).a*voo.w:0.;", "textureLod(drag,uv,1.6).a*voo.w:0.;float aura=textureLod(drag,clamp(uv,.0,1.),4.6).a*voo.w*smoothstep(.62,.40,max(abs(uv.x-.5),abs(uv.y-.5)));")
troca("Math.min(devicePixelRatio||1,2),W=", "Math.min(devicePixelRatio||1,NITIDEZ),W=")
# a câmera se afasta: dado do tamanho de um dado, não da tela
troca("dist=mix(Math.max(16.5*Math.min(est,1.75),e.dist*1.3),e.dist)", "dist=AFASTA*mix(Math.max(13*Math.min(est,1.75),e.dist*1.15),e.dist)")
troca('"use strict";\n/* ============================================================\n   2. CENA', '"use strict";const AFASTA=1.7,NITIDEZ=1.5; // 1,5 em vez de 2: metade dos pontos a pintar numa camada do tamanho da tela\n\n/* ============================================================\n   2. CENA')
troca("  function medir(){\n", "  function medir(){return [.16,.90];\n")

# o 3 da Fraunces tem o topo reto e, girado, passa por 5: nos dados vai a mesma letra da cápsula, de 3 redondo
troca("x.font=`800 ${s}px Fraunces`;", "x.font=`800 ${s*(n>9?.98:1)}px ui-serif`;")
# primeiro o dado para e mostra o número; só depois vêm o som do veredito e a cápsula
troca("if(t>=lance.total)concluir(", "if(t>=lance.total+(lance.calmo?.3:.8))concluir(")

# ---- som: em ligação os dados rolam calados
troca("    alternar(){mudo=!mudo;", "    calar(v){mudo=v;if(m)m.saida.gain.value=v?0:VOLUME},\n    alternar(){mudo=!mudo;")

# ---- conversa com o app
troca('"use strict";\n/* ============================================================\n   4. JOGO', '"use strict";const contar=o=>{try{webkit.messageHandlers.dados.postMessage(o)}catch{}};let modo="";\n/* ============================================================\n   4. JOGO')
troca("20:1};\n  const total", "20:0};\n  const total")
troca("const est={dados:[novoDado(20,[0,0])]", "const est={dados:[]")
troca(
    "{soma,fx,ordem}=avaliar(lidos),v=VEREDITOS[fx],varios=lidos.length>1;",
    "vale=modo?[lidos.reduce((a,b)=>(modo===\"maior\"?b.n>a.n:b.n<a.n)?b:a)]:lidos,{soma,fx,ordem}=avaliar(vale),v=VEREDITOS[fx],varios=lidos.length>1;contar({dados:lidos,soma,faixa:fx,titulo:v[0],frase:v[1]});",
)
troca("  return{est,qtd,rolar,mudar,", """  // mao = {"6":2,"20":1}. A mesma mão rola de onde os dados pararam.
  function lancar(mao,m,mudo){
    if(lance)return false;modo=m||"";Som.calar(!!mudo);
    if(TIPOS.some(l=>qtd[l]!==(mao[l]||0))){for(const l of TIPOS)qtd[l]=mao[l]||0;refazer()}
    rolar();return true}
  return{lancar,est,qtd,rolar,mudar,""")
troca("Cena.iniciar();enquadrar();abastecer();requestAnimationFrame(quadro);", "Cena.iniciar();enquadrar();abastecer();requestAnimationFrame(quadro);contar({pronto:1});")
troca('sem os dados em 3D.";return}', 'sem os dados em 3D.";contar({pronto:1});return}')
troca("</style>", """main,.veu{display:none!important}html,body{background:transparent!important}
#cena{opacity:0;transition:opacity .22s;pointer-events:none}.aqui #cena{opacity:1}.indo #cena{transition-duration:.6s}
</style>""")
troca("<title>Rolador de dados</title>", "<title>Dados</title>\n<!-- Gerado por ferramentas/dados.py. Não edite aqui: mude o projeto ou o gerador. -->")

destino = RAIZ / "Recursos/dados.html"
destino.write_text(s, encoding="utf-8")
print(f"{destino.relative_to(RAIZ)}: {len(s) // 1024} KB")
