# Kiểm tra quy trình ký số Authenticode trong thư mục tạm (không chạm .qlvb-khoa thật hay Cert Store hệ thống)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$goc = Split-Path (Split-Path $PSScriptRoot)
$loi = 0; $dat = 0
function Check([bool]$ok, [string]$ten) {
  if ($ok) { $script:dat++; Write-Host "  ĐẠT  $ten" -ForegroundColor Green }
  else { $script:loi++; Write-Host "  SAI  $ten" -ForegroundColor Red }
}
function ChayPs([string[]]$argList) {
  $p = Start-Process -FilePath 'powershell.exe' -ArgumentList (@('-NoProfile', '-ExecutionPolicy', 'Bypass') + $argList) -NoNewWindow -Wait -PassThru -RedirectStandardOutput (Join-Path $tmp 'ps-out.txt') -RedirectStandardError (Join-Path $tmp 'ps-err.txt')
  return $p.ExitCode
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

  Write-Host "`n== 3. Ký Authenticode & phát hiện sửa đổi tệp (ky-exe.ps1) =="
  $kyScript = Join-Path $goc 'cong-cu\ky-exe.ps1'
  $exeGoc = Join-Path $goc 'Quản lý văn bản đến.exe'
  $exeTest = Join-Path $tmp 'test-app.exe'
  $exeTamper = Join-Path $tmp 'test-app-tampered.exe'
  Copy-Item -LiteralPath $exeGoc -Destination $exeTest
  if (Test-Path -LiteralPath $kyScript) {
    & $kyScript -Exe $exeTest -CheDo pfx -Pfx (Join-Path $khoaDir 'chung-chi-ky.pfx') -TepMatKhau (Join-Path $khoaDir 'mat-khau-ky.dpapi') -KhongTimestamp -BatBuoc
    $sig = Get-AuthenticodeSignature -LiteralPath $exeTest
    Check ($sig.SignerCertificate -ne $null -and $sig.SignerCertificate.Thumbprint -eq $thumb1) 'Tệp exe mang đúng chữ ký của chứng chỉ vừa tạo'
    Check ($sig.SignerCertificate -ne $null -and $sig.SignerCertificate.SignatureAlgorithm.FriendlyName -match 'sha256') 'Thuật toán chữ ký dùng SHA-256'
    Check ($sig.Status -in @('Valid', 'UnknownError')) "Trạng thái chữ ký hợp lệ về băm ($($sig.Status))"

    Copy-Item -LiteralPath $exeTest -Destination $exeTamper
    $bytes = [IO.File]::ReadAllBytes($exeTamper)
    $bytes[1024] = $bytes[1024] -bxor 0xFF
    [IO.File]::WriteAllBytes($exeTamper, $bytes)
    $sigTamper = Get-AuthenticodeSignature -LiteralPath $exeTamper
    Check ($sigTamper.Status -eq 'HashMismatch') "Sửa 1 byte bị phát hiện ngay HashMismatch ($($sigTamper.Status))"

    $rc1 = ChayPs @('-File', "`"$kyScript`"", '-Exe', "`"$exeTest`"", '-CheDo', 'pfx', '-Pfx', "`"$(Join-Path $tmp 'khong-ton-tai.pfx')`"")
    Check ($rc1 -eq 0) 'Thiếu PFX không có -BatBuoc thì bỏ qua (exit 0)'

    $rc2 = ChayPs @('-File', "`"$kyScript`"", '-Exe', "`"$exeTest`"", '-CheDo', 'pfx', '-Pfx', "`"$(Join-Path $tmp 'khong-ton-tai.pfx')`"", '-BatBuoc')
    Check ($rc2 -ne 0) 'Thiếu PFX có -BatBuoc thì báo lỗi (exit != 0)'
  } else {
    Check $false 'Tồn tại cong-cu\ky-exe.ps1'
  }

  Write-Host "`n== 4. Công cụ cài tin cậy máy mới & chống tráo .cer giả =="
  $caiPs = Join-Path $goc 'cong-cu\cai-tin-cay-may-moi.ps1'
  $caiBat = Join-Path $goc 'cong-cu\cai-tin-cay-may-moi.bat'
  Check (Test-Path -LiteralPath $caiBat) 'Tồn tại cong-cu\cai-tin-cay-may-moi.bat'
  if (Test-Path -LiteralPath $caiPs) {
    $rcHopLe = ChayPs @('-File', "`"$caiPs`"", '-Cer', "`"$cerPath`"", '-Exe', "`"$exeTest`"", '-ChiKiemTra')
    Check ($rcHopLe -eq 0) 'cai-tin-cay-may-moi.ps1 chấp nhận .cer khớp với .exe đã ký'

    $cerGia = Join-Path $tmp 'gia.cer'
    & $taoScript -ThuMucKhoa (Join-Path $tmp 'khoa-gia') -TepCer $cerGia -TenChuThe 'CN=Chung Chi Gia Mao' | Out-Null
    $rcGia = ChayPs @('-File', "`"$caiPs`"", '-Cer', "`"$cerGia`"", '-Exe', "`"$exeTest`"", '-ChiKiemTra')
    Check ($rcGia -ne 0) 'Từ chối .cer giả không khớp Thumbprint của .exe'

    $rcSua = ChayPs @('-File', "`"$caiPs`"", '-Cer', "`"$cerPath`"", '-Exe', "`"$exeTamper`"", '-ChiKiemTra')
    Check ($rcSua -ne 0) 'Từ chối cài tin cậy khi .exe bị sửa đổi (HashMismatch)'

    $rcPinSai = ChayPs @('-File', "`"$caiPs`"", '-Cer', "`"$cerPath`"", '-Exe', "`"$exeTest`"", '-ExpectedThumbprint', '0000000000000000000000000000000000000000', '-ChiKiemTra')
    Check ($rcPinSai -ne 0) 'Từ chối khi -ExpectedThumbprint không khớp dù có -Exe hợp lệ (QA3-01)'

    $rcPinXau = ChayPs @('-File', "`"$caiPs`"", '-Cer', "`"$cerPath`"", '-Exe', "`"$exeTest`"", '-ExpectedThumbprint', 'khong-phai-hex', '-ChiKiemTra')
    Check ($rcPinXau -ne 0) 'Từ chối -ExpectedThumbprint sai định dạng hex 40 ký tự (NG-01)'
  } else {
    Check $false 'Tồn tại cong-cu\cai-tin-cay-may-moi.ps1'
  }

  Write-Host "`n== 5. Tích hợp đóng gói (dong-goi.ps1) & pipeline phát hành =="
  Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
  $khoaCapNhat = Join-Path $tmp 'khoa-cap-nhat.xml'
  & (Join-Path $goc 'cong-cu\tao-khoa.ps1') -Tep $khoaCapNhat | Out-Null
  $outDir = Join-Path $tmp 'out'
  $zipOut = & (Join-Path $goc 'cong-cu\dong-goi.ps1') -Exe $exeTest -Goc $goc -Ra $outDir -Khoa $khoaCapNhat -Cer $cerPath
  Check (($zipOut -is [string]) -and (Test-Path -LiteralPath $zipOut)) 'dong-goi.ps1 trả về đúng 1 đường dẫn .zip hợp lệ'
  $pbJson = Get-Content -LiteralPath (Join-Path $outDir 'phien-ban.json') -Raw | ConvertFrom-Json
  $noiDung = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($pbJson.noiDung)) | ConvertFrom-Json
  $hashExe = (Get-FileHash -LiteralPath $exeTest -Algorithm SHA256).Hash
  Check ($noiDung.tep.'Quản lý văn bản đến.exe' -eq $hashExe) 'SHA-256 trong phien-ban.json khớp 100% với tệp .exe đã ký Authenticode'

  $zMain = [IO.Compression.ZipFile]::OpenRead($zipOut)
  try {
    $tenMain = $zMain.Entries | ForEach-Object { $_.FullName }
    Check (-not ($tenMain | Where-Object { $_ -match '\.(pfx|p12|pvk|dpapi|cer|xml)$' })) 'Gói cập nhật chính KHÔNG chứa tệp khóa hay tệp lạ'
  } finally { $zMain.Dispose() }

  $trustZip = Join-Path $outDir 'cai-tin-cay-may-moi.zip'
  Check (Test-Path -LiteralPath $trustZip) 'Xuất gói đi kèm cai-tin-cay-may-moi.zip khi dùng chứng chỉ nội bộ'
  if (Test-Path -LiteralPath $trustZip) {
    $zTrust = [IO.Compression.ZipFile]::OpenRead($trustZip)
    try {
      $tenTrust = $zTrust.Entries | ForEach-Object { $_.FullName }
      Check (($tenTrust -contains 'chung-chi-cong-khai.cer') -and ($tenTrust -contains 'cai-tin-cay-may-moi.ps1') -and ($tenTrust -contains 'cai-tin-cay-may-moi.bat')) 'cai-tin-cay-may-moi.zip chứa đủ .cer, .ps1 và .bat'
      Check (-not ($tenTrust | Where-Object { $_ -match '\.(pfx|p12|pvk|dpapi|xml)$' })) 'cai-tin-cay-may-moi.zip KHÔNG chứa bất kỳ khóa bí mật nào'
    } finally { $zTrust.Dispose() }
  } else {
    Check $false 'cai-tin-cay-may-moi.zip chứa đủ .cer, .ps1 và .bat'
    Check $false 'cai-tin-cay-may-moi.zip KHÔNG chứa bất kỳ khóa bí mật nào'
  }

  $outTamper = Join-Path $tmp 'out-tamper'
  & (Join-Path $goc 'cong-cu\dong-goi.ps1') -Exe $exeTamper -Goc $goc -Ra $outTamper -Khoa $khoaCapNhat -Cer $cerPath | Out-Null
  Check (-not (Test-Path -LiteralPath (Join-Path $outTamper 'cai-tin-cay-may-moi.zip'))) 'dong-goi.ps1 KHÔNG tạo cai-tin-cay-may-moi.zip cho exe bị HashMismatch (QA3-13)'

  Copy-Item -LiteralPath $cerGia -Destination $cerPath -Force
  & $taoScript -ThuMucKhoa $khoaDir -TepCer $cerPath | Out-Null
  $cerResync = New-Object Security.Cryptography.X509Certificates.X509Certificate2($cerPath)
  try { Check ($cerResync.Thumbprint -eq $thumb1) 'tao-chung-chi-ky.ps1 tự đồng bộ lại .cer khi bị lệch Thumbprint (QA3-14)' } finally { $cerResync.Dispose() }

  Check ([IO.File]::ReadAllText((Join-Path $goc 'src\build.bat')).Contains('ky-exe.ps1')) 'src\build.bat đã tích hợp gọi ky-exe.ps1'
  Check ([IO.File]::ReadAllText((Join-Path $goc 'cong-cu\phat-hanh.ps1')).Contains('(^|/)data/')) 'cong-cu\phat-hanh.ps1 chặn cả thư mục gốc data/ (QA3-03)'
  Check ([IO.File]::ReadAllText((Join-Path $goc 'cong-cu\phat-hanh.ps1')).Contains('kiem-tra-ky-so.ps1')) 'cong-cu\phat-hanh.ps1 đã thêm kiem-tra-ky-so.ps1'
  Check (Test-Path -LiteralPath (Join-Path $goc 'HUONG-DAN-CHU-KY-SO.md')) 'Tồn tại tài liệu HUONG-DAN-CHU-KY-SO.md'
} finally {
  if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($loi) { Write-Host "`nCÓ $loi MỤC SAI (đạt $dat)" -ForegroundColor Red; exit 1 }
Write-Host "`nTẤT CẢ ĐẠT ($dat mục)" -ForegroundColor Green
