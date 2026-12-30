@echo off
cd /d "%~dp0"
set XELATEX="C:\Users\OS\AppData\Local\Programs\MiKTeX\miktex\bin\x64\xelatex.exe"
if not exist %XELATEX% set XELATEX=xelatex
%XELATEX% -interaction=nonstopmode main.tex
%XELATEX% -interaction=nonstopmode main.tex
%XELATEX% -interaction=nonstopmode main.tex
copy /y main.pdf ..\docs\BaoCao_KMeans_IP_DT070111.pdf >nul
echo Build finished: ..\docs\BaoCao_KMeans_IP_DT070111.pdf
