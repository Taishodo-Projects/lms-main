@echo off
rem Download and extract the third-party packages listed in ThirdParty.txt (Windows).
rem
rem Usage: update_3rd.cmd [--target OS-ARCH] [--force]
rem
rem   --target OS-ARCH   Section of ThirdParty.txt to use, e.g. Windows-AMD64, Windows-ARM64.
rem                      Default: detected from this machine.
rem   --force            Download and extract again even if a package is already installed.
rem
rem ThirdParty.txt format:
rem   [ OS - ARCH ]      OS = Windows, Linux, MacOS; ARCH = AMD64, ARM64 (case and spaces ignored)
rem   URL-or-path        one zip per line, extracted as-is into ThirdParty\
rem   # comment
rem
rem Needs curl.exe and tar.exe (built into Windows 10 1803+); falls back to PowerShell.

setlocal EnableExtensions DisableDelayedExpansion

set "SCRIPT_NAME=%~nx0"
set "ROOT_DIR=%~dp0"
set "ROOT_DIR=%ROOT_DIR:~0,-1%"
set "MANIFEST=%ROOT_DIR%\ThirdParty.txt"
set "OUT_DIR=%ROOT_DIR%\ThirdParty"
set "DOWNLOAD_DIR=%OUT_DIR%\.downloads"
set "MARKER_DIR=%OUT_DIR%\.installed"
set "TARGET="
set "FORCE=0"

:parse_args
if "%~1"=="" goto :args_done
if /i "%~1"=="--target" (
    if "%~2"=="" (
        echo [ERROR] Missing value for --target. 1>&2
        exit /b 1
    )
    set "TARGET=%~2"
    shift
    shift
    goto :parse_args
)
if /i "%~1"=="--force" (
    set "FORCE=1"
    shift
    goto :parse_args
)
if /i "%~1"=="--help" goto :help
if /i "%~1"=="-h" goto :help
call :usage 1>&2
echo [ERROR] Unknown argument: %1 1>&2
exit /b 1

:help
call :usage
exit /b 0

:args_done
if not exist "%MANIFEST%" (
    echo [ERROR] Not found: "%MANIFEST%" 1>&2
    exit /b 1
)

if defined TARGET goto :have_target
set "ARCH=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "ARCH=%PROCESSOR_ARCHITEW6432%"
if /i "%ARCH%"=="AMD64" set "TARGET=Windows-AMD64"
if /i "%ARCH%"=="ARM64" set "TARGET=Windows-ARM64"
if not defined TARGET (
    echo [ERROR] Cannot detect target for architecture "%ARCH%". Use --target OS-ARCH. 1>&2
    exit /b 1
)
:have_target
set "TARGET=%TARGET: =%"

set "HAVE_CURL="
where curl >nul 2>&1
if not errorlevel 1 set "HAVE_CURL=1"
set "TAR_EXE=%SystemRoot%\System32\tar.exe"
if not exist "%TAR_EXE%" set "TAR_EXE="

echo === Target:   %TARGET%
echo === Manifest: "%MANIFEST%"
echo === Output:   "%OUT_DIR%"

rem Pass 1 checks every entry so a malformed line fails before anything is downloaded.
rem Pass 2 downloads and extracts.
set "FAILED="
set "HAS_TARGET_SECTION="
set "MODE=check"
call :read_manifest
if defined FAILED exit /b 1

if not defined HAS_TARGET_SECTION echo [WARN] ThirdParty.txt has no section for %TARGET%.
if "%COUNT%"=="0" (
    echo [WARN] No packages to install for %TARGET%.
    exit /b 0
)

if not exist "%DOWNLOAD_DIR%\" (
    mkdir "%DOWNLOAD_DIR%" || exit /b 1
)
if not exist "%MARKER_DIR%\" (
    mkdir "%MARKER_DIR%" || exit /b 1
)

set "MODE=install"
call :read_manifest
if defined FAILED (
    echo [ERROR] Third-party setup failed. 1>&2
    exit /b 1
)

echo === Third-party setup complete: %COUNT% package^(s^) in "%OUT_DIR%"
exit /b 0


rem ---------------------------------------------------------------------------
:read_manifest
set "SECTION="
set "COUNT=0"
for /f "usebackq eol=# delims=" %%L in ("%MANIFEST%") do (
    set "LINE=%%L"
    call :handle_line
)
exit /b 0


rem ---------------------------------------------------------------------------
rem In: LINE, SECTION, MODE
:handle_line
if defined FAILED exit /b 0
set "TOK="
for /f "tokens=1" %%T in ("%LINE%") do set "TOK=%%T"
if not defined TOK exit /b 0
if "%TOK:~0,1%"=="#" exit /b 0

rem A section line: join its tokens to drop blanks, e.g. "[ Linux - AMD64 ]" -> "[Linux-AMD64]".
rem Anything before "[" (such as a UTF-8 BOM on the first line) is ignored.
if not "%TOK:[=%"=="%TOK%" (
    for /f "tokens=1-8" %%a in ("%LINE%") do set "KEY=%%a%%b%%c%%d%%e%%f%%g%%h"
    goto :section_line
)
if /i not "%SECTION%"=="%TARGET%" exit /b 0

