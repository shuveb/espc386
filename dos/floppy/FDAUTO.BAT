@echo off
SET DOSDRV=A:
SET DOSDIR=A:\FREEDOS
SET LANG=EN
SET TZ=UTC
SET NLSPATH=%dosdir%\NLS
SET PATH=%dosdir%\BIN
SET DIRCMD=/OGN /Y
SET COPYCMD=/-Y
SET OS_NAME=FreeDOS
SET OS_VERSION=1.4
alias reboot=fdapm warmboot
alias halt=fdapm poweroff
CTMOUSE.EXE
FDBANNER.COM
echo.
echo FreeDOS 1.4 on tiny386 / Olimex ESP32-P4-PC, booted from flash.
echo.
echo Extras: EDIT, DZ (file manager), DEBUG, MOUSETST, PG, UNZIP, FLPYBIRD.
echo Benchmarks on C: - run C:\DOSBENCH\DOSBENCH.BAT or C:\TOPBENCH\TOPBENCH.EXE
echo.
