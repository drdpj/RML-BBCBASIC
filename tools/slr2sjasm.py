#!/usr/bin/env python3
"""Convert R.T. Russell's SLR Z80ASM modules (BBC BASIC Z80) into one sjasmplus source.

usage: slr2sjasm.py OUT.asm MODULE.Z80 [MODULE.Z80 | @ADDR]...

Each module is assembled in its own namespace: every symbol it defines is renamed
<module>_<name>, except GLOBAL symbols, which become G_<name>; EXTRN names refer to G_<name>.
'@ADDR' (hex) in the list starts a new ORG, like LINK's /p: option.
Word operators (AND OR GT ...) become C operators, character literals and strings become numbers.
"""
import re, sys
from pathlib import Path

REGS = {'A', 'B', 'C', 'D', 'E', 'H', 'L', 'I', 'R', 'AF', 'BC', 'DE', 'HL', 'SP', 'IX', 'IY',
        'IXH', 'IXL', 'IYH', 'IYL', 'NZ', 'Z', 'NC', 'PO', 'PE', 'P', 'M', "AF'"}
WORDOPS = {'AND': '&', 'OR': '|', 'XOR': '^', 'GT': '>', 'LT': '<', 'GE': '>=', 'LE': '<=',
           'EQ': '==', 'NE': '!=', 'SHL': '<<', 'SHR': '>>', 'NOT': '~', 'MOD': '%'}
DROP = {'TITLE', 'SUBTTL', 'ASEG', 'CSEG', 'DSEG', 'PAGE', 'EJECT', 'END', 'NAME'}

def split_line(line):
    """-> (label, mnemonic, operand text, comment) honouring quotes (and AF')."""
    s = line.rstrip('\n').rstrip('\x1a')
    # find comment start outside quotes
    i, q, n = 0, None, len(s)
    code = s
    while i < n:
        ch = s[i]
        if q:
            if ch == q:
                if i + 1 < n and s[i + 1] == q:
                    i += 2; continue
                q = None
        else:
            if ch == ';':
                code = s[:i]; break
            if ch in "'\"":
                # AF' is not a quote
                if ch == "'" and s[max(0, i - 2):i].upper() == 'AF':
                    i += 1; continue
                q = ch
        i += 1
    label = None
    m = re.match(r'^([A-Za-z_$?@.][\w$?@.]*):?', code) if code and not code[0].isspace() else None
    rest = code
    if m:
        label = m.group(1)
        rest = code[m.end():]
    rest = rest.strip()
    if not rest:
        return label, None, '', ''
    parts = rest.split(None, 1)
    mn = parts[0].upper()
    ops = parts[1].strip() if len(parts) > 1 else ''
    return label, mn, ops, ''

def tokenize(ops):
    """Yield tokens: ('str', text) ('id', name) ('num', value) ('op', text)."""
    toks, i, n = [], 0, len(ops)
    while i < n:
        ch = ops[i]
        if ch.isspace():
            toks.append(('ws', ch)); i += 1; continue
        if ch in "'\"":
            j, buf = i + 1, ''
            while j < n:
                if ops[j] == ch:
                    if j + 1 < n and ops[j + 1] == ch:
                        buf += ch; j += 2; continue
                    break
                buf += ops[j]; j += 1
            toks.append(('str', buf)); i = j + 1; continue
        m = re.match(r"[0-9][0-9A-Fa-f]*[HhBbOoQqDd]?", ops[i:])
        if m:
            t = m.group(0)
            u = t.upper()
            if u.endswith('H'): v = int(u[:-1], 16)
            elif re.fullmatch(r'[01]+B', u): v = int(u[:-1], 2)
            elif u.endswith(('O', 'Q')): v = int(u[:-1], 8)
            elif u.endswith('D') and re.fullmatch(r'[0-9]+D', u): v = int(u[:-1])
            else: v = int(u)
            toks.append(('num', v)); i += len(t); continue
        m = re.match(r"[A-Za-z_?@.][\w$?@.]*'?", ops[i:])
        if m:
            t = m.group(0)
            if t.endswith("'") and t.upper() != "AF'":
                t = t[:-1]
            toks.append(('id', t)); i += len(t); continue
        toks.append(('op', ch)); i += 1
    return toks

