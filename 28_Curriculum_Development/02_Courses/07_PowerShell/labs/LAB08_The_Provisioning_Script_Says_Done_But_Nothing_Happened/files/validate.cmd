@echo off
rem Fails (exit code 3) when a generated file still contains an unreplaced {{token}}.
findstr /c:"{{" "%~1" >nul
if %errorlevel%==0 (
    echo validate: unreplaced token in %~1
    exit /b 3
)
exit /b 0
