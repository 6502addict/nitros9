********************************************************************
* krnp3 - test of the S/09 Level 2 kernel
*
* KrnP2 links and calls krnp3 when it has installed its system calls.
* There is no IOMan yet : this module prints on the ACIA itself and
* never returns.
********************************************************************

                    nam       krnp3
                    ttl       S/09 kernel test

                    use       defsfile

ACIA_STATUS         equ       $E004
ACIA_DATA           equ       $E005

PATTERN_SIZE        equ       200

                    mod       eom,name,Systm+Objct,ReEnt+0,entry,0

name                fcs       /krnp3/
                    fcb       1

entry               leax      msg_title,pcr
                    lbsr      Print
                    lbsr      ShowModules
                    lbsr      TestSystemMemory
                    lbsr      TestProcess
                    leax      msg_done,pcr
                    lbsr      Print
stop                bra       stop

*--------------------------------------------------------------------
* names of the modules of the directory
ShowModules         leax      msg_modules,pcr
                    lbsr      Print
                    ldy       <D.ModDir
next_entry          ldd       MD$MPDAT,y          DAT image of the module
                    beq       skip_module
                    pshs      y
                    ldx       MD$MPtr,y           X = module, Y = image
                    ldy       MD$MPDAT,y
                    ldd       #M$Name
                    os9       F$LDDDXY            D = offset of the name
                    pshs      d
next_letter         ldd       ,s
                    os9       F$LDDDXY            A = one letter
                    pshs      a
                    anda      #$7F
                    lbsr      PutChar
                    ldd       1,s
                    addd      #1
                    std       1,s
                    puls      a
                    tsta
                    bpl       next_letter         bit 7 : last letter
                    leas      2,s
                    puls      y
                    lda       #C$SPAC
                    lbsr      PutChar
skip_module         leay      MD$ESize,y
                    cmpy      <D.ModEnd
                    blo       next_entry
                    leax      msg_end,pcr
                    lbra      Print

*--------------------------------------------------------------------
* F$SRqMem and F$SRtMem : 512 bytes of system memory
TestSystemMemory    leax      msg_memory,pcr
                    lbsr      Print
                    ldd       #512
                    os9       F$SRqMem
                    lbcs      Failed
                    ldd       #$55AA              is it really RAM ?
                    std       ,u
                    std       510,u
                    cmpd      ,u
                    lbne      Failed
                    cmpd      510,u
                    lbne      Failed
                    ldd       #512
                    os9       F$SRtMem
                    lbcs      Failed
                    lbra      Ok

*--------------------------------------------------------------------
* a process descriptor, 8K of memory, a task, a copy in its map
TestProcess         leax      msg_process,pcr
                    lbsr      Print
                    os9       F$AllPrc            U = descriptor
                    lbcs      Failed
                    pshs      u
                    leax      ,u
                    ldd       #$0002              2 blocks from $0000
                    os9       F$AllImg
                    lbcs      Failed
                    ldx       ,s
                    os9       F$AllTsk
                    lbcs      Failed
                    ldd       #2*PATTERN_SIZE     buffers of the system
                    os9       F$SRqMem
                    lbcs      Failed
                    pshs      u                   0,s buffers  2,s descriptor
                    leax      ,u
                    clra
fill_next           sta       ,x+
                    inca
                    cmpa      #PATTERN_SIZE
                    bne       fill_next
                    ldx       2,s
                    lda       <D.SysTsk
                    ldb       P$Task,x
                    ldx       ,s
                    ldu       #$0FA0              across the blocks 0 and 1
                    ldy       #PATTERN_SIZE
                    os9       F$Move
                    lbcs      Failed
                    ldx       2,s
                    lda       P$Task,x
                    ldb       <D.SysTsk
                    ldx       #$0FA0
                    ldu       ,s
                    leau      PATTERN_SIZE,u
                    ldy       #PATTERN_SIZE
                    os9       F$Move
                    lbcs      Failed
                    ldx       ,s
                    leax      PATTERN_SIZE,x
                    clra
check_next          cmpa      ,x+
                    lbne      Failed
                    inca
                    cmpa      #PATTERN_SIZE
                    bne       check_next
                    puls      u                   give everything back
                    ldd       #2*PATTERN_SIZE
                    os9       F$SRtMem
                    lbcs      Failed
                    ldx       ,s
                    os9       F$DelTsk
                    lbcs      Failed
                    ldx       ,s
                    ldd       #$0002
                    os9       F$DelImg
                    lbcs      Failed
                    puls      x
                    lda       P$ID,x
                    os9       F$DelPrc
                    lbcs      Failed
                    lbra      Ok

*--------------------------------------------------------------------
Ok                  leax      msg_ok,pcr
                    bra       Print

* B = error code
Failed              leax      msg_failed,pcr
                    lbsr      Print
                    tfr       b,a
                    lsra
                    lsra
                    lsra
                    lsra
                    lbsr      PrintDigit
                    tfr       b,a
                    anda      #$0F
                    lbsr      PrintDigit
                    leax      msg_end,pcr
                    lbsr      Print
                    lbra      stop

PrintDigit          adda      #'0
                    cmpa      #'9
                    bls       PutChar
                    adda      #7
* A = character
PutChar             pshs      b
wait_tx             ldb       >ACIA_STATUS
                    bitb      #$02
                    beq       wait_tx
                    sta       >ACIA_DATA
                    puls      b,pc

* X = string ended by 0
Print               lda       ,x+
                    beq       printed
                    bsr       PutChar
                    bra       Print
printed             rts

msg_title           fcb       13,10
                    fcc       "krnp3 : KrnP2 is running"
                    fcb       13,10,0
msg_modules         fcc       "modules : "
                    fcb       0
msg_memory          fcc       "system memory : "
                    fcb       0
msg_process         fcc       "process, memory and task : "
                    fcb       0
msg_ok              fcc       "OK"
msg_end             fcb       13,10,0
msg_failed          fcc       "FAILED, error $"
                    fcb       0
msg_done            fcc       "end of the test"
                    fcb       13,10,0

                    emod
eom                 equ       *
                    end
