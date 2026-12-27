#!/bin/bash
# Checks that each toolchain in the image can turn a source file into a binary.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"

echo "== 6309 assembler (lwasm)"
printf ' org $E000\nstart ldq #$12345678\n tfr d,w\n rts\n end start\n' > t.asm
lwasm -3 -f ihex -o t.ihex t.asm
grep -q '^:' t.ihex

echo "== 6809 C compiler (cmoc)"
printf 'int main(void) { return 42; }\n' > t.c
cmoc --srec --org=0xE000 --data=0xC000 -o t.srec t.c
grep -q '^S1' t.srec

echo "== 6309 C compiler (vbcc) with vasm and vlink"
cp "$here/link.ld" .
printf 'int count;\nint main(void) { count += 42; return count; }\n' > v.c
vc -o v.srec v.c
# Code must land at $E000.
grep -q '^S1..E000' v.srec

echo "== Disk image tools (ToolShed)"
# Copy a file into a new image and back out again.
os9 format -e -t35 -ss -sd os9.dsk > /dev/null
os9 copy t.asm os9.dsk,t.asm
os9 copy os9.dsk,t.asm os9.out
cmp t.asm os9.out
decb dskini decb.dsk
decb copy -3 -a t.asm decb.dsk,T.ASM
decb copy -3 -a decb.dsk,T.ASM decb.out
cmp t.asm decb.out

echo "== GAL compiler (cupl)"
cp "$here/gal22v10.pld" "$here/gal16v8.pld" .
cupl gal22v10.pld > cupl.log || { cat cupl.log; exit 1; }
cupl gal16v8.pld > cupl.log || { cat cupl.log; exit 1; }
# Fuse checksums of these designs. They change only if the compiler does.
grep -aq '^\*C1751' gal22v10.jed
grep -aq '^\*C14E6' gal16v8.jed
# A broken design must fail and must not leave a fuse map.
sed 's/A & B/A & \& B/' gal16v8.pld > broken.pld
if cupl broken.pld > /dev/null 2>&1 || [ -e broken.jed ]; then
    echo "cupl accepted a broken design" >&2
    exit 1
fi

echo "== AVR compiler (avr-gcc)"
printf '#include <avr/io.h>\nint main(void) { DDRB = 1; for (;;) PORTB ^= 1; }\n' > a.c
avr-gcc -mmcu=atmega88 -DF_CPU=8000000UL -Os -std=c11 -o a.elf a.c
avr-objcopy -O ihex a.elf a.hex
grep -q '^:' a.hex

echo "== Programmer (minipro)"
# Look the parts up in the device database; this needs no programmer.
for part in ATF22V10C ATF16V8B ATMEGA88; do
    minipro -q TL866II -L "$part" 2>/dev/null | grep -q "$part"
done

echo "All tools work."
