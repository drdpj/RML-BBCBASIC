# BBC BASIC (Z80) for the RML LINK 480Z
#   build/BBCBASIC.COM  full version: teletext MODE 7 on the HRG, four-channel sound with envelopes
#   build/BBCLITE.COM   lite version: MODE 7 as 480Z text, a single-voice beeper, more room for programs
-include local.mk
SJASM ?= sjasmplus
UP    := src
B     := build

MODULES := src/DIST480.Z80 $(UP)/MAIN.Z80 $(UP)/EXEC.Z80 $(UP)/EVAL.Z80 $(UP)/ASMB.Z80 \
           $(UP)/MATH.Z80 src/RML.Z80 src/CMOS480.Z80 src/mos.asm @ALIGN $(UP)/DATA.Z80 src/mosbank.asm

all: $(B)/BBCBASIC.COM $(B)/BBCLITE.COM

$(B)/tables.inc $(B)/nibtab.inc: tools/mktables.py
	@mkdir -p $(B)
	python3 tools/mktables.py $(B)/tables.inc

$(B)/font.inc: tools/mkfont.py
	@mkdir -p $(B)
	python3 tools/mkfont.py $@

$(B)/bbc480z.asm: tools/slr2sjasm.py $(filter-out @ALIGN,$(MODULES))
	@mkdir -p $(B)
	python3 tools/slr2sjasm.py $@ $(MODULES)

DEPS := $(B)/bbc480z.asm $(B)/tables.inc $(B)/nibtab.inc $(B)/font.inc $(wildcard src/*.asm)

$(B)/BBCBASIC.COM: $(DEPS)
	cd $(B) && $(SJASM) --nologo --msg=war --lst=bbc480z.lst --sym=bbc480z.sym bbc480z.asm
	mv $(B)/bbc480z.com $@
	@ls -l $@

$(B)/BBCLITE.COM: $(DEPS) $(B)/BBCBASIC.COM
	cd $(B) && $(SJASM) --nologo --msg=war -DLITE --lst=bbclite.lst --sym=bbclite.sym bbc480z.asm
	mv $(B)/bbc480z-lite.com $@
	@ls -l $@

# The same tools rebuild R. T. Russell's generic CP/M edition; it must match bin/cpm/BBCBASIC.COM.
check: tools/slr2sjasm.py
	@mkdir -p $(B)
	python3 tools/slr2sjasm.py $(B)/generic.asm $(UP)/DIST.Z80 $(UP)/MAIN.Z80 $(UP)/EXEC.Z80 $(UP)/EVAL.Z80 \
	    $(UP)/ASMB.Z80 $(UP)/MATH.Z80 $(UP)/HOOK.Z80 $(UP)/CMOS.Z80 @4B00 $(UP)/DATA.Z80
	cd $(B) && $(SJASM) --nologo --msg=war generic.asm
	cmp -n $$(stat -c %s bin/cpm/BBCBASIC.COM) $(B)/generic.com bin/cpm/BBCBASIC.COM
	@echo "generic CP/M build matches bin/cpm/BBCBASIC.COM"

# Copy the built .COM files to bin/rml480z (committed, like the other editions' binaries)
bin: $(B)/BBCBASIC.COM $(B)/BBCLITE.COM
	@mkdir -p bin/rml480z
	cp $(B)/BBCBASIC.COM $(B)/BBCLITE.COM bin/rml480z/

clean:
	rm -rf $(B)

.PHONY: all clean check bin

# A bootable disc: a copy of your RM CP/M 2.2F system disc (SYSDISK, never changed) with both BASICs and the
# demos. RM BASIC, MOVCPM, SYSGEN, TURNKEY, RELEASE.PRN and LIST.BAS are left off the copy to make room.
SYSDISK ?=
DISC    := $(B)/BBCBASIC-480Z.IMD

disc: $(DISC)

$(DISC): $(B)/BBCBASIC.COM $(B)/BBCLITE.COM $(wildcard demos/*.TXT)
	@test -n "$(SYSDISK)" || { echo "set SYSDISK to your RM CP/M 2.2F system disc image (e.g. in local.mk)"; exit 1; }
	cp "$(SYSDISK)" $@
	chmod 644 $@
	cpmdw rm $@ 0:BASIC.COM 0:MOVCPM.COM 0:RELEASE.PRN 0:LIST.BAS 0:TURNKEY.COM 0:SYSGEN.COM --force >/dev/null
	cpmdw put $@ $(B)/BBCBASIC.COM $(B)/BBCLITE.COM demos/*.TXT 0: >/dev/null
	cpmdw ls $@

.PHONY: disc
