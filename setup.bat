@echo off
rem Builds the project database. Options: setup.bat --help
setlocal
cd /d "%~dp0"
set "PYTHON=python"
where py >nul 2>nul && set "PYTHON=py -3"
%PYTHON% scripts\setup_database.py %*
set "RESULT=%ERRORLEVEL%"
rem Keep the window open when the file was started with a double click
if "%~1"=="" pause
exit /b %RESULT%
