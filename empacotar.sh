#!/bin/zsh
# Monta build/Piloto.app com assinatura local.
set -e -o pipefail
cd "${0:A:h}"; rm -f .build/release/piloto; swift build -c release 2>&1 | grep -E "error|Build"; [[ -x .build/release/piloto ]]
A=build/Piloto.app/Contents; rm -rf build/Piloto.app; mkdir -p $A/MacOS $A/Resources
cp .build/release/piloto $A/MacOS/Piloto; cp Recursos/*.md $A/Resources/
cat > $A/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.piloto.macos</string><key>CFBundleName</key><string>Piloto</string>
<key>CFBundleExecutable</key><string>Piloto</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>0.3</string>
<key>LSMinimumSystemVersion</key><string>26.0</string><key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>O Piloto transcreve sua voz neste Mac para saber quando você fala com ele.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>A transcrição acontece neste Mac.</string>
<key>NSAudioCaptureUsageDescription</key><string>O Piloto mede só o volume da chamada para saber quando outra pessoa falou. Não grava nem transcreve.</string></dict></plist>
P
codesign --force --sign - build/Piloto.app && codesign --verify --strict build/Piloto.app && echo "pronto: build/Piloto.app"
