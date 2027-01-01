# Versões

## Windows 0.1, experimental
- Primeira versão para Windows, montada num Mac e **nunca testada num Windows**.
- Começa só observando. Faz menos que a do Mac: veja [docs/WINDOWS.md](docs/WINDOWS.md).

## 0.49.2
- **Fechar as mãos exclui mesmo quando uma fecha antes da outra.** A primeira que fechava virava "arrastar", e a segunda só valia se as duas tivessem sido vistas abertas menos de 1,5 segundo antes. Agora cada mão é acompanhada separadamente: com uma arrastando, feche a outra, e a lupa sai.
- Punho apontado para a câmera também conta, pelo tamanho da mão, que encolhe ao fechar.
- O registro do app anota, só em números, como as mãos foram lidas perto da lupa.

## 0.49.1
- **Feche as duas mãos para excluir a lupa.** Uma mão fechada continua só arrastando. A saída pela borda foi retirada: no uso de verdade, a mão teria de sair da imagem para chegar lá.
- **Sem tamanho máximo.** A lupa cresce até cobrir a imagem inteira. Solte e afaste as mãos de novo para continuar aumentando.
- **Zoom reto.** A borda não curva mais a imagem, e o aro tem a mesma grossura em qualquer tamanho.
- "Exclui a lupa" e "apaga a bolha" também valem por voz.

## 0.49
- **Lupa com as mãos nas ligações.** Encoste as pontas dos dedos das duas mãos, como uma moldura, e segure: nasce uma lupa que amplia a imagem duas vezes. Afaste ou junte as mãos para mudar o tamanho. Feche uma mão em cima dela para arrastar e abra para soltar. Na borda da imagem, ela sai.
- Também por voz ("cria uma lupa", "tira a lupa") e no menu, em **Efeitos visuais**. Ela acompanha a chave dos corvos até você escolher, e funciona sem eles.
- **Experimentar na câmera…** reúne os dois efeitos numa janela só, cada um com a sua chave.
- Com você fora da imagem, a lupa sai junto.

## 0.48.4
- **O jutsu também vale perto da câmera.** Com o rosto grande na imagem, as mãos ficam na altura do queixo, e o app recusava o gesto ali. Agora aceita, desde que os indicadores estejam em pé. Em cenas montadas de perto, acertou 24 de 30, contra 6 antes; de longe, ficou igual.

## 0.48.3
- **O jutsu é reconhecido de mais longe.** Com a pessoa à distância normal de uma ligação, as mãos ficavam pequenas demais no recorte analisado e o gesto não era visto. Agora o app procura em mais de um tamanho. Em cenas montadas para o teste, acertou 47 de 60, contra 29 antes.
- Coração com as mãos e "ok" deixam de ser confundidos com o jutsu: os indicadores precisam estar em pé.
- O registro do app passa a dizer, só em números, por que o gesto não disparou.

## 0.48.2
- **Volume da TV.** O controle acompanha o volume e o mudo do aparelho Google Cast enquanto a janela está visível. Se o aparelho demorar ou falhar, o controle avisa e tenta de novo. Só mostra zero quando o aparelho confirma esse valor ou você arrasta o controle até zero.

## 0.48.1
- **Controle da Fire TV.** O painel mostra o título, o estado e o tempo estimado quando disponíveis. Após pausar, continuar, avançar ou voltar, consulta a TV de novo. O botão de reprodução indica a ação disponível.

## 0.48
- **Transmissão da Fire TV no controle.** A janela visível recebe até 10 quadros por segundo, sem áudio. A transmissão pausa quando a janela fica oculta e retoma quando ela reaparece.
- Quando a TV envia apenas uma legenda sobre preto, o controle mantém a última captura parcial com o horário entre falas. A proteção de vídeo dos aplicativos continua valendo.

## 0.47.3
- **Prévia da Fire TV.** O controle agora mostra detalhes pequenos sobre fundo preto e busca a imagem de novo enquanto a captura estiver escura e a janela em primeiro plano. O vídeo protegido continua fora da captura.

## 0.47.2
- **Controle da TV.** A CPU do Mac agora redimensiona a prévia da Fire TV para telas comuns e Retina. O macOS continua responsável pela composição da janela. A captura na TV e as restrições dos apps permanecem iguais.

