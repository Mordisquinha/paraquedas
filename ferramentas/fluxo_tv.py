#!/usr/bin/env python3
"""Gera o ajudante da prévia da Fire TV. Usa a mesma captura de foto.py.
python3 ferramentas/fluxo_tv.py saida.dex

    public class FluxoTV {
        public static void main(String[] args) throws Exception {
            Rect area = new Rect();
            ByteArrayOutputStream jpg = new ByteArrayOutputStream();
            DataOutputStream out = new DataOutputStream(System.out);
            while (System.in.read() == 1) {
                Bitmap b = SurfaceControl.screenshot(area, 480, 270, 0);
                jpg.reset();
                b.compress(Bitmap.CompressFormat.JPEG, 75, jpg);
                b.recycle();
                out.writeInt(jpg.size());
                jpg.writeTo(out);
                out.flush();
            }
        }
    }

Só produz outro quadro quando o Mac pede. Fechar o canal encerra o laço.
"""
from dex import montar
import sys

EU, RECT, TELA, BMP, JPG = ("LFluxoTV;", "Landroid/graphics/Rect;", "Landroid/view/SurfaceControl;",
                           "Landroid/graphics/Bitmap;", "Landroid/graphics/Bitmap$CompressFormat;")
SIS, OBJ, ARGS = "Ljava/lang/System;", "Ljava/lang/Object;", "[Ljava/lang/String;"
ENT, PRINT, FLUXO, DADOS, BUF = ["Ljava/io/" + nome + ";" for nome in
                                ("InputStream", "PrintStream", "OutputStream", "DataOutputStream", "ByteArrayOutputStream")]
TIPOS = [EU, RECT, TELA, BMP, JPG, SIS, OBJ, ARGS, ENT, PRINT, FLUXO, DADOS, BUF, "V", "I", "Z"]
CAMPOS = [(SIS, "in", ENT), (SIS, "out", PRINT), (JPG, "JPEG", JPG)]
METODOS = [(RECT, "<init>", ("V", ())), (BUF, "<init>", ("V", ())), (DADOS, "<init>", ("V", (FLUXO,))),
           (ENT, "read", ("I", ())), (TELA, "screenshot", (BMP, (RECT, "I", "I", "I"))),
           (BUF, "reset", ("V", ())), (BMP, "compress", ("Z", (JPG, "I", FLUXO))), (BMP, "recycle", ("V", ())),
           (BUF, "size", ("I", ())), (DADOS, "writeInt", ("V", ("I",))), (BUF, "writeTo", ("V", (FLUXO,))),
           (DADOS, "flush", ("V", ())), (EU, "main", ("V", (ARGS,)))]

def escrever(S, T, C, chama):
    def novo(r, classe, *args):
        return [0x22 | r << 8, T[classe]] + chama(0x70, (classe, "<init>"), r, *args)
    def virtual(classe, nome, *args):
        return chama(0x6E, (classe, nome), *args)
    # v0..v3 = área, largura, altura, rotação. v4..v7 = JPEG, saída, entrada, sinal.
    codigo = (novo(0, RECT) + [0x113, 480, 0x213, 270, 0x312] + novo(4, BUF)
              + [0x862, C["out"]] + novo(5, DADOS, 8) + [0x662, C["in"], 0x1712])
    inicio = len(codigo)
    codigo += virtual(ENT, "read", 6) + [0x80A]
    saida = len(codigo)
    codigo += [0x7833, 0]  # if-ne v8, v7, fim
    codigo += chama(0x71, (TELA, "screenshot"), 0, 1, 2, 3) + [0x80C]
    codigo += virtual(BUF, "reset", 4) + [0x962, C["JPEG"], 0xA13, 75]
    codigo += virtual(BMP, "compress", 8, 9, 10, 4) + virtual(BMP, "recycle", 8)
    codigo += virtual(BUF, "size", 4) + [0x80A] + virtual(DADOS, "writeInt", 5, 8)
    codigo += virtual(BUF, "writeTo", 4, 5) + virtual(DADOS, "flush", 5)
    codigo += [0x28 | ((inicio - len(codigo)) & 255) << 8]
    codigo[saida + 1] = len(codigo) - saida
    return codigo + [0x0E]

with open(sys.argv[1], "wb") as arquivo:
    arquivo.write(montar(EU, TIPOS, CAMPOS, METODOS, escrever, regs=12, saem=4))
