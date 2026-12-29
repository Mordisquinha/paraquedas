# Piloto
Assistente de voz para macOS, sem palavra de ativação. Usa o login local do Claude Code, só para uso pessoal.

**Em uma frase:** o Mac ouve e age; o Claude decide se a fala era para ele.

    microfone (sem o som do próprio Mac) -> transcrição local -> Claude Sonnet -> agir | sugerir | ignorar

- Abrir: `./empacotar.sh && open build/Piloto.app`. Começa em **Observar**: mostra o que faria, sem fazer.
- Vai ao Claude em qualquer modo: texto das falas captadas pelo microfone, nome do app em foco, se há reunião e há quantos segundos alguém falou. O áudio não vai.
- Vai ao Claude só no modo **Agir**, durante um pedido: a imagem da janela em foco e a lista dos elementos dela. Campos de senha do macOS vão sem o conteúdo na lista.
- Parar: diga "para", aperte Esc ou use o menu.
- Confiança 70+: age. 50 a 69: pergunta num aviso. Enviar, apagar, publicar e pagar: só com clique.

## Medições (28/12/2026, falas escritas por IA)
| Prova | O que ele sabe dos colegas | Atendeu | Intrometeu-se |
|---|---|---|---|
| 1, limiar 80 fixado antes | tudo | 13/22 | 0/34 |
| 2, limiar 70 fixado antes | nada | 25/27 | 5/55 |
| 2, repetida após ver os erros | só que alguém falou | 27/27 | 1/55 |
| 2, versão atual do detector | só que alguém falou | 23/27 (as outras 4 viram pergunta) | 0/55 |

As duas últimas linhas são otimistas: o texto do detector mudou depois de ver os erros da prova 2, e o sinal da prova dizia se a fala do colega era pergunta. O app ainda não tem essa informação. Falta uma prova 3 inédita.

## Agente (ver, agir, conferir)
Bancada própria, que registra o que foi clicado de fato: Sonnet 8/8 depois de corrigir 2 falhas vistas na primeira rodada (6/8). Primeira ação em 1,3 a 1,7 s; tarefa completa e conferida em 1,9 a 3,5 s. Haiku também 8/8, mas chegou a 10 turnos em algumas tarefas.
Apps reais: busca no Dicionário e no Catálogo de Fontes funcionaram. São só 3 pedidos.
Rodar: `.build/debug/piloto bancada sonnet`.

## Ritmo (0.4): da última palavra à primeira ação
Medido com `avaliacao/ritmo.sh`, pelo caminho do app, sem microfone (não inclui o atraso da transcrição).
| Pedido | Antes | Depois |
|---|---|---|
| Abrir um app pelo nome | 1,9 s | 0,8 s |
| Pedido que usa a tela | 3,2 a 3,5 s | 2,3 a 2,5 s |

O que mudou: decide enquanto a fala assenta, fotografa a janela em paralelo (a imagem só é enviada se o pedido for para o Piloto) e abre ou fecha apps sem o Claude fora de reunião. O piso atual são duas idas ao Claude, cerca de 1 s cada.

## Quando ele pergunta (0.5)
O que você pediu com as próprias palavras, ele faz sem perguntar: "escreve ok e envia" envia. Ele só pergunta quando o passo arriscado (enviar, apagar, publicar, sair) não estava no pedido.
- Texto ditado e negação não autorizam: "escreve me envia o relatório" e "escreve ok sem enviar" não enviam.
- Pagamento sempre pergunta, porque o valor só aparece na tela.
- Se ele perguntar sobre um envio, "pode enviar" por voz confirma, exceto em reunião.
- Em reunião, pedido arriscado com menos de 85% de confiança vira "É comigo?".

## Ainda não provado
O caminho completo no app: voz real, modo Agir e clique de confirmação. Reunião real. WhatsApp, navegador, Slack e outros apps do dia a dia. Consumo da cota e da memória.

## Decidido
Sem reconhecimento da voz do dono: qualquer voz captada pelo microfone é tratada como a dele.

## Trocar de versão
`open` sozinho só reativa o Piloto que já está aberto. Depois de compilar: `tccutil reset All local.piloto.macos && open -n build/Piloto.app`. A versão nova encerra a antiga, e o macOS pede as permissões de novo, porque a assinatura local muda a cada compilação.
Ensaio sem microfone: `PILOTO_TESTE="frase 1|frase 2" build/Piloto.app/Contents/MacOS/Piloto`.
