# No Windows, ele está montado, mas ninguém o viu funcionar

A versão 0.2 foi compilada num Mac. **Ela nunca rodou num Windows.** É provável que algo falhe na primeira vez. Use num PC sem nada importante aberto.

## Metade está provada; a outra depende de um PC
| Parte | Situação |
|---|---|
| Compilar o app completo | 0 erros |
| Regras: quando perguntar antes de apagar, pagar ou enviar | Todos os testes passaram, no Mac |
| Saber se a fala era para ele, com o Claude real | 5 de 5 frases |
| Planejar o pedido, com o Claude real e uma tela simulada | 6 de 6 pedidos |
| Microfone e transcrição | Nunca testado |
| Ler a tela, clicar e digitar | Nunca testado |
| Cartão na tela, menu e voz | Nunca testado |
| Atalho Ctrl+Alt+P, som e ícone | Só a leitura da combinação e o som foram testados, no Mac |
| Trabalho em projetos e pesquisa na web | Nunca testado |

São 11 frases escritas para o teste: um bom sinal, não uma medida de precisão.

## Instale em cinco passos
1. **Baixe** pelo botão do [README](../README.md), com o GitHub logado numa conta com acesso, e extraia o zip inteiro.
2. **Tenha o Claude Code** para Windows com login feito.
3. **Tenha o [Visual C++ Redistributable x64](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)**, da Microsoft. Se faltar, o app foi feito para avisar.
4. **Abra `Paraquedas.exe`.** Ele não tem assinatura digital, então o Windows pode bloquear: "Mais informações" e "Executar assim mesmo".
5. **Ligue o microfone** na tela de aviso. Ele começa no modo **Observar**; para ele fazer o que você pede, escolha **Agir** no ícone perto do relógio.

**Ctrl+Alt+P** liga e desliga a escuta. No teclado "Estados Unidos Internacional", AltGr+P escreve ö e passaria a acionar o atalho: troque em **Atalho da escuta**, no ícone.

Se falhar, o motivo está em `%LOCALAPPDATA%\Paraquedas\paraquedas.log`. O arquivo registra erros e não foi feito para guardar o que você disse; confira antes de enviar a alguém.

## Faz menos que a versão do Mac
- Não usa a câmera, não vigia janelas e não desenha na tela.
- Tem gatilho por frase e horário, mas não por estalo ou palma.
- Não ouve enquanto fala, e ignora falas enquanto o PC toca som. Esc interrompe.
- Responde com a voz em português do Windows, se houver uma. A Santa é só do Mac.
- Não separa quem falou, e guarda só os pedidos: não há Histórico com áudio e telas.

## O que sai do PC
O áudio é transcrito no próprio PC e não é gravado. **O texto do que o microfone capta vai ao Claude sempre que ele está ouvindo**, também no modo Observar. No modo Agir, durante um pedido, vai também a imagem da janela.

## Como funciona
**Simples:** ele ouve, transforma a fala em texto no PC, pergunta ao Claude se era com ele e, se era, olha a janela, clica e digita até terminar.

**Técnico:** C# e .NET 9, em `windows/Paraquedas`.

| Peça | No Mac | No Windows |
|---|---|---|
| Transcrição | SpeechAnalyzer | Whisper small, com corte da fala por volume |
| Ler a tela | Acessibilidade e ScreenCaptureKit | UI Automation e captura da tela |
| Clicar e digitar | Eventos do macOS | `SendInput` |
| Voz | Santa (Kokoro) | `System.Speech` |
| Decidir e agir | `claude -p` com o seu login | O mesmo |
