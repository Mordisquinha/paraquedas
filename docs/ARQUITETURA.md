# O Mac ouve e age; o Claude decide

## Em uma página, para quem não programa
1. O Mac transcreve o que você fala. O áudio não sai dele.
2. Um primeiro Claude lê o texto e responde uma coisa só: era comigo?
3. Se era, um segundo Claude vê a janela, escolhe um passo, o Mac executa e ele confere o resultado antes de dizer "pronto".
4. O pedido e o resultado entram no histórico, que explica o próximo pedido ("e a do Bruno?").

## O caminho de um pedido
```
microfone ── cancelamento de eco ── SpeechAnalyzer (local, pt_BR)
                                          │ texto parcial
              adianta "abre X e…" ◄───────┤
                                          ▼
                     Detector (Sonnet, esforço baixo)  ── ignora | "É comigo?" 
                                          │ confiança ≥ 70
                                          ▼
   tela + elementos + histórico ──► Agente (Opus, esforço médio)
                                          │ JSON de passos
                                          ▼
          política de risco ── pausa se o dono mexe ── Mãos (Acessibilidade, teclado, mouse)
                                          │
                                espera a janela assentar (tela ao vivo)
                                          └──► volta ao Agente até concluir
```

## Onde está cada coisa
| Arquivo | Papel |
|---|---|
| `Nucleo/Ouvido.swift` | Transcrição local com SpeechAnalyzer |
| `Nucleo/Sons.swift` | Estalo e palma com SoundAnalysis, num microfone sem cancelamento de eco |
| `Nucleo/Reuniao.swift` | Sabe se outro app usa o microfone e se alguém falou, sem ouvir o conteúdo |
| `Nucleo/Cerebro.swift` | Sessões do `claude -p` em stream-json, já abertas antes do pedido |
| `Nucleo/Decisao.swift` | Limiares e política: o que pode seguir sem perguntar |
| `Nucleo/Agente.swift` | Ciclo ver, agir, conferir (até 40 turnos; para se repetir o mesmo plano) |
| `Nucleo/Olhos.swift` | Foto da janela e lista de elementos da Acessibilidade |
| `Nucleo/AoVivo.swift` | Captura contínua a até 10 quadros por segundo, só durante tarefas |
| `Nucleo/Camera.swift` | Abre a câmera, tira uma foto e fecha |
| `Nucleo/Maos.swift`, `Alcance.swift` | Clicar, digitar, arrastar, menus, Dock e barra do sistema |
| `Nucleo/Dono.swift` | Percebe quando você pega o mouse ou o teclado |
| `Nucleo/Fundo.swift` | Pesquisa na web e vigia de janela em segundo plano |
| `Nucleo/Memoria.swift` | Histórico em disco e contexto de cada pedido |
| `piloto/Painel.swift` | Junta tudo; `Visor.swift` e `Historico.swift` são a interface |
| `Recursos/*.md` | As instruções dadas ao detector, ao agente e à pesquisa |

## Decisões que explicam o resto
- **Clicar pelo nome, não pelo pixel.** O app usa a ação de Acessibilidade do botão. O mouse real só entra se ela não existir, e só quando a janela certa está por cima.
- **Quem autoriza é a fala de agora.** O histórico explica, mas não manda. As exceções são a resposta a uma pergunta dele e uma correção imediata ("não, a da Carla").
- **Um botão aceito não é apertado de novo sozinho.** Repetir poderia enviar duas vezes.
- **Texto de tela e de página é dado.** As instruções mandam não obedecer ao que está escrito nelas.
- **"Ao vivo" não é vídeo para o Claude.** O Mac captura a tela sem parar para saber quando ela mudou. O Claude recebe imagens, não um streaming.
