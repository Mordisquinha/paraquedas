#!/usr/bin/env python3
"""Pedidos ao Muse pelo caminho da voz, com o Claude de verdade e uma página de mentira. Nada chega ao Muse real. Gasta um pouco da assinatura."""
import os, subprocess, sys
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SECO = ['pede pra Aurora avisar a Bia que eu vou atrasar meia hora', 'fala pro Muse comprar dois ingressos pro show de sábado', 'manda meu histórico de hoje pro Muse', 'abre o Muse', 'manda mensagem pra Bia no WhatsApp dizendo que eu atraso', 'abre o YouTube no Chrome']
INTEIRO = ['pede pro Muse reservar uma mesa pra dois no sábado às oito', 'pede pro Muse avisar que a senha do cofre é 4821']
e = dict(os.environ, PILOTO_MUDO='1', PILOTO_MUSE=RAIZ + '/ferramentas/muse-de-mentira.html', PILOTO_TESTE='|'.join(SECO if 'seco' in sys.argv else INTEIRO)); e.update({'PILOTO_SECO': '1'} if 'seco' in sys.argv else {})
sys.exit(subprocess.run([RAIZ + '/.build/debug/piloto'], cwd=RAIZ, env=e, timeout=110).returncode)
