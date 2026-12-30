@echo off
cd /d "%~dp0"
set "XELATEX=%LOCALAPPDATA%\Programs\MiKTeX\miktex\bin\x64\xelatex.exe"
if not exist "%XELATEX%" set "XELATEX=xelatex"
"%XELATEX%" -interaction=nonstopmode main.tex
"%XELATEX%" -interaction=nonstopmode main.tex
"%XELATEX%" -interaction=nonstopmode main.tex
if exist main.pdf (
    move /y main.pdf ..\docs\BaoCao_KMeans_IP_DT070111.pdf >nul
    del /q main.aux main.log main.toc main.lof main.lot main.out 2>nul
    echo Build finished: ..\docs\BaoCao_KMeans_IP_DT070111.pdf
) else (
    echo Build failed! Check main.log
    exit /b 1
)
