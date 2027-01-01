#!/usr/bin/env python3
"""Monta um .dex de uma classe só, com um `main`, sem precisar do kit do Android. Usado por teclado.py e foto.py."""
import hashlib, struct, zlib

def montar(EU, tipos_, campos_, metodos_, escrever, regs, saem, textos_fixos=()):
    """`escrever(S, T, C, chama)` devolve o código do main; S, T e C dão o número de cada texto, tipo e campo."""
    OBJ = "Ljava/lang/Object;"
    curta = lambda p: "".join("L" if t[0] in "L[" else t for t in (p[0],) + p[1])
    protos = {m[2] for m in metodos_}
    strs = sorted(set(tipos_) | {c[1] for c in campos_} | {m[1] for m in metodos_} | {curta(p) for p in protos} | set(textos_fixos))
    S = {s: i for i, s in enumerate(strs)}
    tipos = sorted(tipos_, key=S.get); T = {t: i for i, t in enumerate(tipos)}
    protos = sorted(protos, key=lambda p: (T[p[0]], [T[x] for x in p[1]])); P = {p: i for i, p in enumerate(protos)}
    campos = sorted(campos_, key=lambda c: (T[c[0]], S[c[1]])); C = {c[1]: i for i, c in enumerate(campos)}
    metodos = sorted(metodos_, key=lambda m: (T[m[0]], S[m[1]], P[m[2]])); M = {(m[0], m[1]): i for i, m in enumerate(metodos)}

    chama = lambda op, m, *r: [op | len(r) << 12, M[m], sum(x << 4 * i for i, x in enumerate(r))]
    codigo = escrever(S, T, C, chama)

    def uleb(n):
        b = b""
        while n > 127: b, n = b + bytes([n & 127 | 128]), n >> 7
        return b + bytes([n])

    n = [len(strs), len(tipos), len(protos), len(campos), len(metodos), 1]
    off, p = [], 0x70
    for q, t in zip(n, (4, 4, 12, 8, 8, 32)): off.append(p); p += q * t
    base, dados = p, b""
    def por(b, alinha=1):
        nonlocal dados
        while (base + len(dados)) % alinha: dados += b"\0"
        o = base + len(dados); dados += b; return o
    cod = por(struct.pack("<HHHHII", regs, 1, saem, 0, 0, len(codigo)) + struct.pack(f"<{len(codigo)}H", *codigo), 4)
    listas = {a: por(struct.pack("<I", len(a)) + b"".join(struct.pack("<H", T[x]) for x in a), 4) for a in dict.fromkeys(q[1] for q in protos if q[1])}
    textos = [por(uleb(len(s)) + s.encode() + b"\0") for s in strs]
    classe = por(uleb(0) + uleb(0) + uleb(1) + uleb(0) + uleb(M[(EU, "main")]) + uleb(9) + uleb(cod))
    mapa = por(b"", 4)
    itens = [(0, 1, 0)] + [(i + 1, q, o) for i, (q, o) in enumerate(zip(n, off))] + [(0x2001, 1, cod), (0x1001, len(listas), min(listas.values())), (0x2002, len(textos), textos[0]), (0x2000, 1, classe), (0x1000, 1, mapa)]
    por(struct.pack("<I", len(itens)) + b"".join(struct.pack("<HHII", t, 0, q, o) for t, q, o in itens))
    ids = (b"".join(struct.pack("<I", o) for o in textos) + b"".join(struct.pack("<I", S[t]) for t in tipos)
           + b"".join(struct.pack("<III", S[curta(q)], T[q[0]], listas.get(q[1], 0)) for q in protos) + b"".join(struct.pack("<HHI", T[c[0]], T[c[2]], S[c[1]]) for c in campos)
           + b"".join(struct.pack("<HHI", T[m[0]], P[m[2]], S[m[1]]) for m in metodos) + struct.pack("<8I", T[EU], 1, T[OBJ], 0, 0xFFFFFFFF, 0, classe, 0))
    tam = base + len(dados)
    resto = struct.pack("<6I", tam, 0x70, 0x12345678, 0, 0, mapa) + b"".join(struct.pack("<II", q, o) for q, o in zip(n, off)) + struct.pack("<II", len(dados), base) + ids + dados
    resto = hashlib.sha1(resto).digest() + resto
    return (b"dex\n035\0" + struct.pack("<I", zlib.adler32(resto)) + resto)
