@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
title OpenWorld RP - Android APK build

rem ============================================================
rem  OpenWorld RP - one-click Android APK build (Windows)
rem  Requires: Unreal Engine 5.4, Visual Studio 2022 (C++ game
rem  workload), Android Studio SDK + NDK 25.1.8937393, JDK 17.
rem  Override the engine location with:  set UE_ROOT=D:\UE_5.4
rem ============================================================

if not defined UE_ROOT set "UE_ROOT=C:\Program Files\Epic Games\UE_5.4"
set "PROJECT=%~dp0OpenWorldRP.uproject"
set "MAP=/Game/Maps/MainCity"
set "OUTDIR=%~dp0Build\AndroidAPK"

echo [1/4] Engine: %UE_ROOT%
if not exist "%UE_ROOT%\Engine\Binaries\Win64\UnrealEditor.exe" (
    echo ERROR: Unreal Engine not found at "%UE_ROOT%".
    echo Set UE_ROOT to your UE 5.4 folder and run again, e.g.:
    echo   set UE_ROOT=D:\Games\UE_5.4 ^&^& BuildAndroid.bat
    pause
    exit /b 1
)

if not exist "%~dp0Content\Maps\MainCity.umap" (
    echo ERROR: Content\Maps\MainCity.umap not found.
    echo Create it once in the editor first ^(see README "Quick start", step 3^):
    echo   New Level -^> Empty, place ORPCityGenerator, Save As Content\Maps\MainCity
    pause
    exit /b 1
)

echo [2/4] Generating Visual Studio project files...
"%UE_ROOT%\Engine\Binaries\DotNET\UnrealBuildTool\UnrealBuildTool.exe" -projectfiles -project="%PROJECT%" -game -rocket -progress
if errorlevel 1 ( echo ERROR: project file generation failed. & pause & exit /b 1 )

echo [3/4] Building editor module (Development)...
call "%UE_ROOT%\Engine\Build\BatchFiles\Build.bat" OpenWorldRPEditor Win64 Development -Project="%PROJECT%" -WaitMutex -NoHotReload
if errorlevel 1 ( echo ERROR: editor build failed - see errors above. & pause & exit /b 1 )

echo [4/4] Cooking and packaging Android APK (Shipping)...
call "%UE_ROOT%\Engine\Build\BatchFiles\RunUAT.bat" BuildCookRun -project="%PROJECT%" -noP4 -platform=Android -clientconfig=Shipping -build -cook -pak -stage -archive -archivedirectory="%OUTDIR%" -map=%MAP% -compressed -iterative
if errorlevel 1 ( echo ERROR: Android packaging failed - see errors above. & pause & exit /b 1 )

echo.
echo DONE. APK is in: %OUTDIR%
echo Install with:  adb install -r ^<apk file^>
echo The game server is the UE dedicated server + the backend API
echo from https://github.com/worktime901/openworld-rp-server
pause
