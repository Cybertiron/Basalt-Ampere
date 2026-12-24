@echo off
rem Builds bin\basalt-convert.exe (one file) from tools\convert with PyInstaller, in its own uv venv.
rem   tools\convert\exe\build.bat            (needs uv on PATH)
setlocal
cd /d "%~dp0..\..\.."
set "VENV=build\convert-exe\.venv"
if not exist "%VENV%\Scripts\python.exe" uv venv --python 3.12 "%VENV%" || exit /b 1
uv pip install --python "%VENV%\Scripts\python.exe" "numpy>=2,<3" "regex==2026.9.10" "pyinstaller>=6" || exit /b 2
set "HIDDEN="
for %%F in (tools\convert\*.py) do (
  echo %%~nF| findstr /b /c:"test_" >nul || call set "HIDDEN=%%HIDDEN%% --hidden-import %%~nF"
)
for %%F in (tools\model_file.py tools\gguf_reader.py tools\gguf_writer.py tools\ggufq.py tools\tokenizer.py tools\resplit.py) do (
  if exist %%F call set "HIDDEN=%%HIDDEN%% --hidden-import %%~nF"
)
"%VENV%\Scripts\pyinstaller.exe" --noconfirm --onefile --name basalt-convert --distpath bin ^
  --workpath build\convert-exe\work --specpath build\convert-exe ^
  --paths tools\convert --paths tools %HIDDEN% --collect-submodules arch ^
  --add-data "%CD%\tools\convert\qwen-community-license-1.0.txt;." --add-data "%CD%\tools\convert\qwen4-apache-2.0.txt;." ^
  --exclude-module test --exclude-module unittest.mock ^
  tools\convert\exe\basalt_convert.py || exit /b 3
echo CONVERT_EXE_OK bin\basalt-convert.exe
