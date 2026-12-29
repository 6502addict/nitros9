********************************************************************
* boot.asm - TAVBUG boot sector of the NitrOS-9 floppy (stage 1)
*
* The command U of SBUG reads track 0 sector 1 of the drive 0 at $C000
* and jumps to $C000.
*
* This sector is also the identification sector (LSN0) of OS-9 :
*   offset $00 : 00 03    NEG <$03     (start of DD.TOT, harmless)
*   offset $02 : 20 0A    BRA $C00E    (end of DD.TOT and DD.TKS)
*   offset $0E : 20 5A    BRA $C06A    (DD.DSK, patched by mkdisk.sh)
*   offset $6A : this code (ToolShed uses the bytes before)
*
* There is not enough room here for the whole loader : this code only
* reads the first sector of the boot file (DD.BT), which is boot2.asm.
********************************************************************

WD_COMMAND          equ       $E018               command and status
WD_TRACK            equ       $E019
WD_SECTOR           equ       $E01A
WD_DATA             equ       $E01B
DRIVE_SELECT        equ       $E014               bits 1-0 = drive, bit 6 = side

BOOT_LSN            equ       $C016               low 16 bits of DD.BT

STAGE2              equ       $9000               free RAM, out of the loaded image
TRACK_NUMBER        equ       $9100               logical track : cylinder * 2 + side
SECTOR_NUMBER       equ       $9101               1 to 10

                    org       $C06A

start               orcc      #$50
                    lds       #$9F00

                    ldd       BOOT_LSN            LSN to track and sector : divide by 10
                    ldx       #0
divide_loop         subd      #10
                    blo       divide_done
                    leax      1,x
                    bra       divide_loop
divide_done         addd      #11                 B = sector, 1 to 10
                    stb       SECTOR_NUMBER
                    tfr       x,d
                    stb       TRACK_NUMBER

                    lda       TRACK_NUMBER
                    lsra                          A = cylinder, carry = side
                    ldb       #0                  keeps the carry
                    bcc       side_selected
                    ldb       #$40                side 1
                    lda       SECTOR_NUMBER       FLEX numbering : 11 to 20
                    adda      #10
                    sta       SECTOR_NUMBER
                    lda       TRACK_NUMBER
                    lsra
side_selected       stb       DRIVE_SELECT        drive 0
                    sta       WD_DATA
                    lda       #$1F                seek
                    sta       WD_COMMAND
                    bsr       delay
wait_seek           ldb       WD_COMMAND
                    bitb      #$01
                    bne       wait_seek

                    lda       SECTOR_NUMBER
                    sta       WD_SECTOR
                    ldb       #$8C                read sector
                    stb       WD_COMMAND
                    bsr       delay

                    ldy       #STAGE2
transfer_loop       bitb      #$02                data request ?
                    beq       no_data
                    lda       WD_DATA
                    sta       ,y+
no_data             ldb       WD_COMMAND
                    bitb      #$01                busy ?
                    bne       transfer_loop
                    andb      #$1C                read error : back to TAVBUG
                    bne       read_error
                    jmp       STAGE2
read_error          jmp       [$FFFE]

* the WD1795 needs some time before its status is valid
delay               bsr       delay_end
                    bsr       delay_end
                    ldb       WD_COMMAND
delay_end           rts

                    end       start
