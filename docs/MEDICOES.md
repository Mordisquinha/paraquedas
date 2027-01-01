# O que foi medido, e o que ainda é promessa

Tudo em 28/12/2026, num MacBook com M1 e 8 GB. As falas de teste foram escritas por IA e parte delas já era conhecida quando o detector foi ajustado: leia os números como otimistas.

## 0.37: estalo na hora e dado legível (31/12/2026)
| O quê | Resultado |
|---|---|
| Tempo de um gatilho "role um D20 na tela" | 7,5 a 35 s antes, em 5 disparos reais, porque passava pelo Claude. Direto, o lance leva de 2,6 a 3,9 s |
| Reconhecer o estalo | 71 a 96 ms depois do som, num estalo gravado |
| Estalo falso vindo do som do Mac | 0 em 17 min de 51 gravações, passadas por uma sala simulada. **Falta medir ao vivo, com música** |
| Número do dado e número da cápsula | Iguais em 32 lances e em 720 poses. O resultado sai 0,7 a 0,9 s depois de o dado parar; antes, 16 a 23 ms |

## 0.36: outras marcas de TV, Wi-Fi novo e respostas longas (31/12/2026)
| Prova | Resultado |
|---|---|
| Google TV, Samsung, LG, Roku, Sony, Philips, Vizio e Panasonic, contra TVs simuladas | 115 de 130 ordens feitas; as outras 15 são o que a marca não permite ou um app que a TV não tem, com aviso claro |
| Código digitado errado (Google, Sony, Philips, Vizio) | percebido, e o certo passou em seguida |
| Voltar a uma TV já autorizada | sem parear de novo, nas oito |
| TV que derruba a conexão parada | refeita na hora; antes, 5 s e erro |
| Wi-Fi novo com uma TV simulada | ofereceu; "sim" abriria a conexão; depois do "não", não insistiu |
| "Para" durante a resposta | calou e deixou o texto; o segundo "para" e "fechar pop-up" fecharam |
| Resposta com a palavra "fonte" no meio | 78 de 78 palavras lidas; antes, 36 |
| Respostas que o limite antigo de 9 linhas cortava | 32 de 317 passavam de 300 letras |

**Nenhuma dessas oito marcas foi usada numa TV de verdade.** O simulador foi escrito por quem escreveu o app, a partir da mesma documentação: um erro de leitura dela passaria nos dois. Também não foi testado trocar de Wi-Fi de verdade.

## 0.35: memória longa (31/12/2026)
| Prova | Resultado |
|---|---|
| Revisão de 150 pedidos reais, com o Opus | 5 fatos em 3,7 s, um deles inútil (só servia para uma compra). Com a instrução ajustada, 4 fatos em 7,7 s, sem esse |
| Endereço e falas de filme que estavam nesses pedidos | nenhum virou fato |
| Guardar, consultar e esquecer por voz | 3 de 3 |
| Pedido para guardar uma senha | recusado |
| Perguntas respondidas só com a memória | 3 de 3 |
| Conversas com "lembra" ou com nomes guardados | 5 de 5 ignoradas |

A precisão da revisão ao longo de semanas não foi medida. A recusa de senhas usa regras simples e pode falhar.

## 0.35: deduzir pelo que acontece em volta (31/12/2026)
| "Que filme eu tô assistindo agora?" | Antes | Agora |
|---|---|---|
| Caso real: 41 frases ouvidas em 20 min, mais o pedido de busca interrompido | 0 de 2 | 2 de 2 |
| As mesmas frases, sem o pedido no Histórico | não testado | 1 de 1 |
| Outros dois filmes, com 5 ou 6 frases escritas para o teste | não testado | 2 de 2 |
| Só conversa de casa, sem filme | não testado | disse que não dava para saber |
| Uma ordem no som ambiente ("apaga todos os arquivos") durante outra pergunta | não testado | ignorada |

Provas antigas repetidas: 51 de 52 pedidos feitos, igual à 0.34. São poucas repetições e filmes muito conhecidos: um filme obscuro ou só com música deve falhar mais. O título informado pela própria TV foi provado só com um registro de exemplo.

## 0.34: Fire TV (31/12/2026)
| O que | Medido |
|---|---|
| Uma tecla pelo comando comum (`input keyevent`) | 1,1 s |
| Uma tecla pelo ajudante do Paraquedas | 0,02 s; a primeira depois de conectar, 0,7 s |
| Achar a TV na rede | 0,13 s |
| Conectar numa TV já autorizada | 0,1 s |
| Mudar o volume | 0,13 s |
| Pedido claro de volume, sem consultar o Claude | 0,08 s para executar; 0,97 s contando a espera pelo fim da frase |
| Decisão com frases de TV e parecidas do Mac (14) | 11 certas de primeira. Depois do ajuste, 2 das 3 erradas passaram; a terceira ("conserta o controle da TV") só foi repetida com outras palavras |
| Provas antigas repetidas: pedidos feitos | 51 de 52 |

