#!/bin/sh
# mkdisc.sh OUT.imd [FILES...]: copy of the CP/M 2.2F system disc (test/sys.imd) with BBCBASIC.COM and FILES
set -e
out=$1; shift
cp test/sys.imd "$out"
chmod 644 "$out"
cpmdw rm "$out" 0:BASIC.COM 0:MOVCPM.COM 0:RELEASE.PRN 0:LIST.BAS 0:TURNKEY.COM 0:SYSGEN.COM --force >/dev/null
cpmdw put "$out" build/BBCBASIC.COM build/BBCLITE.COM "$@" 0: >/dev/null
