********************************************************************
* loader of the test kernel, under S-BUG :  L   then   G
*
* S-BUG runs in the last bank.  The loader puts the kernel in the
* blocks $0C-$0D, gives the pages 0-F the blocks 0-F (except the page 9
* where it runs, done by the kernel) and jumps in the kernel.
********************************************************************

                    ifndef    KRN_START
KRN_START           set       $CC00
                    endc

DAT_REGISTERS       equ       $FFF0
WINDOW_ENTRY        equ       $FFF8               $8000-$8FFF
WINDOW              equ       $8000
WHERE               equ       $CC00

                    org       $9000

start               orcc      #$50
                    lds       #loader_stack

* clear the blocks 0, 1, $0C and $0D
                    ldy       #blocks_to_clear
clear_block         lda       ,y+
                    coma
                    sta       >WINDOW_ENTRY
                    ldx       #WINDOW
clear_byte          clr       ,x+
                    cmpx      #WINDOW+$1000
                    bne       clear_byte
                    cmpy      #blocks_end
                    bne       clear_block

* copy the kernel : first part in the block $0C, at offset $C00
                    lda       #$0C
                    coma
                    sta       >WINDOW_ENTRY
                    ldy       #image
                    ldx       #WINDOW+$C00
copy_low            lda       ,y+
                    sta       ,x+
                    cmpx      #WINDOW+$1000
                    bne       copy_low
                    lda       #$0D
                    coma
                    sta       >WINDOW_ENTRY
                    ldx       #WINDOW
copy_high           lda       ,y+
                    sta       ,x+
                    cmpy      #image_end
                    bne       copy_high

* the modules go in the blocks 8 to B (the pages $8000-$BFFF of the kernel)
                    ldu       #modules
                    lda       #$08
next_block          pshs      a
                    coma
                    sta       >WINDOW_ENTRY
                    ldx       #WINDOW
copy_modules        cmpu      #modules_end
                    beq       modules_done
                    lda       ,u+
                    sta       ,x+
                    cmpx      #WINDOW+$1000
                    bne       copy_modules
                    puls      a
                    inca
                    bra       next_block
modules_done        leas      1,s

* linear map : entry = complement of the page, except the page 9
                    ldx       #DAT_REGISTERS
                    lda       #$FF
set_entry           cmpa      #$F6                page 9 ?
                    beq       skip_entry
                    sta       ,x
skip_entry          leax      1,x
                    deca
                    cmpa      #$EF
                    bne       set_entry

                    clra
                    tfr       a,dp
                    lds       #$1F00
                    ldy       #modules_end-modules
                    jmp       >KRN_START

blocks_to_clear     fcb       $00,$01,$08,$09,$0A,$0B,$0C,$0D
blocks_end

                    rmb       64
loader_stack        equ       *

image               includebin krnsw.bin
image_end
modules             includebin modules.bin
modules_end

                    end       start