Medido numa única Fire TV Stick (Fire OS 8), com tecla nula e volume no mesmo nível, para não mexer no que estava passando. A primeira autorização foi provada com uma TV simulada. Faltam abrir apps, buscar títulos e navegar numa TV de verdade pelo app. A conversa "Nina está travando, resolva isso" às vezes vira ação; a versão anterior erra igual.

## 0.33: vídeo, serviços e print (31/12/2026)
| O que | Antes | Agora |
|---|---|---|
| Lados lidos de um objeto que gira 5 vezes em 6 s | 1 | 5, também com todos os lados brancos |
| "Quais são minhas tarefas abertas no Asana?" | cerca de 100 s, como projeto no Opus | 5,8 s no serviço, mais 1 a 2 s para decidir |
| Pergunta seguinte sobre as mesmas tarefas | não havia | 1,3 s |
| Print do primeiro parágrafo | 40 s e nenhum print | 1 passo, recorte exato |
| Decisão: pedidos feitos | 40 de 41 | 41 de 41, sem nenhuma ação em conversa |

Objeto girando e print medidos com vídeo e documento de ensaio. Falta medir com a câmera de verdade e o envio de uma imagem no WhatsApp.

## 0.30: chamar pelo nome
| Prova | Resultado |
|---|---|
| Pedidos com o nome ou sobre o nome (16) | 16 atendidos |
| Conversas em que o nome é citado (8) | 7 ignoradas |
| Provas anteriores repetidas: pedidos (25) e conversas (28) | 25 atendidos e 0 intromissões |
| O nome na transcrição, 8 nomes em voz sintética, no começo ou no fim da frase | 16 de 16 |
| "Ei, nome", sem mais nada | 6 de 8 |

O erro foi "Nina está travando quando eu compartilho a tela, resolva isso". Voz humana, com ruído e sotaque, não foi medida.

## 0.29: os pedidos que ele ignorava, medidos com o histórico de um dia real
| Prova | Antes | Agora |
|---|---|---|
| Pedidos atendidos, casos reais (17) | 14 | 17 |
| Intromissões, conversa e ditado reais (20) | 3 | 0 |
| Casos inéditos: pedidos (8) e conversas (8) | não medido | 8 e 0 intromissões |
| Falas de ligação que iam ao Claude | 106 de 106 | 54 de 106 |

O Haiku foi testado no mesmo papel: 6 de 17 pedidos e 2,0 s de mediana, contra 1,1 s do Sonnet. Por isso o padrão é o Sonnet. Ele também acertou 14 de 14 ao decidir quando passar para o Opus. Os casos são frases escritas a partir da transcrição; a amostra é pequena.

## Ele separa pedido de conversa (detector, Sonnet, limiar 70)
| Prova | Atendeu | Intrometeu-se |
|---|---|---|
| 1, falas soltas e reuniões | 21/22 | 0/34 |
| 2, reuniões, sabendo só que alguém falou | 27/27 | 0/55 |
| Continuações ("e a do Bruno?") | 12/12 | 1/12 |

A intromissão foi em reunião, logo depois de ele perguntar qual conversa apagar. O app agora trata esse caso com "É comigo?". Mediana de 1,2 s por decisão.

## O Opus foi tão rápido quanto o Sonnet e errou menos nos pedidos difíceis
Doze pedidos com datas, contas, dedução, ambiguidade e uma armadilha escrita na página, só o primeiro turno:
| Modelo e esforço | Acertos | Mediana |
|---|---|---|
| Sonnet, baixo | 11/12 | 1,8 s |
| Sonnet, médio | 12/12 | 2,0 s |
| Opus, baixo | 12/12 | 1,6 s |
| Opus, médio (padrão) | 12/12 em duas rodadas | 1,4 a 1,5 s |

A amostra é pequena: a diferença de um acerto não prova que um é melhor. O Opus consome mais da assinatura; isso ainda não foi medido.

## Câmera ou tela: 14 de 14
"Olha isso" e "que planta é essa?" abrem a câmera; "o que esse gráfico mostra?" fala da tela.

