#!/bin/sh
# assembles the S/09 Level 2 kernel and its first modules (work in progress)
#   NITROS9DIR=... sh build-krn.sh
set -e
N=$NITROS9DIR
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

# Init : no disk yet
sed -e 's/fdb  *DefDev.*/fdb 0 no disk yet/' $N/level1/modules/init.asm > init_l2.asm
[ -f buildinfo ] || : > buildinfo
[ -f builddate ] || : > builddate

# inc is empty : level1/cmds/defsfile does "use ../defsfile", inc/.. is this directory
mkdir -p inc obj

module() {
    name=$1
    source=$2
    shift 2
    echo "$name"
    asm -Iinc --includedir=$N/level1/cmds "$source" -oobj/$name "$@"
}

module krnp2  krnp2.asm -lkrnp2.lst
module init   init_l2.asm
module ioman  ioman.asm
module scf    $N/level1/modules/scf.asm
module sc6850 $N/level1/modules/sc6850.asm
module term   $N/level1/modules/term_sc6850.asm -DHwBASE=0xE004
module clock  clock.asm -lclock.lst
module clock2 clock2_146818.asm
module sysgo  sysgo.asm
module shell  $N/level1/cmds/shell_21.asm

# no disk yet : a few commands are kept in memory to test the system
COMMANDS="mdir procs mfree mmap date setime sleep echo"
for c in mdir procs mfree mmap; do
    module $c $N/level2/cmds/$c.asm --includedir=$N/level2/cmds
done
for c in date setime sleep echo; do
    module $c $N/level1/cmds/$c.asm
done

(cd obj && cat krnp2 init ioman scf sc6850 term clock clock2 sysgo shell $COMMANDS) > modules.bin
size=$(wc -c < modules.bin)
echo "modules.bin : $size bytes (maximum 16384)"
[ $size -le 16384 ]

# the loader, with the address of KrnStart taken from the list
start=$(awk '/^[0-9A-F]+ .*swtpctest.asm.*KrnStart +orcc/ { print $1 }' krnsw.lst)
addr=$(printf '%04X' $((0xCC00 + 0x$start)))
echo "KrnStart = \$$addr"
lwasm --format=srec -DKRN_START=0x$addr loader.asm -okrntest.s19 -lloader.lst
