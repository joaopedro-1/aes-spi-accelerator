#!/usr/bin/env python3
"""Modelo de referencia do AES engine (semana 6).

AES-128 em Python puro (FIPS-197) + os 6 modos da secao 8.2 do Block Guide.
Gera tb/vectors/aes_top.hex para o tb_minisoc_aes_top: 1, 2 e 256 blocos em cada
modo, cifra e decifra. Uso (da raiz do repo): python3 tb/ref/aes_ref.py

Formato (uma palavra de 128 bits por linha, em hex, lido com $readmemh):
  cabecalho {modo[7:0], decrypt[7:0], n_blocos[15:0], 96'b0}
  chave, IV, {64'b0, contador}
  n blocos de entrada, n blocos esperados
  ... proximo caso ...; o arquivo termina com uma linha de zeros (n_blocos = 0)
"""
import random

SBOX = [0] * 256
INV_SBOX = [0] * 256


def _gf_mul(a, b):
    r = 0
    while b:
        if b & 1:
            r ^= a
        a = ((a << 1) ^ 0x11B) & 0xFF if a & 0x80 else a << 1
        b >>= 1
    return r


def _build_sbox():
    for x in range(256):
        inv = next((y for y in range(1, 256) if _gf_mul(x, y) == 1), 0) if x else 0
        s = inv
        for i in range(1, 5):
            s ^= ((inv << i) | (inv >> (8 - i))) & 0xFF
        SBOX[x] = s ^ 0x63
        INV_SBOX[SBOX[x]] = x


_build_sbox()


def key_expansion(key):
    w = [list(key[4 * i:4 * i + 4]) for i in range(4)]
    rcon = 1
    for i in range(4, 44):
        t = list(w[i - 1])
        if i % 4 == 0:
            t = [SBOX[b] for b in t[1:] + t[:1]]
            t[0] ^= rcon
            rcon = _gf_mul(rcon, 2)
        w.append([a ^ b for a, b in zip(w[i - 4], t)])
    return [sum(w[4 * r:4 * r + 4], []) for r in range(11)]


def _shift(s, inv=False):
    # estado em ordem de coluna: byte n = s[r][c], r = n % 4, c = n // 4
    d = -1 if inv else 1
    return [s[4 * ((c + d * r) % 4) + r] for c in range(4) for r in range(4)]


def _mix(s, m):
    out = []
    for c in range(4):
        col = s[4 * c:4 * c + 4]
        for r in range(4):
            out.append(_gf_mul(col[0], m[r][0]) ^ _gf_mul(col[1], m[r][1]) ^
                       _gf_mul(col[2], m[r][2]) ^ _gf_mul(col[3], m[r][3]))
    return out


MIX = [[2, 3, 1, 1], [1, 2, 3, 1], [1, 1, 2, 3], [3, 1, 1, 2]]
INV_MIX = [[14, 11, 13, 9], [9, 14, 11, 13], [13, 9, 14, 11], [11, 13, 9, 14]]


def encrypt(key, blk):
    rk = key_expansion(key)
    s = [a ^ b for a, b in zip(blk, rk[0])]
    for r in range(1, 11):
        s = _shift([SBOX[b] for b in s])
        if r < 10:
            s = _mix(s, MIX)
        s = [a ^ b for a, b in zip(s, rk[r])]
    return bytes(s)


def decrypt(key, blk):
    rk = key_expansion(key)
    s = [a ^ b for a, b in zip(blk, rk[10])]
    for r in range(9, -1, -1):
        s = [INV_SBOX[b] for b in _shift(s, inv=True)]
        s = [a ^ b for a, b in zip(s, rk[r])]
        if r > 0:
            s = _mix(s, INV_MIX)
    return bytes(s)


def xor(a, b):
    return bytes(x ^ y for x, y in zip(a, b))


ECB, CBC, PCBC, CFB, OFB, CTR = range(6)
NAMES = ["ECB", "CBC", "PCBC", "CFB", "OFB", "CTR"]


def engine(mode, dec, key, iv, ctr, blocks):
    """Mesmo comportamento do minisoc_aes_top (in-place, bloco a bloco)."""
    ch, out = iv, []
    for blk in blocks:
        if mode == ECB:
            res = decrypt(key, blk) if dec else encrypt(key, blk)
        elif mode in (CBC, PCBC):
            res = xor(decrypt(key, blk), ch) if dec else encrypt(key, xor(blk, ch))
            ch = (blk if dec else res) if mode == CBC else xor(blk, res)
        elif mode in (CFB, OFB):
            ks = encrypt(key, ch)
            res = xor(blk, ks)
            ch = ks if mode == OFB else (blk if dec else res)
        else:  # CTR: IV ^ {64'b0, contador}
            cb = xor(iv, bytes(8) + ctr.to_bytes(8, "big"))
            res = xor(blk, encrypt(key, cb))
            ctr = (ctr + 1) & (2 ** 64 - 1)
        out.append(res)
    return out


def _self_test():
    # FIPS-197 apendices B e C.1, NIST SP 800-38A F.2.1 (CBC) e F.5.1 (CTR)
    k = bytes.fromhex("2b7e151628aed2a6abf7158809cf4f3c")
    assert encrypt(k, bytes.fromhex("3243f6a8885a308d313198a2e0370734")).hex() == "3925841d02dc09fbdc118597196a0b32"
    k1 = bytes(range(16))
    ct = encrypt(k1, bytes.fromhex("00112233445566778899aabbccddeeff"))
    assert ct.hex() == "69c4e0d86a7b0430d8cdb78070b4c55a"
    assert decrypt(k1, ct).hex() == "00112233445566778899aabbccddeeff"
    pt = [bytes.fromhex("6bc1bee22e409f96e93d7e117393172a"), bytes.fromhex("ae2d8a571e03ac9c9eb76fac45af8e51")]
    assert engine(CBC, 0, k, bytes(range(16)), 0, pt)[1].hex() == "5086cb9b507219ee95db113a917678b2"
    iv = bytes.fromhex("f0f1f2f3f4f5f6f7") + bytes(8)
    assert engine(CTR, 0, k, iv, 0xf8f9fafbfcfdfeff, pt)[1].hex() == "9806f66b7970fdff8617187bb9fffdff"


def main():
    _self_test()
    rnd = random.Random(2026)
    rb = lambda: bytes(rnd.getrandbits(8) for _ in range(16))
    lines = []
    for mode in range(6):
        for dec in (0, 1):
            for n in (1, 2, 256):
                key, iv = rb(), rb()
                ctr = rnd.getrandbits(64) if mode == CTR else 0
                if n == 256 and mode == CTR:
                    ctr = 2 ** 64 - 100   # o contador passa por 2^64 - 1 e volta a 0
                blocks = [rb() for _ in range(n)]
                exp = engine(mode, dec, key, iv, ctr, blocks)
                lines.append(f"{mode:02x}{dec:02x}{n:04x}" + "0" * 24)
                lines += [key.hex(), iv.hex(), f"{ctr:032x}"]
                lines += [b.hex() for b in blocks + exp]
    lines.append("0" * 32)
    with open("tb/vectors/aes_top.hex", "w") as f:
        f.write("\n".join(lines) + "\n")
    print(f"tb/vectors/aes_top.hex: 36 casos, {len(lines)} linhas")


if __name__ == "__main__":
    main()
