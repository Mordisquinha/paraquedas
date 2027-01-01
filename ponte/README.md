# O relay: um canal entre o Paraquedas e o Muse, na sua conta

**Em palavras simples:** o Mac deixa o pedido aqui, e o Muse vem buscar. Quando termina, ele deixa a resposta, e o Mac mostra. Ninguém além da sua conta da Cloudflare hospeda esses recados.

**Para quem programa:** um Cloudflare Worker sem dependências, com um banco D1. O Mac fala REST em `/v1/*` com `CHAVE_MAC`; o Muse fala MCP (Streamable HTTP) em `/mcp` com `CHAVE_MUSE`. Cada chave só abre o lado dela. As tabelas são criadas no primeiro acesso.

## Ligue pelo app, em três passos
Abra **Ajustes › Agente pessoal (Muse) › Conectar**.

1. **Crie o relay.** Clique em **Criar na Cloudflare**. Ela pede `CHAVE_MAC` e `CHAVE_MUSE`: copie as duas na janela do Paraquedas. No fim, cole nela o endereço que termina em `workers.dev`.
2. **Apresente o Mac ao Muse.** Copie a mensagem pronta e mande no chat do Muse. Quando ele pedir a chave, cole na tela segura de credenciais, nunca no chat. O app percebe sozinho quando ele se conecta e apaga deste Mac a chave do Muse.
3. **Diga para onde vai o e-mail que acorda o Muse.** O endereço que envia precisa estar verificado no Muse. Clique em **Ligar e testar**: o app faz um pedido de verdade e mede cada etapa.

Pelo terminal, com `wrangler`: crie o banco com `wrangler d1 create paraquedas-relay`, ponha o `database_id` em `wrangler.jsonc`, grave as chaves com `wrangler secret put` e rode `wrangler deploy`.

## O que o Muse pode fazer
| Ferramenta | Para quê |
|---|---|
| `listar_pedidos`, `pegar_pedido` | Ver o que espera por ele e assumir um pedido |
| `perguntar_ao_dono` | Perguntar algo; a resposta volta no mesmo pedido |
| `avisar_aprovacao` | Dizer que falta a pessoa aprovar algo no app do Muse |
| `concluir_pedido` | Entregar o resultado ou dizer que não deu |
| `ler_eventos` | Ler os resumos do Mac, só os tipos que a pessoa ligou |

Ele não tem ferramenta para clicar, digitar, ver a tela ou ouvir o Mac.

## Limites
- 200 pedidos e 500 eventos por dia. Tudo é apagado depois de 7 dias.
- Sem as duas chaves, ou com chaves iguais ou de menos de 32 caracteres, o relay responde 503 e não atende ninguém.
- O texto fica legível para quem entrar na sua conta da Cloudflare. Ele vai cifrado na rede, mas não no banco.

## O que foi provado
`python3 ferramentas/testar-relay.py` passa o Worker por 25 verificações, e `testar-muse.py` liga o app a ele com um Muse de mentira. **Nenhum dos dois usa a Cloudflare nem o Muse de verdade**: o botão de testar, no app, existe para isso.