def convert(modules, out):
    lines = ['\tDEVICE\tNOSLOT64K']
    globals_ = set()
    parsed = []
    for m in modules:
        if m.upper() == '@ALIGN':
            parsed.append(('align', 0)); continue
        if m.startswith('@'):
            parsed.append(('org', int(m[1:], 16))); continue
        if m.endswith('.asm'):
            parsed.append(('raw', Path(m).resolve())); continue
        p = Path(m)
        mod = p.stem.upper()
        src = p.read_text(errors='replace').splitlines()
        defs, ext, gl = set(), set(), set()
        rows = []
        for ln in src:
            lab, mn, ops, _ = split_line(ln)
            rows.append((lab, mn, ops))
            if lab:
                defs.add(lab.upper())
            if mn == 'GLOBAL':
                for g in ops.split(','):
                    gl.add(g.strip().upper())
            if mn == 'EXTRN':
                for g in ops.split(','):
                    ext.add(g.strip().upper())
        parsed.append((mod, defs, ext | gl, rows))
    for item in parsed:
        if item[0] == 'raw':
            lines.append(f'; ---- sjasmplus source {item[1].name}')
            lines.append(f'\tINCLUDE\t"{item[1]}"'); continue
        if item[0] == 'align':
            lines.append('CODE_END:\n\tALIGN\t256'); continue
        if item[0] == 'org':
            lines.append(f'CODE_END:\n\tASSERT\t$ <= 0x{item[1]:04X}\n\tORG\t0x{item[1]:04X}'); continue
        mod, defs, ext, rows = item
        def sym(name):
            u = name.upper()
            if u in ext:
                return 'G_' + u
            if u in defs:
                return f'{mod}_{u}'
            return None
        lines.append(f'; ---- module {mod}')
        cond = []
        for lab, mn, ops in rows:
            out_lab = ''
            if lab:
                out_lab = sym(lab)
            if mn in ('GLOBAL', 'EXTRN'):
                mn = None
            if mn in DROP:
                mn = None
            if mn == 'IF':
                # only used for size checks: turn into ASSERT !(cond)
                cond.append(ops); mn = 'ASSERT_IF'
            if mn == 'ERROR' or mn == 'ENDIF':
                if mn == 'ENDIF': cond.pop()
                mn = None
            if mn is None:
                if out_lab:
                    lines.append(f'{out_lab}:')
                continue
            if mn == 'ASSERT_IF':
                mn, ops = 'ASSERT', '!(' + ops + ')'
            toks = tokenize(ops)
            res = []
            for kind, t in toks:
                if kind == 'ws':
                    res.append(' ')
                elif kind == 'str':
                    if mn in ('DEFM', 'DEFB'):
                        res.append(','.join(str(ord(c)) for c in t) if t else '')
                    elif len(t) == 1:
                        res.append(str(ord(t)))
                    else:
                        raise SystemExit(f'{mod}: string operand {t!r} in {mn} {ops}')
                elif kind == 'num':
                    res.append(str(t))
                elif kind == 'id':
                    s = sym(t)
                    if s:
                        res.append(s)
                    elif t.upper() in WORDOPS and mn not in ('INSTR',):
                        res.append(' ' + WORDOPS[t.upper()] + ' ')
                    elif t.upper() in REGS or t == '$':
                        res.append(t.upper())
                    else:
                        raise SystemExit(f'{mod}: unknown symbol {t} in {mn} {ops}')
                else:
                    res.append(t)
            o = ''.join(res).strip()
            if mn == 'DEFM':
                mn = 'DEFB'
            if mn == 'EQU':
                lines.append(f'{out_lab}\tEQU\t{o}')
                continue
            if mn == 'ASSERT':
                lines.append(f'\tASSERT\t{o}')
                continue
            lines.append(f'{out_lab + ":" if out_lab else ""}\t{mn}\t{o}')
    stem = Path(out).stem
    lines.append('FILE_END:')
    lines.append(f'\tIFDEF LITE\n\tSAVEBIN\t"{stem}-lite.com",0x100,FILE_END-0x100\n\tELSE')
    lines.append(f'\tSAVEBIN\t"{stem}.com",0x100,FILE_END-0x100\n\tENDIF')
    Path(out).write_text('\n'.join(lines) + '\n')



if __name__ == '__main__':
    convert(sys.argv[2:], sys.argv[1])
