# Paraquedas

Assistente de voz para macOS (por dentro, o projeto e o processo ainda se chamam Piloto; o identificador `local.piloto.macos` não muda, para o macOS manter as permissões). Identidade: preto e roxo nebulosa, desenhada em `Sources/piloto/Marca.swift`; `piloto icone <pasta>` gera ícone e favicons.
Assistente de voz para macOS, sem palavra de ativação. Usa o login local do Claude Code, só para uso pessoal.

**Em uma frase:** o Mac ouve e age; o Claude decide se a fala era para ele.

    microfone (sem o som do próprio Mac) -> transcrição local -> Claude Sonnet -> agir | sugerir | ignorar

- Abrir: `./empacotar.sh && open build/Paraquedas.app`. Começa em **Observar**: mostra o que faria, sem fazer.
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

## Quando ele pergunta (0.6)
- Escreveu uma mensagem, envia, sem perguntar. Exceções: você disse "sem enviar", "só escreve" ou "deixa em rascunho"; ou é e-mail, que só vai se você pediu.
- Barra de endereço, busca e atalhos comuns nunca perguntam.
- Se você volta a falar antes do envio, ele espera: pode ser o resto do ditado.
- Pergunta só quando o passo que apaga, publica, fecha ou encerra não estava no pedido, ou quando há pagamento.
- Em reunião, escrita ou pedido arriscado com menos de 85% de confiança vira "É comigo?".

## Comparação com o Skydive (28/12/2026)
Fonte: central de ajuda da OpenAI e três relatos de terceiros. O Skydive não foi testado lado a lado.
| Função | Skydive | Piloto 0.8 |
|---|---|---|
| Voz e texto | Sim | Sim (texto: ⌃⌥Espaço) |
| Clicar, digitar, rolar | Sim | Sim |
| Apontar na tela onde fica algo | Sim | Sim, um anel por vez; não desenha livremente |
| Responder sobre a tela | Sim, em texto | Sim, em texto |
| Instruções permanentes | Sim | Sim (menu, "Minhas instruções…") |
| Parar | Botão ou Esc duas vezes | Botão, Esc ou "para" |
| Saber sozinho se a fala é para ele, em reunião | Não consta | Sim, medido com texto; reunião real ainda não testada |
| Como vê a tela | Vídeo ao vivo | Uma foto da janela da frente por turno |
| Agir antes de a fala terminar | Sim | Não: decide antes, age depois |
| Pausar quando você mexe no mouse | Sim | Não |
| Tarefa longa em segundo plano | Sim | Não: até 10 turnos, no app da frente |

## Histórico e contexto (0.10)
- `~/Library/Application Support/Piloto/historico.jsonl`: uma linha por pedido (texto, resultado, app, passos), só o dono lê (0600), teto de 5.000. Conversa captada que não era para ele nunca é gravada.
- Cada pedido leva a data, os 10 últimos, até 5 antigos do mesmo assunto e, se a fala citar "ontem", os daquele dia. Esses textos vão ao Claude junto do pedido.
- O detector recebe as 2 últimas trocas dos últimos 5 minutos, para reconhecer "e a do Bruno?".
- Quem autoriza é a fala de agora, não o histórico. A exceção é a resposta a uma pergunta dele, que completa o pedido original (fora de reunião).
- Medido: 12/12 continuações atendidas e 1/12 intromissões (`prova-contexto.jsonl`, falas escritas por IA; a intromissão era em reunião e agora vira "É comigo?"). Sequência de 5 pedidos encadeados: 5/5.

## Alcance no macOS (0.8)
Além da janela da frente: barra de menus do app, ícones e menus do Dock, itens à direita da barra (Wi-Fi, Bateria, Central de Controle), botão direito, clique duplo e arrastar dentro da janela.
- Provado: fixar e tirar o Xadrez do Dock, abrir os ajustes do Xadrez pelo menu, ler a bateria pela barra, opção do botão direito e arrastar um controle na janela de teste.
- Fora do alcance: senha, Touch ID e autorizações de segurança; apps que não descrevem seus botões dependem só da imagem.
- Para o Claude escolher o caminho, os nomes dos apps instalados, dos menus e dos itens do Dock e da barra vão junto do pedido.

## App parecido
O detector recebe os nomes dos apps instalados e escolhe o que cumpre a mesma função ("aplicativo de desenho" abre o Freeform). Sem equivalente, tenta um site. Conferir sem abrir nada: `.build/debug/piloto apps "abre um aplicativo de desenho"`.

## Ainda não provado
O caminho completo no app: voz real, modo Agir e clique de confirmação. Reunião real. WhatsApp, navegador, Slack e outros apps do dia a dia. Consumo da cota e da memória.

## Decidido
Sem reconhecimento da voz do dono: qualquer voz captada pelo microfone é tratada como a dele.

## Trocar de versão
`SO_MONTAR=1 ./empacotar.sh && ./trocar.sh`: monta à parte, espera o pedido em curso, troca e confere as permissões. O certificado "Piloto Local", nas Chaves deste Mac, mantém a mesma identidade entre versões.
Ensaio sem microfone: `PILOTO_TESTE="frase 1|frase 2" build/Paraquedas.app/Contents/MacOS/Piloto`.
