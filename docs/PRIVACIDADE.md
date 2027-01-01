# O áudio fica no Mac; o texto e as imagens do pedido vão ao Claude

| Dado | Sai do Mac? | Quando |
|---|---|---|
| Áudio do microfone | Não | Nunca. Fica gravado só no Mac, se **Gravar tudo** estiver ligado |
| Texto do que o microfone captou | **Sim** | Sempre que ele está ouvindo, mesmo se a fala não era para ele: é assim que ele decide |
| O que ele sabe sobre você | **Sim** | Os fatos guardados acompanham os seus pedidos. Uma vez por dia, os pedidos novos (até 150) são relidos pelo Claude para aprender; desligue em **Ajustes > O que ele sabe sobre você** |
| O que se falou por perto e não era pedido | **Sim, junto dos pedidos** | Frases dos últimos 10 minutos, ou 45 se a pergunta é sobre filme, música ou jogo. Já tinham ido uma a uma, na decisão. As ditas durante ligações não entram, e a lista some ao fechar o app |
| Fala dos colegas na chamada | Só o fato de que alguém falou | Durante reuniões. Mas quem fala perto do seu microfone é transcrito como você |
| Janela em foco (imagem e elementos) | Sim | Durante um pedido |
| Tela inteira | Sim | Só se o agente precisar olhar fora da janela. Pode incluir outras janelas abertas |
| Imagens da câmera | Sim | Quando você mostra algo ("olha isso"): até 8 imagens de lados diferentes, e mais 4 a cada nova olhada. Ficam guardadas no Histórico |
| Vídeo da câmera | Não | Fica gravado só no Mac, sem som, com **Gravar tudo** ligado. São cerca de 19 MB por minuto, no máximo 3 minutos por vez. Se você pedir para rever, vão até 8 imagens dele |
| Câmera do Controle por gestos | Não | Cada imagem vira a posição dos dedos e é descartada no Mac. Nenhuma imagem é gravada; da calibragem ficam só as medidas da mão, neste Mac. Só abre com o controle ligado |
| Câmera Paraquedas nas ligações | Não para o Claude | Aberta só quando a ligação usa a câmera Paraquedas, ou na janela de experimentar. Nada é gravado, mas a imagem vai para a ligação em que você está. Até o navegador, ela passa por uma porta que só existe dentro deste Mac (127.0.0.1:47863) e só atende a extensão do Paraquedas num navegador com assinatura conhecida. O site só recebe a imagem se você já permitiu a câmera para ele no Chrome |
| Pedidos aos serviços ligados (Asana, agenda, documentos) | Sim, ao Claude e ao serviço | Quando o pedido é sobre algo que mora lá. São as conexões que já existem na sua conta do Claude e no Claude Code deste Mac |
| Voz dos participantes, captada do som do Mac | Não | Vira texto e áudio no Histórico, só neste Mac. Vai ao Claude só se você pedir algo sobre a conversa, como um resumo |
| Nomes dos apps, dos menus e do Dock | Sim | Junto dos pedidos |
| Histórico de pedidos | Sim, um trecho | Os últimos pedidos e os antigos do mesmo assunto acompanham cada pedido novo |
| Conversas, telas e fotos guardadas no Histórico | **Só quando você pede para lembrar** | "Me mostra aquela foto de ontem", "o que ele falou sobre o contrato?": a busca é feita no Mac, e vão ao Claude até 6 imagens ou 18 falas que combinam, por busca. Os áudios nunca vão |
| Perguntas de pesquisa | Sim, para o Claude e a busca na web | Quando a resposta não está na tela |
| Conversa de cada tarefa, guardada no claude.ai | Sim, até você desligar | Com **Mostrar o chat das tarefas no Claude** ligado, como vem em instalações novas desde a 0.24: pedido, comandos, trechos de arquivos e respostas |
| Ordens para a TV | O pedido, sim; a TV, não | A ordem vai do Mac direto à TV, pela sua rede. O Claude recebe o que você falou e se há uma TV conectada; ele não recebe o nome nem o endereço dela |
| A tela da TV | Só se você perguntar algo que dependa dela | Ele só olha quando você pede um print, pergunta sobre o que está nela ou abre o controle. Com a janela do controle visível, ele recebe a tela sem parar, até 10 imagens por segundo e sem áudio, e consulta o título, o tempo e o volume; ao esconder ou fechar a janela, para. O print fica neste Mac. Por voz, a imagem entra no Histórico e, se você ligou o envio de imagens, segue dele para o Muse; a da janela do controle não é guardada |
| Pedido ao Muse | **Sim, à Meta, pela sua conta** | Só quando você pede. Vai o texto do pedido. Com senha, documento ou cartão, não sai |
| Histórico, ao Muse | **Sim, à Meta, pela sua conta** | Só se você ligar em Ajustes, ou quando pedir. De 3 em 3 horas, os pedidos novos e os resultados, em texto; na primeira vez, os últimos 7 dias. Um resultado pode citar o que outra pessoa escreveu. Áudio, telas e câmera só vão com as duas chaves seguintes. Desligar para os envios; o que já foi se apaga no Muse |
| Imagens e áudios dos pedidos, ao Muse | **Sim, à Meta, pela sua conta** | Só se você ligar em Ajustes. Telas, câmera, vídeo e a sua voz, dos pedidos. O que mostra ou diz senha, documento ou cartão é barrado por um filtro, que pode errar |
| Ligações e conversas à volta, ao Muse | **Sim, à Meta, pela sua conta** | Só se você ligar outra chave. Leva a voz e a tela de outras pessoas, que não têm como saber. Combine com elas antes |
| Consulta de versão nova | Nada sobre você | Ao abrir e a cada 6 horas ele pergunta ao GitHub qual é a última versão. O GitHub vê o endereço de rede, como em qualquer página |

