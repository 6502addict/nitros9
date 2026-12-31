#!/bin/sh
# Build the floppies with the languages and the utilities of the Tavernier
#
#   NITROS9DIR=../.. LANGDIR=~/nitros9-languages sh mktools.sh
#
# Run buildkrn.sh and mkdisk.sh first.
#
#   nitros9c.dsk   /D0 : the boot floppy plus the C headers and libraries
#   outils.dsk     /D1 : BASIC09 and utilities
#   outils2.dsk    /D1 : more utilities
#   cc.dsk         /D1 : the C compiler

set -e

if [ -z "$NITROS9DIR" ] || [ -z "$LANGDIR" ]; then
    echo "NITROS9DIR and LANGDIR must be set"
    exit 1
fi
N=$(cd "$NITROS9DIR" && pwd)
L=$(cd "$LANGDIR" && pwd)

# the languages have their own makefiles
make -C $L/basic09 NITROS9DIR=$N basic09_6809 runb_6809 inkey syscall
make -C $L/ccompiler NITROS9DIR=$N

cd work

asm() {
    lwasm --no-warn=ifp1 --6309 --format=os9 \
      --pragma=pcaspcr,nosymbolcase,condundefzero,undefextern,dollarnotlocal,noforwardrefmax \
      -I. -Iinc --includedir=. --includedir=$N/defs \
      --includedir=$N/level1/cmds --includedir=$N/level2/cmds --includedir=$N/level1/modules \
      -DH6309=0 -Dswtpc=1 -DNOS9VER=0 -DNOS9MAJ=0 -DNOS9MIN=0 -DNOS9RC=0 "$@"
}

new_disk() {
    rm -f "${1:?}"
    os9 format -q -t40 -ds -st10 -e $1 -n"$2"
}

# copy an executable module : add_module disk file name
add_module() {
    os9 copy -r $2 $1,CMDS/$3
    os9 attr -q -e -pe -r -pr $1,CMDS/$3
}

# ---- boot floppy with the C headers and libraries ---------------------
# the C compiler looks for them on /DD
cp nitros9l2.dsk nitros9c.dsk
os9 makdir nitros9c.dsk,LIB
os9 makdir nitros9c.dsk,DEFS
for f in clib.l cstart.r; do
    os9 copy -r $L/ccompiler/lib/$f nitros9c.dsk,LIB/$f
done
for f in $L/ccompiler/defs/*.h; do
    os9 copy -r -l $f nitros9c.dsk,DEFS/$(basename $f)
done

# the commands of the boot floppy, to keep them after "chx /d1/cmds"
add_base() {
    for f in cmds/*; do
        add_module $1 $f $(basename $f)
    done
}

# ---- BASIC09 and utilities ---------------------------------------------
new_disk outils.dsk "Outils"
os9 makdir outils.dsk,CMDS
os9 makdir outils.dsk,SAMPLES
add_base outils.dsk
add_module outils.dsk $L/basic09/basic09_6809 basic09
add_module outils.dsk $L/basic09/runb_6809    runb
add_module outils.dsk $L/basic09/inkey        inkey
add_module outils.dsk $L/basic09/syscall      syscall

mkdir -p tools
for c in asm edit debug more tee touch cmp verify dirsort devs irqs \
         error printerr display save build xmode iniz deiniz dsave backup \
         dcheck os9gen; do
    asm $N/level1/cmds/$c.asm -otools/$c
    add_module outils.dsk tools/$c $c
done

for f in hello primes sieve fibonacci computepi hammurabi wumpus startrek; do
    os9 copy -r -l $L/basic09/samples/$f* outils.dsk,SAMPLES/$f
done

# ---- more utilities ----------------------------------------------------
# left out : the CoCo only commands, format (the floppy driver cannot write
# a track) and cobbler (it would write a boot track of CoCo)
new_disk outils2.dsk "Outils2"
os9 makdir outils2.dsk,CMDS
add_base outils2.dsk
for c in bawk binex exbin cputype ded disasm dmode help login minted prompt \
         park resize tsmon; do
    asm $N/level1/cmds/$c.asm -otools/$c
    add_module outils2.dsk tools/$c $c
done
for c in dmem modpatch proc smap; do
    asm $N/level2/cmds/$c.asm -otools/$c
    add_module outils2.dsk tools/$c $c
done

# ---- C compiler --------------------------------------------------------
new_disk cc.dsk "CCompiler"
os9 makdir cc.dsk,CMDS
add_base cc.dsk
for c in cc1 c.prep c.pass1 c.pass2 c.opt c.asm c.link; do
    add_module cc.dsk $L/ccompiler/$c $c
done
printf '#include <stdio.h>\n\nmain()\n{\n    printf("Bonjour Didier\\n");\n}\n' > hello.c
os9 copy -r -l hello.c cc.dsk,hello.c

for d in nitros9c.dsk outils.dsk outils2.dsk cc.dsk; do
    echo "== $d"
    os9 free $d
    cp $d ..
done
