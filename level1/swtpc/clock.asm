********************************************************************
* Clock - NitrOS-9 Level 1 system clock of the SWTPC S/09
*
* Derived from level1/modules/clock.asm (NitrOS-9), without the code
* of the other machines.
*
* The tick is the periodic interrupt of the MC146818 of the PT-6818
* board : 64 Hz.  The date is read from the same chip by Clock2
* (clock2_146818).
*
* The address of the board is RTCBase (see swtpc.d).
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

* MC146818 registers
R_A                 equ       10                  divider and periodic rate
R_B                 equ       11                  control
R_C                 equ       12                  interrupt flags, cleared by a read

A_RATE_64HZ         equ       $0A
A_DIVIDER           equ       $70
A_DIVIDER_32KHZ     equ       $20
B_SET               equ       $80
B_PIE               equ       $40                 periodic interrupt enable
C_PF                equ       $40                 periodic flag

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

* last second and last tick : the first tick reads the chip
                    ldd       #59*256+$01
                    std       <D.Sec
                    ldb       #TkPerSec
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

* keep the divider of the board (it depends on its crystal), set the rate
start_timer         clrb                          no error
                    pshs      cc
                    orcc      #IntMasks
                    lda       #R_A
                    sta       >RTC.Idx
                    lda       >RTC.Dat
                    anda      #A_DIVIDER
                    cmpa      #$60                divider held in reset ?
                    blo       divider_ok
                    lda       #A_DIVIDER_32KHZ
divider_ok          ora       #A_RATE_64HZ
                    sta       >RTC.Dat
                    lda       #R_B
                    sta       >RTC.Idx
                    lda       >RTC.Dat
                    anda      #^B_SET
                    ora       #B_PIE
                    sta       >RTC.Dat
                    lda       #R_C                forget an old flag
                    sta       >RTC.Idx
                    lda       >RTC.Dat
                    puls      cc,pc

*------------------------------------------------------------
* IRQ entry point
*
SvcIRQ              clra
                    tfr       a,dp
                    lda       #R_C
                    sta       >RTC.Idx
                    lda       >RTC.Dat            reading clears the flags
                    bita      #C_PF
                    bne       tick
                    jmp       [>D.SvcIRQ]         an other interrupt

tick                dec       <D.Tick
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
