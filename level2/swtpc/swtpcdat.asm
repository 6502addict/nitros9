********************************************************************
* The two sets of DAT registers of the S/09 (see datsets.asm)
*
* These macros select a set : they copy it in the DAT.  They use no
* stack, because the stack may be in the map which is left.  D is
* saved in the common page (KeepD), so all the registers and the carry
* are kept.  Only use them with the interrupts masked.
********************************************************************

DatCopy             macro
                    std       >Where+KeepD
                    ldd       >Where+\1
                    std       >DAT.Regs
                    ldd       >Where+\1+2
                    std       >DAT.Regs+2
                    ldd       >Where+\1+4
                    std       >DAT.Regs+4
                    ldd       >Where+\1+6
                    std       >DAT.Regs+6
                    ldd       >Where+\1+8
                    std       >DAT.Regs+8
                    ldd       >Where+\1+10
                    std       >DAT.Regs+10
                    ldd       >Where+\1+12
                    std       >DAT.Regs+12
                    ldd       >Where+\1+14
                    std       >DAT.Regs+14
                    ldd       >Where+KeepD
                    endm

DatSystem           macro
                    DatCopy   SystemSet
                    endm

DatProcess          macro
                    DatCopy   ProcessSet
                    endm