## 0.47.1
- **O controle da TV diz por que não há imagem.** Com um filme tocando, o Prime Video entrega a tela preta, e a janela voltava ao desenho sem explicar. Agora mostra "Prime Video esconde o vídeo", ou o motivo do erro. Os menus continuam aparecendo.

## 0.47
- **Ele vê a tela da TV.** "Mostra um print do que está na TV" traz a imagem, salva e copia; "o que está escrito na TV?" é respondido olhando para ela. A janela do controle mostra a tela e se atualiza depois de cada tecla. Só na Fire TV. Pelo caminho comum levava 6 s; com um ajudante de 1 KB na TV, 1,7 s, ou 2,1 s em resolução cheia.
- **Os atalhos de teclado funcionam.** ⌘C, ⌘V, ⌘X, ⌘A, ⌘Z, ⇧⌘Z, ⌘W, ⌘M, ⌘Q, ⌘H, ⌘, e, no painel do Muse, ⌘R, ⌘[, ⌘], ⌘+, ⌘- e ⌘0. No Histórico, ⌘F busca. Um app que só vive na barra de menus não ganha esses atalhos do macOS sozinho, e ele não os tinha.
- **Os corvos só saem com o jutsu.** Dedos trançados, só os dois indicadores para cima, por meio segundo. Antes, mãos em posições comuns disparavam: em 53 cenas sem o gesto, 20 faziam sumir e 35 faziam voltar. Agora, em 1.200 cenas sorteadas, 2 quadros isolados, que não bastam para disparar. O gesto certo foi reconhecido em 141 de 144.
- **Ensine o seu gesto.** Em **Experimentar os corvos…**, seis segundos ajustam o reconhecimento à sua mão e à sua luz.
- **O envio ao Muse se recupera mais rápido.** Um tropeço segurava os arquivos por uma hora; agora ele tenta de novo em dez minutos.

## 0.46
- **O Muse também recebe imagens e áudios.** Em **Ajustes**, abaixo de "Mandar o meu histórico ao Muse", duas chaves novas: as telas, a câmera e a sua voz nos pedidos; e, à parte, as ligações e as conversas à volta. As duas vêm desligadas. Até quatro imagens vão soltas, e tudo vai num zip com a hora e a descrição de cada arquivo. Testado com uma conta real: o Muse abriu os arquivos, e oito remessas seguidas saíram sem falha.
- **O que mostra ou diz senha, documento ou cartão fica fora.** O filtro lê o texto das imagens e a transcrição dos áudios. Ele erra: pode barrar um número comprido qualquer e pode deixar passar o que não reconheceu.
- **Corrigido: o histórico parava de ir sozinho.** Na 0.45, com o painel do Muse fechado, a página não mostrava o campo de mensagem e o envio falhava em silêncio, tentando de novo sem sucesso.
- **Ajustes cabe em telas baixas.** A janela passava da altura de um MacBook Air e cortava as últimas linhas; agora rola.

## 0.45
- **O Muse agora fica dentro do Paraquedas.** A página oficial abre num painel ao lado. Entre uma vez na sua conta e peça por voz: "pede pro Muse reservar uma mesa". Testado com uma conta real: o pedido foi enviado em 0,6 s.
- **O Muse pode acompanhar o seu histórico.** Ligue em **Ajustes › Mandar o meu histórico ao Muse**: de 3 em 3 horas vai só o que é novo, em silêncio. Na primeira vez vão os últimos 7 dias, em partes. Vem desligado. É só o texto dos pedidos e dos resultados; o que tem senha, documento ou cartão fica fora.
- **A ponte antiga saiu inteira.** Sem Cloudflare, sem chaves e sem e-mail. Ao abrir, a versão nova apaga as chaves dela deste Mac. O relay que você criou na sua conta da Cloudflare só você pode remover.

