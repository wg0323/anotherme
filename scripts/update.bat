@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

rem ============================================================
rem  anotherme one-click update
rem
rem  Daily entry point: mounts new/changed skill folders into
rem  every IDE (install.bat, idempotent), lets install.bat sync
rem  the always_on rule copies, then lints the skill tree
rem  (check-skills.bat, L0). --relations adds the slower L1 pass
rem  (check-relations.bat).
rem
rem  Skill CONTENT edits need no script at all -- the junctions
rem  read the sources live. Use this script after adding /
rem  removing / renaming skill folders or editing
rem  common_rule.md.
rem
rem  Usage:
rem    update.bat             Mount skills + sync rules + L0 lint
rem    update.bat --relations Also run the L1 relations report
rem    update.bat --no-check  Skip the L0 lint
rem    --only= / --dir= / --force are passed through to install.bat
rem ============================================================

rem resolve the script dir once: %~dp0 stops pointing at scripts\
rem after the shift loop below
for %%i in ("%~dp0..") do set "REPO=%%~fi"
set "SCRIPTS=%REPO%\scripts"

set "NOCHECK="
set "RELATIONS="
set "FWD="

:parse
if "%~1"=="" goto parse_done
if /i "%~1"=="--help" goto usage
if /i "%~1"=="-h" goto usage
if /i "%~1"=="--no-check" (
    set "NOCHECK=1"
    shift
    goto parse
)
if /i "%~1"=="--relations" (
    set "RELATIONS=1"
    shift
    goto parse
)
rem re-quote every argument so --dir paths with spaces survive
set "FWD=!FWD! "%~1""
shift
goto parse
:parse_done

echo ============================================================
echo  anotherme update
echo  1  install.bat         mount skills + sync rules (idempotent)
if not defined NOCHECK echo  2  check-skills.bat     L0 lint of the skill tree
if defined RELATIONS echo  3  check-relations.bat  L1 relations report
echo ============================================================
echo.

set "RC=0"
if defined FWD (
    call "%SCRIPTS%\install.bat" !FWD!
) else (
    call "%SCRIPTS%\install.bat"
)
if errorlevel 1 set "RC=1"

if not defined NOCHECK (
    echo.
    call "%SCRIPTS%\check-skills.bat"
    if errorlevel 1 set "RC=1"
)

if defined RELATIONS (
    echo.
    call "%SCRIPTS%\check-relations.bat"
    if errorlevel 1 set "RC=1"
)

echo.
echo ==================== Update summary ====================
if "%RC%"=="0" (
    echo All done.
) else (
    echo Finished WITH ERRORS -- see output above.
)
exit /b %RC%

:usage
echo anotherme one-click update
echo Usage: update.bat [--only=codebuddy^|qoder^|qodercn^|claude^|cursor] [--dir=SKILLS_PATH] [--force] [--no-check] [--relations]
echo.
echo   no option    mount skills + sync rules + L0 lint, one shot
echo   --only=IDE   target a single IDE ^(passed to install.bat^)
echo   --dir=PATH   override that IDE^'s skills dir; must pair with --only
echo   --force      rebuild junctions pointing elsewhere
echo   --no-check   skip the L0 lint
echo   --relations  also run the L1 relations report ^(slower, advisory^)
exit /b 0
