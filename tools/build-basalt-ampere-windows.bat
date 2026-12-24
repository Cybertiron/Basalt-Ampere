@echo off
setlocal
set "SRC=%~1"
if "%SRC%"=="" set "SRC=%~dp0.."
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq delims=" %%V in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSDIR=%%V"
call "%VSDIR%\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
if "%CUDA_PATH%"=="" for /d %%C in ("%ProgramFiles%\NVIDIA GPU Computing Toolkit\CUDA\v*") do set "CUDA_PATH=%%~fC"
set "PATH=%CUDA_PATH%\bin;%CUDA_PATH%\bin\x64;%PATH%"
echo CUDA: %CUDA_PATH%
cd /d "%SRC%"
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=86 -DBASALT_MODELS=mistral5 -DCMAKE_CUDA_COMPILER="%CUDA_PATH%\bin\nvcc.exe" || exit /b 2
cmake --build build -- -k 0 || exit /b 3
echo BUILD_OK