## 0.44
- **Peça ao seu Muse por voz.** "Pede pra Aurora avisar a Bia que eu atraso": o pedido segue para o Muse, um cartão mostra o andamento e a resposta volta ao Mac. Se ele perguntar algo, responda falando. Vem desligado; ligue em **Ajustes › Agente pessoal**. **Testado com um Muse simulado, ainda não com o de verdade.**
- **O canal é seu.** Os recados passam por um relay na sua conta da Cloudflare, e o e-mail que acorda o Muse leva só o número do pedido.
- **Atualizou, já configura.** Ao abrir a versão nova, uma tela mostra os recursos que entraram desde a sua e precisam de configuração: TV, gestos, extensão do Chrome e Muse. O que você já configurou não aparece.
- **Não fecha mais sozinho com som tocando.** Uma corrida rara na leitura do som do Mac derrubava o app, às vezes depois de horas.

## 0.43
- **A extensão do Chrome agora é do Paraquedas inteiro.** Os corvos são o primeiro recurso dela. A câmera passou a se chamar só Paraquedas, e o cadastro também fica em Ajustes.
- **Recurso novo chega sem cadastrar de novo.** A extensão se atualiza junto com o app, e espera a ligação acabar para não cortar a sua imagem.

## 0.42
- **Os corvos funcionam no Chrome sem o OBS.** Uma extensão cria a câmera Paraquedas no Meet, no Zoom, no Teams, no Discord, no WhatsApp e no Slack abertos no navegador. O efeito continua sendo feito pelo app, neste Mac.
- **O setup pede para cadastrar a extensão.** Ele abre o Chrome no lugar certo, com a pasta pronta para arrastar, e percebe sozinho quando ela entra.
- **Se o app fechar com você fora da imagem, você não reaparece.** A cena vazia fica, e um botão na página traz você de volta.

## 0.41
- **Abrir os corvos não fecha mais o app.** A janela recalculava a própria altura sem parar, até o macOS encerrar o Paraquedas. As janelas do guia dos gestos e da TV eram montadas do mesmo jeito e também foram trocadas.

## 0.40
- **O guia ensina e calibra ao mesmo tempo.** Você faz cada gesto uma vez, e ele ajusta clique, pinça, tremor e velocidade à sua mão. Depois, um treino com três círculos e um resumo. Abre na primeira vez que os gestos são ligados, pelo menu ou com "calibra os gestos".
- **Apontar não trava mais o ponteiro.** Só o punho inteiro trava, segurado por 1,3 s, e um anel mostra quanto falta.

