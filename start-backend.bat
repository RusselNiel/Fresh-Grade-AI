@echo off
title COGNITRIX Backend
cd /d "%~dp0backend"

echo ============================================================
echo   COGNITRIX backend server
echo ============================================================
echo.

rem ---- show this PC's LAN IP so you know what to put in the app ----
echo   This PC's IP addresses (use one on the SAME WiFi as your phone):
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /i "IPv4"') do echo     %%a
echo.

rem ---- quick check: is PostgreSQL reachable? ----
"venv\Scripts\python.exe" -c "import psycopg2; psycopg2.connect(host='localhost', port=5432, database='cognitrix', user='postgres', password='4545').close(); print('  Database: OK')"
if errorlevel 1 (
    echo   Database: NOT REACHABLE - start the PostgreSQL service first.
    echo.
)

echo   Starting server on http://0.0.0.0:80  - open  http://YOUR-PC-IP ...
echo   Keep this window open. Close it to stop the server.
echo.
echo ============================================================
echo.

"venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port 80

echo.
echo Server stopped.
pause