Tirando essa consulta e o que vai ao Muse, o destino é a Anthropic, pelo Claude Code instalado no Mac e com o login do dono. As regras de retenção são as da conta dele.

## O chat ao vivo abre uma porta para a tarefa
Ele usa o Controle Remoto do Claude Code. Enquanto a tarefa trabalha, quem estiver na sua conta do Claude pode mandar mensagens para ela, e ela roda comandos neste Mac. Ao terminar, o processo fecha e a porta também; a conversa continua na conta. Se a tarefa ler o Histórico a seu pedido, o trecho lido entra na conversa. Vale só para as tarefas do Paraquedas e vem desligado.

## O que fica gravado no Mac
- `~/Library/Application Support/Piloto/historico.jsonl`: pedidos e resultados, até 20.000.
- `~/Library/Application Support/Piloto/Diario/AAAA-MM-DD/`: uma pasta por dia, com as falas (`dia.jsonl`), `audio/`, `telas/` e `camera/`.
  - `vistas.jsonl` guarda o texto e os objetos que o próprio macOS reconheceu em cada imagem, para a busca. A leitura não usa internet, para durante ligações e some junto com o dia apagado.
  - Entram também as conversas que não eram com ele, e quem mais o microfone captar.
  - Entram as telas enviadas ao Claude e, no máximo a cada 10 segundos, a janela em foco quando alguém fala.
  - Só o usuário do Mac lê. Nada é apagado sozinho; ele para de gravar se restarem menos de 5 GB livres.
  - Desligue em **Ajustes, Guardar conversas, áudios e telas**. Apague um dia ou tudo no menu **…** do Histórico.
