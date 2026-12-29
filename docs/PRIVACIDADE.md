# O áudio fica no Mac; o texto e as imagens do pedido vão ao Claude

| Dado | Sai do Mac? | Quando |
|---|---|---|
| Áudio do microfone | Não | Nunca. Não é gravado |
| Texto do que o microfone captou | **Sim** | Sempre que ele está ouvindo, mesmo se a fala não era para ele: é assim que ele decide |
| Fala dos colegas na chamada | Só o fato de que alguém falou | Durante reuniões. Mas quem fala perto do seu microfone é transcrito como você |
| Janela em foco (imagem e elementos) | Sim | No modo Agir, durante um pedido |
| Tela inteira | Sim | Só se o agente precisar olhar fora da janela. Pode incluir outras janelas abertas |
| Foto da câmera | Sim | Quando você mostra algo ("olha isso"). Não é gravada em disco |
| Nomes dos apps, dos menus e do Dock | Sim | Junto dos pedidos |
| Histórico de pedidos | Sim, um trecho | Os últimos pedidos e os antigos do mesmo assunto acompanham cada pedido novo |
| Perguntas de pesquisa | Sim, para o Claude e a busca na web | Quando a resposta não está na tela |

O destino é a Anthropic, pelo Claude Code instalado no Mac e com o login do dono. As regras de retenção são as da conta dele.

## O que fica gravado no Mac
- `~/Library/Application Support/Piloto/historico.jsonl`: pedidos e resultados, até 5.000. Só o dono lê. Apague em **Histórico… > Apagar tudo**.
- `~/Library/Application Support/Piloto/instrucoes.md`: o que você escreveu em **Minhas instruções…**.
- O registro do sistema recebe tempos e contagens, nunca o que foi dito.

## O que ele pergunta antes de fazer
| Situação | O que acontece |
|---|---|
| Pagamento | Pergunta sempre |
| Apagar, publicar, sair ou encerrar | Pergunta se isso não estava no seu pedido |
| Mensagem que você mandou escrever | Envia. Diga "sem enviar" para ele só escrever |
| E-mail | Envia só se você pediu |
| Senha, Touch ID e autorizações de segurança | Não faz: é com você |

## Riscos que continuam existindo
- Ele pode entender mal e agir. Diga "para" ou aperte Esc.
- Uma página pode conter texto feito para enganar o agente. Ele é instruído a ignorar e passou no teste feito, mas isso não prova que resiste a todos.
- Em reunião, avise as pessoas: o que o seu microfone capta vira texto e vai ao Claude.
