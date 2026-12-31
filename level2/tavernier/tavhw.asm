********************************************************************
* Tavernier with DAT : routines added to Krn, register sets, debug output.
*
* This file is included after the interrupt branches of krn : the code
* and the data are in the page $D or C, loaded in RAM.
********************************************************************

ACIA_STATUS         equ       $EB04
ACIA_DATA           equ       $EB05
WINDOW_ENTRY        equ       DAT.Regs+8          dat entry of $8000-$8FFF
WINDOW_BYTE         equ       $8E00
RAM_BLOCKS          equ       $80                 512 KB
* TAVBUG calls the interrupts through these pointers, in its ram (block $E)
VECTOR_SWI3         equ       $EFC8
VECTOR_SWI2         equ       $EFCA
VECTOR_FIRQ         equ       $EFCC
VECTOR_IRQ          equ       $EFCE
VECTOR_SWI          equ       $EFD0
VECTOR_NMI          equ       $EFD2

* the register sets : DAT entries, complements of the blocks
SystemSet           fcb       $FF,$FE,$FD,$FC,$FB,$FA,$F9,$F8,$F7,$F6,$F5,$F4,$F3,$F2,$F1,$F0
ProcessSet          fcb       $FF,$FE,$FD,$FC,$FB,$FA,$F9,$F8,$F7,$F6,$F5,$F4,$F3,$F2,$F1,$F0
KeepD               fdb       0         ; D, kept across a switch of DAT set

*--------------------------------------------------------------------
* system DAT image, X = P$DATImg of the system process.
* Block 0 and 1 (globals), the kernel ($0C, $0D), i/o, rom.
SystemImage         pshs      d,x,y,u
                    ldy       #SystemBlocks+Where
                    ldb       #DAT.BlCt
image_next          ldu       ,y++
                    stu       ,x++
                    decb
                    bne       image_next
                    puls      d,x,y,u,pc

SystemBlocks        fdb       $0000,$0001
                    fdb       DAT.Free,DAT.Free,DAT.Free,DAT.Free,DAT.Free,DAT.Free
                    fdb       DAT.Free,DAT.Free,DAT.Free,DAT.Free
                    fdb       $000C,$000D,$000E,$000F

* copy a DAT image (U, one byte more : the low bytes) in a register set X
ImageToSet          pshs      cc,a,b,x,u
                    orcc      #IntMasks
                    leau      1,u                 low bytes of the image
                    ldb       #DAT.BlCt
set_next            lda       ,u++                the block number
                    coma
                    sta       ,x+
                    decb
                    bne       set_next
* TAVBUG has its vectors in the block $E and its stubs in the block $F :
* they stay mapped in every process (X points after the 16 entries)
                    ldd       #$F1F0              complements of $0E and $0F
                    std       -2,x
                    puls      cc,a,b,x,u,pc

*--------------------------------------------------------------------
* block map : one byte for each of the 256 blocks of 4K.
* The blocks xE and xF are i/o and rom.  A block is RAM if it keeps
* what is written and if it is not an other view of a block of the
* first bank.  D.BlkMap points to the map (set by krn).
BlockMap            pshs      d,x,y,u
                    ldu       <D.BlkMap
                    clrb                          B = block
block_next          lda       #NotRAM
                    pshs      b
                    andb      #$0F
                    cmpb      #$0E
                    puls      b
                    bhs       block_store
                    cmpb      #RAM_BLOCKS         512 KB on this board
                    bhs       block_store
                    lbsr      TestBlock           A = 0 or NotRAM
block_store         sta       ,u+
                    incb
                    bne       block_next
                    ldd       <D.BlkMap
                    addd      #DAT.BMSz
                    std       <D.BlkMap+2
* blocks in use : the globals and the kernel
                    ldx       <D.BlkMap
                    lda       #RAMinUse
                    sta       ,x
                    sta       1,x
                    sta       $0C,x
                    sta       $0D,x
                    lda       #$08                back to the block of the window
                    coma
                    sta       >WINDOW_ENTRY
                    puls      d,x,y,u,pc

* B = block : A = 0 if RAM, NotRAM if not.  B is kept.
TestBlock           pshs      cc,b
                    orcc      #IntMasks
                    tfr       b,a
                    coma
                    sta       >WINDOW_ENTRY
                    ldx       #WINDOW_BYTE
                    lda       ,x
                    pshs      a                   old byte
                    lda       #$55
                    sta       ,x
                    cmpa      ,x
                    bne       not_ram
                    lda       #$AA
                    sta       ,x
                    cmpa      ,x
                    bne       not_ram
* other view of the block (B & $0F) of the first bank ?  (bank bits
* not decoded).  The system map holds this block at the page B & $0F.
                    cmpb      #$10
                    blo       is_ram
                    tfr       b,a
                    anda      #$0F
                    cmpa      #$08
                    beq       is_ram              the window itself
                    lsla
                    lsla
                    lsla
                    lsla
                    adda      #$0E
                    clrb
                    tfr       d,y                 same byte in the first bank
                    ldb       ,y
                    pshs      b
                    comb
                    stb       ,x                  write through the window
                    cmpb      ,y
                    puls      b
                    bne       is_ram
                    stb       ,x
                    leas      1,s
                    lda       #NotRAM
                    puls      cc,b,pc
