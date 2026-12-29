@echo off
setlocal
rem 用 Godot 4.7.2 启动本工程。
rem 可先设置环境变量 GODOT_BIN 指向 Godot 可执行文件；
rem 否则尝试使用 PATH 中的 godot，或 Godot 默认安装位置。
set "ENGINE=%GODOT_BIN%"
if not defined ENGINE (
  where godot >nul 2>nul && set "ENGINE=godot"
)
if not defined ENGINE (
  for /d %%D in ("%LOCALAPPDATA%\Godot\Godot_v4*") do if exist "%%~fD\Godot_v4.7.2-stable_win64.exe" set "ENGINE=%%~fD\Godot_v4.7.2-stable_win64.exe"
)
if not defined ENGINE (
  echo Godot 4.7.2 was not found. Set GODOT_BIN or open project.godot in Godot 4.
  pause
  exit /b 1
)
pushd "%~dp0"
"%ENGINE%" --path . %*
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" (
  echo Game exited with code %RESULT%.
  pause
)
exit /b %RESULT%
