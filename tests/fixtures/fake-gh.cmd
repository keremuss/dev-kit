@echo off
>>"%FAKE_LOG%" echo %*
if "%2"=="list" type "%FAKE_ISSUES%"
