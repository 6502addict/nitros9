#!/bin/sh
# Build the NitrOS-9 Level 2 floppy of the Tavernier with DAT : nitros9l2.dsk
# (40 cylinders, 2 sides, 10 sectors of 256 bytes).
#
#   NITROS9DIR=../.. sh buildkrn.sh
#   NITROS9DIR=../.. sh mkdisk.sh
#
# Needs lwasm and the os9 tool of ToolShed.
# The disk is bootable with the command X of TAVDAT09.

set -e

if [ -z "$NITROS9DIR" ]; then
    echo "NITROS9DIR is not set"
    exit 1
fi
N=$(cd "$NITROS9DIR" && pwd)
cd work
DISK=nitros9l2.dsk

asm() {
    lwasm --no-warn=ifp1 --6309 --format=os9 \
      --pragma=pcaspcr,nosymbolcase,condundefzero,undefextern,dollarnotlocal,noforwardrefmax \
      -I. -Iinc --includedir=. --includedir=$N/defs \
      --includedir=$N/level1/cmds --includedir=$N/level2/cmds --includedir=$N/level1/modules \
      -DH6309=0 -Dswtpc=1 -DNOS9VER=0 -DNOS9MAJ=0 -DNOS9MIN=0 -DNOS9RC=0 "$@"
}

mkdir -p inc cmds
rm -f "${DISK:?}" cmds/*

os9 format -q -t40 -ds -st10 -e $DISK -n"NitrOS-9 L2 Tavernier"
os9 makdir $DISK,CMDS

add_command() {
    name=$1
    echo "$name"
    asm $2 -ocmds/$name
    os9 copy cmds/$name $DISK,CMDS/$name
    os9 attr -q -e -pe -r -pr $DISK,CMDS/$name
}

add_command shell $N/level1/cmds/shell_21.asm
for c in mdir procs mfree mmap; do
    add_command $c $N/level2/cmds/$c.asm
done
for c in attr copy date del deldir dir dump echo free ident link list load \
         makdir merge rename setime sleep unlink; do
    add_command $c $N/level1/cmds/$c.asm
done

# boot file : boot2, the kernel and the modules, in whole sectors
sectors() { echo $(( ($(wc -c < $1) + 255) / 256 )); }
pad() { dd if=$1 bs=256 conv=sync 2>/dev/null; }

krn_sectors=$(sectors krnsw.bin)
module_sectors=$(sectors modules.bin)
module_size=$(wc -c < modules.bin)
# KrnStart : offset in the kernel list, the kernel is at $CC00
start=$(awk '/^[0-9A-F]+ .*tavhw.asm.*KrnStart +orcc/ { print $1 }' krnsw.lst)
krn_start=$(printf '%04X' $((0xCC00 + 0x$start)))
echo "kernel $krn_sectors sectors, modules $module_sectors sectors, KrnStart = \$$krn_start"

lwasm --format=raw -DKRN_SECTORS=$krn_sectors -DMODULE_SECTORS=$module_sectors \
      -DMODULE_SIZE=$module_size -DKRN_START=0x$krn_start boot2.asm -oboot2.bin -lboot2.lst
[ $(wc -c < boot2.bin) -eq 256 ]
( cat boot2.bin; pad krnsw.bin; pad modules.bin ) > nos9boot
os9 gen -b=nos9boot $DISK

# boot sector for the command X of TAVBUG (see boot.asm)
lwasm --format=raw -oboot.bin boot.asm
size=$(wc -c < boot.bin)
if [ "$size" -gt 139 ]; then
    echo "boot.bin too big : $size bytes (maximum 139)"
    exit 1
fi
printf '\040\132' | dd of=$DISK bs=1 seek=14  conv=notrunc 2>/dev/null
dd if=boot.bin     of=$DISK bs=1 seek=106 conv=notrunc 2>/dev/null
printf 'PV'        | dd of=$DISK bs=1 seek=245 conv=notrunc 2>/dev/null

os9 free $DISK
cp $DISK ..
echo "$DISK done"
