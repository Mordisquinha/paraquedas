#!/usr/bin/env python3
"""A ponte com o Muse de ponta a ponta: o app de verdade, o relay de verdade, e um Muse de mentira. Nenhum e-mail sai."""
import os, subprocess, sys, time
from relay_local import MAC, MUSE, RAIZ, Relay
r = Relay(47872)
try: sys.exit(subprocess.run([RAIZ + '/.build/debug/piloto', 'museprova', '47872', MAC, MUSE], cwd=RAIZ, timeout=100).returncode)
finally: r.fechar()