## 0.39
- **A sua mão vira o mouse.** Com "liga o controle por gestos", ou pelo menu, a câmera lê a sua mão: mover, clicar, arrastar, rolar e uma roda com oito atalhos. Começa desligado, e para sozinho enquanto você digita ou usa o mouse. O motor é do [AirControl](https://github.com/Jishan97/aircontrol), licença MIT.
- **Suma em corvos na ligação.** Junte as mãos e a câmera mostra só o fundo; junte de novo e você volta. O microfone continua ligado.
- **Efeitos visuais no menu.** Ligue e desligue os corvos, os dados 3D e a onda do estalo, com um clique ou por voz. Sem os dados 3D, o resultado aparece na cápsula.

## 0.38
- **Só o dado na tela.** Rolar dados não abre mais a cápsula com frase, total e botão. Erro ainda aparece, e "quanto deu?" ou "de novo" valem por voz.

## 0.37
- **O estalo responde na hora.** Uma onda sai da cápsula assim que ele ouve o estalo ou a palma.
- **Gatilho simples não espera o Claude.** Dados, TV, volume, abrir e fechar app disparam direto; antes, "role um D20 na tela" levava de 7,5 a 35 s. O que precisa ler a tela, como mandar mensagem, continua passando por ele.
- **Estalo vale com som tocando.** Só é ignorado se o próprio Mac tocou um estalo.
- **O 3 dos dados não parece mais 5.** E o resultado só aparece 0,8 s depois de o dado parar.

## 0.36
- **Mais oito famílias de TV.** Google TV e Android TV, Samsung, LG, Roku, Sony, Philips, Panasonic e Vizio, com as mesmas frases da Fire TV. **Testadas só com TVs simuladas, sem aparelho real.** O README diz o que cada uma não deixa fazer.
- **Wi-Fi novo, TV nova: ele avisa.** Ao trocar de rede, procura uma TV e pergunta se você quer conectar. A que já conhece volta a obedecer sozinha. Se você recusar, não insiste naquela rede.
- **Dados soltos na tela.** "Rola um D20 com vantagem", "2d6 mais 3": dados 3D caem por cima de tudo, com som, runas e dragão, e ele diz o total.
- **Resposta longa inteira.** O texto não é mais cortado em 9 linhas: a caixa cresce e rola. A voz não para no meio: ela se confundia com a própria fala e com a palavra "fonte".
- **"Para" cala a voz e deixa o texto.** "Fecha o pop-up", ou "para" de novo, fecha.

## 0.35
- **Diga uma vez, ele lembra.** "Lembra que a Bia é minha irmã", "prefiro respostas curtas". Ele usa isso nos pedidos seguintes, sem você explicar de novo. "O que você sabe sobre mim?" e "esquece isso" também funcionam.
- **Aprende sozinho, com prova.** Uma vez por dia, o Claude relê os seus pedidos e guarda o que vale para sempre. Cada dedução mostra a frase sua que a sustenta; sem frase, não entra.
- **Tudo à vista.** Em **Ajustes > O que ele sabe sobre você**, edite, apague ou desligue o aprendizado. São arquivos de texto no seu Mac.
- **Recusa** senha, documento e cartão, por regras simples que podem falhar com frases incomuns. Endereço e saúde, só se você pedir. O que aparece na tela ou toca por perto não vira memória.
- **Não aperta OK na TV sem você pedir.**
- **Ele deduz pelo que está acontecendo em volta.** "Que filme eu tô assistindo?" agora se responde pelas falas que o microfone já tinha ouvido, pelo que você pediu antes e pelo que a TV informa. Antes ele julgava cada frase, descartava e dizia que não tinha como saber.
- **Diz a pista que usou**, e quando nada aponta uma resposta, diz que não sabe em vez de inventar. O que ele ouve por perto nunca vale como ordem.
- **"Volta 10 segundos" volta 10 segundos.** Na TV, isso virava 10 toques no botão.
- **O que muda na privacidade:** os fatos guardados acompanham os seus pedidos ao Claude, e uma vez por dia ele relê os pedidos novos para aprender (dá para desligar). Também, as frases ouvidas nos últimos 10 minutos acompanham os seus pedidos ao Claude; se a pergunta é sobre filme, música ou jogo, são os últimos 45. Elas já iam ao Claude uma a uma. As ditas durante ligações ficam de fora.

## 0.34
- **Fale, e a TV obedece.** "Abre a Netflix na TV", "volume da TV em 10", "procura Matrix na TV", "pausa a TV". Funciona com Fire TV no mesmo Wi-Fi do Mac.
- **Conecta numa tela, sem Terminal.** O Paraquedas acha a TV, mostra o que ligar nela e segue sozinho. Está na primeira abertura, como opcional, no menu **Conectar uma TV…** e em Ajustes.
- **Sem box e sem aviso.** Ele faz e pronto, como no Mac. Só aparece quando você pergunta algo, quando dá erro ou antes de uma compra.
- **Cada tecla em cerca de 0,02 s.** Pelo caminho comum eram 1,1 s.
- **Controle na tela.** Setas, OK, volume e play, pelo mouse ou pelo teclado.
- **O que ele não faz:** não funciona em Fire TV com Vega OS, como o Stick 4K Select; e desligar põe a Fire TV em repouso, o que nem sempre apaga o televisor.

## 0.33
- **Ele vê o objeto por todos os lados.** Enquanto a câmera está aberta, grava um vídeo e manda ao Claude uma imagem nítida de cada lado. Antes, de um objeto com 5 lados, ia 1. O vídeo fica no Histórico, só no seu Mac.
- **MCP primeiro.** "Quais são minhas tarefas no Asana?" vai direto ao serviço ligado ao seu Claude, sem abrir o navegador nem criar projeto: de cerca de 100 segundos para cerca de 7. Consulta não pergunta nada; alteração que você não pediu, sim.
- **Print só do que você pediu.** "Tira um print do primeiro parágrafo" recorta aquele trecho, copia e salva, sem selecionar texto, sem atalho e sem perguntar.
- **Manda a foto que ele já viu.** "Manda essa foto pra Ana" anexa a imagem na conversa. Antes ele dizia que não conseguia.
- **Navegação simples sem aviso.** Abrir um app, uma aba ou rolar a página não mostra mais "Abri o Chrome".
- Quando o Opus assume um pedido no meio, recebe também as imagens que já tinham sido vistas.

## 0.32
- **Ele lembra do que viu.** "Me mostra aquela foto do cachorro que eu te mostrei ontem" traz a foto para a tela, com um botão para abrir. Vale para tudo o que já passou pela câmera e pela tela, inclusive antes desta versão, e para o que ele ouviu.
- Também responde sobre a imagem: "qual era a marca daquele ketchup?". Se não achar, diz onde procurou.
- As imagens são reconhecidas no próprio Mac. **Só as que combinam com o seu pedido vão ao Claude**, e só quando você pede para lembrar.
- **A câmera sai da tela na hora.** Some quando ele termina de responder, ou assim que você muda de assunto. Antes ficava pelo menos 10 segundos e podia seguir aberta no pedido seguinte.
- **"Sim" vale para o que ele ofereceu.** Ele perguntava se podia abrir uma tarefa e recusava o seu "sim".

## 0.31
- **Ele espera você terminar a frase.** Antes, decidia quando o texto parava de crescer, e o texto do macOS chega em blocos de cerca de 1 s: julgava frases pela metade. Agora mede o volume da voz, junta pausas de até 2,5 s e relê a frase inteira num modo mais preciso.
- **Chamou pelo nome, sempre reage.** Dizer o nome e emendar o pedido não perde mais o chamado. Se não entender, ele diz isso em vez de ficar calado.
- **"Sim" não é mais engolido** quando você já tinha dito "sim" na pergunta anterior, e repetir a mesma frase vale como novo pedido.
- **Projetos vão no Opus.** Na 0.29 eles passaram a usar o Sonnet por padrão, o que piorou o resultado: foi um erro. Só retoques, como trocar cor ou texto, vão no modelo rápido. Quem começou no Opus continua nele.
- **O Opus assume sozinho** quando o pedido é difícil, quando você reclama do resultado ou quando o modelo rápido demora ou falha repetidas vezes.
- "Leia" e "mande", ditos logo depois de uma ação, continuam essa ação.
- **Mantém o Mac acordado**, como o `caffeinate`: "não deixa o Mac dormir por 2 horas".
- Ditar para o Claude ou para o Wispr Flow não conta mais como reunião. Com a tela bloqueada, ele não atende ninguém.
- O Histórico mostra, em cada fala, o que ele entendeu e por que agiu ou não.

## 0.30
- **Dê um nome a ele.** Escolha em Ajustes, ou diga "seu nome agora é Nina". "Nina, abre a planilha" é sempre com ele, também em reunião. Dizer só "Nina" faz ele esperar o pedido. Sem o nome, tudo continua funcionando.
- Citar o nome não é chamar: "falei com a Nina ontem" ele ignora.
- **O botão de minimizar voltou a funcionar.** Com dois ou mais cartões na tela, o fundo invisível de um cobria os botões do outro.
- **A caixa de escrever saiu.** Fica só a cápsula pequena; ela abre apenas para mostrar o que ele ouviu, faz e responde. O atalho ⌃⌥Espaço ficou livre para outros apps.

## 0.29
- **Ordem clara não é mais ignorada.** "Maximize o vídeo" era descartado porque havia som tocando, e "abra o YouTube" logo depois de uma conversa era tomado por conversa. Repetir uma ordem ignorada agora também conta. Ditar um texto para o Claude deixou de virar pedido.
- **Sempre o modelo mais rápido.** A escolha entre rápido e lento saiu dos Ajustes: ele mesmo passa para o Opus quando a tarefa é complexa, inclusive nas tarefas de código.
- **Mais leve em ligações.** Em chamada, só frases com sinal de pedido vão ao Claude, e ele para de fotografar e ler a janela da reunião a cada fala.
- **Os participantes entram no Histórico**, com áudio e texto, separados da sua fala. No Google Meet, ele tenta ler o nome de quem está falando; sem certeza, escreve "Participante". Fica só no seu Mac. **Avise quem estiver na ligação.** Antes, o som do Mac só era medido em volume.
- **A câmera olha o tempo todo.** Abre enquanto você fala, mostra a imagem ao vivo e continua aberta até responder. Ele escolhe os quadros nítidos, inclusive de antes de você abaixar o objeto.
- **Atualizar fecha o app por completo e abre de novo.** Antes as duas versões ficavam abertas juntas, disputando o microfone. Se a nova não ficar de pé, a anterior volta.
- **O microfone não fica abrindo e fechando** quando o fone oscila.
- **Ele aparece em prints e no compartilhamento de tela.** Quem vê a sua tela vê o que ele ouviu e respondeu.
- Em ligação, "sim" por voz vale se ninguém falou junto.

## 0.28
- **"Som do Mac" não trava mais a tela de permissões.** O app congelava até a janela do macOS ser respondida, e ela podia estar escondida atrás das outras. O pedido agora é feito sem segurar nada.
- **Qualquer etapa pode ser pulada.** Se o macOS demorar, a linha avisa que há uma janela esperando resposta.
- Sem essa permissão ele funciona normalmente; em reunião, só sugere em vez de agir sozinho.

## 0.27
- **Pôr ou tirar o fone não desliga mais a escuta.** O macOS para a captura quando o microfone muda, e ele seguia dizendo que ouvia, sem ouvir nada. Agora ele passa para o microfone novo sozinho, mostra qual está usando e volta quando você tira o fone.
- Se ficar sem microfone nenhum, ele avisa e volta a ouvir quando um aparecer.
- O reconhecimento de estalo e palma e a separação do som do Mac acompanham a troca.

## 0.26
- **A tela de permissões aparece sempre que falta algo essencial.** Se você instalasse de novo com ela aberta, a versão nova abria sem mostrar nada, parada na barra de menus.
- **Clicar no ícone com o app aberto mostra uma janela**: as permissões, se faltar alguma, ou os Ajustes.
- **O instalador confere se o app ficou aberto** antes de dizer que deu certo, e avisa se houver outra cópia no Mac.
- Em conta que não é de administrador, a tela avisa que o macOS vai pedir a senha de quem administra.

## 0.25
- **O Terminal fecha sozinho depois do login no Claude.** Fecha só a janela que o Paraquedas abriu; se ela tiver outras abas, fica. Se o login não terminar, continua aberta e diz o que fazer.
- O comando de instalação passou para o começo do README.

## Instalador, 29/12/2026
- **Instala com uma linha no Terminal**, sem o bloqueio da primeira abertura. Confere o SHA-256 e a assinatura, não pede senha e, se algo falhar, mantém o app que já estava lá.

## 0.24
- **Atualiza com um clique.** Quando sai versão nova, ele avisa e mostra **Atualizar**: baixa, confere, troca e reabre, sem pedir as permissões de novo. O aviso não aparece em reunião nem no meio de um pedido, e o item fica no menu até você atualizar.
- **Só instala o que é do Paraquedas.** O pacote precisa vir deste repositório, bater com o SHA-256 publicado e ter a mesma assinatura do app.
- **Acha o Claude sozinho**, também o que vem dentro do app do Claude, sem instalar nada à parte. Se faltar o Claude ou o login, ele diz e leva ao passo certo; antes, ouvia e não fazia nada.
- **As tarefas já aparecem no app do Claude** em instalações novas. A tela da primeira abertura avisa, e Ajustes desliga. Sem o app, o chat abre no navegador.
- A tela da primeira abertura fecha sozinha quando está tudo pronto.
- Quem tem a 0.23 ou anterior precisa baixar esta à mão.

## 0.23
- **Saiu o modo Observar.** Ele sempre faz o que você pede; a opção sumiu dos Ajustes e da tela da primeira abertura. Quem estava só observando passa a ter os pedidos atendidos.
- Continua perguntando quando não sabe se a fala era com ele, e antes de pagar ou de apagar e enviar algo que você não pediu. **Esc** interrompe, e o atalho desliga a escuta.

## Windows 0.3, experimental
- **Saiu o modo Observar.** Ele já começa fazendo o que você pede, com clique e digitação. Como a versão nunca foi testada num Windows, comece por algo que dê para desfazer.

## 0.22
- **Todas as permissões são pedidas na primeira abertura**, numa tela só, com o motivo de cada uma. Ele só começa a ouvir depois dela.
- A tela confere também se o Claude Code está instalado e com login, e baixa o português do ditado, que não vem em todo Mac.
- Permissão recusada não trava as outras. Reabrir no meio volta ao mesmo ponto.
- Em instalações novas, **Fazer o que você pede** já vem ligado, à vista nessa tela. Antes, ele começava só observando.
- Ajustes ganhou **Permissões**. Quem já usava e tinha tudo liberado não vê a tela.

## 0.21.1
- O pacote passou a incluir o texto completo da licença Apache 2.0 da voz Santa. O funcionamento é igual ao da 0.21.

## 0.21
- **O chat da tarefa aparece ao vivo no Claude**, na lista do Claude Code, com o pedido, os passos e a resposta. Quando você volta à tarefa, ela continua no mesmo chat.
- O botão **Ver chat** do cartão funciona também durante o trabalho.
- Vem desligado. Ligue em **Ajustes, Mostrar o chat das tarefas no Claude**. Usa o Controle Remoto do Claude Code: a conversa fica também na sua conta do claude.ai, e quem entrar nela pode mandar comandos para a tarefa enquanto ela trabalha.
- Se o Controle Remoto não estiver disponível, a tarefa segue normalmente, sem o chat ao vivo.

## 0.20
- **⌃⌥P liga e desliga a escuta**, em qualquer app. Desligar fecha o microfone; o que já está em andamento continua.
- Um som que sobe avisa que ligou, e outro que desce avisa que desligou. O de ligar só toca quando o microfone já está ouvindo.
- Dá para trocar a combinação em **Ajustes**. As que quebrariam outros apps, como ⌘C, são recusadas.
- **O cartão minimiza.** O botão "–" guarda tudo numa aba pequena no canto de baixo da tela, só com os anéis. Clique nela para voltar.
- Religar o microfone leva cerca de 0,2 s.

## Windows 0.2, experimental
- **Ctrl+Alt+P liga e desliga a escuta**, com som e ícone sem cor quando está parado. Dá para trocar no ícone perto do relógio.
- Desligar a escuta não cancela mais o que ele estava fazendo.
- Se o microfone não abrir ou não entregar som, ele avisa e continua parado.
- Continua **sem teste num Windows**.

## 0.19
- **Nada abre sozinho na sua frente.** Quando uma tarefa termina, ele diz "Pronto: página do biscoito. Quer ver?" e espera. "Quero ver" abre; "não", "depois" ou silêncio deixam quieto.
- O cartão pronto ganha o botão **Ver**. Depois de um minuto ele encolhe e continua lá. O resultado também fica em **Tarefas**, no menu, e atende a "me mostra a página do biscoito".
- A voz diz só uma frase no fim. O texto completo fica no cartão.
- Ele espera você terminar de falar antes de avisar.
- O chat da tarefa só abre no app do Claude quando você pede: aquele app se põe na frente sempre que recebe um link.
- Só abre documento da sua pasta ou endereço da web, nunca programa ou script.
- Corrige "desfaz isso" apontando para a tarefa errada: acontecia em 4 de 12 tentativas.

## 0.18
- **Cartões na lateral da tela.** Cada trabalho em segundo plano tem o seu, com anel girando, etapa atual, tempo e botão de parar. O que corre em paralelo dentro dele ganha um cartão menor.
- O anel só enche quando o Claude Code listou as etapas ("3/4"). Sem lista ele apenas gira: não há porcentagem inventada.
- **O chat entra no app do Claude quando o trabalho termina, já completo.** Antes entrava vazio, com um `/usage` no lugar do pedido, e ficava parado na tela.
- Se você está usando o Claude, ele espera você sair antes de abrir o chat novo.
- Corrige trabalho com subtarefas em paralelo encerrado na primeira resposta parcial.
- Se o app fechar no meio, o cartão volta na etapa certa.

## 0.17
- **Corrige pedidos ignorados em silêncio.** Quando a versão final da transcrição mudava só a pontuação, a decisão em curso era descartada e o pedido sumia.
- Pedido dito em pedaços, com pausas, vira um pedido só. O que já foi concluído fica de fora, para não ser feito duas vezes.
- Cada tarefa abre um chat próprio no Claude Code, com nome, e aparece no app do Claude. Voltar à tarefa volta ao mesmo chat, mesmo com ela ainda andando.
- Se o app fechar no meio, o chat continua. Ao reabrir, ele reencontra a tarefa e conta como terminou.
- Menu curto: ouvir, Histórico, Tarefas, Gatilhos e Ajustes. O resto foi para a janela de Ajustes.

## 0.16
- Trabalha nos seus projetos: cria, altera, corrige, testa e explica, pelo Claude Code deste Mac, com as instruções e conversas de cada projeto.
- Roda em segundo plano, mostra a etapa no menu e avisa por voz quando termina. "Como está indo?" responde na hora.
- Guarda o estado do projeto antes de mexer, para "desfaz" funcionar.
- Se outra sessão do Claude Code estiver trabalhando no projeto, espera ela parar.

## 0.15
- Voz nova, a Santa, gerada no próprio Mac. Lê valores, horas, porcentagens e siglas em português do Brasil.
- Um resto da própria voz no microfone não o interrompe mais.
- O download subiu para perto de 290 MB, porque a voz vai junto.

## 0.14
- Saiu o chamar com estalo ou palma. Os dois sons servem só aos gatilhos.
- Estalo dado enquanto ele ainda faz o pedido anterior entra numa fila (até cinco, por um minuto); antes se perdia. Esc esvazia a fila.
- Estalo mais fraco também dispara o gatilho.
- Sem gatilho de estalo ou palma ligado, o microfone extra fica fechado.

## 0.13
- Ouve você enquanto responde em voz alta, e se cala quando você fala por cima.
- Gatilhos: "toda vez que eu estalar o dedo, manda…". Por estalo, palma, frase ou horário; dá para alterar, pausar e apagar por voz ou no menu.
- Cancelador de eco próprio: o microfone dos outros apps não muda mais.
- As barras se mexem quando ele está captando você, mesmo com uma resposta na tela.

## 0.12
- Quando ele pergunta, "sim", "pode", "pode fazer" e "não" respondem por voz, sem clique. Pagamento pede a frase "pode fazer"; em reunião, continua o clique.
- Corrige o microfone baixo em outros apps enquanto o Paraquedas ouvia.
- O Histórico guarda falas, áudio, telas e fotos, separados por dia, com busca, filtros e exportação em `.zip`.
- Mostra a foto que a câmera tirou.
- Responde perguntas em voz alta, fora de reunião. Falar por cima faz ele se calar.
- Percebe tarefas complexas e usa o Opus pensando mais.
- Gravar com OBS, QuickTime ou Gravador não conta mais como reunião.

## 0.11.1
- O reconhecimento de estalo só trabalha quando há um barulho súbito, para gastar menos bateria.

## 0.11
- Opus como padrão, com opção rápida (Sonnet) no menu.
- Tela capturada ao vivo durante tarefas: ele espera a janela assentar em vez de esperar um tempo fixo.
- Pausa quando você pega o mouse ou o teclado e volta quando você solta.
- Abre o app ou a aba enquanto você ainda fala.
- Câmera para "olha isso".
- Pesquisa na web e vigia de janela em segundo plano.
- Várias marcas na tela de uma vez; ritmo passo a passo; estalo ou palma para chamar.
- Entende correções: "não, era pra Carla".

## 0.10
- Histórico salvo no Mac, com busca e opção de apagar. Contexto entre pedidos.

## 0.9
- Vira Paraquedas: nome, ícone e interface em preto e roxo nebulosa.

## 0.8
- Dock, barra de menus, barra do sistema, botão direito e arrastar.

## 0.7
- Acha o app parecido, visor novo, pedido por texto, marca na tela e instruções permanentes.

## 0.6
- Escreveu a mensagem, envia. Barra de endereço e busca não perguntam.
