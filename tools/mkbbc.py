#!/usr/bin/env python3
"""mkbbc.py OUTDIR DEMO.TXT...: tokenise BBC BASIC text files into .BBC program files.

There is no tokeniser outside BBC BASIC itself, so this boots the system disc (test/sys.imd) in MAME, starts
build/BBCBASIC.COM, *EXECs a script that types each program in (without its NEW, '*EXEC' and RUN lines) and
SAVEs it, then reads the .BBC files back off the disc MAME wrote (after tools/imdfix.py).
"""
import os, subprocess, sys, tempfile, shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def main(outdir, files):
    out = Path(outdir)
    out.mkdir(parents=True, exist_ok=True)
    lines = []
    names = []
    for f in files:
        name = Path(f).stem.upper()[:8]
        names.append(name)
        lines.append('NEW')
        for l in Path(f).read_text().replace('\r', '').split('\n'):
            s = l.strip()
            if not s or s in ('NEW', 'RUN') or s.split(None, 1)[-1] == '*EXEC' and s.split()[0].isdigit():
                continue
            lines.append(l)
        lines.append(f'SAVE "{name}"')
    lines.append('*DIR')
    work = Path(tempfile.mkdtemp(prefix='mkbbc', dir=os.environ.get('TMPDIR')))
    script = work / 'MK.TXT'
    script.write_bytes(('\r\n'.join(lines) + '\r\n').encode())
    img = work / 'mk.imd'
    subprocess.run([str(ROOT / 'tools/mkdisc.sh'), str(img), str(script)], check=True, cwd=ROOT)
    secs = 40 + len(lines) // 2
    subprocess.run([sys.executable, str(ROOT / 'tools/mame480z.py'), str(img), str(work / 'run'),
                    '--seconds', str(secs), '--type', 'bbcbasic\\n', '--at', '13',
                    '--type', '*EXEC MK.TXT\\n', '--at', '28', '--snap', str(secs - 1)],
                   check=True, cwd=ROOT, capture_output=True)
    fixed = work / 'fixed.imd'
    subprocess.run([sys.executable, str(ROOT / 'tools/imdfix.py'), str(work / 'run/a.imd'), str(fixed)], check=True)
    get = work / 'get'
    get.mkdir()
    for n in names:
        subprocess.run(['cpmdw', 'get', str(fixed), f'0:{n}.BBC', str(get)], check=True, capture_output=True)
        src = get / f'{n.lower()}.bbc'
        data = src.read_bytes()
        end = 0                                 # lines: length byte, line number, tokens, CR;
        while data[end] != 0:                   # the program ends with a zero length and FFFFh
            if data[end + data[end] - 1] != 13:
                raise SystemExit(f'{n}.BBC: bad line at {end}')
            end += data[end]
        if data[end:end + 3] != b'\x00\xff\xff':
            raise SystemExit(f'{n}.BBC: no end marker')
        (out / f'{n}.BBC').write_bytes(data[:end + 3])
        print(f'{n}.BBC {end + 3} bytes')
    shutil.rmtree(work)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:])
