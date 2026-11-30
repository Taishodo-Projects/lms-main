@echo off
rem Download and extract the third-party packages listed in ThirdParty.txt (Windows).
rem
rem Usage: update_3rd.cmd [--target OS-ARCH] [--force]
rem
rem   --target OS-ARCH   Section of ThirdParty.txt to use, e.g. Windows-AMD64, Windows-ARM64.
rem                      Default: detected from this machine.
rem   --force            Download and extract again even if a package is up to date.
rem
rem A package is installed again when its file changed at the source, even under the same URL
rem (e.g. a release asset uploaded again). Checked from the ETag / Last-Modified / Content-Length
rem HTTP headers of a URL, or the SHA-256 of a local file. Files that the new version no longer
rem has are left in place.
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

set "IS_URL="
if not "%PKG_SRC:://=%"=="%PKG_SRC%" set "IS_URL=1"
if not defined IS_URL call :local_path
call :get_stamp

rem The marker holds the source (line 1) and the stamp (line 2) of the installed package, so a
rem changed URL with the same file name, or a new file behind the same URL, is installed again.
if "%FORCE%"=="1" goto :install_start
if not exist "%MARKER%" goto :install_start
rem FOR /F reads lines ending in CRLF or LF (a marker written by update_3rd.sh in Git Bash).
set "OLD_SRC="
set "OLD_STAMP="
for /f "usebackq delims=" %%M in ("%MARKER%") do (
    if not defined OLD_SRC (set "OLD_SRC=%%M") else if not defined OLD_STAMP set "OLD_STAMP=%%M"
)
if not "%OLD_SRC%"=="%PKG_SRC%" goto :install_start
if not defined STAMP goto :install_keep

set "SAME_STAMP="
setlocal EnableDelayedExpansion
set "RESULT="
if "!OLD_STAMP!"=="!STAMP!" set "RESULT=1"
endlocal & set "SAME_STAMP=%RESULT%"
if defined SAME_STAMP goto :install_skip

if defined OLD_STAMP echo --- %ZIP_NAME%: changed at the source, installing again
if not defined OLD_STAMP echo --- %ZIP_NAME%: installed without a version stamp, installing again
goto :install_start

:install_keep
echo [WARN] %ZIP_NAME%: cannot check the source for a newer file, keeping the installed one
exit /b 0

:install_skip
echo --- %ZIP_NAME%: up to date, skipped
exit /b 0

:install_start
if exist "%PKG_PART%" del /f /q "%PKG_PART%"
echo --- %ZIP_NAME%: fetching "%PKG_SRC%"
if not defined IS_URL goto :fetch_local
if defined HAVE_CURL (
    curl -fL --retry 3 --progress-bar -o "%PKG_PART%" "%PKG_SRC%"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; Invoke-WebRequest -UseBasicParsing -Uri $env:PKG_SRC -OutFile $env:PKG_PART"
)
if errorlevel 1 goto :fetch_failed
goto :fetched

