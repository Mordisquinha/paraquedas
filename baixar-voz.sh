#!/bin/zsh
# Baixa a voz Santa (312 MB, Apache 2.0) para Modelos/voz e confere cada arquivo. O que já está certo não baixa de novo.
set -e; cd "${0:A:h}"; mkdir -p Modelos/voz; cd Modelos/voz
U=https://huggingface.co/aufklarer/Kokoro-82M-CoreML/resolve/d21aa979562ed8c0f4ff6b9e64807cef8e7a38e4
while read -r soma arq origem; do
  [[ -f $arq && $(shasum -a 256 $arq | cut -d' ' -f1) == $soma ]] && continue
  mkdir -p ${arq:h}; curl -fL --retry 3 -o $arq.parte "$U/${origem:-$arq}"
  [[ $(shasum -a 256 $arq.parte | cut -d' ' -f1) == $soma ]] || { rm -f $arq.parte; echo "arquivo diferente do esperado: $arq"; exit 1; }
  mv $arq.parte $arq
done <<'L'
44b885fee34be42cbdfa9dc5b187aa5e5025e08f87f953902f7c725c83411f23 kokoro_5s.mlmodelc/analytics/coremldata.bin
30ddb81e4ad4808035f7e37a6e9c6bbaf64720769de074ea732a99c26bb2b37e kokoro_5s.mlmodelc/coremldata.bin
da18c50b27bdb712c23ea5d1eee42b91c34528f1ace21749872c176f3b834c2f kokoro_5s.mlmodelc/model.mil
f74a5ee806a3a3111a86c7ac56268c6689f13c5761471307937281f5a23ee84f kokoro_5s.mlmodelc/weights/weight.bin
926f02d81007834c95536dc92a911d08ab5f60fb3af8784a9c80fe96b0ee8869 pm_santa.json voices/pm_santa.json
433690ab1da1256639c00179e7961a9e9f50ec91077a9c0877107c14e04fb989 vocab_index.json
L
echo "voz pronta em Modelos/voz"
