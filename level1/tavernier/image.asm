********************************************************************
* image.asm - start stub followed by the NitrOS-9 modules
*
* TAVBUG stays in ROM : its interrupt entries jump through pointers
* in RAM, we make them point to the jump table that Krn copies at
* $0100.
********************************************************************

PTM_CR13            equ       $EB08               6840 control register 1 or 3
PTM_CR2             equ       $EB09               6840 control register 2

                    org       $A000

start               orcc      #$50                mask IRQ and FIRQ

* stop the timers left by TAVBUG
                    lda       #$01
                    sta       PTM_CR2             bit 0 of CR2 = 1 : CR1 is selected
                    sta       PTM_CR13            CR1 : all timers held in reset

* TAVBUG interrupt pointers
                    ldd       #$0100              SWI3
                    std       $EFC8
                    ldd       #$0103              SWI2
                    std       $EFCA
                    ldd       #$010F              FIRQ
                    std       $EFCC
                    ldd       #$010C              IRQ
                    std       $EFCE
                    ldd       #$0106              SWI
                    std       $EFD0
                    ldd       #$0109              NMI
                    std       $EFD2

* jump to the entry point of Krn (offset 9 of the module header)
                    ldx       #kernel
                    ldd       9,x
                    jmp       d,x

                    fill      $FF,$A100-*

kernel              includebin "modules.bin"

                    end       start
