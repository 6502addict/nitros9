********************************************************************
* swtpc.d - NitrOS-9 definitions for the SWTPC S/09 (MP-09)
*
* Level 1, with the DAT as SBUG leaves it.
*
*     $0000-$04FF   NitrOS-9 system globals and system stack
*     $0500-$9FFF   free RAM
*     $A000-$DFBF   NitrOS-9 image (start stub and modules)
*     $DFC0-$DFFF   SBUG vectors and variables
*     $E000-$E7FF   I/O
*     $E800-$FFFF   SBUG ROM and its work RAM
********************************************************************

HW.Page             equ       $E0                 device descriptor hardware page
TkPerSec            equ       64                  ticks per second (MC146818 periodic)

* PT-6818 board (MC146818), slot 4 : register number at RTCBase, data at
* RTCBase+1.  build.sh takes an other address from RTC=xxxx
                    ifndef    RTCBase
RTCBase             set       $E04D
                    endc
RTC.Idx             equ       RTCBase
RTC.Dat             equ       RTCBase+1

Bt.Start            equ       $A000               start of the image in RAM
Bt.Size             equ       $4000               size of the area scanned for modules
Bt.Track            equ       0
Bt.Sec              equ       0