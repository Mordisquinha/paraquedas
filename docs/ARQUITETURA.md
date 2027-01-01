# O Mac ouve e age; o Claude decide

## Em uma página, para quem não programa
1. O Mac transcreve o que você fala. O áudio não sai dele.
2. Um primeiro Claude lê o texto e responde uma coisa só: era comigo?
3. Se era, um segundo Claude vê a janela, escolhe um passo, o Mac executa e ele confere o resultado antes de dizer "pronto".
4. O pedido e o resultado entram no histórico, que explica o próximo pedido ("e a do Bruno?").

## O caminho de um pedido
```
microfone ── menos o som do próprio Mac ── SpeechAnalyzer (local, pt_BR)
                                          │ texto ao vivo
              adianta "abre X e…" ◄───────┤
                    a voz parou (volume) ─┤ relê a frase inteira no modo preciso
                                          ▼
                     Detector (Sonnet, esforço baixo)  ── ignora | "É comigo?" 
                                          │ confiança ≥ 70
                                          ▼
   tela + elementos + histórico ──► Agente (Sonnet, esforço baixo; Opus no difícil)
                                          │ JSON de passos
                                          ▼
          política de risco ── pausa se o dono mexe ── Mãos (Acessibilidade, teclado, mouse)
                                          │
                                espera a janela assentar (tela ao vivo)
                                          └──► volta ao Agente até concluir

Diario (só no Mac): falas, áudio, telas e fotos ──► Histórico por dia ──► .zip
```

