@echo off
setlocal EnableExtensions
::
:: clean-dir.bat  -  show or clean build output in this project directory
::
::  Usage:  clean-dir show        list what would be deleted (nothing is removed)
::          clean-dir clean       list, ask for confirmation, then delete
::          clean-dir clean -y    delete without asking
::
::  Always works on the directory holding this script, so it can be run from anywhere.
::  Master copy: c:\opt\projects\common\clean-dir.bat - copy it into each project root.
::
::  Inside a git work tree (files tracked by git are never deleted):
::   1. Build output by name  (bin obj .vs build publish x64\Debug *.obj *.exe ...)
::      that git does not track, ignored or not        -> git clean -x  <name patterns>
::   2. Everything else .gitignore marks as ignored    -> git clean -X
::      Nested repos (e.g. private\, .claude\worktrees) are skipped by git.
::   Tracked files matching the name patterns are listed as a warning only.
::
::  Outside git: the same name patterns are removed with lr (LandenLabs delete tool).
::
::  Never removed: .claude\ (settings, worktrees) and loose secret files
::  (.env*, *.pfx, *.p12, *.snk, *.jks, *.keystore, local.properties).
::  NOTE - git removes a fully ignored directory as one unit, so a secret file
::  inside such a directory (e.g. an ignored secrets\ folder) is NOT protected.
::

cd /d "%~dp0"

:: ---- name patterns, git pathspec form ------------------------------------------
set NAMES=":(glob)**/bin/**" ":(glob)**/obj/**" ":(glob)**/.vs/**" ":(glob)**/build/**" ":(glob)**/publish/**" ":(glob)**/DerivedData/**" ":(glob)**/TestResults/**" ":(glob)**/AppPackages/**" ":(glob)**/BundleArtifacts/**" ":(glob)**/dist-store/**" ":(glob)**/msix-layout/**" ":(glob)**/PROFILE_DIR/**"
set NAMES=%NAMES% ":(glob,icase)**/x64/Debug/**" ":(glob,icase)**/x64/Release/**" ":(glob,icase)**/x86/Debug/**" ":(glob,icase)**/x86/Release/**" ":(glob,icase)**/ARM64/Debug/**" ":(glob,icase)**/ARM64/Release/**" ":(glob,icase)**/Win32/Debug/**" ":(glob,icase)**/Win32/Release/**"
set NAMES=%NAMES% ":(glob)**/*.obj" ":(glob)**/*.pdb" ":(glob)**/*.ilk" ":(glob)**/*.class" ":(glob)**/*.apk" ":(glob)**/*.aar" ":(glob)**/*.exe"
:: pathspec excludes for the name pass (-x ignores .gitignore, so -e negation has no effect there)
set NOTNAMES=":(exclude).claude" ":(exclude,glob)**/.claude/**" ":(exclude,glob)**/.env*" ":(exclude,glob)**/*.pfx" ":(exclude,glob)**/*.p12" ":(exclude,glob)**/*.snk" ":(exclude,glob)**/*.jks" ":(exclude,glob)**/*.keystore" ":(exclude,glob)**/local.properties"
:: un-ignore rules for the -X pass (pathspec excludes cannot stop removal of a fully ignored dir)
set KEEP=-e "!.claude/" -e "!.claude/**" -e "!.env*" -e "!*.pfx" -e "!*.p12" -e "!*.snk" -e "!*.jks" -e "!*.keystore" -e "!local.properties"

:: ---- same name patterns, lr form (regex on full path) ---------------------------
set "LR_DIRS=bin|obj|\.vs|build|publish|DerivedData|TestResults|AppPackages|BundleArtifacts|dist-store|msix-layout|PROFILE_DIR|(x64|x86|ARM64|Win32)\\(Debug|Release)"
set LR_FILES=-F=*.obj -F=*.pdb -F=*.ilk -F=*.class -F=*.apk -F=*.aar -F=*.exe
set "LR_SKIP=-X=*\.git\*,*\.claude\*"

:: ---- tool detection -------------------------------------------------------------
set "HAVE_P="
where p >nul 2>&1 && set "HAVE_P=1"
set "HAVE_LR="
where lr >nul 2>&1 && set "HAVE_LR=1"
set "IN_GIT="
where git >nul 2>&1 && git rev-parse --is-inside-work-tree >nul 2>&1 && set "IN_GIT=1"

if /i "%~1"=="show"  goto :show
if /i "%~1"=="clean" goto :clean

echo Clean build output in %CD%
echo   clean-dir show        list what would be deleted
echo   clean-dir clean       list, confirm, then delete
echo   clean-dir clean -y    delete without asking
goto :done

:: =================================================================================
:show
call :say green "--- show directories and files to clean ---"
echo %CD%
call :list
goto :done

:: =================================================================================
:clean
call :say green "--- directories and files to clean ---"
echo %CD%
call :list
if /i "%~2"=="-y" goto :doclean
echo.
choice /c YN /m "Delete these files"
if errorlevel 2 (
    echo Cancelled. Nothing was deleted.
    goto :done
)

:doclean
call :say red "=== delete directories and files ==="
if defined IN_GIT goto :cleangit
if not defined HAVE_LR (
    echo   lr not found on PATH - nothing deleted
    goto :done
)
lr -f -q %LR_SKIP% "-P=.*\\(%LR_DIRS%)\\.*" -r .
lr -f -q %LR_SKIP% %LR_FILES% -r .
echo Done.
goto :done

:cleangit
git clean -fdx -- %NAMES% %NOTNAMES%
git clean -fdX %KEEP% -- .
echo Done.
goto :done

:: =================================================================================
:list
if defined IN_GIT goto :listgit
if not defined HAVE_LR (
    echo   not a git work tree and lr not found on PATH - nothing to do
    exit /b 0
)
call :say cyan "-- build output by name (lr) --"
lr -n %LR_SKIP% "-P=.*\\(%LR_DIRS%)\\.*" -r .
lr -n %LR_SKIP% %LR_FILES% -r .
exit /b 0

:listgit
call :say cyan "-- build output by name, untracked (git clean -x) --"
git clean -ndx -- %NAMES% %NOTNAMES%
call :say cyan "-- other gitignored files (git clean -X) --"
git clean -ndX %KEEP% -- .
set "TFILE=%TEMP%\clean-dir-%RANDOM%%RANDOM%.txt"
git ls-files -- %NAMES% > "%TFILE%" 2>nul
for %%z in ("%TFILE%") do if %%~zz gtr 0 call :tracked "%TFILE%"
del "%TFILE%" 2>nul
exit /b 0

:tracked
call :say yellow "-- WARNING: tracked by git, match clean patterns, NOT deleted --"
type "%~1"
echo   To untrack:  git rm -r --cached ^<path^>   then add it to .gitignore
exit /b 0

:: Colored message via p.exe when available. Keep backslashes out of messages,
:: p treats them as escapes. No parenthesized block, so text may contain ( ).
:say
if not defined HAVE_P goto :sayplain
p -C=%~1 -p="%~2\n"
exit /b 0
:sayplain
echo %~2
exit /b 0

:done
endlocal
