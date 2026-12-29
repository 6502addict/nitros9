********************************************************************
* boot2.asm - second stage of the NitrOS-9 Level 2 boot of the S/09
* (first sector of the boot file, loaded at $9000 by boot.asm)
*
* The rest of the boot file is the kernel, then the modules, both
* padded to a whole number of sectors.  They are read directly in
* their physical blocks, through the window $8000-$8FFF :
*
*     kernel    block $0C offset $C00, then block $0D
*     modules   blocks $08 to $0B
*
* Then the pages get the blocks of the same number (except the page 9
* where this code runs, done by the kernel) and Krn is entered.
*
* mkdisk.sh gives : KRN_SECTORS, MODULE_SECTORS, MODULE_SIZE, KRN_START
********************************************************************

WD_COMMAND          equ       $E018               command and status
WD_TRACK            equ       $E019
WD_SECTOR           equ       $E01A
WD_DATA             equ       $E01B
DRIVE_SELECT        equ       $E014               bits 1-0 = drive, bit 6 = side

DAT_REGISTERS       equ       $FFF0
WINDOW_ENTRY        equ       $FFF8               $8000-$8FFF
WINDOW              equ       $8000

TRACK_NUMBER        equ       $9100               logical track : cylinder * 2 + side
SECTOR_NUMBER       equ       $9101               1 to 10, set by boot.asm
BLOCK_NUMBER        equ       $9102               block seen in the window
SECTOR_COUNT        equ       $9103

                    org       $9000

start               lds       #$9F00

* boot.asm has left 11 to 20 in SECTOR_NUMBER on the side 1
                    lda       SECTOR_NUMBER
                    cmpa      #10
                    bls       sector_ok
                    suba      #10
                    sta       SECTOR_NUMBER

* clear the blocks 0 and 1 (globals) and 8 to $0D (modules and kernel)
sector_ok           clra
clear_block         bsr       map_block
                    ldx       #WINDOW
clear_byte          clr       ,x+
                    cmpx      #WINDOW+$1000
                    bne       clear_byte
                    lda       BLOCK_NUMBER
                    inca
                    cmpa      #$02
                    bne       next_clear
                    lda       #$08
next_clear          cmpa      #$0E
                    bne       clear_block

* the kernel
                    lda       #$0C
                    ldy       #WINDOW+$C00
                    ldb       #KRN_SECTORS
                    bsr       load

* the modules
                    lda       #$08
                    ldy       #WINDOW
                    ldb       #MODULE_SECTORS
                    bsr       load

* linear map : entry = complement of the page, except the page 9
                    ldx       #DAT_REGISTERS
                    lda       #$FF
set_entry           cmpa      #$F6                page 9 ?
                    beq       skip_entry
                    sta       ,x
skip_entry          leax      1,x
                    deca
                    cmpa      #$EF
                    bne       set_entry

                    clra
                    tfr       a,dp
                    lds       #$1F00
                    ldy       #MODULE_SIZE
                    jmp       >KRN_START

* A = physical block to see in the window
map_block           sta       BLOCK_NUMBER
                    coma                          the DAT takes the complement
                    sta       >WINDOW_ENTRY
                    rts

* load B sectors in the block A, from the address Y of the window
load                stb       SECTOR_COUNT
                    bsr       map_block
load_sector         inc       SECTOR_NUMBER       the sector after the last one
                    lda       SECTOR_NUMBER
                    cmpa      #11
                    bne       same_track
                    lda       #1
                    sta       SECTOR_NUMBER
                    inc       TRACK_NUMBER
same_track          cmpy      #WINDOW+$1000       next block ?
                    bne       same_block
                    ldy       #WINDOW
                    lda       BLOCK_NUMBER
                    inca
                    bsr       map_block
same_block          bsr       read_sector
                    dec       SECTOR_COUNT
                    bne       load_sector
                    rts

* read the sector TRACK_NUMBER / SECTOR_NUMBER at Y
read_sector         lda       TRACK_NUMBER
                    lsra                          A = cylinder, carry = side
                    ldb       #0                  keeps the carry
                    pshs      b                   sector offset on this side
                    bcc       side_selected
                    ldb       #10                 FLEX numbering : 11 to 20
                    stb       ,s
                    ldb       #$40                side 1
side_selected       stb       DRIVE_SELECT        drive 0
                    cmpa      WD_TRACK
                    beq       on_cylinder
                    sta       WD_DATA
                    lda       #$1F                seek
                    sta       WD_COMMAND
                    bsr       delay
wait_seek           ldb       WD_COMMAND
                    bitb      #$01
                    bne       wait_seek
on_cylinder         puls      a
                    adda      SECTOR_NUMBER
                    sta       WD_SECTOR
                    ldb       #$8C                read sector
                    stb       WD_COMMAND
                    bsr       delay

transfer_loop       bitb      #$02                data request ?
                    beq       no_data
                    lda       WD_DATA
                    sta       ,y+
no_data             ldb       WD_COMMAND
                    bitb      #$01                busy ?
                    bne       transfer_loop
                    andb      #$1C                read error : back to S-BUG
                    bne       read_error
                    rts
read_error          jmp       [$FFFE]

* the WD needs some time before its status is valid
delay               bsr       delay_end
                    bsr       delay_end
                    ldb       WD_COMMAND
delay_end           rts

boot2_end
                    fill      $00,$9100-boot2_end
                    end       start
