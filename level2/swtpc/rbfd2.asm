********************************************************************
* rbfd2 - floppy driver for the SWTPC floppy controllers (FD-2, DC-x,
* WD1771/179x family)
*
* The transfers are polled (DRQ) : no interrupt, no DMA.  IRQ and FIRQ
* are masked while a sector is transferred.
*
* Disk : 256 byte sectors.  The drive and the side are in the drive
* select register.  The sectors are numbered as FLEX does : 1 to 10 on
* the side 0, 11 to 20 on the side 1.
*
* Not done : format (SS.WTrk) and double density.
********************************************************************

                    nam       rbfd2
                    ttl       SWTPC floppy driver

                    ifp1
                    use       defsfile
                    endc

tylg                set       Drivr+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

N.Drives            equ       2

* controller registers, offsets from V.PORT ($E018)
WD_Command          equ       0                   write
WD_Status           equ       0                   read
WD_Track            equ       1
WD_Sector           equ       2
WD_Data             equ       3

* drive select register : bits 1-0 = drive, bit 6 = side
DriveSelect         equ       $E014

* WD1795 commands
CMD_Restore         equ       $0F                 load head, verify, 20 ms (as SBUG)
CMD_Seek            equ       $1F                 load head, verify, 20 ms
CMD_Read            equ       $8C                 256 byte sector, 15 ms delay
CMD_Write           equ       $AC
CMD_Force           equ       $D0
DRV_SideBit         equ       $40                 side 1 in the drive select register

* WD1795 status bits
STA_Busy            equ       $01
STA_DRQ             equ       $02
STA_Lost            equ       $04
STA_CRC             equ       $08
STA_NotFound        equ       $10                 seek error for a type I command
STA_Protected       equ       $40
STA_NotReady        equ       $80

                    mod       eom,name,tylg,atrv,start,size

                    rmb       DRVBEG+(DRVMEM*N.Drives)
current_side        rmb       1                   0 or DRV_SideBit
current_cylinder    rmb       1
current_sector      rmb       1
size                equ       .

                    fcb       DIR.+SHARE.+PEXEC.+PWRIT.+PREAD.+EXEC.+UPDAT.
name                fcs       /rbfd2/
                    fcb       edition

start               lbra      Init
                    lbra      Read
                    lbra      Write
                    lbra      GetStat
                    lbra      SetStat
                    lbra      Term

********************************************************************
* Init - Y = device descriptor, U = device static storage
********************************************************************
Init                ldb       #N.Drives
                    stb       V.NDRV,u
                    leax      DRVBEG,u            first drive table
                    lda       #$FF
init_drive          sta       DD.TOT,x            not zero : LSN 0 can be read
                    sta       V.TRAK,x            head position unknown
                    leax      DRVMEM,x
                    decb
                    bne       init_drive
                    ldx       V.PORT,u
                    lda       #CMD_Force          stop any command
                    sta       WD_Command,x
                    lbsr      short_delay
                    lda       WD_Status,x
GetStat             clrb
Term                rts

********************************************************************
* Read - B:X = logical sector number, Y = path descriptor, U = static
********************************************************************
Read                pshs      x,b                 keep the sector number
                    lbsr      seek_sector
                    bcs       read_error
                    lda       #CMD_Read
                    lbsr      read_sector
                    bcs       read_error
* LSN 0 : keep a copy of the disk description in the drive table
                    ldx       1,s
                    bne       read_done
                    tst       ,s
                    bne       read_done
                    ldx       PD.BUF,y
                    pshs      y
                    ldy       PD.DTB,y
                    ldb       #DD.SIZ
copy_lsn0           lda       ,x+
                    sta       ,y+
                    decb
                    bne       copy_lsn0
                    puls      y
read_done           leas      3,s
                    clrb
                    rts

read_error          leas      3,s                 carry and B are kept
                    rts

********************************************************************
* Write - B:X = logical sector number, Y = path descriptor, U = static
********************************************************************
Write               lbsr      seek_sector
                    bcs       write_exit
                    lda       #CMD_Write
                    lbsr      write_sector
write_exit          rts

********************************************************************
* SetStat - A = function code
********************************************************************
SetStat             ldx       PD.RGS,y            registers of the caller
                    ldb       R$B,x
                    cmpb      #SS.Reset
                    bne       unknown_service
                    lbsr      select_drive
                    bcs       setstat_exit
                    lbsr      restore
setstat_exit        rts

unknown_service     comb
                    ldb       #E$UnkSvc
                    rts

********************************************************************
* select_drive - Y = path descriptor
* Returns X = address of the controller
********************************************************************
select_drive        ldb       PD.DRV,y
                    cmpb      #N.Drives
                    bhs       bad_unit
                    orb       current_side,u
                    stb       DriveSelect
                    ldx       V.PORT,u
                    clrb
                    rts

bad_unit            comb
                    ldb       #E$Unit
                    rts

********************************************************************
* restore - put the head of the selected drive on cylinder 0
* X = controller, Y = path descriptor
********************************************************************
restore             lda       #CMD_Restore
                    sta       WD_Command,x
                    lbsr      wait_ready
                    bcs       restore_exit
                    pshs      x
                    ldx       PD.DTB,y
                    clr       V.TRAK,x
                    puls      x
                    clrb
restore_exit        rts

********************************************************************
* seek_sector - B:X = logical sector number
* Selects the drive, moves the head, sets the sector register.
* Returns X = address of the controller
********************************************************************
seek_sector         tstb                          more than 65535 sectors ?
                    bne       bad_sector