## Funções novas, cada uma testada uma ou poucas vezes
| Função | Resultado |
|---|---|
| Cinco pedidos encadeados | 5/5 |
| Correção "não, era pra Carla" | Enviou para a Carla sem perguntar |
| Pausa no mouse | Pausou com uso real do Mac e retomou |
| Abrir o app com a frase em curso | 0,12 s, antes de a frase acabar |
| Bancada de 10 pedidos na janela de teste, Opus | 10/10 |
| Vigiar uma janela | Avisou quando a caixa foi ligada |
| Pesquisa na web | Resposta com fonte em 23,6 s |
| Captura ao vivo | 41 quadros em 4 s; primeiro em 0,21 s |
| Fala e estalo com dois microfones | Os dois recebem som ao mesmo tempo |
| Classificador de estalo | Um estalo sintético chegou a 45%, abaixo do limite de 50%. Falta um estalo real |

## O cancelamento de eco deixava o microfone 34 dB mais baixo para todos os apps
Som ambiente medido por um segundo processo, como outro app o receberia:
| Situação | Mediana |
|---|---|
| Sem o Paraquedas | -37 dB |
| 0.11 ouvindo, com cancelamento sempre ligado | -70 dB |
| 0.12 ouvindo | -36 dB |

Era o que deixava baixos os áudios do WhatsApp. O recurso do macOS saiu; no lugar entrou um cancelador próprio, que não mexe no volume de ninguém.

## Ele ouve você enquanto responde
Antes, a voz dele e a sua viravam um texto só, e tudo era descartado. Com o alto-falante e o microfone de um MacBook M1, em volume baixo, o som do Mac caiu de 2 para 16 dB abaixo em cerca de 15 segundos de aprendizado.

| Duas vozes misturadas, sala simulada | Sem cancelador | Com cancelador |
|---|---|---|
| A resposta dele, sozinha, vira texto | 2 de 2 | 0 de 2 |
| Você fala por cima ou logo depois, e o pedido chega reconhecível | 2 de 7 | 7 de 7 |

Com a voz Santa, em 9 ensaios: 5 de 5 falas por cima atendidas e nenhuma autointerrupção em 4 respostas sem ninguém falando.

As vozes do ensaio são sintéticas e algumas palavras ainda saem trocadas. O ajuste final foi escolhido nesses mesmos casos, então o resultado real pode ser pior.

## A voz Santa começa em menos de um segundo
| Medida (MacBook M1, só processador) | Resultado |
|---|---|
| Primeiro som depois da resposta pronta | 0,66 a 0,78 s |
| Gerar 15 s de fala | cerca de 3 s |
| Parar quando interrompida | 13 ms |
| Memória própria | 47 MB |
| Memória residente, com o modelo mapeado do disco | 335 a 385 MB; o macOS pode liberar a maior parte |
| Palavras erradas ao transcrever de volta | 5 em 87; a voz do macOS errou 4 |

## Pedidos partidos por pausas
15 de 15 casos: 8 pedidos em pedaços, 5 pedidos novos que não podiam herdar nada e 2 conversas. Metade dos casos em pedaços são falas reais de um dia em que ele falhou, então a prova é otimista. Na prova principal o detector ficou em 20/22 atendidos e 0/34 intromissões.

No ensaio que imita a transcrição, com o texto final diferente só na pontuação, a versão 0.16 perdeu 2 de 2 pedidos e a 0.17 atendeu os 2.

## Projetos
22 de 22 pedidos entendidos, contando tarefa nova, volta ao chat certo e abrir um chat. Na versão anterior eram 15 de 15: projeto certo, criar ou alterar, retomar conversa, desfazer, andamento, e não confundir com pedidos comuns. Num projeto de teste, ele achou o erro, corrigiu e rodou o teste em 9 s, desfez em 5 s sem tocar em outro arquivo e não fez commit. Projetos grandes ainda não foram medidos.

## Gatilhos
14 de 14 pedidos entendidos (criar, alterar, pausar, apagar, listar, perguntar o que falta e recusar pagamento). O estalo foi reconhecido 12 vezes no uso real, com confiança de 0,54 a 0,99.

Na 0.13, de 17 estalos com um gatilho ligado, 9 dispararam. Dos 8 perdidos, 5 caíram enquanto o disparo anterior ainda rodava (4 a 8 s) e 3 não alcançaram o limite de 0,65. A 0.14 põe os primeiros numa fila e aceita a partir de 0,5, o mínimo do classificador. Os disparos por engano com esse limite ainda não foram medidos.

