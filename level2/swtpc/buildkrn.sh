#!/bin/sh
# assembles the S/09 Level 2 kernel and its first modules (work in progress)
#   NITROS9DIR=... sh build-krn.sh
set -e
N=$NITROS9DIR
# address of the PT-6818 : RTC=E05D sh buildkrn.sh when it is in the slot 5
RTC=${RTC:-E05D}
asm() {
    lwasm --no-warn=ifp1 --6309 --format=os9 \
      --pragma=pcaspcr,nosymbolcase,condundefzero,undefextern,dollarnotlocal,noforwardrefmax \
      -I. --includedir=. --includedir=$N/defs \
      --includedir=$N/level2/modules/kernel --includedir=$N/level1/modules/kernel \
      --includedir=$N/level1/modules --includedir=$N/level2/modules \
      -DH6309=0 -Dswtpc=1 -DNOS9VER=0 -DNOS9MAJ=0 -DNOS9MIN=0 -DNOS9RC=0 "$@"
}

asm krnsw.asm -okrnsw.bin -lkrnsw.lst
# the kernel starts at $CC00 and must end below the S-BUG vectors ($DFC0)
size=$(wc -c < krnsw.bin)
echo "krnsw.bin : $size bytes (maximum 5056)"
[ $size -le 5056 ]

# Init : only the machine name changes
sed -e 's|"Unknown Machine"|"SWTPC S/09"|' $N/level1/modules/init.asm > init_swtpc.asm
[ -f buildinfo ] || : > buildinfo
[ -f builddate ] || : > builddate

# inc is empty : level1/cmds/defsfile does "use ../defsfile", inc/.. is this directory
mkdir -p inc obj

module() {
    name=$1
    source=$2
    shift 2
    echo "$name"
    asm "$source" -oobj/$name "$@"
}

module krnp2  krnp2.asm -lkrnp2.lst
module init   init_swtpc.asm
module ioman  ioman.asm
module scf    $N/level1/modules/scf.asm
module sc6850 $N/level1/modules/sc6850.asm
module term   $N/level1/modules/term_sc6850.asm -DHwBASE=0xE004
module rbf    $N/level1/modules/rbf.asm
module rbfd2  rbfd2.asm
module dd     floppy.asm -DDNum=0 -DDD=1
module d0     floppy.asm -DDNum=0
module d1     floppy.asm -DDNum=1
module d2     floppy.asm -DDNum=2
module d3     floppy.asm -DDNum=3
module clock  clock.asm -DRTCBase=0x$RTC -lclock.lst
module clock2 clock2_146818.asm -DRTCBase=0x$RTC
module sysgo  sysgo.asm

# the shell is not here : it is loaded from /DD/CMDS
(cd obj && cat krnp2 init ioman scf sc6850 term rbf rbfd2 dd d0 d1 d2 d3 clock clock2 sysgo) > modules.bin
size=$(wc -c < modules.bin)
echo "modules.bin : $size bytes (maximum 16384)"
[ $size -le 16384 ]

echo "build done, now : sh mkdisk.sh"
