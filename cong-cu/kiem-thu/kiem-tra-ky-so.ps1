# Kiểm tra quy trình ký số Authenticode trong thư mục tạm (không chạm .qlvb-khoa thật hay Cert Store hệ thống)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$goc = Split-Path (Split-Path $PSScriptRoot)
$loi = 0; $dat = 0
function Check([bool]$ok, [string]$ten) {
  if ($ok) { $script:dat++; Write-Host "  ĐẠT  $ten" -ForegroundColor Green }
  else { $script:loi++; Write-Host "  SAI  $ten" -ForegroundColor Red }
}

$tmp = Join-Path $env:TEMP ("qlvb-test-ky-so-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force $tmp | Out-Null
try {
  Write-Host "`n== 1. Chặn tệp khóa Authenticode trong .gitignore =="
  foreach ($mau in @('test.pfx', 'test.p12', 'test.pvk', 'mat-khau-ky.dpapi', 'chung-chi-ky.pfx')) {
    cmd /c "git -C `"$goc`" check-ignore -q `"$mau`""
    Check ($LASTEXITCODE -eq 0) ".gitignore chặn $mau"
  }

  Write-Host "`n== 2. Tạo chứng chỉ tự ký nội bộ (tao-chung-chi-ky.ps1) =="
  $taoScript = Join-Path $goc 'cong-cu\tao-chung-chi-ky.ps1'
  $khoaDir = Join-Path $tmp 'khoa'
  $cerPath = Join-Path $tmp 'cong-khai.cer'
  $thumb1 = $null
  if (Test-Path -LiteralPath $taoScript) {
    $thumb1 = (& $taoScript -ThuMucKhoa $khoaDir -TepCer $cerPath -TenChuThe 'CN=QLVB Test Noi Bo' | Select-Object -Last 1)
  }
  Check (Test-Path -LiteralPath (Join-Path $khoaDir 'chung-chi-ky.pfx')) 'Tạo được chung-chi-ky.pfx'
  Check (Test-Path -LiteralPath (Join-Path $khoaDir 'mat-khau-ky.dpapi')) 'Tạo được mat-khau-ky.dpapi (DPAPI)'
  Check (Test-Path -LiteralPath $cerPath) 'Xuất được tệp chứng chỉ công khai .cer'
  if (Test-Path -LiteralPath $cerPath) {
    $certObj = New-Object Security.Cryptography.X509Certificates.X509Certificate2($cerPath)
    try {
      Check (-not $certObj.HasPrivateKey) 'Tệp .cer công khai KHÔNG chứa khóa riêng'
      Check ($thumb1 -and $certObj.Thumbprint -eq $thumb1) 'Thumbprint trả về khớp tệp .cer'
      Check (-not (Test-Path -LiteralPath "Cert:\CurrentUser\My\$thumb1")) 'Đã dọn chứng chỉ tạm khỏi Cert:\CurrentUser\My'
    } finally { $certObj.Dispose() }
    $thumb2 = (& $taoScript -ThuMucKhoa $khoaDir -TepCer $cerPath -TenChuThe 'CN=QLVB Test Noi Bo' | Select-Object -Last 1)
    Check ($thumb2 -eq $thumb1) 'Gọi lại không có -GhiDe giữ nguyên cùng Thumbprint'
  } else {
    Check $false 'Tệp .cer công khai KHÔNG chứa khóa riêng'
    Check $false 'Thumbprint trả về khớp tệp .cer'
    Check $false 'Đã dọn chứng chỉ tạm khỏi Cert:\CurrentUser\My'
    Check $false 'Gọi lại không có -GhiDe giữ nguyên cùng Thumbprint'
  }
} finally {
  if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($loi) { Write-Host "`nCÓ $loi MỤC SAI (đạt $dat)" -ForegroundColor Red; exit 1 }
Write-Host "`nTẤT CẢ ĐẠT ($dat mục)" -ForegroundColor Green
