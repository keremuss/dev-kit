@echo off
rem Records its arguments, then exits with the next code listed in FAKE_CODES.
>>"%FAKE_LOG%" echo %*
if defined FAKE_SECONDS ping -n %FAKE_SECONDS% 127.0.0.1 >nul
set "code="
for /f "usebackq delims=" %%a in ("%FAKE_CODES%") do if not defined code set "code=%%a"
more +1 "%FAKE_CODES%" > "%FAKE_CODES%.tmp"
move /y "%FAKE_CODES%.tmp" "%FAKE_CODES%" >nul
echo fake output %code%
exit %code%
