********************************************************************
* Clock - NitrOS-9 Level 1 system clock of the SWTPC S/09, MP-T version
*
* Derived from level1/modules/clock.asm (NitrOS-9), without the code
* of the other machines.
*
* The tick comes from the MP-T timer board : 100 Hz.  The date is still
* read by Clock2.
********************************************************************

                    nam       Clock
                    ttl       SWTPC system clock

                    ifp1
                    use       defsfile
                    endc

tylg                set       Systm+Objct
atrv                set       ReEnt+rev
rev                 set       8
edition             set       9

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

TickRate            equ       100                 ticks per second
TkPerTS             equ       TickRate/10         ticks per time slice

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
                    lda       #TickRate           start of a second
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

* last second and last tick : the first tick reads the chip
                    ldd       #59*256+$01
                    std       <D.Sec
                    ldb       #TickRate
                    stb       <D.TSec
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

*------------------------------------------------------------
* IRQ entry point
*
SvcIRQ              clra
                    tfr       a,dp
                    lda       >MPT.CRB            bit 7 : the interval is over
                    bmi       tick
                    jmp       [>D.SvcIRQ]         an other interrupt

tick                lda       >MPT.PRB            reading the port clears the flag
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