* cylinder and side : divide the sector number by the sectors per track
                    tfr       x,d
                    clr       current_cylinder,u
divide              cmpd      PD.SCT,y
                    blo       divided
                    subd      PD.SCT,y
                    inc       current_cylinder,u  counts tracks, both sides
                    bne       divide
                    bra       bad_sector
divided             incb                          sectors are numbered from 1
                    stb       current_sector,u
                    clr       current_side,u
                    lda       PD.SID,y
                    cmpa      #2
                    bne       check_cylinder
                    lsr       current_cylinder,u  two sides : bit 0 is the side
                    bcc       check_cylinder
                    lda       #DRV_SideBit
                    sta       current_side,u
                    ldb       current_sector,u    FLEX numbering : the side 1 goes on
                    addb      PD.SCT+1,y
                    stb       current_sector,u
check_cylinder      ldb       current_cylinder,u
                    cmpb      PD.CYL+1,y
                    bhs       bad_sector
* select the drive and move the head
                    bsr       select_drive
                    bcs       seek_exit
                    pshs      x
                    ldx       PD.DTB,y
                    lda       V.TRAK,x
                    puls      x
                    cmpa      #$FF                position unknown ?
                    bne       position_known
                    bsr       restore
                    bcs       seek_exit
                    clra
position_known      sta       WD_Track,x          the drives share this register
                    lda       current_cylinder,u
                    sta       WD_Data,x
                    lda       #CMD_Seek
                    sta       WD_Command,x
                    bsr       wait_ready
                    bcs       seek_exit
                    bitb      #STA_NotFound
                    bne       bad_seek
                    pshs      x
                    ldx       PD.DTB,y
                    lda       current_cylinder,u
                    sta       V.TRAK,x
                    puls      x
                    lda       current_sector,u
                    sta       WD_Sector,x
                    clrb
seek_exit           rts

bad_sector          comb
                    ldb       #E$Sect
                    rts

bad_seek            bsr       forget_position
                    comb
                    ldb       #E$Seek
                    rts

forget_position     pshs      x
                    ldx       PD.DTB,y
                    lda       #$FF
                    sta       V.TRAK,x
                    puls      x,pc

********************************************************************
* wait_ready - wait for the end of a type I command
* Returns B = status
********************************************************************
wait_ready          bsr       short_delay         the busy bit is not set at once
                    pshs      y
                    ldy       #0
wait_busy           ldb       WD_Status,x
                    bitb      #STA_Busy
                    beq       now_ready
                    bsr       short_delay
                    leay      -1,y
                    bne       wait_busy
                    lda       #CMD_Force
                    sta       WD_Command,x
                    puls      y
                    bsr       forget_position
                    comb
                    ldb       #E$NotRdy
                    rts

now_ready           puls      y
                    clra                          clear carry, B is kept
                    rts

* about 60 us at 1 MHz
short_delay         pshs      a
                    lda       #8
delay_loop          deca
                    bne       delay_loop
                    puls      a,pc

********************************************************************
* read_sector - A = command, X = controller, Y = path descriptor
********************************************************************
read_sector         pshs      cc,y,u
                    orcc      #IntMasks           a byte must not be lost
                    ldu       PD.BUF,y
                    sta       WD_Command,x
                    bsr       short_delay
                    ldy       #0                  time limit for the first byte
read_first          ldb       WD_Status,x
                    bitb      #STA_DRQ
                    bne       read_byte
                    bitb      #STA_Busy
                    beq       read_end
                    leay      -1,y
                    bne       read_first
                    lbra      timeout
read_next           ldb       WD_Status,x
                    bitb      #STA_DRQ
                    bne       read_byte
                    bitb      #STA_Busy
                    bne       read_next
                    bra       read_end
read_byte           lda       WD_Data,x
                    sta       ,u+
                    bra       read_next

read_end            puls      cc,y,u
                    bitb      #STA_NotReady
                    lbne      not_ready
                    bitb      #STA_NotFound+STA_CRC+STA_Lost
                    bne       read_failed
                    clrb
                    rts

read_failed         lbsr      forget_position     restore before the next access
                    comb
                    ldb       #E$Read
                    rts

********************************************************************
* write_sector - A = command, X = controller, Y = path descriptor
********************************************************************
write_sector        pshs      cc,y,u
                    orcc      #IntMasks
                    ldu       PD.BUF,y
                    sta       WD_Command,x
                    lbsr      short_delay
                    ldy       #0
write_first         ldb       WD_Status,x
                    bitb      #STA_DRQ
                    bne       write_byte
                    bitb      #STA_Busy
                    beq       write_end
                    leay      -1,y
                    bne       write_first
                    bra       timeout
write_next          ldb       WD_Status,x
                    bitb      #STA_DRQ
                    bne       write_byte
                    bitb      #STA_Busy
                    bne       write_next
                    bra       write_end
write_byte          lda       ,u+
                    sta       WD_Data,x
                    bra       write_next

write_end           puls      cc,y,u
                    bitb      #STA_NotReady
                    bne       not_ready
                    bitb      #STA_Protected
                    bne       protected
                    bitb      #STA_NotFound+STA_CRC+STA_Lost
                    bne       write_failed
                    clrb
                    rts

write_failed        lbsr      forget_position
                    comb
                    ldb       #E$Write
                    rts

protected           comb
                    ldb       #E$WP
                    rts

not_ready           comb
                    ldb       #E$NotRdy
                    rts

timeout             lda       #CMD_Force
                    sta       WD_Command,x
                    puls      cc,y,u
                    bra       not_ready

                    emod
eom                 equ       *
                    end
