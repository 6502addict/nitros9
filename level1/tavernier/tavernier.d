********************************************************************
* tavernier.d - NitrOS-9 definitions for the Tavernier 6809 board
*
* Stage 1 : the whole system is loaded in RAM, no disk, no clock.
*
*     $0000-$04FF   NitrOS-9 system globals and system stack
*     $0500-$9FFF   free RAM
*     $A000-$DFFF   NitrOS-9 image (start stub and modules)
*     $E000-$EFFF   I/O and TAVBUG work RAM
*     $F000-$FFFF   TAVBUG ROM
********************************************************************

HW.Page             equ       $E0                 device descriptor hardware page
TkPerSec            equ       50                  ticks per second

Bt.Start            equ       $A000               start of the image in RAM
Bt.Size             equ       $4000               size of the area scanned for modules
Bt.Track            equ       0
Bt.Sec              equ       0