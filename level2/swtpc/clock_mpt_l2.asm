********************************************************************
* Clock - NitrOS-9 Level 2 system clock of the SWTPC S/09, MP-T version
*
* Derived from the generic part of level2/modules/clock.asm (NitrOS-9),
* without F$Alarm.
*
* The tick comes from the MP-T timer board : 100 Hz.  The date is still
* read by Clock2.
********************************************************************

                    nam       Clock
                    ttl       SWTPC Level 2 system clock

                    ifp1
                    use       defsfile
                    endc

TkPerSec            set       100                  ticks per second
TkPerTS             equ       10                  ticks per time slice

* MP-T board : a 6821 PIA, its side B drives a MK5009 counter.
* MPTBase is the address of the first register of the board.
                    ifndef    MPTBase
MPTBase             set       $E020
                    endc
MPT.PRB             equ       MPTBase+2           port B : interval code
MPT.CRB             equ       MPTBase+3           control B : bit 7 = interval over
PIA_DDR             equ       $00                 port B address is the direction register
PIA_CB1_IRQ         equ       $3D                 port B selected, interrupt on CB1
MK_RESET            equ       $80                 reset of the divider
MK_10MS             equ       $04                 one interrupt every 10 ms

                    mod       eom,name,Systm+Objct,ReEnt+1,init,0

name                fcs       "Clock"
                    fcb       1

NewSvc              fcb       F$Time
                    fdb       FTime-*-2
                    fcb       F$VIRQ
                    fdb       FVIRQ-*-2
                    fcb       F$STime
                    fdb       FSTime-*-2
                    fcb       $80                 end of the table

*------------------------------------------------------------
* IRQ entry point, called by the kernel on every IRQ
*
SvcIRQ              lda       >MPT.CRB            bit 7 : the interval is over
                    bmi       tick

                    leax      DoPoll,pcr          not the clock : poll the devices
                    lda       #$FF
                    sta       <D.QIRQ
                    bra       chain

tick                lda       >MPT.PRB            reading the port clears the flag
                    ldx       <D.VIRQ
                    clr       <D.QIRQ
chain               stx       <D.SvcIRQ
                    jmp       [D.XIRQ]            time slice handler of the kernel

*------------------------------------------------------------
* The kernel comes back here on a clock tick
*
SvcVIRQ             clra
                    pshs      a                   flag : a VIRQ fired
                    ldy       <D.CLTb
                    bra       virq_next

virq_loop           ldd       Vi.Cnt,x
                    subd      #$0001
                    bne       virq_save
                    lda       Vi.Stat,x           one shot or repeated ?
                    bmi       virq_flag
                    lbsr      DelVIRQ
virq_flag           ora       #$01                mark the VIRQ as triggered
                    sta       Vi.Stat,x
                    lda       #$80
                    sta       ,s
                    ldd       Vi.Rst,x
virq_save           std       Vi.Cnt,x
virq_next           ldx       ,y++
                    bne       virq_loop

                    puls      a
                    bsr       DoPoll              devices are also polled on each tick

                    jsr       [>D.AltIRQ]

                    dec       <D.Tick             end of a second ?
                    bne       virq_end
                    lda       #TkPerSec
                    sta       <D.Tick

                    inc       <D.Sec
                    lda       <D.Sec
                    cmpa      #60                 end of a minute ?
                    blo       virq_end
                    clr       <D.Sec

                    ldx       <D.Clock2
                    jsr       $03,x               GetTime entry of Clock2

virq_end            jmp       [>D.Clock]          time slice routine of the kernel

*------------------------------------------------------------
* Call [D.Poll] until no device asks for service
* Carry set if nothing was serviced
*
DoPoll              pshs      b
                    clrb                          number of serviced devices
poll_loop           jsr       [>D.Poll]
                    bcs       poll_done
                    incb
                    bra       poll_loop
poll_done           cmpb      #1                  carry set only if B = 0
                    puls      b,pc

*------------------------------------------------------------
* F$VIRQ : install or remove a virtual interrupt
*
FVIRQ               pshs      cc
                    orcc      #IntMasks
                    ldy       <D.CLTb
                    ldx       <D.Init
                    ldb       PollCnt,x
                    ldx       R$X,u               zero means remove
                    beq       virq_remove

virq_find_free      ldx       ,y++
                    beq       virq_add
                    decb
                    bne       virq_find_free
                    puls      cc
                    comb
                    ldb       #E$Poll
                    rts

virq_add            leay      -2,y
                    ldx       R$Y,u
                    stx       ,y
                    ldy       R$D,u
                    sty       ,x
                    bra       virq_exit

virq_remove         ldx       ,y++
                    beq       virq_exit
                    cmpx      R$Y,u
                    bne       virq_remove
                    bsr       DelVIRQ
virq_exit           puls      cc
                    clrb
                    rts

DelVIRQ             pshs      x,y
delete_loop         ldx       ,y++
                    stx       -4,y
                    bne       delete_loop
                    puls      x,y
                    leay      -2,y
                    rts

*------------------------------------------------------------
* F$Time : copy D.Time to the caller
*
FTime               ldx       #D.Time
                    ldy       <D.Proc
                    ldb       P$Task,y            destination task
                    lda       <D.SysTsk           source task
                    ldu       R$X,u
                    ldy       #6
                    os9       F$Move
                    rts

*------------------------------------------------------------
* F$STime : copy the caller packet to D.Time, then give it to Clock2
*
FSTime              ldx       <D.Proc
                    lda       P$Task,x            source task
                    ldx       R$X,u
                    ldu       #D.Time
                    ldb       <D.SysTsk           destination task
                    ldy       #6
                    os9       F$Move
                    lda       #TkPerSec
                    sta       <D.Tick
                    ldx       <D.Clock2
                    jsr       $06,x               SetTime entry of Clock2
                    rts

*------------------------------------------------------------
* Initialization, called by the kernel on the first F$STime
*
Clock2Name          fcs       "Clock2"

init                ldx       <D.Proc             link Clock2 as the system
                    pshs      x
                    ldx       <D.SysPrc
                    stx       <D.Proc
                    leax      <Clock2Name,pcr
                    lda       #Sbrtn+Objct
                    os9       F$Link
                    puls      x
                    stx       <D.Proc
                    bcc       link_ok
                    lda       #E$MNF
                    jmp       <D.Crash
link_ok             sty       <D.Clock2

                    clra
                    pshs      cc
                    orcc      #IntMasks

                    ldd       #59*256+TkPerTS     read the chip soon
                    std       <D.Sec              D.Sec and D.Tick
                    stb       <D.TSlice
                    stb       <D.Slice
                    leax      SvcIRQ,pcr
                    stx       <D.IRQ
                    leax      SvcVIRQ,pcr
                    stx       <D.VIRQ
                    leay      NewSvc,pcr
                    os9       F$SSvc
                    ldy       <D.Clock2
                    jsr       ,y                  init entry of Clock2

* program the PIA of the MP-T, then the interval of the MK5009
                    lda       #PIA_DDR
                    sta       >MPT.CRB
                    lda       #$FF                port B : all outputs
                    sta       >MPT.PRB
                    lda       #PIA_CB1_IRQ
                    sta       >MPT.CRB
                    lda       #MK_RESET
                    sta       >MPT.PRB
                    lda       #MK_10MS
                    sta       >MPT.PRB
                    lda       >MPT.PRB            forget an old flag
                    puls      cc,pc

                    emod
eom                 equ       *
                    end
