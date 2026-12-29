********************************************************************
* boot2.asm - second stage of the NitrOS-9 Level 2 boot of the
* Tavernier with DAT (first sector of the boot file, loaded at $EC00
* by boot.asm)
*
* The rest of the boot file is the kernel, then the modules, both
* padded to a whole number of sectors.
*
* This code runs in the block $E, which is never remapped : it can set
* the whole map first (logical = physical, bank 0), then read
*
*     modules   at $8000 (blocks $08 to $0B)
*     kernel    at $CC00 (blocks $0C and $0D)
*
* mkdisk.sh gives : KRN_SECTORS, MODULE_SECTORS, MODULE_SIZE, KRN_START
********************************************************************

WD_COMMAND          equ       $E000               WD1795 command and status
WD_TRACK            equ       $E001
WD_SECTOR           equ       $E002
WD_DATA             equ       $E003

DAT_REGISTERS       equ       $FFF0               write only, complement of the block
MODULES             equ       $8000
KERNEL              equ       $CC00

TRACK_NUMBER        equ       $ED00               logical track : cylinder * 2 + side
SECTOR_NUMBER       equ       $ED01               1 to 10, set by boot.asm
SECTOR_COUNT        equ       $ED02

                    org       $EC00

start               orcc      #$50
                    lds       #$EF00              in the block $E too

* TAVBUG has left the page 1 : map the blocks $0 to $E of the bank 0
                    ldx       #DAT_REGISTERS
                    lda       #$FF                complement of block 0
set_entry           sta       ,x+
                    deca
                    cmpa      #$F0
                    bne       set_entry

* clear the globals (blocks 0 and 1) and the blocks 8 to $D
                    ldx       #$0000
                    ldy       #$2000
                    bsr       clear
                    ldx       #MODULES
                    ldy       #$E000
                    bsr       clear

* the kernel, then the modules : they follow each other on the disk
                    ldy       #KERNEL
                    ldb       #KRN_SECTORS
                    bsr       load
                    ldy       #MODULES
                    ldb       #MODULE_SECTORS
                    bsr       load

                    clra
                    tfr       a,dp
                    lds       #$1F00
                    ldy       #MODULE_SIZE
                    jmp       >KRN_START

* clear from X up to Y
clear               pshs      y
clear_byte          clr       ,x+
                    cmpx      ,s
                    bne       clear_byte
                    puls      y,pc

* load B sectors at Y
load                stb       SECTOR_COUNT
load_sector         inc       SECTOR_NUMBER       the sector after the last one
                    lda       SECTOR_NUMBER
                    cmpa      #11
                    bne       same_track
                    lda       #1
                    sta       SECTOR_NUMBER
                    inc       TRACK_NUMBER
same_track          bsr       read_sector
                    dec       SECTOR_COUNT
                    bne       load_sector
                    rts

* read the sector TRACK_NUMBER / SECTOR_NUMBER at Y
read_sector         lda       TRACK_NUMBER
                    lsra                          A = cylinder, carry = side
                    ldb       #$8C                read sector
                    bcc       side_selected
                    orb       #$02                side 1
side_selected       pshs      b
                    cmpa      WD_TRACK
                    beq       on_cylinder
                    sta       WD_DATA
                    lda       #$1C                seek
                    sta       WD_COMMAND
                    bsr       delay
wait_seek           ldb       WD_COMMAND
                    bitb      #$01
                    bne       wait_seek
on_cylinder         lda       SECTOR_NUMBER
                    sta       WD_SECTOR
                    puls      b
                    stb       WD_COMMAND
                    bsr       delay

transfer_loop       bitb      #$02                data request ?
                    beq       no_data
                    lda       WD_DATA
                    sta       ,y+
no_data             ldb       WD_COMMAND
                    bitb      #$01                busy ?
                    bne       transfer_loop
                    andb      #$1C                read error : back to TAVBUG
                    bne       read_error
                    rts
read_error          jmp       [$FFFE]

* the WD1795 needs some time before its status is valid
delay               bsr       delay_end
                    bsr       delay_end
                    ldb       WD_COMMAND
delay_end           rts

boot2_end
                    fill      $00,$ED00-boot2_end
                    end       start
