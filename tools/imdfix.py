#!/usr/bin/env python3
"""imdfix.py IN.IMD OUT.IMD: undo MAME's double-stepping of a 40-track 480Z disc.

MAME's rm480z writes a 40-track image back as 80 tracks with every odd cylinder empty. This drops the empty
track records and halves the cylinder numbers, so cpmdw can read the image again.
"""
import sys

def main(src, dst):
    d = open(src, 'rb').read()
    i = d.index(0x1A) + 1
    out = bytearray(d[:i])
    recs = []
    while i < len(d):
        start = i
        mode, cyl, head, ns, sz = d[i:i + 5]
        i += 5 + ns
        if head & 0x80:
            i += ns
        if head & 0x40:
            i += ns
        size = 128 << sz
        for _ in range(ns):
            t = d[i]
            i += 1
            if t in (1, 3, 5, 7):
                i += size
            elif t:
                i += 1
        recs.append((cyl, ns, bytearray(d[start:i])))
    doubled = any(c > 0 and c % 2 == 1 and ns == 0 for c, ns, _ in recs) and max(c for c, _, _ in recs) >= 50
    for cyl, ns, rec in recs:
        if doubled:
            if ns == 0 and cyl % 2 == 1:
                continue
            rec[1] = cyl // 2
        out += rec
    open(dst, 'wb').write(out)

if __name__ == '__main__':
    main(*sys.argv[1:3])
