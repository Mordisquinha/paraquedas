#!/bin/zsh
# Tempo entre a última palavra e a primeira ação, pelo caminho real do app, sem microfone. Usa o Dicionário.
cd "${0:A:h}/.."; pgrep -x Dictionary >/dev/null && { echo "feche o Dicionário antes"; exit 1; }
PILOTO_TESTE="abre o Dicionário|procura saudade|agora procura fluidez|Paula, fecha essa janela aí pra mim|fecha o Dicionário" build/Piloto.app/Contents/MacOS/Piloto > /tmp/ritmo.$$ 2>&1 & B=$!
for i in {1..55}; do kill -0 $B 2>/dev/null || break; sleep 1; done; kill $B 2>/dev/null; grep '»' /tmp/ritmo.$$; rm -f /tmp/ritmo.$$
