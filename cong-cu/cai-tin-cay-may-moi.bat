@echo off
chcp 65001 >nul
rem Cai dat chung chi tin cay 1 lan cho may moi trong mang LAN (QLVB).
rem Dat cung thu muc voi "Quản lý văn bản đến.exe" va "chung-chi-cong-khai.cer", sau do nhap dup.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0cai-tin-cay-may-moi.ps1" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo CAI DAT KHONG THANH CONG. Xem thong bao loi o tren.
)
set "NO_PAUSE="
for %%A in (%*) do if /I "%%~A"=="-KhongTuongTac" set "NO_PAUSE=1"
if not defined NO_PAUSE pause
exit /b %RC%
