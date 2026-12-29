********************************************************************
* image.asm - start stub followed by the NitrOS-9 modules
*
* SBUG stays in ROM : its interrupt entries jump through pointers in
* RAM ($DFC0), we make them point to the jump table that Krn copies at
* $0100.
********************************************************************

                    org       $A000

start               orcc      #$50                mask IRQ and FIRQ

* SBUG interrupt pointers
                    ldd       #$0109              NMI
                    std       $DFC0
                    ldd       #$0100              SWI3
                    std       $DFC2
                    ldd       #$0103              SWI2
                    std       $DFC4
                    ldd       #$010F              FIRQ
                    std       $DFC6
                    ldd       #$010C              IRQ
                    std       $DFC8
                    ldd       #$0106              SWI
                    std       $DFCA

* jump to the entry point of Krn (offset 9 of the module header)
                    ldx       #kernel
                    ldd       9,x
                    jmp       d,x

                    fill      $FF,$A100-*

kernel              includebin "modules.bin"

                    end       start
