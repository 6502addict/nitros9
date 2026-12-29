********************************************************************
* boot2.asm - second stage of the NitrOS-9 boot (first sector of the
* boot file, loaded at $EC00 by boot.asm)
*
* Reads the rest of the boot file at $A000 in the memory page 1 and
* jumps to it.
********************************************************************

WD_COMMAND          equ       $E000               WD1795 command and status
WD_TRACK            equ       $E001
WD_SECTOR           equ       $E002
WD_DATA             equ       $E003

BOOT_LSN            equ       $C116               low 16 bits of DD.BT

STAGE2              equ       $EC00               RAM which is in every page
TRACK_NUMBER        equ       $ED00               logical track : cylinder * 2 + side
SECTOR_NUMBER       equ       $ED01               1 to 10
PIA_PORT_A          equ       $EB00               PA0 and PA1 : memory page
BOOT_SIZE           equ       $C118               DD.BSZ
SECTOR_COUNT        equ       $ED02
LOAD_ADDRESS        equ       $A000

                    org       STAGE2

start               ldd       BOOT_SIZE           read it before the page changes
                    addd      #255
                    deca                          this sector is already loaded
                    sta       SECTOR_COUNT

                    lda       PIA_PORT_A          select the memory page 1
                    anda      #$FC
                    ora       #$01
                    sta       PIA_PORT_A

                    ldy       #LOAD_ADDRESS
                    bra       sector_done         go to the sector after this one


next_sector         lda       TRACK_NUMBER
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
