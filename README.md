![Paraquedas: fale com o Mac, ele sabe quando é com ele](docs/imagens/banner.png)

**Instale no Mac com uma linha.** Abra o **Terminal**, cole e aperte Return:

```bash
curl -fsSL https://raw.githubusercontent.com/Mordisquinha/paraquedas/main/instalar.sh | bash
```

Depois, clique em **Permitir tudo** na janela que abrir. Ele fica na barra de menus, no alto da tela, e não no Dock. Por aqui o macOS não bloqueia a primeira abertura; pelo botão abaixo, sim. [Como funciona](#instale-com-uma-linha-sem-o-bloqueio-do-macos)

<p align="center"><a href="https://github.com/Mordisquinha/paraquedas/releases/latest/download/Paraquedas.zip"><img src="docs/imagens/baixar.svg" alt="Baixar para macOS" width="320"></a></p>
<p align="center">Versão 0.49.2 · macOS 26 · Apple Silicon · usa o <a href="https://claude.com/download">Claude</a> que você já tem</p>
<p align="center"><a href="https://github.com/Mordisquinha/paraquedas/releases/download/windows-v0.3/Paraquedas-Windows.zip"><img src="docs/imagens/baixar-windows.svg" alt="Baixar para Windows, experimental, nunca testado" width="320"></a></p>
<p align="center">Windows 0.3 · 64 bits · <b>nunca rodou num Windows</b>: <a href="docs/WINDOWS.md">leia antes de baixar</a></p>

Você fala, e ele abre, clica, escreve, envia, pesquisa e mostra onde fica. Não há palavra de ativação nem chave de API: ele usa o Claude Code que já está no computador, com o seu login.

![O visor mostra o que ouviu e o que está fazendo](docs/imagens/3-agindo.png)

## Peça como pediria a uma pessoa
| Você diz | Ele faz |
|---|---|
| "Em uma nova aba, abre o YouTube" | Abre a aba enquanto você ainda fala, digita e entra |
| "Manda oi pro Bruno" e depois "agora a mesma coisa pra Carla" | Escreve e envia as duas |
| "Tira o Xadrez do Dock" | Usa o menu do ícone |
| "Onde eu clico pra exportar?" | Marca o lugar na tela, sem clicar |
| "Olha isso", mostrando um objeto | Abre a câmera, grava enquanto você vira o objeto e responde juntando todos os lados: frente, verso, rótulo e detalhes |
| "Quais são minhas tarefas no Asana?" | Pergunta direto ao serviço que você ligou ao Claude (MCP), sem abrir o navegador, e responde em voz alta em segundos |
| "Tira um print do primeiro parágrafo" | Recorta só aquele trecho, copia e salva, sem selecionar nada nem perguntar |
| "Manda essa foto pra Ana no WhatsApp" | Anexa a imagem que ele acabou de mostrar, ou que já viu antes, e envia |
| Participa de uma ligação | Registra no Histórico a sua fala e a dos outros, em linhas separadas; no Google Meet, tenta pôr o nome de quem falou |
| "Abre a Netflix na TV", "volume da TV em 10" | Controla a sua TV pelo Wi-Fi, sem abrir nada na tela |
| "Rola um D20 com vantagem" | Dados 3D caem soltos na tela, com som, e mais nada: nem aviso, nem texto. Para somar, pergunte "quanto deu?" |
| "Liga o controle por gestos" | A sua mão vira o mouse, pela câmera: move, clica, arrasta, rola e abre uma roda de atalhos. Também no menu. Os gestos estão [logo abaixo](#controle-por-gestos) |
| "Mostra um print do que está na TV", "que filme é esse na TV?" | Vê a tela da sua Fire TV naquele instante: mostra a imagem aqui, salva e copia, ou responde olhando para ela |
| Fazer o jutsu numa ligação | Trance os dedos, levante só os dois indicadores e segure: você some em corvos e volta com o mesmo gesto. Vale no Chrome: Meet, Zoom, Teams, Discord, WhatsApp e Slack. Precisa da [extensão do Paraquedas](#extensão-do-chrome). O microfone continua ligado |
| Fazer uma moldura com as duas mãos numa ligação | Nasce uma lupa na sua câmera. Afaste ou junte as mãos para mudar o tamanho; feche uma mão em cima dela para arrastar. Também por voz: "cria uma lupa", "tira a lupa". Usa a mesma [extensão](#extensão-do-chrome) |
| "Para", no meio de uma resposta | Cala a voz e deixa o texto; "fecha o pop-up" ou outro "para" fecha |
| "Lembra que a Bia é minha irmã" | Guarda para sempre e usa nos próximos pedidos. "Esquece isso" apaga |
| "Que filme eu tô assistindo?" | Deduz pelas falas que ouviu por perto e pelo que você pediu antes, e diz qual foi a pista |
| "Me avisa quando o download terminar" | Vigia a janela enquanto você trabalha |
| "Quanto está o dólar hoje?" | Pesquisa na web e responde no visor e em voz alta |
| "No projeto da loja, corrige o login e roda os testes" | Trabalha num chat do Claude Code só para isso, mostra o progresso num cartão e avisa quando terminar |
| "Volta naquela página e deixa o fundo mais escuro" | Volta ao mesmo chat, com tudo o que já foi feito |
| "Cria um site pra minha padaria" | Cria o projeto numa pasta nova, ao lado dos seus |
| "Toda vez que eu estalar o dedo, manda um 👍 pra Ana no WhatsApp" | Cria um gatilho. Também vale palma, uma frase ou um horário |
| "Compara os três contratos e me diz o mais arriscado" | Percebe que é complexo e passa para o Opus pensando mais |
| "Não deixa o Mac dormir por 2 horas" | Mantém o Mac e a tela acordados, como o `caffeinate` |
| "Me mostra aquela foto que eu te mostrei ontem" | Procura em tudo o que já viu pela câmera e na tela e põe a imagem na sua frente |
| "O que eu te pedi ontem?" | Consulta o histórico salvo no Mac |

Se ele perguntar algo, responda "sim", "pode fazer" ou "não". Pode falar enquanto ele responde: ele se cala e atende. Se você mexer no mouse, ele espera.

| Para | Faça |
|---|---|
| Ligar ou desligar a escuta | **⌃⌥P**, em qualquer app. Um som avisa, e desligar fecha o microfone. Dá para trocar a combinação em Ajustes |
| Chamar pelo nome | Escolha o nome em **Ajustes**, ou diga "seu nome agora é Nina". Depois, "Nina, abre a planilha" vale até no meio de uma reunião. Sem o nome também funciona |
| Minimizar os cartões | O botão **–**; clique nos anéis do canto para voltar |
| Interromper | Diga "para" ou aperte **Esc** |

### Extensão do Chrome

A extensão leva os recursos do Paraquedas ao navegador. O primeiro é a câmera **Paraquedas**, que põe os efeitos dele nas ligações: o app trabalha neste Mac, e a extensão entrega a imagem à página. Recurso novo chega com a atualização do app, sem cadastrar de novo.

1. No setup, ou em **Ajustes › Extensão do Chrome**, clique em **Cadastrar**. O Chrome abre na página de extensões, com a pasta ao lado.
2. Ligue **Modo do desenvolvedor** e arraste a pasta **Extensão do Chrome** para a página. Deixe o modo ligado: sem ele, o Chrome desativa a extensão.
3. Na ligação, escolha a câmera **Paraquedas**.

**Corvos:** fique uns segundos à vista, trance os dedos, levante só os dois indicadores e segure meio segundo. Mão aberta, palmas juntas, tchau e mão no rosto não disparam. Se ele não reconhecer a sua mão, ensine em **Experimentar na câmera… › O seu jutsu**: leva 6 segundos. Se o app fechar com você fora da imagem, a cena vazia continua até você decidir voltar.

**Lupa:** faça um círculo com as duas mãos, polegares embaixo e dedos em cima, com as pontas encostadas, e segure um instante.

| Para | Faça |
|---|---|
| Mudar o tamanho | Afaste ou junte as mãos, sem limite: ela pode cobrir a imagem inteira. Baixe as duas para deixar como está. Para mexer de novo, ponha as mãos em volta da borda |
| Mudar de lugar | Mostre a mão aberta em cima da lupa, feche e arraste. Abra para soltar |
| Excluir | Feche as duas mãos em volta dela, ou diga "tira a lupa" |

Mostre a palma ou o lado do punho: um soco apontado para a câmera não é reconhecido como mão fechada.

Hoje ela age só no Meet, Zoom, Teams, Discord, WhatsApp e Slack abertos no navegador. Os apps de mesa, como o do Zoom, não usam extensões e ficam de fora.

### Controle por gestos

Ligue em **Controle por gestos**, no menu, ou por voz. Começa desligado a cada abertura do app, e a câmera só fica acesa enquanto ele está ligado.

| Gesto | O que faz |
|---|---|
| Mão aberta | Move o ponteiro |
| Abaixar o indicador | Clica. Duas vezes, clique duplo. Segurando, arrasta |
| Dois dedos para cima, inclinando | Rola a página |
| Juntar polegar e indicador | Abre a roda de atalhos: aponte e solte |
| Punho fechado | Pausa. Segurando, trava; segurando de novo, destrava |
| ⌃⌥Esc | Desliga |

Na primeira vez, um guia curto ensina cada gesto e mede a sua mão: quanto o indicador desce, quão junta é a pinça, quanto ela treme e quanto ela anda. O ponteiro passa a seguir essas medidas, e a velocidade pode ser mudada ali. Para rever ou refazer, com os gestos ligados, abra **Guia e calibragem dos gestos…** no menu, ou diga "calibra os gestos" ou "como uso os gestos?".

Ele espera quando você digita ou pega o mouse. A leitura da mão vem do [AirControl](https://github.com/Jishan97/aircontrol), de Jishan Shaikh, com [licença MIT](Sources/AirCore/LICENSE).

## Trabalhos longos andam ao lado, sem tomar a sua tela
<p align="center"><img src="docs/imagens/cartoes.png" width="320" alt="Cartões na lateral: um por trabalho, com a etapa atual, e um menor para cada parte em paralelo"></p>

- **Cada trabalho tem um cartão** com a etapa atual. Clique para ver os detalhes ou parar; arraste para mudar de lugar.
- **O botão "–" guarda os cartões** numa aba pequena no canto da tela, só com os anéis. Clique nela para voltar.
- **Ao terminar, ele só avisa** e pergunta se você quer ver. O resultado espera no cartão e em **Tarefas**, no menu.
- **Cada tarefa tem o seu chat no Claude Code**, e voltar ao assunto continua no mesmo chat.
- **O chat aparece ao vivo no app do Claude.** Em instalações novas já vem ligado. Leia [o que isso expõe](docs/PRIVACIDADE.md#o-chat-ao-vivo-abre-uma-porta-para-a-tarefa); para desligar, vá em **Ajustes**.
- **Versão nova chega com um clique.** Ele procura no GitHub ao abrir e a cada 6 horas, avisa e, em **Atualizar**, baixa, confere a assinatura, troca e reabre. As permissões ficam.

## Diga uma vez, ele lembra
<p align="center"><img src="docs/imagens/memoria.png" width="440" alt="Tela com o que ele sabe sobre você: cada fato com data, origem e botão de apagar"></p>

Ele guarda preferências, correções, pessoas e coisas da casa em arquivos de texto no seu Mac. Uma vez por dia, relê os seus pedidos e deduz o que vale para sempre, sempre mostrando a frase sua que provou. Veja, corrija ou apague em **Ajustes > O que ele sabe sobre você**.

**Memória errada é usada com a mesma confiança que a certa.** Por isso cada fato tem data e origem, e o que você escreve nunca é mudado por ele.

## Fale, e a TV obedece
<p align="center"><img src="docs/imagens/tv.png" width="440" alt="Controle da TV: setas, OK, volume, atalhos de apps e exemplos do que dizer"></p>

Clique em **Conectar uma TV…** no menu. Ele acha as TVs do seu Wi-Fi e mostra, passo a passo, o que fazer em cada uma; quando você termina na TV, a tela segue sozinha. Só precisa uma vez. **Mudou de Wi-Fi e tem uma TV lá?** Ele avisa e pergunta se você quer conectar. Uma TV já conectada volta a obedecer sem perguntar.

Depois, é falar. Ele faz calado e só aparece quando você pergunta algo, quando dá erro ou antes de uma compra. Cada tecla leva cerca de **0,02 s**; pelo caminho comum, levava 1,1 s.

**A telinha transmite a Fire TV enquanto o controle está visível.** A prévia recebe até 10 quadros por segundo, sem áudio. Funciona também com o controle físico. Se você minimizar, cobrir por completo ou fechar a janela, a transmissão para. Selecione a prévia para reconectar. Em modelos sem suporte ao fluxo contínuo, o Paraquedas tenta mostrar fotos periódicas.

**Para acompanhar o filme**, o controle mostra o título, a reprodução ou pausa e a posição quando a Fire TV informa esses dados. Durante a reprodução, o tempo é uma estimativa calculada a partir da última posição e da velocidade informadas pelo aplicativo. O controle consulta a TV a cada quatro segundos e depois dos comandos de reprodução.

**O vídeo protegido pode ficar preto.** O Prime Video às vezes só envia a legenda. Entre as falas, a prévia mantém a última captura parcial com o horário. Esses quadros ficam na memória do controle, fora do histórico. Para salvar um print separado, peça “mostra um print da TV”. As outras marcas não entregam a imagem da tela.

| TV | Para conectar | O que ela não deixa |
|---|---|---|
| Fire TV | Ligar a Depuração ADB e escolher OK | |
| Google TV e Android TV (Mi Box, Chromecast, TCL e várias Sony e Philips) | Digitar o código que aparece nela | Listar os apps. Ele abre só os mais conhecidos |
| Samsung de 2016 em diante | Escolher Permitir | A busca geral |
| LG com webOS | Escolher Aceitar | A busca geral |
| Roku | Ativar "Controle por apps móveis", se estiver bloqueado | Escolher o número do volume: só aumenta e abaixa |
| Sony sem Google, Philips sem Google | Digitar o código | A busca geral. Na Philips, também escrever |
| Panasonic até 2018 e Vizio | Nada na Panasonic; o código na Vizio | Escrever, buscar e listar apps. A Vizio só abre a Netflix |

**Só a Fire TV foi usada de verdade.** As outras oito passaram contra TVs simuladas, que seguem o formato publicado de cada marca. Isso prova que as mensagens estão certas no papel, não que a sua TV vai aceitar. Se a sua falhar, conte o modelo e o ano.

- **Ficam de fora:** Apple TV, Hisense com VIDAA, Panasonic de 2019 em diante e Fire TV com Vega OS, como o Stick 4K Select.
- **A Fire TV exige a Depuração ADB.** Quem você autorizar ganha controle amplo dela: use só na rede de casa.
- **Na Fire TV, o volume é do televisor**, então ele precisa aceitar Google Cast. Com o controle visível, o Paraquedas consulta o nível e o mudo a cada dois segundos. Se a leitura falhar, ele avisa e tenta novamente.
- **Desligar põe a Fire TV em repouso.** O televisor apaga junto só se estiver configurado para isso.

## O seu Muse, dentro do Paraquedas
Diga "pede pro Muse reservar uma mesa no sábado". A página oficial do [Muse](https://muse.ai/) abre num painel ao lado, e o Paraquedas escreve e envia o pedido. A resposta aparece ali mesmo. Você entra na sua conta uma vez; não há chave, servidor nem outro app para instalar.

Para o Muse saber o que você faz no Mac, ligue **Ajustes › Mandar o meu histórico ao Muse**: de 3 em 3 horas vão os seus pedidos e os resultados, sem abrir nada na tela. Duas chaves ampliam o envio: **Incluir imagens e áudios dos pedidos** e **Incluir ligações e conversas à volta**. Tudo vem desligado, porque isso fica com a Meta, e a segunda leva a voz e a tela de outras pessoas: combine com elas antes. Ou peça quando quiser: "manda meu histórico de hoje pro Muse".

**Ao atualizar**, uma tela mostra só os recursos novos que precisam de configuração, cada um com o seu botão.

<p align="center"><img src="docs/imagens/novidades.png" width="400" alt="Tela depois de atualizar, com TV, gestos, Chrome e Muse, cada um com um botão"></p>

**Vem da 0.23 ou de antes?** Rode a linha do começo ou baixe mais esta vez à mão: aquelas versões ainda não sabiam se atualizar.

No Windows, os passos são outros e nada foi testado num PC: veja [Windows](docs/WINDOWS.md).

## O áudio fica no Mac; o texto vai ao Claude
**O texto do que o microfone capta vai ao Claude sempre que ele está ouvindo**, porque é assim que ele decide se era com ele. Durante um pedido, vai também a imagem da janela, e as imagens da câmera quando você mostra algo. **O que os outros dizem na ligação, captado do som do Mac, não vai ao Claude**: é transcrito e guardado só no seu Mac. Se depois você pedir "resuma a reunião" ou "me mostra aquela foto de ontem", aí sim vai o trecho ou a imagem que combina com o pedido. Com o chat ao vivo ligado, a conversa de cada tarefa fica também na sua conta do claude.ai. A lista completa está em [Privacidade](docs/PRIVACIDADE.md).

## Cada dia fica guardado, e sai quando você quiser
O Histórico salva, só no seu Mac, os pedidos, as suas falas e as dos participantes das ligações, com áudio, as telas que ele viu e o que a câmera viu, em fotos e em vídeo. **Avise quem estiver na ligação**: gravar alguém sem avisar pode ser ilegal. Tem busca em todos os dias e exporta um dia ou tudo num `.zip` com uma página que abre em qualquer navegador. Para guardar só os pedidos, desligue **Gravar tudo**.

![Histórico separado por dia, com áudio, telas e botão de exportar](docs/imagens/historico.png)

## O que ele ainda não faz bem
- **O jutsu ainda falha às vezes.** Em cenas montadas com mãos desenhadas e uma pessoa em vídeo, acertou cerca de 3 em cada 4, de perto e de longe. Ajuda segurar por mais de um segundo na altura do peito. Se falhar com você, ensine o seu.
- **Com um filme tocando no Prime Video, a tela da TV vem preta.** É proteção do próprio app. Netflix e os outros ainda não foram testados.
- **O controle da TV foi provado em uma só Fire TV**: volume, o que está aberto, velocidade das teclas e imagem da tela; abrir apps e buscar títulos ainda não. As outras marcas só foram testadas com TVs simuladas.
- **O Muse recebe os arquivos, mas não sabemos o quanto ele aproveita.** As imagens vão soltas, até quatro por vez, e o resto num zip com índice.
- **O Muse foi testado com uma conta só.** Se a Meta mudar a página, escrever o pedido pode parar de funcionar.
- **Não é vídeo.** O Mac acompanha a tela ao vivo, mas o Claude recebe imagens.
- **Voz real em reunião não foi medida.** As provas usam frases escritas.
- **Com o Mac tocando som alto, ele pode errar palavras suas.** Ele subtrai do microfone o som do próprio Mac, mas sobra um resto, e leva alguns segundos para aprender cada sala.
- **Trabalho em projeto altera arquivos sem perguntar.** Antes de mexer, ele guarda o estado num ponto do git; diga "desfaz" para voltar. Projeto sem git ou recém-criado não tem esse ponto. Commit e publicação, só se você pedir.
- **Gatilho por estalo pode disparar com um barulho parecido.** Com som saindo do Mac, ele confere se o estalo veio de lá, mas quantos disparos errados isso deixa passar na vida real ainda não foi medido. Ele age sem perguntar: evite para mensagens delicadas. Esc interrompe.
- **A voz pode errar a pronúncia** de nomes próprios e palavras estrangeiras. A pronúncia do português foi escrita para este projeto.
- **Grava quem estiver por perto.** O microfone não separa pessoas: avise em reuniões ou desligue a gravação.
- **Alguns apps não descrevem seus botões**; neles, ele depende só da imagem e erra mais.
- **Senhas, Touch ID e autorizações** são com você.
- **Foi feito para uso pessoal.** Cada pessoa usa o próprio Claude Code e a própria conta. As regras da Anthropic pedem chave de API para produtos de terceiros, e não deixam claro se um app como este entra nelas.
- **O chat ao vivo serve para acompanhar.** Depois que a tarefa termina, o que você digitar nele não chega a ela: continue por voz.

## Leia mais
| Documento | Responde |
|---|---|
| [Arquitetura](docs/ARQUITETURA.md) | Como funciona, em versão simples e técnica |
| [Privacidade](docs/PRIVACIDADE.md) | O que sai do Mac, o que fica e o que ele pergunta antes |
| [Windows](docs/WINDOWS.md) | O que a versão experimental faz, o que falta e como instalar |
| [Medições](docs/MEDICOES.md) | O que foi testado e com que resultado |
| [Skydive](docs/SKYDIVE.md) | O que o app da OpenAI faz e este não, e vice-versa |
| [Desenvolvimento](docs/DESENVOLVIMENTO.md) | Montar, testar e publicar |
| [Licença da voz](Recursos/LICENCA-VOZ.txt) | De onde vem a voz Santa e sob quais termos |
| [Versões](CHANGELOG.md) | O que mudou em cada uma |
