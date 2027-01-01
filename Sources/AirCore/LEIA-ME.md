# Motor de gestos do AirControl

Parte do [AirControl](https://github.com/Jishan97/aircontrol), de Jishan Shaikh, licença MIT (em `LICENSE`).
Copiado da revisão `e7a7af86149a5d12dba116aed6ed8be2aadb6663`.

O que mudou aqui:

- Só vieram os arquivos do motor: captura, leitura da mão, filtro, gestos e ponteiro. Janelas, ditado e atualizações do AirControl ficaram de fora.
- `CameraCaptureService.stopAndWait()` é nosso: espera a câmera ficar livre antes de entregá-la a outra parte do app.
- `MouseHandEngine` só trava com o punho inteiro: apontar com o indicador apenas pausa. `setStillnessRadius` recebe o tremor medido na calibragem.
- `HandCalibration` perdeu a gravação em disco; a nossa está em `Sources/piloto/Calibragem.swift`, que também mede tremor e alcance.
- `CursorController` perdeu a busca por apps de ditado.
- `TargetElementHighlight` saiu de `AccessibilityContextReader.swift` para um arquivo próprio.

A ligação com o Paraquedas está em `Sources/piloto/Gestos.swift`.
