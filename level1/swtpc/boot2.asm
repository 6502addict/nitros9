********************************************************************
* boot2.asm - second stage of the NitrOS-9 boot (first sector of the
* boot file, loaded at $9000 by boot.asm)
*
* Reads the rest of the boot file at $A000 and jumps to it.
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
BOOT_SIZE           equ       $C018               DD.BSZ
SECTOR_COUNT        equ       $9102
LOAD_ADDRESS        equ       $A000

                    org       STAGE2

start               ldd       BOOT_SIZE           read it before the image covers it
                    addd      #255
                    deca                          this sector is already loaded
                    sta       SECTOR_COUNT

* stage 1 has left 11 to 20 in SECTOR_NUMBER on the side 1
                    lda       SECTOR_NUMBER
                    cmpa      #10
                    bls       sector_ok
                    suba      #10
                    sta       SECTOR_NUMBER

sector_ok           ldy       #LOAD_ADDRESS
                    bra       sector_done         go to the sector after this one

next_sector         lda       TRACK_NUMBER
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
                    andb      #$1C                read error : back to TAVBUG
                    beq       sector_done
                    jmp       [$FFFE]

sector_done         inc       SECTOR_NUMBER
                    lda       SECTOR_NUMBER
                    cmpa      #11
                    bne       same_track
                    lda       #1
                    sta       SECTOR_NUMBER
                    inc       TRACK_NUMBER
same_track          dec       SECTOR_COUNT
                    bpl       next_sector
                    jmp       LOAD_ADDRESS

* the WD1795 needs some time before its status is valid
delay               bsr       delay_end
                    bsr       delay_end
                    ldb       WD_COMMAND
delay_end           rts

                    fill      $00,STAGE2+256-*
                    end       start
