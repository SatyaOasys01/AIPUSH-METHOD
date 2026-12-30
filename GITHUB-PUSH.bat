@echo off
setlocal EnableExtensions DisableDelayedExpansion
title BTMS Tenders - send to GitHub
cd /d "%~dp0"

echo.
echo   BTMS Tenders - send this project to GitHub
echo   -------------------------------------------
echo.

if not exist "lib\main.dart" goto notextracted
if not exist ".github\workflows\ios.yml" goto notextracted

rem ---- 1. Git
set "GIT=git"
where git >nul 2>nul
if not errorlevel 1 goto havegit
call :findgit
if defined FOUND goto havegit
echo   Git is not on this PC. Installing it now. Press Yes if Windows asks.
where winget >nul 2>nul
if errorlevel 1 goto nogit
winget install --exact --id Git.Git --source winget --accept-package-agreements --accept-source-agreements
call :findgit
if not defined FOUND goto nogit

:havegit
rem ---- 2. A repository in this folder only, never one from a folder above
if exist ".git\HEAD" goto haverepo
"%GIT%" init -q
if errorlevel 1 goto failed
:haverepo
"%GIT%" symbolic-ref HEAD refs/heads/main
if errorlevel 1 goto failed
"%GIT%" config user.name >nul 2>nul
if errorlevel 1 "%GIT%" config --local user.name "BTMS"
"%GIT%" config user.email >nul 2>nul
if errorlevel 1 "%GIT%" config --local user.email "btms@users.noreply.github.com"

rem ---- 3. Which GitHub repository. Asked once, then remembered
set "URL="
"%GIT%" config --local --get remote.origin.url >"%TEMP%\btms-remote.txt" 2>nul
if not errorlevel 1 set /p URL=<"%TEMP%\btms-remote.txt"
if defined URL goto connect

:ask
echo   Open your repository on github.com and copy the address from the browser.
echo   Example:  https://github.com/yourname/btms-mobile
echo   The repository should be PRIVATE. It lists your portals and document names.
echo.
set "URL="
set /p "URL=  Paste the address here and press Enter: "
if not defined URL goto ask
set "URL=%URL:"=%"
if not defined URL goto ask
set "URL=%URL: =%"
if not defined URL goto ask
if "%URL:~-1%"=="/" set "URL=%URL:~0,-1%"
if /i "%URL:~-4%"==".git" set "URL=%URL:~0,-4%"
set URL | findstr /r /i /c:"^URL=https://github\.com/[A-Za-z0-9-][A-Za-z0-9-]*/[A-Za-z0-9._-][A-Za-z0-9._-]*$" >nul
if errorlevel 1 goto badurl
"%GIT%" remote add origin "%URL%"
if errorlevel 1 goto failed

:connect
echo.
echo   Repository: %URL%
echo   Connecting. If a GitHub window opens, sign in and press Authorize.
"%GIT%" ls-remote origin >nul
if errorlevel 1 goto noaccess

rem ---- 4. Continue from what is already on GitHub. Nothing there is deleted or overwritten by force
"%GIT%" ls-remote --exit-code --heads origin main >nul 2>nul
if errorlevel 1 goto commit
"%GIT%" fetch -q origin main
if errorlevel 1 goto failed
"%GIT%" reset -q FETCH_HEAD
if errorlevel 1 goto failed

:commit
"%GIT%" add --ignore-removal .
if errorlevel 1 goto failed
"%GIT%" diff --cached --quiet
if not errorlevel 1 goto push
"%GIT%" commit -q -m "BTMS Tenders iPhone app"
if errorlevel 1 goto failed

:push
echo   Sending the files...
"%GIT%" push -u origin main
if errorlevel 1 goto failed
echo.
echo   DONE. All files and folders are on GitHub.
echo   The Actions page opens now. "iPhone app" should start by itself.
echo.
start "" "%URL%/actions"
pause
exit /b 0

:findgit
set "FOUND="
for %%g in ("%ProgramFiles%\Git\cmd\git.exe" "%LocalAppData%\Programs\Git\cmd\git.exe" "%ProgramFiles(x86)%\Git\cmd\git.exe") do if not defined FOUND if exist "%%~g" set "FOUND=%%~g"
if defined FOUND set "GIT=%FOUND%"
exit /b 0

:notextracted
echo   Some project files are missing next to this script.
echo   Right-click the ZIP, choose Extract All, then run GITHUB-PUSH.bat
echo   from inside the extracted btms_mobile folder.
goto stop

:nogit
echo.
echo   Git could not be installed automatically.
echo   Install it from https://git-scm.com/download/win and run this file again.
goto stop

:badurl
echo.
echo   That is not a repository address. It must look like
echo   https://github.com/yourname/btms-mobile
echo.
goto ask

:noaccess
echo.
echo   GitHub did not accept the connection. Check that the address is right,
echo   that you signed in with the account that owns the repository, and that
echo   the internet works. Then run this file again.
"%GIT%" remote remove origin
goto stop

:failed
echo.
echo   It stopped before finishing. Nothing on GitHub was deleted.
echo   Send a screenshot of this window and it can be fixed.

:stop
echo.
pause
exit /b 1
