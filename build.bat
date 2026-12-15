@echo off
vita-mksfoex -s TITLE_ID=NOBPL0001 "NoboruPlus" param.sfo
move /Y param.sfo source\sce_sys\
if exist "NoboruPlus.vpk" del /F /Q "NoboruPlus.vpk"
7z a -tzip "NoboruPlus.vpk" -r .\source\* .\source\eboot.bin
