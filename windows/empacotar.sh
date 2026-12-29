#!/bin/zsh
# Monta o zip de Windows neste Mac, em build/windows. Compila, mas não prova que roda: isso só num Windows.
# Precisa do kit .NET 9 em build/dotnet (ou "dotnet" no PATH) e do modelo em Modelos/whisper.
set -e -o pipefail
cd "${0:A:h}/.."; B=$PWD/build; O=$B/windows; M=ggml-small-q5_1.bin; SHA=ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb
if [[ -x $B/dotnet/dotnet ]]; then D=$B/dotnet/dotnet; export DOTNET_ROOT=$B/dotnet DOTNET_CLI_HOME=$B/dotnet-casa NUGET_PACKAGES=$B/dotnet-pacotes; else D=dotnet; fi
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
[[ -f Modelos/whisper/$M ]] || { mkdir -p Modelos/whisper; curl -fL -o Modelos/whisper/$M https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$M; }
[[ "$(shasum -a 256 Modelos/whisper/$M | cut -d' ' -f1)" == $SHA ]] || { echo "modelo diferente do esperado"; exit 1; }
rm -rf $O windows/Paraquedas/obj windows/Paraquedas/bin; mkdir -p $O  # sem sobra de testar.sh
$D publish windows/Paraquedas -c Release -p:EnableWindowsTargeting=true "-p:PathMap=$PWD=/_" -p:EnableSourceLink=false -o $O/Paraquedas -v q  # PathMap: sem o caminho deste Mac no app
rm -rf $O/Paraquedas/runtimes/win-(arm64|x86)(N); mkdir $O/Paraquedas/Modelo; cp -c Modelos/whisper/$M $O/Paraquedas/Modelo/; cp windows/LEIA-ME.txt windows/LICENCAS.txt $O/Paraquedas/
(cd $O && zip -qrX -1 Paraquedas-Windows.zip Paraquedas); du -h $O/Paraquedas-Windows.zip
