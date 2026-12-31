********************************************************************
* Clock - NitrOS-9 Level 1 system clock of the Tavernier board
*
* Derived from level1/modules/clock.asm (NitrOS-9), without the code
* of the other machines.
*
* The tick is the timer 1 of the MC6840 at $EB08 : continuous mode,
* E clock (1 MHz), IRQ enabled.  The date is kept by Clock2
* (clock2_soft).
********************************************************************

                    nam       Clock
                    ttl       Tavernier system clock

                    ifp1
                    use       defsfile
                    endc

tylg                set       Systm+Objct
atrv                set       ReEnt+rev
rev                 set       8
edition             set       9

PTM_CONTROL13       equ       $EB08               write : control register 1 or 3
PTM_CONTROL2        equ       $EB09               write : control register 2
PTM_STATUS          equ       $EB09               read  : status register
PTM_COUNTER1        equ       $EB0A               timer 1 : latch and counter

TICK_LATCH          equ       (1000000/TkPerSec)-1
SELECT_CR1          equ       $01                 CR2 : address 0 is CR1
CR1_RESET           equ       $01                 all timers held in reset
                    ifdef     ExtClock
CR1_RUN             equ       $40                 IRQ enabled, C1 (1 MHz), continuous
                    else
CR1_RUN             equ       $42                 IRQ enabled, E clock, continuous
                    endc

TkPerTS             equ       TkPerSec/10         ticks per time slice

                    mod       len,name,tylg,atrv,init,0

name                fcs       "Clock"
                    fcb       edition

* service calls installed by this module
NewSvc              fcb       F$Time
                    fdb       FTime-*-2
                    fcb       F$VIRQ
                    fdb       FVIRQ-*-2
                    fcb       F$STime
                    fdb       FSTime-*-2
                    fcb       $80                 end of the table

*------------------------------------------------------------
* F$STime : copy the time packet, then give it to Clock2
*
FSTime              ldx       R$X,u
                    ldd       ,x
                    std       <D.Year
                    ldd       2,x
                    std       <D.Day
                    ldd       4,x
                    std       <D.Min
                    lda       #TkPerSec           start of a second
                    sta       <D.Tick
                    ldx       <D.Clock2
                    beq       stime_done
                    clra
                    jmp       $06,x               SetTime entry of Clock2
stime_done          rts

*------------------------------------------------------------
* Initialization : called by the kernel on the first F$STime
*
Clock2Name          fcs       "Clock2"

init                pshs      dp,cc
                    clra
                    tfr       a,dp
                    leax      <Clock2Name,pcr
                    lda       #Sbrtn+Objct
                    os9       F$Link
                    bcc       link_ok
                    ldy       #$0000              no Clock2
link_ok             puls      cc,dp
                    sty       <D.Clock2

* the kernel has already stored the time : only start the second
                    ldb       #TkPerSec
                    stb       <D.TSec
                    stb       <D.Tick
                    ldb       #TkPerTS
                    stb       <D.TSlice
                    stb       <D.Slice
                    leax      SvcIRQ,pcr
                    stx       <D.IRQ

                    leay      NewSvc,pcr
                    os9       F$SSvc

                    ldy       <D.Clock2
                    beq       start_timer
                    jsr       ,y                  init entry of Clock2

start_timer         clrb                          no error
                    pshs      cc
                    orcc      #IntMasks
                    lda       #SELECT_CR1
                    sta       PTM_CONTROL2
                    lda       #CR1_RESET
                    sta       PTM_CONTROL13
                    ldd       #TICK_LATCH
                    std       PTM_COUNTER1
                    lda       #CR1_RUN
                    sta       PTM_CONTROL13
                    puls      cc,pc

*------------------------------------------------------------
* IRQ entry point
*
SvcIRQ              clra
                    tfr       a,dp
                    lda       PTM_STATUS
                    bita      #$01                timer 1 ?
                    bne       tick
                    jmp       [>D.SvcIRQ]         an other interrupt

tick                ldd       PTM_COUNTER1        clears the interrupt flag
                    dec       <D.Tick
                    bne       virq_scan
                    ldb       <D.Sec
                    incb
                    cmpb      #60
                    bcs       store_second
                    ldx       <D.Clock2
                    beq       reload_tick
                    jsr       $03,x               GetTime entry : next minute
                    fcb       $8C                 skip the next 2 bytes
store_second        stb       <D.Sec
reload_tick         lda       <D.TSec
                    sta       <D.Tick

* virtual interrupts
virq_scan           clra
                    pshs      a                   flag : a VIRQ fired
                    ldy       <D.CLTb
                    bra       virq_next
virq_loop           ldd       Vi.Cnt,x
                    subd      #$0001
                    bne       virq_save
                    lda       #$01
                    sta       ,s
                    lda       Vi.Stat,x
                    beq       virq_one_shot
virq_flag           ora       #Vi.IFlag
                    sta       Vi.Stat,x
                    ldd       Vi.Rst,x
virq_save           std       Vi.Cnt,x
virq_next           ldx       ,y++
                    bne       virq_loop
                    lda       ,s+
                    beq       go_alternate
                    ldx       <D.Proc
                    beq       system_poll
                    tst       P$State,x
                    bpl       user_poll
system_poll         jsr       [>D.Poll]
                    bcc       system_poll
go_alternate        jmp       [>D.AltIRQ]         time slicing of the kernel

virq_one_shot       bsr       DelVIRQ
                    bra       virq_flag

user_poll           leay      >user_routine,pcr
                    jmp       [>D.URtoSs]         user to system state
user_routine        jsr       [>D.Poll]
                    bcc       user_routine
                    ldx       <D.Proc
                    ldb       P$State,x
                    andb      #^SysState
                    stb       P$State,x
                    ldd       <P$SWI2,x
                    std       <D.SWI2
                    ldd       <D.UsrIRQ
                    std       <D.SvcIRQ
                    bra       go_alternate

DelVIRQ             pshs      y,x
delete_loop         ldx       ,y++
                    stx       -$04,y
                    bne       delete_loop
                    puls      y,x
                    leay      -2,y
                    rts

*------------------------------------------------------------
* F$VIRQ : install or remove a virtual interrupt
*
FVIRQ               pshs      cc
                    orcc      #IntMasks
                    ldy       <D.CLTb
                    ldx       <D.Init
                    ldb       PollCnt,x
                    ldx       R$X,u
                    beq       virq_remove
                    tst       ,y
                    beq       virq_store
                    subb      #$02
                    lslb
                    leay      b,y
                    tst       ,y
                    bne       table_full
virq_search         tst       ,--y
                    beq       virq_search
                    leay      $02,y
virq_store          ldx       R$Y,u
                    stx       ,y
                    ldy       R$D,u
                    sty       ,x
                    bra       virq_done
virq_remove         leax      R$Y,u
virq_find           tst       ,y
                    beq       virq_done
                    cmpx      ,y++
                    bne       virq_find
                    bsr       DelVIRQ
virq_done           puls      cc
                    clrb
                    rts
table_full          puls      cc
                    comb
                    ldb       #E$Poll
                    rts

*------------------------------------------------------------
* F$Time
*
FTime               ldx       R$X,u
                    ldd       <D.Year
                    std       ,x
                    ldd       <D.Day
                    std       2,x
                    ldd       <D.Min
                    std       4,x
                    clrb
                    rts

                    emod
len                 equ       *
                    end
