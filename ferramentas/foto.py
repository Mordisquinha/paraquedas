#!/usr/bin/env python3
"""Gera o ajudante que fotografa a tela da Fire TV (um .dex de 1 KB).

`screencap -p` leva 1,6 s só para comprimir e manda 1,5 MB; pelo Wi-Fi de um Fire TV são 6 s. Este pede a
tela já reduzida ao sistema e manda em JPEG, com um décimo do tamanho. Em Java, seria:

    public class Foto {
        public static void main(String[] a) {
            SurfaceControl.screenshot(new Rect(), Integer.parseInt(a[0]), Integer.parseInt(a[1]), 0)
                .compress(Bitmap.CompressFormat.JPEG, 80, System.out);
        }
    }

Essa chamada existe no Android 9 ao 11. Nos outros, o app volta ao `screencap -p`.
Uso: foto.py saida.dex   (o app leva o resultado em base64, em Sources/Nucleo/Televisao.swift)
"""
import sys
from dex import montar

EU, RECT, TELA, BMP, JPG, SIS, SAIDA, FLUXO, INT, TXT, OBJ, TXTS = (
    "LFoto;", "Landroid/graphics/Rect;", "Landroid/view/SurfaceControl;", "Landroid/graphics/Bitmap;", "Landroid/graphics/Bitmap$CompressFormat;", "Ljava/lang/System;",
    "Ljava/io/PrintStream;", "Ljava/io/OutputStream;", "Ljava/lang/Integer;", "Ljava/lang/String;", "Ljava/lang/Object;", "[Ljava/lang/String;")
TIPOS = [EU, RECT, TELA, BMP, JPG, SIS, SAIDA, FLUXO, INT, TXT, OBJ, TXTS, "V", "I", "Z"]
CAMPOS = [(SIS, "out", SAIDA), (JPG, "JPEG", JPG)]
METODOS = [(RECT, "<init>", ("V", ())), (INT, "parseInt", ("I", (TXT,))), (TELA, "screenshot", (BMP, (RECT, "I", "I", "I"))),
           (BMP, "compress", ("Z", (JPG, "I", FLUXO))), (SAIDA, "flush", ("V", ())), (EU, "main", ("V", (TXTS,)))]

def escrever(S, T, C, chama):
    numero = lambda r, i: [0x12 | 4 << 8 | i << 12, 0x46 | r << 8, 4 << 8 | 5] + chama(0x71, (INT, "parseInt"), r) + [0x0A | r << 8]
    return ([0x22, T[RECT]] + chama(0x70, (RECT, "<init>"), 0) + numero(1, 0) + numero(2, 1) + [0x12 | 3 << 8]
            + chama(0x71, (TELA, "screenshot"), 0, 1, 2, 3) + [0x0C, 0x62 | 1 << 8, C["JPEG"], 0x13 | 2 << 8, 80, 0x62 | 3 << 8, C["out"]]
            + chama(0x6E, (BMP, "compress"), 0, 1, 2, 3) + chama(0x6E, (SAIDA, "flush"), 3) + [0x0E])

open(sys.argv[1], "wb").write(montar(EU, TIPOS, CAMPOS, METODOS, escrever, regs=6, saem=4))
