#!/bin/zsh
# O processo se chama Piloto por dentro; o app, Paraquedas.
# Troca o app aberto pela versão montada em build/novo, sem interromper um pedido em curso, e confere que as permissões ficaram.
cd "${0:A:h}"; N=build/novo/Paraquedas.app; [[ -d $N ]] && codesign --verify --strict $N && $N/Contents/MacOS/Piloto autoteste | grep -q 'TUDO OK' || { echo "nada pronto para trocar"; exit 1; }
for i in {1..10}; do /usr/bin/log show --last 6s --style compact --predicate "subsystem == 'local.piloto.macos' AND process ==[c] 'Piloto'" 2>/dev/null | grep -qE 'atalho|escrito|acao=(clicar|digitar|tecla|abrir|outra|buscar)' || break; sleep 2; done
T="$(date '+%Y-%m-%d %H:%M:%S')"; for p in $(pgrep -x Piloto); do kill $p; for i in {1..20}; do kill -0 $p 2>/dev/null || break; sleep 0.25; done; done
rm -rf build/Paraquedas.app build/Piloto.app && mv $N build/Paraquedas.app && rmdir build/novo && open -n build/Paraquedas.app; sleep 5
echo "no ar: $(defaults read $PWD/build/Paraquedas.app/Contents/Info.plist CFBundleShortVersionString), pid $(pgrep -x Piloto)"
echo "pedidos de permissão: $(/usr/bin/log show --start "$T" --style compact --predicate 'process == "tccd" AND eventMessage CONTAINS "local.piloto.macos"' 2>/dev/null | grep -cE 'AUTHREQ_PROMPTING|Failed to match')"
/usr/bin/log show --start "$T" --style compact --predicate "subsystem == 'local.piloto.macos' AND process ==[c] 'Piloto'" 2>/dev/null | grep -oE '(bloqueado|atalho de teclado).*'; exit 0
