#!/bin/zsh
# Testa neste Mac o que não depende do Windows. Com "claude", testa também os prompts com o Claude Code real.
set -e -o pipefail
cd "${0:A:h}"; B=$PWD/../build; T=$(mktemp -d); trap 'rm -rf $T' EXIT
if [[ -x $B/dotnet/dotnet ]]; then D=$B/dotnet/dotnet; export DOTNET_ROOT=$B/dotnet DOTNET_CLI_HOME=$B/dotnet-casa NUGET_PACKAGES=$B/dotnet-pacotes; else D=dotnet; fi
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 PARAQUEDAS_DADOS=$T/dados PARAQUEDAS_CLAUDE=${PARAQUEDAS_CLAUDE:-$(command -v claude || true)}
$D build Portatil -v q -o $T/portatil >/dev/null
# Sem prender ao processador, para o macOS conseguir carregar
$D build Paraquedas -c Release -t:Rebuild -p:EnableWindowsTargeting=true -p:PlatformTarget=AnyCPU -p:Platform=AnyCPU -o $T/app -v q >/dev/null
$D $T/portatil/Portatil.dll $T/app $1