- `~/Library/Application Support/Piloto/gatilhos.json`: seus gatilhos. Acompanham os pedidos enviados ao Claude, para ele poder alterá-los.
- Nomes, pastas e títulos das conversas dos seus projetos do Claude Code acompanham os pedidos enviados ao Claude. O conteúdo das conversas só é lido quando você pede trabalho naquele projeto.
- `~/Library/Application Support/Piloto/tarefas.json`: nome, pasta, pedido, resultado e número do chat das últimas 60 tarefas.
- Se o pedido fala do que já aconteceu ("resume o que você ouviu ontem"), o chat da tarefa recebe o caminho do Histórico e pode ler dele. O que ele ler vai ao Claude. Nos outros pedidos, o caminho não é informado.
- O arquivo exportado não tem senha: quem o abrir vê e ouve tudo.
- `~/Library/Application Support/Piloto/tv.chave`: a chave que a sua TV autorizou, se você conectou uma. Só o seu usuário lê. Se este Mac já tinha a do Android (`~/.android/adbkey`), ele usa aquela e não cria outra. Nome e endereço da TV ficam nas preferências do app.
- `~/Library/Application Support/Piloto/tvs.json`, `tv.google.chave` e `tv.google.cert`: o que as TVs de outras marcas entregaram ao autorizar este Mac. Só o seu usuário lê. **Desconectar** apaga a autorização daquela TV.
- **Ao trocar de rede**, ele procura TVs por cerca de 8 segundos: escuta quem se anuncia e faz uma pergunta padrão à rede, que os outros aparelhos dela podem ver. Não testa endereço por endereço, não lê o nome do Wi-Fi e nada disso vai ao Claude. Para reconhecer a rede, guarda só um resumo do roteador. Na primeira troca, o macOS pode pedir a permissão de rede local; recusar só desliga a busca de TVs.
- `~/Library/Application Support/Piloto/Memoria/`: o que ele sabe sobre você, um arquivo Markdown por tema, que só o seu usuário lê. Senha, documento e cartão são recusados por regras simples, que podem falhar com frases incomuns. **Esquecer um fato não apaga a frase do Histórico**: para isso, apague o dia.
- O login do Muse fica na página dele, guardado pelo macOS como num navegador. O Paraquedas não vê a sua senha e não lê a conversa. Quem usou a ponte da 0.44 ainda tem `~/Library/Application Support/Piloto/ponte.jsonl`, com os pedidos antigos; pode apagar.
- `~/Library/Application Support/Piloto/instrucoes.md`: o que você escreveu em **Minhas instruções…**.
- O registro do sistema recebe tempos e contagens, nunca o que foi dito.

## O que ele pergunta antes de fazer
| Situação | O que acontece |
|---|---|
| Compra na TV | Antes de um "ok" nas telas da Amazon, lê o botão; se ele compra, aluga ou assina, pergunta. Na Google TV, pergunta antes de qualquer "ok" dentro da loja. Nas outras marcas e nos outros apps ele não confere |
| Pagamento | Pergunta sempre. Por voz, só vale a frase completa: "pode fazer" ou "pode pagar" |
| Apagar, publicar, sair ou encerrar | Pergunta se isso não estava no seu pedido |
| Mensagem que você mandou escrever | Envia. Diga "sem enviar" para ele só escrever |
| E-mail | Envia só se você pediu |
| Senha, Touch ID e autorizações de segurança | Não faz: é com você |

Quando ele pergunta, "sim", "pode fazer" ou "não" bastam. Em reunião também, se ninguém falou nos últimos 3 segundos; se alguém falou junto, ele pede de novo ou um clique.

## Riscos que continuam existindo
- A Depuração ADB dá controle amplo da TV a quem ela autorizar. Ligue só na rede de casa e desligue se deixar de usar.
- A conversa com Roku, Sony, Panasonic e Philips antiga não é cifrada: quem está no mesmo Wi-Fi pode ver o que você digita na TV. Não dite senhas. Nas outras, a conversa é cifrada, mas ele aceita o certificado da própria TV sem ter como conferir quem o emitiu.
- O Muse decide sozinho como cumprir o pedido, com as regras e as aprovações dele. O que ele responde fica no painel e nunca vira ordem para o Mac.
- Ele pode entender mal e agir. Diga "para" ou aperte Esc.
- Uma página pode conter texto feito para enganar o agente. Ele é instruído a ignorar e passou no teste feito, mas isso não prova que resiste a todos.
- Em reunião, avise as pessoas: o que o seu microfone capta vira texto e o que tem sinal de pedido vai ao Claude, com as suas falas logo antes. Com **Guardar conversas, áudios e telas** ligado, a sua voz e a dos participantes ficam gravadas em áudio neste Mac.
- O visor e os cartões aparecem em prints e no compartilhamento de tela: quem vê a sua tela vê o que ele ouviu e respondeu. Gravar alguém sem avisar pode ser ilegal, conforme o lugar e a situação.
- Uma tela guardada pode mostrar senha, banco ou dado de cliente que estava aberto. Trate a pasta como confidencial.
