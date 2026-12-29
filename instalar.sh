#!/bin/bash
# Instala ou atualiza o Paraquedas pelo Terminal:
#   curl -fsSL https://raw.githubusercontent.com/Mordisquinha/paraquedas/main/instalar.sh | bash
# Baixado assim, o app não recebe a marca de quarentena do navegador, e o macOS não bloqueia a primeira abertura.
# Em troca, este roteiro confere o que a Apple não conferiu: o SHA-256 publicado e a assinatura do Paraquedas.
# Não pede senha nem usa sudo. PARAQUEDAS_PASTA muda o destino; PARAQUEDAS_NAO_ABRIR=1 só instala.
set -euo pipefail

REPO="Mordisquinha/paraquedas"
ASSINATURA='identifier "local.piloto.macos" and certificate leaf = H"cf58e9a35d7c5884b6c1a1eeca95b534fc6fff42"'

parar() { echo "Não instalei: $1" >&2; exit 1; }

principal() {
  [[ "$(uname -s)" == Darwin ]] || parar "o Paraquedas para macOS só roda em Mac."
  [[ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" == 1 ]] || parar "precisa de um Mac com chip da Apple (M1 ou mais novo)."
  local sistema; sistema="$(sw_vers -productVersion)"
  (( ${sistema%%.*} >= 26 )) || parar "precisa do macOS 26 ou mais novo. Este é o $sistema."

  local pasta="${PARAQUEDAS_PASTA:-/Applications}"
  if [[ ! -w "$pasta" && -z "${PARAQUEDAS_PASTA:-}" ]]; then pasta="$HOME/Applications"; mkdir -p "$pasta"; fi
  [[ -d "$pasta" && -w "$pasta" ]] || parar "não posso escrever em $pasta."
  local app="$pasta/Paraquedas.app"

  # Global: a limpeza roda depois que esta função termina.
  TEMP="$(mktemp -d "$pasta/.paraquedas.XXXXXX")"
  trap 'if [[ -d "$TEMP/anterior.app" && ! -e "$DESTINO" ]]; then mv "$TEMP/anterior.app" "$DESTINO"; fi; rm -rf "$TEMP"' EXIT
  DESTINO="$app"

  echo "Procurando a versão mais recente…"
  curl -fsSL --proto '=https' -m 30 -o "$TEMP/versao.json" "https://api.github.com/repos/$REPO/releases/latest" || parar "o GitHub não respondeu. Tente de novo em alguns minutos."
  ler() { osascript -l JavaScript -e 'function run(a){ObjC.import("Foundation");const o=JSON.parse($.NSString.stringWithContentsOfFileEncodingError(a[0],4,null).js);const z=(o.assets||[]).find(x=>x.name=="Paraquedas.zip")||{};return [o.tag_name,z.digest,z.size].join(" ")}' "$TEMP/versao.json"; }
  local tag resumo tamanho; read -r tag resumo tamanho <<< "$(ler)"
  [[ "$tag" =~ ^v[0-9]+(\.[0-9]+){1,3}$ && "$resumo" =~ ^sha256:[0-9a-f]{64}$ && "$tamanho" =~ ^[0-9]+$ ]] || parar "não entendi a resposta do GitHub."
  (( $(df -Pk "$pasta" | awk 'NR==2 {print $4}') > tamanho * 3 / 1024 )) || parar "falta espaço no disco."

  echo "Baixando o Paraquedas ${tag#v} ($(( tamanho / 1000000 )) MB)…"
  curl -fL --proto '=https' --progress-bar -o "$TEMP/novo.zip" "https://github.com/$REPO/releases/download/$tag/Paraquedas.zip" || parar "o download falhou."

  echo "Conferindo…"
  [[ "sha256:$(shasum -a 256 "$TEMP/novo.zip" | cut -d' ' -f1)" == "$resumo" ]] || parar "o arquivo chegou diferente do publicado."
  ditto -x -k "$TEMP/novo.zip" "$TEMP/aberto" || parar "o pacote está danificado."
  local novo="$TEMP/aberto/Paraquedas.app"
  codesign --verify --strict --deep -R="$ASSINATURA" "$novo" 2>/dev/null || parar "a assinatura não é a do Paraquedas."
  [[ "$(plutil -extract CFBundleShortVersionString raw "$novo/Contents/Info.plist")" == "${tag#v}" ]] || parar "o pacote traz outra versão."

  if [[ -e "$app" ]]; then
    # Fecha só a cópia desta pasta, com o pedido normal de encerrar.
    pkill -TERM -f "^$app/Contents/MacOS/Piloto" 2>/dev/null && sleep 2 || true
    mv "$app" "$TEMP/anterior.app"
  fi
  mv "$novo" "$app" || parar "não consegui pôr o app em $pasta."

  echo "Pronto: Paraquedas ${tag#v} em $app"
  if [[ -n "${PARAQUEDAS_NAO_ABRIR:-}" ]]; then return; fi

  # -n: sempre a cópia nova; ela encerra a que estiver aberta. A variável pede a tela de permissões mesmo se já estiver tudo liberado.
  local i vivo=""
  open -n --env PARAQUEDAS_MOSTRAR=1 "$app" || true
  for i in 1 2 3 4 5 6 7 8 9 10; do sleep 1; if (( i >= 4 )) && pgrep -f "^$app/Contents/MacOS/Piloto" >/dev/null; then vivo=1; break; fi; done
  if [[ -z "$vivo" ]]; then
    echo "Instalei, mas o app não ficou aberto. Abra por aqui: $app" >&2
    echo "Se fechar de novo, o motivo costuma estar em Ajustes do Sistema > Privacidade e Segurança, ou numa regra da empresa que administra este Mac." >&2
    exit 1
  fi
  echo "Está aberto. Na janela do Paraquedas, clique em Permitir tudo. Ele também fica na barra de menus, no alto da tela."
  local outra; outra="$(mdfind "kMDItemCFBundleIdentifier == 'local.piloto.macos'" 2>/dev/null | grep -vxF "$app" || true)"
  if [[ -n "$outra" ]]; then echo "Há outra cópia do Paraquedas neste Mac. Para não abrir a antiga por engano, apague:"; echo "$outra"; fi
}

# Só roda se o arquivo chegou inteiro.
principal
