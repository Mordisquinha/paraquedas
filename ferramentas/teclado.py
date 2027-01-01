#!/usr/bin/env python3
"""Gera o ajudante de teclas da Fire TV (um .dex de 1 KB), sem precisar do kit do Android.

Cada `input keyevent` abre um programa novo na TV e leva cerca de 1 s. Este fica aberto e chama
o mesmo código do sistema para cada linha que recebe. Fecha sozinho quando a conexão cai. Em Java, seria:

    public class Paraquedas {
        public static void main(String[] a) {
            BufferedReader r = new BufferedReader(new InputStreamReader(System.in));
            for (String s; (s = r.readLine()) != null; ) {
                com.android.commands.input.Input.main(s.split(" "));
                System.out.println(s);
            }
        }
    }

Uso: teclado.py saida.dex   (o app leva o resultado em base64, em Sources/Nucleo/Televisao.swift)
"""
import sys
from dex import montar

EU, LEITOR, ENTRADA, CONV, SAIDA, READER, OBJ, TXT, SIS, INPUT, V, TXTS = (
    "LParaquedas;", "Ljava/io/BufferedReader;", "Ljava/io/InputStream;", "Ljava/io/InputStreamReader;", "Ljava/io/PrintStream;",
    "Ljava/io/Reader;", "Ljava/lang/Object;", "Ljava/lang/String;", "Ljava/lang/System;", "Lcom/android/commands/input/Input;", "V", "[Ljava/lang/String;")
TIPOS = [EU, LEITOR, ENTRADA, CONV, SAIDA, READER, OBJ, TXT, SIS, INPUT, V, TXTS]
CAMPOS = [(SIS, "in", ENTRADA), (SIS, "out", SAIDA)]
METODOS = [(LEITOR, "<init>", (V, (READER,))), (LEITOR, "readLine", (TXT, ())), (CONV, "<init>", (V, (ENTRADA,))), (SAIDA, "println", (V, (TXT,))),
           (TXT, "split", (TXTS, (TXT,))), (INPUT, "main", (V, (TXTS,))), (EU, "main", (V, (TXTS,)))]

def escrever(S, T, C, chama):
    return ([0x62 | 1 << 8, C["in"], 0x22 | 2 << 8, T[CONV]] + chama(0x70, (CONV, "<init>"), 2, 1) + [0x22, T[LEITOR]] + chama(0x70, (LEITOR, "<init>"), 0, 2)
            + [0x1A | 3 << 8, S[" "]] + chama(0x6E, (LEITOR, "readLine"), 0) + [0x0C | 1 << 8, 0x38 | 1 << 8, 15] + chama(0x6E, (TXT, "split"), 1, 3) + [0x0C | 2 << 8]
            + chama(0x71, (INPUT, "main"), 2) + [0x62 | 2 << 8, C["out"]] + chama(0x6E, (SAIDA, "println"), 2, 1) + [0x28 | (-18 & 255) << 8, 0x0E])

open(sys.argv[1], "wb").write(montar(EU, TIPOS, CAMPOS, METODOS, escrever, regs=5, saem=2, textos_fixos=[" "]))