set "PKG_SRC=%TOK%"
call :zip_name_of
if not defined ZIP_NAME (
    echo [ERROR] ThirdParty.txt [%SECTION%]: no file name in "%PKG_SRC%". 1>&2
    set "FAILED=1"
    exit /b 0
)
set /a COUNT+=1
if "%MODE%"=="check" exit /b 0
call :install_package
if errorlevel 1 set "FAILED=1"
exit /b 0

:section_line
if not "%KEY:~-1%"=="]" (
    echo [ERROR] ThirdParty.txt: malformed section "%LINE%". 1>&2
    set "FAILED=1"
    exit /b 0
)
set "KEY=%KEY:*[=%"
set "SECTION=%KEY:~0,-1%"
if /i "%SECTION%"=="%TARGET%" set "HAS_TARGET_SECTION=1"
exit /b 0


rem ---------------------------------------------------------------------------
rem In: PKG_SRC. Out: ZIP_NAME = file name of the URL/path without query string or fragment.
:zip_name_of
set "ZIP_NAME="
for /f "delims=?#" %%Q in ("%PKG_SRC%") do set "ZIP_NAME=%%Q"
if not defined ZIP_NAME exit /b 0
set "ZIP_NAME=%ZIP_NAME:\=/%"
:zip_name_loop
if not defined ZIP_NAME exit /b 0
if "%ZIP_NAME:*/=%"=="%ZIP_NAME%" exit /b 0
set "ZIP_NAME=%ZIP_NAME:*/=%"
goto :zip_name_loop


rem ---------------------------------------------------------------------------
rem In: PKG_SRC, ZIP_NAME
:install_package
set "PKG_ZIP=%DOWNLOAD_DIR%\%ZIP_NAME%"
set "PKG_PART=%DOWNLOAD_DIR%\%ZIP_NAME%.part"
set "MARKER=%MARKER_DIR%\%ZIP_NAME%"

rem The marker stores the source, so a changed URL with the same file name is installed again.
if "%FORCE%"=="1" goto :install_start
if not exist "%MARKER%" goto :install_start
set "OLD_SRC="
set /p OLD_SRC=<"%MARKER%"
if not "%OLD_SRC%"=="%PKG_SRC%" goto :install_start
echo --- %ZIP_NAME%: already installed, skipped
exit /b 0

:install_start
if exist "%PKG_PART%" del /f /q "%PKG_PART%"
echo --- %ZIP_NAME%: fetching "%PKG_SRC%"
if "%PKG_SRC:://=%"=="%PKG_SRC%" goto :fetch_local
if defined HAVE_CURL (
    curl -fL --retry 3 --progress-bar -o "%PKG_PART%" "%PKG_SRC%"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; Invoke-WebRequest -UseBasicParsing -Uri $env:PKG_SRC -OutFile $env:PKG_PART"
)
if errorlevel 1 goto :fetch_failed
goto :fetched

:fetch_local
rem Absolute (C:\... or \\server\share\...) or relative to ThirdParty.txt.
set "PKG_LOCAL=%PKG_SRC:/=\%"
if "%PKG_LOCAL:~1,1%"==":" goto :copy_local
if "%PKG_LOCAL:~0,2%"=="\\" goto :copy_local
set "PKG_LOCAL=%ROOT_DIR%\%PKG_LOCAL%"
:copy_local
copy /y "%PKG_LOCAL%" "%PKG_PART%" >nul
if errorlevel 1 goto :fetch_failed

:fetched
move /y "%PKG_PART%" "%PKG_ZIP%" >nul
if errorlevel 1 goto :fetch_failed

echo --- %ZIP_NAME%: extracting into "%OUT_DIR%"
if defined TAR_EXE (
    "%TAR_EXE%" -xf "%PKG_ZIP%" -C "%OUT_DIR%"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; Expand-Archive -LiteralPath $env:PKG_ZIP -DestinationPath $env:OUT_DIR -Force"
)
if errorlevel 1 goto :extract_failed

rem Delayed expansion writes the URL as-is, even with & or other special characters.
setlocal EnableDelayedExpansion
>"!MARKER!" echo(!PKG_SRC!
endlocal
del /f /q "%PKG_ZIP%"
echo --- %ZIP_NAME%: done
exit /b 0

:fetch_failed
echo [ERROR] %ZIP_NAME%: failed to fetch "%PKG_SRC%" 1>&2
if exist "%PKG_PART%" del /f /q "%PKG_PART%"
exit /b 1

:extract_failed
echo [ERROR] %ZIP_NAME%: failed to extract "%PKG_ZIP%" 1>&2
exit /b 1


rem ---------------------------------------------------------------------------
:usage
echo Download and extract the third-party packages listed in ThirdParty.txt.
echo.
echo Usage: %SCRIPT_NAME% [--target OS-ARCH] [--force]
echo.
echo   --target OS-ARCH   Section of ThirdParty.txt to use, e.g. Windows-AMD64, Windows-ARM64.
echo                      Default: detected from this machine.
echo   --force            Download and extract again even if a package is already installed.
echo.
echo ThirdParty.txt format:
echo   [ OS - ARCH ]      OS = Windows, Linux, MacOS; ARCH = AMD64, ARM64 (case and spaces ignored)
echo   URL-or-path        one zip per line, extracted as-is into ThirdParty\
echo   # comment
exit /b 0
