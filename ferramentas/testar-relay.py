#!/usr/bin/env python3
"""Testa o relay do Muse: estados, repetição, escopos, prazos e MCP. Nada sai deste Mac."""
import sys, threading, time
from relay_local import MAC, MUSE, Relay
falhas = 0
def ver(ok, nome, extra=''):
    global falhas; falhas += not ok; print('ok  ' if ok else 'FALHA', nome, '' if ok else extra, flush=True)
r = Relay(47871); P = lambda i, **k: {'id': f'req_teste{i:04d}', 'fala': 'pede pra Aurora avisar', 'pedido': 'Avisar', **k}; U = lambda i, x='': f'/v1/pedidos/req_teste{i:04d}{x}'
try:
    s, b = r.chamar('GET', '/v1/saude'); ver(s == 200 and b['muse_visto'] is None, 'no ar, e o Muse ainda não apareceu', (s, b))
    ver(r.chamar('GET', '/v1/saude', chave='')[0] == 401 and r.chamar('GET', '/v1/saude', chave='x' * 44)[0] == 401, 'sem chave ou com chave errada, não entra')
    ver([r.chamar('GET', '/v1/fila')[0], r.chamar('POST', U(1, '/resultado'), {'texto': 'x'})[0], r.chamar('GET', '/v1/eventos')[0], r.mcp('ping', chave=MAC)[0]] == [403] * 4, 'a chave do Mac não lê a fila nem responde')
    ver([r.chamar('POST', '/v1/pedidos', P(1), MUSE)[0], r.chamar('POST', U(1, '/cancelar'), {}, MUSE)[0], r.chamar('POST', U(1, '/resposta'), {}, MUSE)[0], r.chamar('POST', '/v1/eventos', {}, MUSE)[0]] == [403] * 4, 'a chave do Muse não cria pedido nem fala pelo dono')
    e = dict(r.env); r.env = {'CHAVE_MAC': MAC, 'CHAVE_MUSE': MAC}; a = r.chamar('GET', '/v1/saude')[0]; r.env = {'CHAVE_MAC': '', 'CHAVE_MUSE': ''}; c = r.chamar('GET', '/v1/saude', chave='')[0]; r.env = e; ver([a, c] == [503, 503], 'chaves vazias ou iguais: fechado', (a, c))
    a = r.chamar('POST', '/v1/pedidos', P(1, contexto='render', app='Premiere')); b = r.chamar('POST', '/v1/pedidos', P(1, pedido='outro')); ver(a[0] == 201 and a[1]['estado'] == 'na_fila' and b[1]['versao'] == 1 and len(r.chamar('GET', '/v1/fila', chave=MUSE)[1]) == 1, 'mesmo id duas vezes é um pedido só', (a, b))
    ver(r.chamar('POST', '/v1/pedidos', P(2, pedido='x' * 2001))[0] == 400 and r.chamar('POST', '/v1/pedidos', {'id': "req_';DROP"})[0] == 400, 'pedido grande demais ou id estranho é recusado')
    i = r.mcp('initialize', {'protocolVersion': '2025-06-18'})[1]['result']; t = [x['name'] for x in r.mcp('tools/list')[1]['result']['tools']]; ver(i['protocolVersion'] == '2025-06-18' and len(t) == 6 and r.pedir({'m': 'POST', 'url': '/mcp', 'h': {'authorization': 'Bearer ' + MUSE}, 'b': '{"jsonrpc":"2.0","method":"notifications/initialized"}'})['s'] == 202 and r.chamar('GET', '/mcp', chave=MUSE)[0] == 405, 'conversa por MCP', (i, t))
    ok, p = r.usar('pegar_pedido', id='req_teste0001'); ver(ok and p['pedido'] == 'Avisar' and p['contexto'] == 'render' and r.chamar('GET', U(1))[1]['estado'] == 'andando', 'pegar o pedido avisa que começou', p)
    q = {}; th = threading.Thread(target=lambda: q.update(t=time.time(), r=r.chamar('GET', U(1, '?versao=2&espera=15')), f=time.time())); th.start(); time.sleep(1); r.usar('perguntar_ao_dono', id='req_teste0001', pergunta='Hoje ou amanhã?'); th.join(); ver(q['r'][1]['pergunta'] == 'Hoje ou amanhã?' and q['f'] - q['t'] < 5, 'a pergunta chega ao Mac na hora', q)
    ver(r.usar('perguntar_ao_dono', id='req_teste0001', pergunta='Hoje ou amanhã?')[1]['pergunta_n'] == 1, 'pergunta repetida não duplica')
    ver(r.chamar('POST', U(1, '/resposta'), {'pergunta_n': 7, 'texto': 'hoje'})[0] == 409, 'resposta a outra pergunta é recusada')
    a = r.chamar('POST', U(1, '/resposta'), {'pergunta_n': 1, 'texto': 'hoje'}); b = r.chamar('POST', U(1, '/resposta'), {'pergunta_n': 1, 'texto': 'hoje'}); c = r.usar('pegar_pedido', id='req_teste0001')[1]['conversa']; ver(a[1]['estado'] == 'andando' and b[0] == 200 and [x['quem'] for x in c] == ['muse', 'dono'] and c[1]['texto'] == 'hoje', 'resposta entra uma vez e chega ao Muse', (a, b, c))
    r.usar('avisar_aprovacao', id='req_teste0001'); ver(r.chamar('GET', U(1))[1]['estado'] == 'aguardando_aprovacao', 'mostra quando falta aprovar no Muse')
    r.usar('concluir_pedido', id='req_teste0001', texto='Avisei', links=['https://a.com/x', 'javascript:alert(1)', 'file:///etc']); r.usar('concluir_pedido', id='req_teste0001', texto='Outro'); p = r.chamar('GET', U(1))[1]; ver(p['estado'] == 'pronto' and p['resultado'] == 'Avisei' and p['links'] == ['https://a.com/x'], 'resultado vale uma vez, e só com link https', p)
    ver(r.chamar('POST', U(1, '/cancelar'), {})[1]['estado'] == 'pronto', 'cancelar depois de pronto não apaga o resultado')
    r.chamar('POST', '/v1/pedidos', P(3)); r.chamar('POST', U(3, '/cancelar'), {}); ok, t = r.usar('concluir_pedido', id='req_teste0003', texto='x'); ver(not ok and 'cancelou' in t and r.chamar('GET', U(3))[1]['estado'] == 'cancelado' and not r.usar('pegar_pedido', id='req_teste0003')[0], 'cancelado: o Muse é mandado parar', t)
    r.chamar('POST', '/v1/pedidos', P(4)); r.usar('concluir_pedido', id='req_teste0004', texto='Sem acesso', deu_certo=False); ver(r.chamar('GET', U(4))[1]['estado'] == 'falhou', 'falha aparece como falha')
    r.chamar('POST', '/v1/pedidos', P(5)); r.sql([["UPDATE pedidos SET expira=1 WHERE id='req_teste0005'", []]]); ver(r.chamar('GET', U(5))[1]['estado'] == 'expirado' and not r.usar('pegar_pedido', id='req_teste0005')[0], 'passou do prazo: expira e não é feito')
    ver(r.usar('pegar_pedido', id='req_naoexiste')[0] is False, 'e-mail com id inventado não vira pedido')
    a = r.chamar('POST', '/v1/eventos', {'eventos': [{'id': 'e1', 'tipo': 'tarefa', 'resumo': 'Site pronto'}, {'id': 'e1', 'tipo': 'tarefa', 'resumo': 'Site pronto'}, {'id': 'e2', 'tipo': 'tela', 'resumo': 'x'}]}); ok, l = r.usar('ler_eventos'); ver([x['resumo'] for x in l] == ['Site pronto'], 'evento entra uma vez, e só dos tipos previstos', (a, l))
    r.sql([['UPDATE eventos SET em=1', []], ["UPDATE pedidos SET mudou=1 WHERE estado='pronto'", []]]); r.pedir({'agenda': True}); n = r.sql([['SELECT (SELECT COUNT(*) FROM eventos) e, (SELECT COUNT(*) FROM pedidos WHERE id="req_teste0001") p', []]])[0]['results'][0]; ver(n == {'e': 0, 'p': 0}, 'depois de 7 dias, apaga sozinho', n)
    r.chamar('POST', '/v1/eventos', {'eventos': [{'id': 'e9', 'tipo': 'tarefa', 'resumo': 'x'}]}); r.chamar('DELETE', '/v1/eventos'); ver(r.usar('ler_eventos')[1] == [], 'desligar eventos apaga os guardados')
    r.sql([["INSERT INTO pedidos (id,criado,expira,mudou,fala,pedido,estado) WITH RECURSIVE c(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM c WHERE n<200) SELECT 'req_cheio'||n, strftime('%s','now')*1000, 1, strftime('%s','now')*1000, 'x','x','pronto' FROM c", []]]); ver(r.chamar('POST', '/v1/pedidos', P(6))[0] == 429, 'teto de pedidos por dia')
    ver(r.chamar('GET', '/v1/saude')[1]['muse_visto'] is not None, 'o Mac sabe que o Muse já se conectou')
finally: r.fechar()
print('TUDO OK' if not falhas else f'{falhas} FALHAS'); sys.exit(falhas > 0)
