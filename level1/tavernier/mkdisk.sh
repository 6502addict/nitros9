#!/bin/sh
# Build the NitrOS-9 floppy of the Tavernier board : nitros9.dsk
# (40 cylinders, 2 sides, 10 sectors of 256 bytes).
#
#   export NITROS9DIR=$HOME/repositories/nitros9
#   ./mkdisk.sh
#
# Needs lwasm and the os9 tool of ToolShed.
# Run build.sh first : the disk is bootable with the command X of TAVBUG.

set -e

if [ -z "$NITROS9DIR" ]; then
    echo "NITROS9DIR is not set"
    exit 1
fi

MODULES_DIR=$NITROS9DIR/level1/modules
COMMANDS_DIR=$NITROS9DIR/level1/cmds
OUT=cmds
DISK=nitros9.dsk

COMMANDS="attr copy date del deldir dir dump echo free ident link list load
          makdir mdir merge mfree procs rename setime sleep unlink"

# inc is empty : level1/cmds/defsfile does "use ../defsfile", inc/.. is this directory
mkdir -p $OUT inc
rm -f "${OUT:?}"/* "${DISK:?}"

os9 format -q -t40 -ds -st10 -e $DISK -n"NitrOS-9 Tavernier"
os9 makdir $DISK,CMDS

for command in $COMMANDS; do
    echo "$command"
    lwasm --no-warn=ifp1 --6309 --format=os9 \
          --pragma=pcaspcr,nosymbolcase,condundefzero,undefextern,dollarnotlocal,noforwardrefmax \
          --includedir=$NITROS9DIR/defs -Iinc -I. -I$MODULES_DIR -I$COMMANDS_DIR \
          -DH6309=0 -DNOS9VER=0 -DNOS9MAJ=0 -DNOS9MIN=0 -DNOS9RC=0 \
          $COMMANDS_DIR/$command.asm -o$OUT/$command
    os9 copy $OUT/$command $DISK,CMDS/$command
    os9 attr -q -e -pe -r -pr $DISK,CMDS/$command
done

# boot file : one sector with the second stage of the loader, then the
# same image as nos9.s19 in binary (modules.bin comes from build.sh)
lwasm --format=raw -oboot2.bin boot2.asm
lwasm --format=raw -oimage.bin image.asm
cat boot2.bin image.bin > nos9boot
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
echo "$DISK done"
