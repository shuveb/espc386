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
CTMOUSE.EXE > NUL
SHSUCDX.COM /D:?ESPCD001 /~+ /Q+ > NUL
cls
echo.
ESPC
echo.
ESPC  {0E}Ctrl+Alt+F12{07}  the menu: floppy, hard disk and CD images, settings, reset
ESPC  {0E}Web page{07}      http://espc386.local, or the address the menu shows:
ESPC                upload and manage images, look into them, the same settings
echo.
ESPC  {0B}A:{07}            EDIT, DZ (file manager), DEBUG, PG, UNZIP, MOUSETST, FLPYBIRD
if exist C:\DOSBENCH\DOSBENCH.BAT ESPC  {0B}C:{07}            benchmarks  C:\DOSBENCH\DOSBENCH.BAT  C:\TOPBENCH\TOPBENCH.EXE
if exist C:\GAMES\README.TXT ESPC                games       Keen, Prince of Persia, Lemmings, Dangerous Dave:
if exist C:\GAMES\README.TXT ESPC                            TYPE C:\GAMES\README.TXT
ESPC  {0B}{cd}{07}            CD-ROM: discs are put in from the menu or the web page
echo.
