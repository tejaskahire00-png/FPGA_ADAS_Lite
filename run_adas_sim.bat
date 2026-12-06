@echo off
setlocal
cd /d "%~dp0ffpga"
if not exist build\simulation mkdir build\simulation
where iverilog >nul 2>&1 || (echo Icarus Verilog not found on PATH. & exit /b 1)
iverilog -g2012 -s adas_top_tb -o build/simulation/adas_top_tb.out -f adas_top_sources.f
if errorlevel 1 exit /b 1
vvp build/simulation/adas_top_tb.out %*
exit /b %errorlevel%
