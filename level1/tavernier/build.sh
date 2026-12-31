#!/bin/sh
# Build NitrOS-9 Level 1 for the Tavernier board (stage 1), without make.
#
#   export NITROS9DIR=$HOME/repositories/nitros9
#   ./build.sh
#
# Result : nos9.s19

set -e

if [ -z "$NITROS9DIR" ]; then
    echo "NITROS9DIR is not set"
    exit 1
fi

MODULES_DIR=$NITROS9DIR/level1/modules
COMMANDS_DIR=$NITROS9DIR/level1/cmds
OUT=obj

# inc is empty : level1/cmds/defsfile does "use ../defsfile", inc/.. is this directory
mkdir -p $OUT inc
rm -f "${OUT:?}"/*

# files included by the Init module
printf ' fcc "Tavernier "\n' > builddate
: > buildinfo
printf ' fcc ""\n' > buildsuffix

# Init : only the machine name changes
sed -e 's|"Unknown Machine"|"Tavernier 6809"|' $MODULES_DIR/init.asm > init_tavernier.asm

assemble() {
    source_file=$1
    module=$2
    shift 2
    echo "$module"
    lwasm --no-warn=ifp1 --6309 --format=os9 \
          --pragma=pcaspcr,nosymbolcase,condundefzero,undefextern,dollarnotlocal,noforwardrefmax \
          --includedir=$NITROS9DIR/defs -Iinc -I. -I$MODULES_DIR/kernel -I$MODULES_DIR -I$COMMANDS_DIR \
          -DH6309=0 -DNOS9VER=0 -DNOS9MAJ=0 -DNOS9MIN=0 -DNOS9RC=0 "$@" \
          "$source_file" -o$OUT/$module
}

assemble $MODULES_DIR/kernel/krn.asm    krn
assemble $MODULES_DIR/kernel/krnp2.asm  krnp2
assemble init_tavernier.asm             init
assemble $MODULES_DIR/ioman.asm         ioman
assemble $MODULES_DIR/scf.asm           scf
assemble $MODULES_DIR/sc6850.asm        sc6850
assemble $MODULES_DIR/term_sc6850.asm   term     -DHwBASE=0xEB04
assemble sysgo.asm                      sysgo
assemble clock.asm                      clock    -DExtClock=1
assemble $MODULES_DIR/clock2_soft.asm   clock2
assemble $COMMANDS_DIR/shell_21.asm     shell
assemble $MODULES_DIR/rbf.asm           rbf
assemble rbwd1795.asm                   rbwd1795
assemble floppy.asm                     dd       -DDNum=0 -DDD=1
assemble floppy.asm                     d0       -DDNum=0
assemble floppy.asm                     d1       -DDNum=1

# Krn must be the first one
(cd $OUT && cat krn krnp2 init ioman scf sc6850 term rbf rbwd1795 dd d0 d1 clock clock2 sysgo shell) > modules.bin

size=$(wc -c < modules.bin)
echo "modules : $size bytes (maximum 16128)"
if [ "$size" -gt 16128 ]; then
    echo "too big : the image does not fit below \$E000"
    exit 1
fi

lwasm --format=srec -onos9.s19 image.asm
echo "nos9.s19 done"
