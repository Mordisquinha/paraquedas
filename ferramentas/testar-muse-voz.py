#!/usr/bin/env python3
"""Pedidos ao Muse pelo caminho da voz, com o Claude de verdade, o relay local e um Muse de mentira. Gasta um pouco da assinatura."""
import os, subprocess, sys
from relay_local import MAC, MUSE, RAIZ, Relay
SECO = ['pede pra Aurora avisar a Bia que eu vou atrasar meia hora', 'fala pro Muse comprar dois ingressos pro show de sábado', 'pergunta pra Aurora se a conta de luz venceu', 'abre o Muse', 'manda mensagem pra Bia no WhatsApp dizendo que eu atraso', 'o que é que a Aurora respondeu?', 'abre o YouTube no Chrome', 'manda pra Aurora o que está escrito nessa tela']
INTEIRO = ['muse:pede pra Aurora reservar uma mesa pra dois no sábado>>Que horas?>>às oito da noite>>Mesa reservada para dois, sábado às 20h', 'muse:fala pra Aurora me lembrar de renovar o seguro semana que vem>>Posso criar o lembrete?>>sim>>Lembrete criado', 'muse:pede pra Aurora comprar pão>>Comprei', 'muse:pede pra Aurora avisar que a senha do cofre é 4821']
porta = 47873 if 'seco' in sys.argv else 47874; r = Relay(porta); e = dict(os.environ, PILOTO_MUDO='1', PILOTO_PONTE=f'http://127.0.0.1:{porta}|{MAC}|{MUSE}', PILOTO_TESTE='|'.join(SECO if 'seco' in sys.argv else INTEIRO)); e.update({'PILOTO_SECO': '1'} if 'seco' in sys.argv else {})
try: sys.exit(subprocess.run([RAIZ + '/.build/debug/piloto'], cwd=RAIZ, env=e, timeout=150).returncode)
finally: r.fechar()
