********************************************************************
* floppy.asm - floppy device descriptors of the Tavernier board
*
* 40 cylinders, 2 sides, 10 sectors of 256 bytes, single density
* (200 KB).
*
*   -DDNum=0       /D0
*   -DDNum=1       /D1
*   -DDD=1         the descriptor is named /DD
********************************************************************

                    nam       floppy
                    ttl       Tavernier floppy descriptor

                    ifp1
                    use       defsfile
                    endc

tylg                set       Devic+Objct
atrv                set       ReEnt+rev
rev                 set       $00

                    ifndef    DNum
DNum                set       0
                    endc
                    ifndef    DD
DD                  set       0
                    endc

Cylinders           equ       40
Sides               equ       2
SectorsPerTrack     equ       10

                    mod       eom,name,tylg,atrv,mgrnam,drvnam

                    fcb       DIR.+SHARE.+PEXEC.+PWRIT.+PREAD.+EXEC.+UPDAT.
                    fcb       HW.Page             extended controller address
                    fdb       $E000               WD1795
                    fcb       initsize-*-1        initialization table size
                    fcb       DT.RBF              IT.DVC
                    fcb       DNum                IT.DRV drive number
                    fcb       STP.30ms            IT.STP step rate
                    fcb       TYP.5               IT.TYP 5 inch floppy
                    fcb       DNS.FM              IT.DNS single density
                    fdb       Cylinders           IT.CYL
                    fcb       Sides               IT.SID
                    fcb       1                   IT.VFY 1 : no verify
                    fdb       SectorsPerTrack     IT.SCT
                    fdb       SectorsPerTrack     IT.T0S
                    fcb       1                   IT.ILV interleave
                    fcb       4                   IT.SAS segment allocation
initsize            equ       *

                    ifne      DD
name                fcs       /DD/
                    else
name                fcb       'D,'0+DNum+$80
                    endc
mgrnam              fcs       /RBF/
drvnam              fcs       /rbwd1795/

                    emod
eom                 equ       *
                    end
