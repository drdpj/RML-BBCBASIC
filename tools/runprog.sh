#!/bin/sh
# runprog.sh PROG.TXT OUTDIR SECONDS [extra mame480z args]: boot, start BASIC, *EXEC the program, snapshot at the end
set -e
p=$1; o=$2; t=$3; shift 3
cd "$(dirname "$0")/.."
img=test/$(basename "$o").imd
tools/mkdisc.sh "$img" "$p"
n=$(basename "$p")
timeout 600 python3 tools/mame480z.py "$img" "test/$o" --seconds "$t" --type "${BAS:-bbcbasic}\n" --at 13 --type "*EXEC $n\n" --at 28 --snap "$(echo "$t - 0.5" | bc)" "$@" 2>&1 | grep -v png || true
ls test/$o/snap/rm480z/*.png | tail -1
