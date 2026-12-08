@echo off
setlocal
cd /d C:\data_pipeline
call .venv\Scripts\activate.bat
if errorlevel 1 exit /b 10
python -m src.ingest
if errorlevel 1 exit /b 20
cd /d C:\data_pipeline\dbt_project
dbt build --profiles-dir "%USERPROFILE%\.dbt"
if errorlevel 1 exit /b 30
exit /b 0
