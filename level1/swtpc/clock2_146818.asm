********************************************************************
* Clock2 - MC146818 driver of the SWTPC PT-6818 board
*
* Derived from level1/modules/clock2_ds12885.asm (NitrOS-9).
*
* The chip is never reconfigured : binary or BCD, 12 or 24 hours are
* read from the register B, so that an other system which uses the
* board still finds its settings.  The register A (divider and rate
* of the tick) is left to Clock.
********************************************************************

                    nam       Clock2
                    ttl       MC146818 RTC driver

                  IFP1
                    use       defsfile
                  ENDC

tylg                set       Sbrtn+Objct
atrv                set       ReEnt+rev
rev                 set       $00
edition             set       1

* DS12885 register numbers (MC146818 compatible)
R.Sec               equ       0         seconds
R.Min               equ       2         minutes
R.Hour              equ       4         hours
R.Date              equ       7         day of month
R.Month             equ       8         month
R.Year              equ       9         year 0-99
R.RegA              equ       10        status/control A
R.RegB              equ       11        control B

* register bit definitions
b.UIP               equ       %10000000 reg A: update in progress
b.SET               equ       %10000000 reg B: halt updates for read or write
b.DM                equ       %00000100 reg B: data mode, 1 = binary
b.24                equ       %00000010 reg B: 1 = 24-hour
b.PM                equ       %10000000 hours in 12-hour mode: afternoon

                    mod       eom,name,tylg,atrv,JmpTable,0

name                fcs       "Clock2"
                    fcb       edition

* clock2 entry table: init at offset 0, GetTime at 3, SetTime at 6
JmpTable            bra       Init      ; offset 0
                    nop
                    bra       GetTime   ; offset 3
                    nop
                    lbra      SetTime   ; offset 6

* RTCRd - read the DS12885 register whose number is in A, return it in A
* enter with interrupts already masked
RTCRd               sta       >RTC.Idx  ; select the register
                    lda       >RTC.Dat  ; read its value
                    rts

* RTCWr - write B to the DS12885 register whose number is in A
* enter with interrupts already masked
RTCWr               sta       >RTC.Idx  ; select the register
                    stb       >RTC.Dat  ; write the value
                    rts

* Init - called from the clock module at start-up.  The Pico owns the
* chip and keeps it running, so there is nothing to do and, above all,
* nothing to write: forcing the mode register or seeding a default here
* would overwrite the good time the Pico had set.
Init                clrb                ; success; never write the chip
                    rts

* GetTime - read the clock into the system D.Time packet
GetTime             pshs      cc,d,x,y
                    orcc      #IntMasks ; disable interrupts around the reads
                    ldx       #$1000    ; bounded wait so a dead chip cannot hang us
GTWait              lda       #R.RegA   ; wait out any update in progress
                    lbsr      RTCRd
                    bita      #b.UIP
                    beq       GTGo      ; not in progress, safe to read
                    leax      -1,x
                    bne       GTWait
GTGo                ldy       #D.Time   ; system time packet
                    lda       #R.Year
                    lbsr      GetField  ; rtc year is two digits (0-99)
                    cmpa      #70       ; century window: 00-69 are 20xx
                    bhs       gtyr@     ; 70-99 stay in the 1900s
                    adda      #100      ; fold to D.Time's 1900-based year
gtyr@               sta       ,y+       ; year
                    lda       #R.Month
                    lbsr      GetField
                    sta       ,y+       ; month
                    lda       #R.Date
                    lbsr      GetField
                    sta       ,y+       ; day
                    lbsr      GetHour
                    sta       ,y+       ; hour
                    lda       #R.Min
                    lbsr      GetField
                    sta       ,y+       ; minute
                    lda       #R.Sec
                    lbsr      GetField
                    sta       ,y+       ; second
                    puls      cc,d,x,y,pc

* GetField - read the time register A, return it in binary in A
GetField            lbsr      RTCRd     ; go on with FromChip

* FromChip - A = value as stored in the chip, returned in binary in A
FromChip            pshs      a
                    lda       #R.RegB
                    lbsr      RTCRd
                    bita      #b.DM
                    puls      a         ; puls does not change the flags
                    bne       binary@
* BCD : value = tens * 10 + units
                    pshs      a
                    lsra
                    lsra
                    lsra
                    lsra
                    ldb       #10
                    mul
                    lda       ,s+
                    anda      #$0F
                    pshs      b
                    adda      ,s+
