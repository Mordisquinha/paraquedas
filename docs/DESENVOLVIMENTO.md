# Montar, testar e publicar

## Requisitos
macOS 26, Command Line Tools (Swift 6) e [Claude Code](https://claude.com/claude-code) com login feito.

## Montar
```bash
SO_MONTAR=1 ./empacotar.sh && ./trocar.sh
```
Monta à parte, assina, roda o autoteste, espera o pedido em curso, troca o app aberto e confere se as permissões ficaram.

A assinatura usa o certificado autoassinado "Piloto Local", das Chaves do Mac de quem monta. Ele mantém a mesma identidade entre versões; sem ele, o macOS pede as permissões de novo a cada troca. Em outro Mac, crie um certificado de assinatura de código com esse nome no Acesso às Chaves.

Por dentro, o processo ainda se chama `Piloto` e o identificador é `local.piloto.macos`. Mudar isso apagaria as permissões já dadas.

## A voz
`./baixar-voz.sh` baixa a voz Santa (312 MB) para `Modelos/voz` e confere cada arquivo. Ela não fica no git. Sem ela o app funciona, com a voz do macOS. Para ouvir: `.build/debug/piloto voz "texto" 0.5`.

## A versão de Windows
`windows/testar.sh` roda neste Mac as regras e, com `claude` no fim, os prompts com o Claude real. `windows/empacotar.sh` monta o zip em `build/windows`. Precisa do kit .NET 9, em `build/dotnet` ou no `PATH`. Num PC, `Paraquedas.exe autoteste`, `ouvir <arquivo.wav>` e `pc <pasta>` testam o resto e escrevem o resultado no arquivo indicado em `PARAQUEDAS_SAIDA`. **`pc` fecha todos os Blocos de Notas abertos** e, com o Claude real, usa o mouse e o teclado.

## Testar
| Comando | O que prova |
|---|---|
| `.build/debug/piloto autoteste` | Regras de decisão, histórico e política. Não usa o Claude |
| `.build/debug/piloto bancada opus:medium` | 10 pedidos numa janela que registra o que foi clicado de fato |
| `python3 avaliacao/avaliar.py avaliacao/prova.jsonl sonnet` | Se o detector separa fala com ele de conversa |
| `python3 avaliacao/dificeis.py opus:medium` | Pedidos que exigem raciocínio |
| `python3 avaliacao/gatilhos.py` | Se ele entende pedidos sobre gatilhos |
| `piloto menu [foto.png]`, `piloto ajustes foto.png` | Mostra o menu e a janela de Ajustes |
| `piloto cartoes foto.png`, `piloto cartoes 10` | Fotografa os cartões, ou mostra na tela por 10 s |
| `piloto simultaneos <casa> <fotos> <pedido>...` | Trabalhos de verdade ao mesmo tempo numa pasta de teste; sem pedidos, retoma o que ficou andando |
| `python3 ferramentas/tvs_simuladas.py <pasta>` e, com `PILOTO_TV_DESLOCA=10000`, `piloto tvmarca <pasta>/<marca> <marca> <ordem>...` | O controle de cada marca contra uma TV simulada. Não prova que uma TV real aceita |
| `piloto tvs 8` | Que TVs a busca acha nesta rede, sem conectar |
| `piloto dados d20 <pasta>` | Rola na tela e fotografa. `ferramentas/dados.py` gera `Recursos/dados.html` |
| `piloto cima "<resposta>" "<ouvido>"` | Se a voz pararia, ou não, com o que o microfone ouviu |
| `python3 avaliacao/pausas.py` | Se ele junta um pedido dito em pedaços |
| `python3 avaliacao/projetos.py` | Se ele entende pedidos de trabalho em projetos |
| `python3 avaliacao/complexos.py` | Se ele percebe quando a tarefa é complexa |
| `python3 avaliacao/camera.py` | Se "olha isso" abre a câmera ou fala da tela |
| `PILOTO_TESTE="frase 1\|frase 2" .build/debug/piloto` | O caminho do app, sem microfone. **Age de verdade no Mac** |

A bancada e o ensaio usam o mouse e o teclado: não digite enquanto rodam. O ensaio usa um histórico à parte. `PILOTO_DIARIO` e `PILOTO_HISTORICO` apontam para outras pastas.
