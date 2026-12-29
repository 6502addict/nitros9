********************************************************************
* SysGo - first process of the Tavernier port
*
* This module replaces the standard SysGo : it makes /DD/CMDS the
* execution directory when there is a disk, and keeps a shell running.
*
* The first F$STime starts the clock (modules Clock and Clock2).
*
* The kernel starts the first process in system state.  A shell must
* run in user state, so it has to be started with F$Fork.
********************************************************************

                    nam       SysGo
                    ttl       Tavernier first process

                    ifp1
                    use       defsfile
                    endc

tylg                set       Prgrm+Objct
atrv                set       ReEnt+rev
rev                 set       $01

                    mod       eom,name,tylg,atrv,start,size

                    org       0
                    rmb       200                 stack
size                equ       .

name                fcs       /SysGo/
shell_name          fcs       /Shell/
commands_path       fcc       "/DD/CMDS"
                    fcb       C$CR
shell_param         fcb       C$CR
shell_param_size    equ       *-shell_param

* default date, change it with the command setime
default_time        fcb       126,12,29           year-1900, month, day
                    fcb       0,0,0               hour, minute, second

start               leax      intercept,pcr       ignore the signals
                    os9       F$Icpt

                    leax      default_time,pcr
                    os9       F$STime             starts the clock

                    lda       #EXEC.
                    leax      commands_path,pcr
                    os9       I$ChgDir            an error means no disk

run_shell           lda       #Objct              object code
                    clrb                          no additional data
                    leax      shell_name,pcr
                    ldy       #shell_param_size
                    leau      shell_param,pcr
                    os9       F$Fork
                    bcs       halt
                    os9       F$Wait              wait for the end of the shell
                    bra       run_shell           and start a new one

halt                bra       halt

intercept           rti

                    emod
eom                 equ       *
                    end
