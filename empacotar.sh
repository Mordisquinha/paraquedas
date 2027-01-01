#!/bin/zsh
# Monta e assina em build/novo; build/Paraquedas.app só é trocado se tudo deu certo.
# O certificado "Piloto Local" mantém a mesma identidade entre versões, para o macOS não esquecer as permissões.
# SO_MONTAR=1 deixa a versão em build/novo, sem trocar.
set -e -o pipefail
[[ $# -eq 0 ]] || { echo "sem argumentos: SO_MONTAR=1 só monta; sem isso, troca build/Paraquedas.app"; exit 1; }
cd "${0:A:h}"; rm -f .build/release/piloto; swift build -c release 2>&1 | grep -E "error|Build"; [[ -x .build/release/piloto ]]
B=build/novo/Paraquedas.app; A=$B/Contents; rm -rf build/novo; mkdir -p $A/MacOS $A/Resources
cp .build/release/piloto $A/MacOS/Piloto; cp -R extensao $A/Resources/; cp Recursos/*.md Recursos/Paraquedas.icns Recursos/dados.html Recursos/LICENCA-FRAUNCES.txt $A/Resources/; cp Sources/AirCore/LICENSE $A/Resources/LICENCA-AIRCONTROL.txt
# A voz Santa não cabe no git (312 MB). Sem ela o app funciona, com a voz do macOS.
if [[ -f Modelos/voz/vocab_index.json ]]; then cp -Rc Modelos/voz $A/Resources/voz; cp Recursos/LICENCA-*.txt $A/Resources/voz/; else echo "AVISO: sem Modelos/voz; rode ./baixar-voz.sh"; fi
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.piloto.macos</string><key>CFBundleName</key><string>Paraquedas</string><key>CFBundleDisplayName</key><string>Paraquedas</string><key>CFBundleIconFile</key><string>Paraquedas</string>
<key>CFBundleExecutable</key><string>Piloto</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>${VERSAO:-0.44}</string>
<key>LSMinimumSystemVersion</key><string>26.0</string><key>LSUIElement</key><true/>
<key>NSCameraUsageDescription</key><string>Quando você diz algo como “olha isso”, o Paraquedas abre a câmera, olha enquanto responde, fecha e guarda no Histórico as imagens que usou. Com o Controle por gestos ou os corvos ligados, ela lê as suas mãos só neste Mac e não guarda nada.</string><key>NSMicrophoneUsageDescription</key><string>O Paraquedas transcreve sua voz neste Mac para saber quando você fala com ele e guarda falas e áudio no Histórico, só neste Mac. Dá para desligar no menu.</string>
<key>NSDesktopFolderUsageDescription</key><string>Para trabalhar nos arquivos e projetos da Mesa quando você pedir.</string><key>NSDocumentsFolderUsageDescription</key><string>Para trabalhar nos arquivos e projetos de Documentos quando você pedir.</string><key>NSDownloadsFolderUsageDescription</key><string>Para usar os arquivos de Downloads quando você pedir.</string>
<key>NSLocalNetworkUsageDescription</key><string>Para achar e controlar a sua TV, e avisar quando houver uma num Wi-Fi novo.</string><key>NSBonjourServices</key><array><string>_amzn-wplay._tcp</string><string>_googlecast._tcp</string><string>_androidtvremote2._tcp</string><string>_airplay._tcp</string><string>_philipstv_s_rpc._tcp</string><string>_philipstv_rpc._tcp</string><string>_viziocast._tcp</string></array>
<key>NSAppleEventsUsageDescription</key><string>Para mandar, pelo app Mail, o e-mail que acorda o seu agente pessoal. Só se você ligar essa função.</string><key>NSSpeechRecognitionUsageDescription</key><string>A transcrição acontece neste Mac.</string>
<key>NSAudioCaptureUsageDescription</key><string>O Paraquedas separa a sua voz do som do Mac e, com o Histórico ligado, grava e transcreve os participantes das ligações, só neste Mac.</string></dict></plist>
P
codesign --force --sign "Piloto Local" --identifier local.piloto.macos $B && codesign --verify --strict $B
[[ -n "$SO_MONTAR" ]] && { echo "montado: $B"; exit 0; }
rm -rf build/Paraquedas.app; mv $B build/Paraquedas.app; rmdir build/novo; echo "pronto: build/Paraquedas.app"
