********************************************************************
* rbwd1795 - floppy driver for the Tavernier board (WD1795)
*
* The transfers are polled (DRQ), as TAVBUG does : no interrupt, no
* DMA.  IRQ and FIRQ are masked while a sector is transferred.
*
* Disk : 256 byte sectors numbered from 1 on each side.  A logical
* sector number is turned into cylinder, side and sector with the
* geometry written in LSN 0 (the one of the descriptor until LSN 0 is
* read), so an image of another size can be mounted : up to 255
* cylinders, 2 sides, 127 sectors per side (16 MB).
*
* Drives : the board can select 3 drives, /d3 exists only in the
* emulator (bits 0-1 = 11 and bit 4 = 0).
*
* Not done : format (SS.WTrk) and double density.
********************************************************************

                    nam       rbwd1795
                    ttl       Tavernier floppy driver

                    ifp1
                    use       defsfile
                    endc

tylg                set       Drivr+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

N.Drives            equ       4

* WD1795 registers, offsets from V.PORT ($E000)
WD_Command          equ       0                   write
WD_Status           equ       0                   read
WD_Track            equ       1
WD_Sector           equ       2
WD_Data             equ       3

* drive select register of the board
DriveSelect         equ       $E080

* WD1795 commands
CMD_Restore         equ       $0C                 load head, verify
CMD_Seek            equ       $1C                 load head, verify
CMD_Read            equ       $8C                 256 byte sector, 15 ms delay
CMD_Write           equ       $AC
CMD_Force           equ       $D0
CMD_SideBit         equ       $02                 side output (SSO)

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
current_side        rmb       1                   0 or CMD_SideBit
current_cylinder    rmb       1
current_sector      rmb       1
sectors_side        rmb       1                   sectors per track of one side
sides               rmb       1                   1 or 2
sectors_cylinder    rmb       2                   sectors_side * sides
size                equ       .

                    fcb       DIR.+SHARE.+PEXEC.+PWRIT.+PREAD.+EXEC.+UPDAT.
name                fcs       /rbwd1795/
                    fcb       edition

start               lbra      Init
                    lbra      Read
                    lbra      Write
                    lbra      GetStat
                    lbra      SetStat
                    lbra      Term

* values of the drive select register : NOT(drive + 1), single density.
* $EF is the fourth drive of the emulator
drive_codes         fcb       $FE,$FD,$FC,$EF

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
                    ora       current_side,u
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
                    ora       current_side,u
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
                    leax      drive_codes,pcr
                    lda       b,x
                    sta       DriveSelect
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
                    lbne      bad_sector
                    pshs      x                   keep the sector number
                    lbsr      get_geometry
                    puls      x
                    lbcs      bad_sector
* cylinder : divide the sector number by the sectors per cylinder
                    tfr       x,d
                    clr       current_cylinder,u
divide              cmpd      sectors_cylinder,u
                    blo       divided
                    subd      sectors_cylinder,u
                    inc       current_cylinder,u
                    bne       divide
                    lbra      bad_sector
* side : what remains is less than 2 * sectors_side, so it fits in B
divided             clr       current_side,u
                    cmpb      sectors_side,u
                    blo       side_found
                    subb      sectors_side,u
                    lda       #CMD_SideBit
                    sta       current_side,u
side_found          incb                          sectors are numbered from 1
                    stb       current_sector,u
* select the drive and move the head
                    lbsr      select_drive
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
* get_geometry - sectors per side and sides of the disk in the drive,
* Y = path descriptor, U = static.  Returns carry set for a bad drive
* or a geometry which the controller cannot address
********************************************************************
get_geometry        lda       PD.DRV,y
                    cmpa      #N.Drives
                    bhs       bad_geometry
                    ldx       PD.DTB,y            drive table : copy of LSN 0
                    ldd       DD.SPT,x
                    beq       from_descriptor     LSN 0 not read yet
                    tsta
                    bne       bad_geometry
                    cmpb      #127
                    bhi       bad_geometry
                    stb       sectors_side,u
                    ldb       DD.FMT,x
                    andb      #FMT.SIDE
                    beq       one_side
                    ldb       #1
one_side            incb
                    bra       set_sides
from_descriptor     ldb       PD.SCT+1,y
                    stb       sectors_side,u
                    ldb       PD.SID,y
set_sides           stb       sides,u
                    lda       sectors_side,u
                    mul                           D = sectors per cylinder
                    std       sectors_cylinder,u
                    clrb
                    rts

bad_geometry        comb
                    rts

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