is_ram              lda       ,s                  old byte
                    sta       ,x
                    leas      1,s
                    clra
                    puls      cc,b,pc
not_ram             lda       ,s
                    sta       ,x
                    leas      1,s
                    lda       #NotRAM
                    puls      cc,b,pc

*--------------------------------------------------------------------
* TEMPORARY TEST, in place of the boot : RAM found, a system call,
* clock interrupts served through the vectors of the kernel
* D.BtBug : print A
BtBugPrint          pshs      cc,b
wait_tx             ldb       >ACIA_STATUS
                    bitb      #$02
                    beq       wait_tx
                    sta       >ACIA_DATA
                    puls      cc,b,pc

Crash               lda       #'!
                    lbsr      BtBugPrint
stop                bra       stop

* X = string ended by 0
Print               pshs      a,x
print_next          lda       ,x+
                    beq       print_end
                    lbsr      BtBugPrint
                    bra       print_next
print_end           puls      a,x,pc

* B in hexadecimal
PrintHex            pshs      a,b
                    tfr       b,a
                    lsra
                    lsra
                    lsra
                    lsra
                    bsr       print_digit
                    lda       1,s
                    anda      #$0F
                    bsr       print_digit
                    puls      a,b,pc
print_digit         adda      #'0
                    cmpa      #'9
                    bls       digit_ready
                    adda      #7
digit_ready         lbra      BtBugPrint

*--------------------------------------------------------------------
* boot banner and list of the modules preloaded by the loader.
*
* -DBootTrace=1 brings back the trace of the kernel (module names and
* one letter for each step of the boot), useful if the boot stops.
                    ifndef    BootTrace
BootTrace           equ       0
                    endc

ModulesStart        equ       $8000     where the loader put the modules

BannerText          fcb       C$CR,C$LF
                    fcc       |NitrOS-9 Level II for Tavernier 6809 with DAT - port 1.0|
                    fcb       C$CR,C$LF,C$CR,C$LF
                    fcc       |Modules :|
                    fcb       C$CR,C$LF,C$SPAC,0
BannerEnd           fcb       C$CR,C$LF,0

* print the banner, then the name of each module
PrintBanner         pshs      d,x,y,u
                    leax      BannerText,pcr
                    lbsr      Print
                    ldx       #ModulesStart
                    ldd       >Where+BootSize
                    leau      d,x                 U = end of the modules
                    pshs      u
banner_module       cmpx      ,s
                    bhs       banner_done
                    ldd       M$ID,x
                    cmpd      #M$ID12             a module header ?
                    bne       banner_done
                    ldd       M$Name,x
                    leay      d,x                 Y = name of the module
banner_name         lda       ,y+
                    bmi       banner_last         bit 7 marks the last character
                    lbsr      BtBugPrint
                    bra       banner_name
banner_last         anda      #$7F
                    lbsr      BtBugPrint
                    lda       #C$SPAC
                    lbsr      BtBugPrint
                    ldd       M$Size,x
                    leax      d,x                 next module
                    bra       banner_module
banner_done         leas      2,s
                    leax      BannerEnd,pcr
                    lbsr      Print
                    puls      d,x,y,u,pc

BootSize            fdb       0         ; size of the modules preloaded by the loader

*--------------------------------------------------------------------
* first instructions after the loader : DP and stack are set by it.
* The TAVBUG vectors are in the block $E, which is in all the maps.
KrnStart            orcc      #IntMasks
                    lda       #$F6                entry 9 : block 9 (the loader was there)
                    sta       >DAT.Regs+9
                    sty       >Where+BootSize
                    ldx       #Where+Crash
                    stx       >VECTOR_NMI
                    ldx       #Where+SWI3VCT
                    stx       >VECTOR_SWI3
                    ldx       #Where+SWI2VCT
                    stx       >VECTOR_SWI2
                    ldx       #Where+FIRQVCT
                    stx       >VECTOR_FIRQ
                    ldx       #Where+IRQVCT
                    stx       >VECTOR_IRQ
                    ldx       #Where+SWIVCT
                    stx       >VECTOR_SWI
                    ifne      BootTrace
                    ldd       #$7E00+((Where+BtBugPrint)/256)
                    std       <D.BtBug
                    lda       #(Where+BtBugPrint)&$FF
                    sta       <D.BtBug+2
                    else
                    lda       #$39                RTS : no trace of the kernel
                    sta       <D.BtBug
                    endc
                    ldd       #$7E00+((Where+Crash)/256)
                    std       <D.Crash
                    lda       #(Where+Crash)&$FF
                    sta       <D.Crash+2
                    lbsr      PrintBanner
                    lbra      entry
