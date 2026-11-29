@echo off
REM P4-CAN Universal (noreboot) firmware build on this machine.
REM Usage: build.cmd            -> postv3 (V3.x silicon), en + zh-CN
REM        build.cmd prev3      -> prev3  (V1.x silicon)
setlocal
set "PATH=H:\arduino\bin;%PATH%"
set "ARDUINO_DIRECTORIES_DATA=H:\arduino\data"
set "ARDUINO_DIRECTORIES_DOWNLOADS=H:\arduino\staging"
set "ARDUINO_DIRECTORIES_USER=H:\arduino\user"
set "ARDUINO_CLI=H:\arduino\bin\arduino-cli.exe"
bash "%~dp0build-p4.sh" %*
endlocal