:fetch_local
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
>"!MARKER!" (
    echo(!PKG_SRC!
    echo(!STAMP!
)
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
rem In: PKG_SRC. Out: PKG_LOCAL = the local source, absolute (C:\... or \\server\share\...)
rem as-is, otherwise relative to ThirdParty.txt.
:local_path
set "PKG_LOCAL=%PKG_SRC:/=\%"
if "%PKG_LOCAL:~1,1%"==":" exit /b 0
if "%PKG_LOCAL:~0,2%"=="\\" exit /b 0
set "PKG_LOCAL=%ROOT_DIR%\%PKG_LOCAL%"
exit /b 0


rem ---------------------------------------------------------------------------
rem In: IS_URL, PKG_SRC or PKG_LOCAL. Out: STAMP = version stamp of the source, empty if unknown.
rem   URL:   ETag, Last-Modified and Content-Length of the final response (after redirects),
rem          quotes removed. Same format as update_3rd.sh, so both can share ThirdParty\.
rem          Empty when the server cannot be reached or sends neither ETag nor Last-Modified.
rem   local: its SHA-256. Empty if the file does not exist.
:get_stamp
set "STAMP="
if not defined IS_URL goto :local_stamp
set "R_ETAG="
set "R_MODIFIED="
set "R_LENGTH="
if defined HAVE_CURL (
    for /f "usebackq tokens=1,* delims=:" %%A in (`curl -fsIL --retry 2 --connect-timeout 15 --max-time 60 "%PKG_SRC%" 2^>nul`) do (
        set "H_NAME=%%A"
        set "H_VALUE=%%B"
        call :stamp_header
    )
) else (
    for /f "usebackq tokens=1,* delims=:" %%A in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "try { $r = Invoke-WebRequest -UseBasicParsing -Method Head -Uri $env:PKG_SRC; 'etag: ' + $r.Headers['ETag']; 'last-modified: ' + $r.Headers['Last-Modified']; 'content-length: ' + $r.Headers['Content-Length'] } catch {}"`) do (
        set "H_NAME=%%A"
        set "H_VALUE=%%B"
        call :stamp_header
    )
)
if not defined R_ETAG if not defined R_MODIFIED exit /b 0
set "STAMP=etag=%R_ETAG%; last-modified=%R_MODIFIED%; length=%R_LENGTH%"
exit /b 0

:local_stamp
if not exist "%PKG_LOCAL%" exit /b 0
for /f "skip=1 delims=" %%H in ('certutil -hashfile "%PKG_LOCAL%" SHA256 2^>nul') do (
    if not defined STAMP set "STAMP=%%H"
)
if not defined STAMP exit /b 0
rem On failure certutil prints "CertUtil: ..." messages instead of the hash.
if not "%STAMP::=%"=="%STAMP%" (
    set "STAMP="
    exit /b 0
)
rem Older certutil prints the hash with spaces between the bytes.
set "STAMP=sha256=%STAMP: =%"
exit /b 0


rem ---------------------------------------------------------------------------
rem In: H_NAME, H_VALUE = one header line split at the first ":". A status line (HTTP/...)
rem starts the next response of a redirect, so only the headers of the last one are kept.
:stamp_header
if /i "%H_NAME:~0,5%"=="HTTP/" (
    set "R_ETAG="
    set "R_MODIFIED="
    set "R_LENGTH="
    exit /b 0
)
if not defined H_VALUE exit /b 0
set "H_VALUE=%H_VALUE:"=%"
for /f "tokens=* delims= " %%V in ("%H_VALUE%") do set "H_VALUE=%%V"
if /i "%H_NAME%"=="etag" set "R_ETAG=%H_VALUE%"
if /i "%H_NAME%"=="last-modified" set "R_MODIFIED=%H_VALUE%"
if /i "%H_NAME%"=="content-length" set "R_LENGTH=%H_VALUE%"
exit /b 0


rem ---------------------------------------------------------------------------
:usage
echo Download and extract the third-party packages listed in ThirdParty.txt.
echo.
echo Usage: %SCRIPT_NAME% [--target OS-ARCH] [--force]
echo.
echo   --target OS-ARCH   Section of ThirdParty.txt to use, e.g. Windows-AMD64, Windows-ARM64.
echo                      Default: detected from this machine.
echo   --force            Download and extract again even if a package is up to date.
echo.
echo A package is installed again when its file changed at the source, even under the same URL
echo ^(e.g. a release asset uploaded again^). Checked from the ETag / Last-Modified / Content-Length
echo HTTP headers of a URL, or the SHA-256 of a local file. Files that the new version no longer
echo has are left in place.
echo.
echo ThirdParty.txt format:
echo   [ OS - ARCH ]      OS = Windows, Linux, MacOS; ARCH = AMD64, ARM64 (case and spaces ignored)
echo   URL-or-path        one zip per line, extracted as-is into ThirdParty\
echo   # comment
exit /b 0
