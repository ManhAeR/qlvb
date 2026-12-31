# Kiểm tra quy trình ký số Authenticode trong thư mục tạm (không chạm .qlvb-khoa thật hay Cert Store hệ thống)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$goc = Split-Path (Split-Path $PSScriptRoot)
$loi = 0; $dat = 0
function Check([bool]$ok, [string]$ten) {
  if ($ok) { $script:dat++; Write-Host "  ĐẠT  $ten" -ForegroundColor Green }
  else { $script:loi++; Write-Host "  SAI  $ten" -ForegroundColor Red }
}

Write-Host "`n== 1. Chặn tệp khóa Authenticode trong .gitignore =="
foreach ($mau in @('test.pfx', 'test.p12', 'test.pvk', 'mat-khau-ky.dpapi', 'chung-chi-ky.pfx')) {
  cmd /c "git -C `"$goc`" check-ignore -q `"$mau`""
  Check ($LASTEXITCODE -eq 0) ".gitignore chặn $mau"
}

if ($loi) { Write-Host "`nCÓ $loi MỤC SAI (đạt $dat)" -ForegroundColor Red; exit 1 }
Write-Host "`nTẤT CẢ ĐẠT ($dat mục)" -ForegroundColor Green
