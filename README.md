![Paraquedas: fale com o Mac, ele sabe quando é com ele](docs/imagens/banner.png)

<p align="center"><a href="https://github.com/Mordisquinha/paraquedas/releases/latest/download/Paraquedas.zip"><img src="docs/imagens/baixar.svg" alt="Baixar para macOS" width="320"></a></p>
<p align="center">Versão 0.21 · macOS 26 · Apple Silicon · exige <a href="https://claude.com/claude-code">Claude Code</a> com login feito</p>
<p align="center"><a href="https://github.com/Mordisquinha/paraquedas/releases/download/windows-v0.2/Paraquedas-Windows.zip"><img src="docs/imagens/baixar-windows.svg" alt="Baixar para Windows, experimental, nunca testado" width="320"></a></p>
<p align="center">Windows 0.2 · 64 bits · <b>nunca rodou num Windows</b>: <a href="docs/WINDOWS.md">leia antes de baixar</a></p>

O Paraquedas ouve, entende se a fala era para ele e faz no Mac: abre, clica, escreve, envia, pesquisa e mostra onde fica. Não há palavra de ativação nem chave de API: ele usa o login do Claude Code que já está no computador.

![O visor mostra o que ouviu e o que está fazendo](docs/imagens/3-agindo.png)

## Peça como pediria a uma pessoa
| Você diz | Ele faz |
|---|---|
| "Em uma nova aba, abre o YouTube" | Abre a aba enquanto você ainda fala, digita e entra |
| "Manda oi pro Bruno" e depois "agora a mesma coisa pra Carla" | Escreve e envia as duas |
| "Tira o Xadrez do Dock" | Usa o menu do ícone |
| "Onde eu clico pra exportar?" | Marca o lugar na tela, sem clicar |
| "Olha isso", mostrando um objeto | Abre a câmera, tira uma foto, mostra a você o que viu, responde e fecha |
| "Me avisa quando o download terminar" | Vigia a janela enquanto você trabalha |
| "Quanto está o dólar hoje?" | Pesquisa na web e responde no visor e em voz alta |
| "No projeto da loja, corrige o login e roda os testes" | Trabalha num chat do Claude Code só para isso, mostra o progresso num cartão e avisa quando terminar |
| "Volta naquela página e deixa o fundo mais escuro" | Volta ao mesmo chat, com tudo o que já foi feito |
| "Cria um site pra minha padaria" | Cria o projeto numa pasta nova, ao lado dos seus |
| "Toda vez que eu estalar o dedo, manda um 👍 pra Ana no WhatsApp" | Cria um gatilho. Também vale palma, uma frase ou um horário |
| "Compara os três contratos e me diz o mais arriscado" | Percebe que é complexo e passa para o Opus pensando mais |
| "O que eu te pedi ontem?" | Consulta o histórico salvo no Mac |

Se ele perguntar algo, responda "sim", "pode fazer" ou "não". Pode falar enquanto ele responde: ele se cala e atende. **⌃⌥P** liga e desliga a escuta (Ctrl+Alt+P no Windows). Pegue o mouse e ele espera. Diga "para" ou aperte Esc e ele para. Para escrever em vez de falar, use ⌃⌥Espaço.

## Instale em três passos
1. **Baixe** pelo botão acima, abra o `.zip` e arraste o Paraquedas para Aplicativos. Como o repositório é privado, o download só funciona com o GitHub logado numa conta com acesso.
2. **Libere a primeira abertura.** O app não tem a notarização da Apple, então o macOS deve bloquear. Vá em Ajustes do Sistema > Privacidade e Segurança e clique em **Abrir Mesmo Assim**.
3. **Permita** Microfone, Acessibilidade e Gravação de Tela. A Câmera só é pedida quando você mostrar algo.

<p align="center"><img src="docs/imagens/cartoes.png" width="380" alt="Cartões na lateral: um por trabalho, com a etapa atual, e um menor para cada parte em paralelo"></p>

Cada trabalho em segundo plano tem um cartão na lateral da tela. Clique nele para ver as etapas e parar; arraste para mudar de lugar. Quando termina, ele pergunta se você quer ver e não abre nada sozinho: o resultado espera no cartão e em **Tarefas**.

Ele começa no modo **Observar**: diz o que faria, sem fazer. Para ele agir, ligue "Fazer o que você pede" em Ajustes, no paraquedas da barra de menus.

## O que sai do Mac
O áudio não sai. **O texto do que o microfone capta vai ao Claude sempre que ele está ouvindo**, porque é assim que ele decide se era com ele. Durante um pedido, vai também a imagem da janela, e a foto da câmera quando você mostra algo. Se você ligar **Mostrar o chat das tarefas no Claude**, a conversa de cada tarefa fica também na sua conta do claude.ai. A lista completa está em [Privacidade](docs/PRIVACIDADE.md).

## Cada dia fica guardado, e sai quando você quiser
O Histórico salva, só no seu Mac, os pedidos, as falas com áudio, as telas que ele viu e as fotos da câmera. Tem busca em todos os dias e exporta um dia ou tudo num `.zip` com uma página que abre em qualquer navegador. Para guardar só os pedidos, desligue **Gravar tudo**.

![Histórico separado por dia, com áudio, telas e botão de exportar](docs/imagens/historico.png)

## O que ele ainda não faz bem
- **Não é vídeo.** O Mac acompanha a tela ao vivo, mas o Claude recebe imagens.
- **Voz real em reunião não foi medida.** As provas usam frases escritas.
- **Com o Mac tocando som alto, ele pode errar palavras suas.** Ele subtrai do microfone o som do próprio Mac, mas sobra um resto, e leva alguns segundos para aprender cada sala.
- **Trabalho em projeto altera arquivos sem perguntar.** Antes de mexer, ele guarda o estado num ponto do git; diga "desfaz" para voltar. Projeto sem git ou recém-criado não tem esse ponto. Commit e publicação, só se você pedir.
- **Gatilho por estalo pode disparar com um barulho parecido.** Quantas vezes isso acontece ainda não foi medido, e ele age sem perguntar: evite para mensagens delicadas. Esc interrompe.
- **A voz pode errar a pronúncia** de nomes próprios e palavras estrangeiras. A pronúncia do português foi escrita para este projeto.
- **Grava quem estiver por perto.** O microfone não separa pessoas: avise em reuniões ou desligue a gravação.
- **Alguns apps não descrevem seus botões**; neles, ele depende só da imagem e erra mais.
- **Senhas, Touch ID e autorizações** são com você.
- **É de uso pessoal.** Oferecer a outras pessoas exige chave de API própria, pelas regras da Anthropic.

## Leia mais
| Documento | Responde |
|---|---|
| [Arquitetura](docs/ARQUITETURA.md) | Como funciona, em versão simples e técnica |
| [Privacidade](docs/PRIVACIDADE.md) | O que sai do Mac, o que fica e o que ele pergunta antes |
| [Windows](docs/WINDOWS.md) | O que a versão experimental faz, o que falta e como instalar |
| [Medições](docs/MEDICOES.md) | O que foi testado e com que resultado |
| [Skydive](docs/SKYDIVE.md) | O que o app da OpenAI faz e este não, e vice-versa |
| [Desenvolvimento](docs/DESENVOLVIMENTO.md) | Montar, testar e publicar |
| [Versões](CHANGELOG.md) | O que mudou em cada uma |