binary@             rts

* GetHour - hour from 0 to 23 in A
GetHour             lda       #R.RegB
                    lbsr      RTCRd
                    bita      #b.24
                    bne       h24@
                    lda       #R.Hour
                    lbsr      RTCRd
                    tfr       a,b       ; keep the PM bit
                    anda      #^b.PM
                    pshs      b
                    lbsr      FromChip
                    puls      b
                    cmpa      #12       ; 12 AM = 0, 12 PM = 12
                    bne       pm@
                    clra
pm@                 tstb
                    bpl       done@
                    adda      #12
done@               rts
h24@                lda       #R.Hour
                    bra       GetField

* SetTime - write the system D.Time packet into the clock.
*
* OS-9's boot start-up sets a placeholder time to kick the software
* clock (SysGo, and dwio's clock-start on a DriveWire boot): both use
* December 31, 23:59:59, expecting the RTC read at the following 00
* seconds to supply the real time.  Never persist that placeholder to
* the Pico's chip - it would clobber the good time the Pico set - so a
* set whose date is exactly Dec-31 23:59:59 is ignored; any other (a
* deliberate setime) is written.
SetTime             pshs      cc,d,y
                    ldy       #D.Time
                    lda       $01,y     ; month
                    cmpa      #12
                    bne       SetGo     ; not the placeholder - write it
                    lda       $02,y     ; day
                    cmpa      #31
                    bne       SetGo
                    lda       $03,y     ; hour
                    cmpa      #23
                    bne       SetGo
                    lda       $04,y     ; minute
                    cmpa      #59
                    bne       SetGo
                    lda       $05,y     ; second
                    cmpa      #59
                    beq       SetDone   ; the boot placeholder - do not write
SetGo               orcc      #IntMasks ; disable interrupts around the writes
                    lbsr      WriteClk  ; y still points at D.Time
SetDone             puls      cc,d,y,pc

* WriteClk - write six binary time bytes (year, month, day, hour, min,
* second) from Y into the clock, freezing updates around the write
* enter with interrupts already masked
WriteClk            lda       #R.RegB
                    lbsr      RTCRd
                    pshs      a         ; settings of the chip, to restore
                    tfr       a,b
                    orb       #b.SET    ; halt updates while we write
                    lda       #R.RegB
                    lbsr      RTCWr
                    lda       ,y+       ; year (D.Time, 1900-based)
                    cmpa      #100      ; 20xx?
                    blo       wtyr@     ; no, it is a 19xx year
                    suba      #100      ; fold back to the RTC two-digit year
wtyr@               ldb       #R.Year
                    lbsr      PutField
                    lda       ,y+       ; month
                    ldb       #R.Month
                    lbsr      PutField
                    lda       ,y+       ; day
                    ldb       #R.Date
                    lbsr      PutField
                    lda       ,y+       ; hour
                    ldb       ,s        ; register B
                    bitb      #b.24
                    bne       h24@
                    clrb                ; 12 hours : B = PM bit
                    cmpa      #12
                    blo       am@
                    ldb       #b.PM
                    suba      #12
am@                 tsta
                    bne       conv@
                    lda       #12
conv@               pshs      b
                    lbsr      ToChip
                    ora       ,s+
                    tfr       a,b
                    lda       #R.Hour
                    lbsr      RTCWr
                    bra       minutes@
h24@                ldb       #R.Hour
                    lbsr      PutField
minutes@            lda       ,y+       ; minute
                    ldb       #R.Min
                    lbsr      PutField
                    lda       ,y+       ; second
                    ldb       #R.Sec
                    lbsr      PutField
                    puls      b         ; release the freeze, updates resume
                    lda       #R.RegB
                    lbsr      RTCWr
                    rts

* PutField - A = binary value, B = register number
PutField            pshs      b
                    lbsr      ToChip
                    tfr       a,b
                    puls      a
                    lbra      RTCWr

* ToChip - A = binary value, returned as the chip stores it
ToChip              pshs      a
                    lda       #R.RegB
                    lbsr      RTCRd
                    bita      #b.DM
                    puls      a
                    bne       done@
                    clrb                ; BCD : count the tens in B
tens@               cmpa      #10
                    blo       units@
                    suba      #10
                    addb      #$10
                    bra       tens@
units@              pshs      b
                    adda      ,s+
done@               rts

                    emod
eom                 equ       *
                    end