## Onde está cada coisa
| Arquivo | Papel |
|---|---|
| `Nucleo/Ouvido.swift` | Transcrição local com SpeechAnalyzer |
| `Nucleo/Folego.swift` | Quando a voz começa e para, e a releitura da frase inteira |
| `Nucleo/Lembranca.swift` | Memória visual: lê cada imagem guardada com o Vision, no Mac, e acha a que combina pelo pedido, pelos objetos e pelo texto nela |
| `Nucleo/Vigilia.swift` | Manter o Mac acordado |
| `Nucleo/Sons.swift` | Estalo e palma com SoundAnalysis, num microfone à parte que só abre se houver um gatilho desses ligado |
| `Nucleo/Reuniao.swift` | Sabe se outro app usa o microfone e se alguém falou, sem ouvir o conteúdo |
| `Nucleo/Cerebro.swift` | Sessões do `claude -p` em stream-json, já abertas antes do pedido |
| `Nucleo/Decisao.swift` | Limiares e política: o que pode seguir sem perguntar |
| `Nucleo/Nome.swift` | O nome dele: acha o chamado no começo ou no fim da fala, tolera erro de transcrição e separa "Nina, abre" de "falei com a Nina" |
| `Nucleo/Agente.swift` | Ciclo ver, agir, conferir (até 40 turnos; para se repetir o mesmo plano) |
| `Nucleo/Olhos.swift` | Foto da janela e lista de elementos da Acessibilidade |
| `Nucleo/AoVivo.swift` | Captura contínua a até 10 quadros por segundo, só durante tarefas |
| `piloto/Preparo.swift` | A tela da primeira abertura: consulta e pede cada permissão, uma por vez |
| `Nucleo/Atualizador.swift` | Lê a última versão no GitHub, baixa, confere SHA-256 e assinatura e troca o app; se a troca falha, volta o antigo |
| `Nucleo/Camera.swift` | Câmera aberta da fala à resposta; grava em MP4 e escolhe um quadro nítido de cada lado do objeto |
| `Nucleo/Conectores.swift` | Sessão do Claude já conectada aos MCPs do dono; libera leitura e confere cada alteração |
| `Nucleo/Fatos.swift` | Memória longa em Markdown: o que pode entrar, busca por pedido e a revisão diária, que exige a frase do dono como prova |
| `piloto/JanelaMemoria.swift` | Tela para ver, editar, apagar e desfazer |
| `Recursos/memoria.md` | Instruções da revisão diária |
| `Nucleo/Arredores.swift` | Junta as frases que não eram pedido e as devolve como pista, com limite de tempo e tamanho |
| `Nucleo/Fio.swift` | Fala com a TV sem programa externo: protocolo ADB (chave RSA, sessões) e volume por Google Cast |
| `Nucleo/Televisao.swift` | Acha a TV por Bonjour, guarda a conexão, traduz ordens curtas e reconhece pedidos claros sem ir ao Claude |
| `Nucleo/FamiliasTV.swift` | O que toda TV sabe fazer (`Controle`) e as peças comuns às marcas: HTTP, WebSocket, ligar pela rede e o cofre de autorizações |
| `Nucleo/TVGoogle.swift` | Google TV e Android TV: certificado próprio, código de 6 letras e mensagens protobuf nas portas 6466 e 6467 |
| `Nucleo/TVSamsungLG.swift`, `Nucleo/TVOutras.swift` | Samsung e LG por WebSocket; Roku, Sony, Philips, Vizio e Panasonic por HTTP |
| `Nucleo/Varredura.swift` | Acha TVs de todas as marcas (Bonjour e SSDP) e percebe a troca de rede pelo roteador, sem ler o nome do Wi-Fi |
| `Nucleo/Dados.swift`, `piloto/MesaDados.swift` | Entende e sorteia a rolagem no Mac, e mostra os dados 3D por cima da tela |
| `AirCore/` | Motor de gestos do AirControl (MIT): captura, leitura da mão, filtro e ponteiro. O que mudou está no `LEIA-ME.md` da pasta |
| `piloto/Gestos.swift` | Liga a mão ao ponteiro: pausas, anel, roda de atalhos e movimento no ritmo da tela |
| `piloto/{Calibragem,GuiaGestos}.swift` | Mede clique, pinça, tremor e alcance da mão, e o guia que ensina enquanto mede |
| `Nucleo/Lupa.swift` | A lupa das ligações: o que as mãos pedem, sem câmera nem tela, e o vidro em Metal por cima do quadro que já ia para a ligação |
| `Nucleo/{Palco,Corvos,Remendo,MaosJuntas}.swift`, `piloto/Bando.swift` | Os corvos: gesto, fundo aprendido e desenho em Metal |
| `Nucleo/Ponte.swift`, `extensao/` | A extensão do Chrome, base dos recursos no navegador. Hoje entrega a câmera com os efeitos: o app manda quadros JPEG por WebSocket local, e a página os recebe como uma câmera. Ela se recarrega sozinha quando o app traz versão nova, fora de ligação. A ponte confere a origem e a assinatura do processo do outro lado. Teste: `ferramentas/testar-extensao.py` |
| `Nucleo/Efeitos.swift` | O que liga e desliga por menu ou voz |
| `piloto/JanelaTV.swift` | Tela de conexão, que segue sozinha, e o controle na tela |
| `piloto/Atalhos.swift` | O menu principal do app. Ele não aparece, mas sem ele o macOS não entrega ⌘C, ⌘V, ⌘W e os outros a nenhuma janela |
| `ferramentas/{dex,foto}.py` | Gera o ajudante (1 KB) que pede a tela da Fire TV já reduzida e em JPEG. Sem ele, usa o `screencap` do Android |
| `ferramentas/fluxo_tv.py` | Gera o ajudante da transmissão no controle da TV: 480×270, um quadro por pedido do Mac, até 10 por segundo. Se falhar, a janela volta às fotos |
| `ferramentas/teclado.py` | Gera o ajudante de teclas (1 KB) que roda na TV enquanto a conexão está aberta |
| `Nucleo/Recorte.swift` | Print de um trecho: fotografa a janela em resolução cheia e encaixa o corte nas linhas de texto |
| `Nucleo/Participantes.swift` | Transcreve no Mac o que sai do computador e diz se uma frase do microfone veio dele |
| `Nucleo/Chamada.swift` | Lê na janela do Google Meet o nome de quem está com o contorno azul |
| `Nucleo/PacoteMuse.swift` | As imagens e os áudios do histórico, em remessas de até 15 MB: até quatro imagens soltas e um zip com `indice.txt`. Barra o que mostra ou diz senha ou documento |
| `piloto/MuseAqui.swift`, `Nucleo/Muse.swift` | O Muse num painel: a página oficial, com a sessão da pessoa. O app só escreve no campo de mensagem e confere se ele esvaziou; nunca lê a conversa nem escreve por cima de um rascunho |
| `piloto/Novidades.swift` | A tela depois de atualizar. **Recurso novo que pede configuração entra em `Novidade.todas`**, com a versão em que sai |
| `piloto/Reabertura.swift` | Fecha por completo e só então abre a versão nova; volta à anterior se ela não ficar de pé |
| `Nucleo/Maos.swift`, `Alcance.swift` | Clicar, digitar, arrastar, menus, Dock e barra do sistema |
| `Nucleo/Dono.swift` | Percebe quando você pega o mouse ou o teclado |
| `Nucleo/Fundo.swift` | Pesquisa na web e vigia de janela em segundo plano |
| `Nucleo/Memoria.swift` | Pedidos em disco e contexto de cada pedido |
| `Nucleo/Diario.swift` | Falas, áudio, telas e fotos, uma pasta por dia |
| `Nucleo/LinhaDoTempo.swift`, `Exportar.swift` | Monta o dia em ordem e gera o `.zip` |
| `Nucleo/Voz.swift` | Fala as respostas e separa a própria voz da sua |
| `Nucleo/Eco.swift`, `Limpeza.swift` | Subtraem do microfone o som que o Mac está tocando |
| `Nucleo/Voz.swift`, `Santa.swift`, `Pronuncia.swift` | Voz das respostas: texto vira fonemas do português do Brasil e o Kokoro (CoreML) gera o som no Mac |
| `Nucleo/Separa.swift` | Separa, no texto, a resposta dele do que você disse por cima |
| `Nucleo/Projetos.swift` | Acha os projetos do Claude Code e guarda as tarefas. Cada uma é uma conversa com `--session-id` próprio, gravado antes de começar; voltar é `--resume` do mesmo número. O chat só entra no app do Claude a pedido do dono: o app recusa importar conversa em andamento, não atualiza na tela o que outro programa escreve e se põe na frente ao receber o link. A lista de sessões de terminal ao vivo existe nele, mas ignora `claude -p` e, em 29/12/2026, não aparecia: parece depender de um recurso liberado aos poucos. Com `chatAoVivo` ligado, o pedido de controle `remote_control` vai pela entrada em `stream-json` antes da fala, com `keep_session_on_exit`; o endereço devolvido só é aceito no formato `https://claude.ai/code/session_…` e fica na tarefa. O `--resume` volta ao mesmo endereço, e uma conversa derivada ganha outro. Se o Paraquedas reabrir no meio, ele acompanha pelo arquivo da conversa |
| `Nucleo/Andamento.swift` | Traduz o `stream-json` em andamento: ação atual, etapas (`Etapas: a \| b` e `Etapa 2`, pedidas nas regras) e subagentes (`task_started`, `parent_tool_use_id`, `task_notification`) |
| `Nucleo/Resultado.swift` | O que a tarefa deixou para ver. O Claude Code é proibido de abrir janelas e termina com `Ver: caminho`; aqui o caminho é conferido (só documentos, só na pasta do dono) e só abre depois do sim |
| `Nucleo/Tecla.swift` | O atalho da escuta e o som de ligar e desligar. O registro é do sistema (`RegisterEventHotKey`): ninguém lê o que se digita |
| `piloto/Cartoes.swift` | Os cartões na lateral. O anel gira por `CABasicAnimation`, no servidor gráfico: em SwiftUI custava 107% de um núcleo; assim, menos de 1% |
| `piloto/Ajustes.swift` | Janela com o que saiu do menu |
| `Nucleo/Gatilhos.swift` | Estalo, palma, frase ou horário que disparam um pedido |
| `piloto/Painel.swift` | Junta tudo; `Visor.swift` e `Historico.swift` são a interface |
| `Recursos/*.md` | As instruções dadas ao detector, ao agente e à pesquisa |