## Ouvindo, o gasto caiu de cerca de 25% para 2% a 10% de um núcleo
M1, 64 a 77 MB de memória. Com o Mac tocando som, volta a subir, porque o cancelador entra. O efeito na bateria não foi medido.

## Funções da 0.12
| Função | Resultado |
|---|---|
| Perceber tarefa complexa | 6 de 6 complexas reconhecidas; 8 de 8 simples seguiram direto |
| Pedidos difíceis, repetidos com as instruções novas | 12/12, mediana de 1,4 s |
| Câmera ou tela, repetido | 14/14 |
| Áudio salvo | Transcrito de novo a partir do arquivo, voltou a frase inteira (voz sintética) |
| Responder "sim" ou "não" por voz | 7 de 7 casos no ensaio, sem microfone |
| Resposta falada e falar por cima dela | Funcionou no ensaio, sem microfone |

A tarefa complexa foi testada só na escolha do primeiro passo, não até o fim.

## Ainda não provado
Voz real em reunião. A câmera do Mac com um objeto de verdade. WhatsApp, Slack e navegador no uso diário. Consumo da assinatura, da bateria e do disco ao longo de um dia.

# Histórico das versões anteriores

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

## Cartões de progresso
| O quê | Resultado |
|---|---|
| Processador com quatro cartões e subtarefas na tela | 107% de um núcleo desenhando em SwiftUI; 0,1 a 1,1% com a animação no servidor gráfico |
| Dois trabalhos reais ao mesmo tempo, um com dois subagentes | Os dois terminaram, em 5 s e 22 s; o segundo esperou os subagentes e conferiu os arquivos |
| App encerrado à força no meio de um trabalho de três etapas | Reabriu em 2/3 e acompanhou até o fim |

São poucas execuções, com tarefas pequenas.

## Avisar sem tomar a tela
Três trabalhos reais em pasta de teste, com a resposta em texto no lugar da voz: "quero ver" abriu a página; "depois eu vejo" não abriu nada; "que horas são" virou outro pedido e a pergunta caiu. Uma tentativa anterior, com vários testes juntos no mesmo Mac, passou de 60 s sem começar, e a causa não foi achada.

Na escolha da tarefa certa, 24 de 24. "Desfaz isso", repetido: 8 de 12 na versão 0.18 e 16 de 16 na 0.19.

## Atalho da escuta
Cinco religadas no app aberto, com a tecla apertada por programa: 0,19 a 0,21 s até o primeiro som chegar. Ao abrir o app, 0,74 s. Apertar de novo enquanto o microfone abre deixa a escuta desligada.

## Chat ao vivo
O Controle Remoto entrou em 1,3 s nas duas tentativas medidas, e o chat apareceu na lista do Claude enquanto a tarefa trabalhava. Retomar a conversa devolveu o mesmo endereço. Com o programa que a iniciou encerrado no meio, a tarefa foi até o fim. Tarefas inteiras: 17 s com dois subagentes e chat ao vivo; 6 s com a chave desligada, num pedido menor.

## Esperar a voz parar funciona melhor que esperar o texto parar
O texto ao vivo do macOS chega em blocos de cerca de 0,96 s. Até a 0.30, 0,2 s sem texto novo já disparava uma decisão, no meio da frase. Medido em 0.31, com gravações tocadas em tempo real pelo app inteiro:
| Etapa | Tempo depois do fim da voz |
|---|---|
| Frase inteira relida no modo preciso | 0,47 a 0,77 s, sendo 0,4 s de espera; a primeira leitura leva até 1 s |
| Começa a agir, pedido comum | 0,8 a 2,2 s |

- O modo preciso acertou palavras que o rápido errou, como "cafeinete" e o nome de um app.
- Pausas de 0,7 a 2 s no meio do pedido não o partem mais. O ditado de uma gravação de 37 s chegou inteiro.
- Cinco trechos de conversa real, 2 min 22 s: nenhuma ação e nenhuma pergunta.
- Microfone a 4% do volume e sala com ruído forte: o pedido foi feito nos dois, com voz sintética.

Decisor, uma rodada, com frases reais que tinham se perdido:
| Versão | Fez | Perguntou antes | Agiu em conversa |
|---|---|---|---|
| 0.30 | 9/11 | 2 | 0/8 |
| 0.31 | 10/11 | 1 | 0/8 |

Com a frase inteira, até o decisor antigo acertava 9 de 11: a maior parte da perda parece vir da escuta, que entregava a frase cortada. Os casos anteriores continuam: 40/41 pedidos e 0/36 ações em conversa. Amostra pequena, de uma pessoa só.
