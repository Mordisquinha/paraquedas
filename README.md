# Piloto
Assistente de voz para macOS, sem palavra de ativação. Usa o login local do Claude Code, só para uso pessoal.

**Em uma frase:** o Mac ouve e age; o Claude decide se a fala era para ele.

    microfone (sem o som do próprio Mac) -> transcrição local -> Claude Sonnet -> agir | sugerir | ignorar

- Abrir: `./empacotar.sh && open build/Piloto.app`. Começa em **Observar**: mostra o que faria, sem fazer.
- Vai ao Claude: texto das falas captadas pelo microfone, nome do app em foco, se há reunião e há quantos segundos alguém falou. Áudio e imagem da tela não vão.
- Confiança 70+: age. 50 a 69: pergunta num aviso. Enviar, apagar, publicar e pagar: só com clique.

## Medições (28/12/2026, falas escritas por IA)
| Prova | O que ele sabe dos colegas | Atendeu | Intrometeu-se |
|---|---|---|---|
| 1, limiar 80 fixado antes | tudo | 13/22 | 0/34 |
| 2, limiar 70 fixado antes | nada | 25/27 | 5/55 |
| 2, repetida após ver os erros | só que alguém falou | 27/27 | 1/55 |

A última linha é otimista: o texto do detector mudou depois de ver os erros da prova 2, e o sinal da prova dizia se a fala do colega era pergunta. O app ainda não tem essa informação. Falta uma prova 3 inédita.

## Ainda não provado
**Cancelamento de eco com voz humana:** no diagnóstico chegou som e nenhum texto, com o Mac tocando áudio. Pode ser o efeito esperado ou surdez. Usar o menu Testar microfone.

Microfone real, reunião real, sinal dos colegas, cancelamento de eco, cliques, digitação e rolagem em apps reais.

## Não existe ainda
Reconhecer a voz do dono (quem estiver na mesma sala é tratado como o dono), usar imagem da tela, volume, timers, janelas, buscas e perguntas sobre o Mac.
