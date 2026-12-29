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

# Init of the test : no disk and no terminal yet
sed -e 's/fdb  *DefDev.*/fdb 0 no disk yet/' -e 's/fdb  *DefCons.*/fdb 0 no terminal yet/' \
    $N/level1/modules/init.asm > init_l2.asm
[ -f buildinfo ] || : > buildinfo
[ -f builddate ] || : > builddate
asm init_l2.asm -oinit.bin
asm krnp2.asm -okrnp2.bin -lkrnp2.lst
asm krnp3.asm -okrnp3.bin -lkrnp3.lst
cat init.bin krnp2.bin krnp3.bin > modules.bin
echo "modules.bin : $(wc -c < modules.bin) bytes (maximum 12288)"

# the loader, with the address of KrnStart taken from the list
start=$(awk '/^[0-9A-F]+ .*swtpctest.asm.*KrnStart +orcc/ { print $1 }' krnsw.lst)
addr=$(printf '%04X' $((0xCC00 + 0x$start)))
echo "KrnStart = \$$addr"
lwasm --format=srec -DKRN_START=0x$addr loader.asm -okrntest.s19 -lloader.lst