## Decisões que explicam o resto
- **Clicar pelo nome, não pelo pixel.** O app usa a ação de Acessibilidade do botão. O mouse real só entra se ela não existir, e só quando a janela certa está por cima.
- **Quem autoriza é a fala de agora.** O histórico explica, mas não manda. As exceções são a resposta a uma pergunta dele e uma correção imediata ("não, a da Carla").
- **Um botão aceito não é apertado de novo sozinho.** Repetir poderia enviar duas vezes.
- **Texto de tela e de página é dado.** As instruções mandam não obedecer ao que está escrito nelas.
- **Quem diz que a frase acabou é o som, não o texto.** `Folego` mede o volume contra o ruído da sala; 0,4 s de silêncio fecham um trecho e pausas de até 2,5 s continuam a mesma frase. A cada parada, `Frase` relê o som inteiro num segundo `SpeechAnalyzer`, sem `.fastResults`. O texto ao vivo segue na tela e só decide quando o som não serve (barulho sem fim, a voz dele tocando junto). Cuidado: `finalize(through: nil)` num fluxo aberto não volta nunca.
- **Serviço antes da tela.** Quem decide se a fala é com ele também diz se um MCP resolve. Aí nem a tela é lida: vai direto a uma sessão já conectada. Se o serviço não resolve e nada foi alterado, o pedido segue pela tela.
- **Quem libera cada chamada é o app, não o modelo.** O MCP informa quais ferramentas só leem; essas passam. As outras passam se a fala pediu criar, mudar, enviar ou apagar; senão, ele pergunta. Dinheiro sempre pergunta.
- **Vídeo vira vistas, porque o modelo recebe imagens.** Entram quadros parados e diferentes entre si; o espaço que sobra vai para momentos ainda sem imagem, porque dois lados brancos com letra miúda são quase iguais em miniatura. Se o objeto continuou girando, ele olha de novo antes de responder.
- **Navegação simples é muda.** Abrir, fechar, voltar e rolar já se veem na tela. Erro, pergunta, troca de app ou demora continuam aparecendo.
- **A foto é achada pelo que se falou dela.** O pedido e a resposta feitos com a imagem na frente valem tanto quanto o que o Vision reconhece, e palavra rara pesa mais. O modelo escolhe olhando as candidatas; o app só mostra imagem que apareceu nessa busca. Se a fala já cita algo visto, a busca vai junto com o pedido e poupa um turno.
- **Projeto começa no Opus.** Só retoque curto vai no Sonnet, e a regra é do código, não do modelo. Na tela, o detector marca o pedido difícil, e o Opus assume depois de 9 turnos ou 3 falhas do Sonnet.
- **O próprio agente pede reforço.** Se o pedido exige raciocínio, ele responde "aprofundar" e recomeça com o Opus em esforço muito alto. O nome `opus` aponta sempre para o Opus mais novo do Claude Code.
- **O cancelador de eco é próprio.** O do macOS baixa o microfone de todos os apps em 34 dB. O daqui usa a cópia digital do que o Mac toca e um filtro de Kalman no domínio da frequência; enquanto ele não reduz pelo menos 8 dB, quem decide é a comparação com a transcrição do próprio som do Mac. Uma ordem clara nunca é descartada só porque havia som tocando.
- **Em ligação, ele economiza.** Uma consulta ao Claude custa 1,5 s de processador e 150 MB. Numa chamada, um filtro local barra a fala sem sinal de pedido, a tela não é fotografada nem lida a cada frase e nenhum agente fica aberto à espera.
- **O Muse entra pela porta da frente.** A 0.44 usava um relay e um e-mail para acordá-lo: pedia conta na Cloudflare, e o e-mail não o acordou em mais de 5 minutos no único teste real. A página oficial dispensa os dois.
- **"Ao vivo" não é vídeo para o Claude.** O Mac captura a tela sem parar para saber quando ela mudou. O Claude recebe imagens, não um streaming.
