@echo off
title Expedicao
cd /d "%~dp0"

rem ---- Acha o Godot 4 (guarda o caminho em godot_caminho.txt) ----
set "GODOT="
if exist "godot_caminho.txt" set /p GODOT=<"godot_caminho.txt"
if defined GODOT if not exist "%GODOT%" set "GODOT="

if not defined GODOT call :procura "%~dp0"
if not defined GODOT call :procura "%~dp0.."
if not defined GODOT call :procura "%USERPROFILE%\Desktop"
if not defined GODOT call :procura "%USERPROFILE%\Downloads"
if not defined GODOT call :procura "%USERPROFILE%\OneDrive\Desktop"
if not defined GODOT (
  echo Procurando o Godot no computador, aguarde...
  for /f "delims=" %%F in ('where /r "%USERPROFILE%" Godot_v4*_win64.exe 2^>nul') do if not defined GODOT set "GODOT=%%F"
)
if not defined GODOT (
  echo.
  echo  Nao achei o Godot 4.8.
  echo  Baixe em https://godotengine.org/download/windows/ e coloque o arquivo
  echo  Godot_v4.8-stable_win64.exe nesta pasta ou na Area de Trabalho.
  echo.
  pause
  exit /b 1
)
> "godot_caminho.txt" echo %GODOT%

rem ---- Primeira vez: prepara as imagens do jogo (importacao) ----
if not exist ".godot\imported" (
  echo.
  echo  Preparando o jogo pela primeira vez. Isso leva alguns minutos...
  "%GODOT%" --headless --path "%~dp0." --import >nul 2>&1
)

start "" "%GODOT%" --path "%~dp0."
exit /b 0

:procura
for %%F in ("%~1\Godot_v4*_win64.exe") do if not defined GODOT set "GODOT=%%~fF"
exit /b 0
