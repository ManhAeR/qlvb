# Cài đặt chứng chỉ công khai (.cer) của phần mềm QLVB vào kho tin cậy của Windows (LocalMachine\Root & TrustedPublisher).
# Chỉ cần chạy 1 lần duy nhất cho mỗi máy mới trong mạng LAN (hoặc đẩy tự động qua GPO Active Directory).
# Tuyệt đối KHÔNG chứa khóa bí mật; đối chiếu khớp Thumbprint với tệp exe đã ký để chống tráo chứng chỉ giả.
param(
  [string]$Cer = (Join-Path $PSScriptRoot 'chung-chi-cong-khai.cer'),
  [string]$Exe = '',
  [string]$ExpectedThumbprint = '',
  [string]$LogLoi = '',
  [switch]$ChiKiemTra,
  [switch]$KhongTuongTac,
  [switch]$GoBo
)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8

$expClean = ''
if ($ExpectedThumbprint) {
  $expClean = ($ExpectedThumbprint -replace '\s+', '').ToUpperInvariant()
  if ($expClean -notmatch '^[0-9A-F]{40}$') {
    throw "ExpectedThumbprint không hợp lệ (cần đúng 40 ký tự hex SHA-1): '$ExpectedThumbprint'"
  }
}

if (-not (Test-Path -LiteralPath $Cer)) {
  throw "Không tìm thấy tệp chứng chỉ công khai: $Cer"
}
$Cer = (Resolve-Path -LiteralPath $Cer).ProviderPath

$cert = New-Object Security.Cryptography.X509Certificates.X509Certificate2($Cer)
try {
  if ($cert.HasPrivateKey) {
    throw "Tệp chứng chỉ '$Cer' chứa khóa bí mật! Tuyệt đối chỉ dùng tệp công khai (.cer)."
  }
  $thumb = $cert.Thumbprint.ToUpperInvariant()
  $subject = $cert.Subject
  $notAfter = $cert.NotAfter.ToString('yyyy-MM-dd')
} finally {
  $cert.Dispose()
}

if (-not $GoBo) {
  if (-not $Exe) {
    $cand1 = Join-Path $PSScriptRoot 'Quản lý văn bản đến.exe'
    $cand2 = Join-Path (Split-Path $PSScriptRoot) 'Quản lý văn bản đến.exe'
    if (Test-Path -LiteralPath $cand1) { $Exe = $cand1 }
    elseif (Test-Path -LiteralPath $cand2) { $Exe = $cand2 }
  }

  if ($expClean -and $expClean -ne $thumb) {
    throw "CẢNH BÁO BẢO MẬT: Thumbprint của '$Cer' ($thumb) KHÔNG khớp ExpectedThumbprint ($expClean). Hủy cài đặt!"
  }

  if ($Exe) {
    if (-not (Test-Path -LiteralPath $Exe)) { throw "Không tìm thấy tệp chương trình: $Exe" }
    $Exe = (Resolve-Path -LiteralPath $Exe).ProviderPath
    $sig = Get-AuthenticodeSignature -LiteralPath $Exe
    if ($null -eq $sig.SignerCertificate -or $sig.Status -in @('NotSigned', 'HashMismatch')) {
      throw "Tệp chương trình '$Exe' chưa được ký hợp lệ hoặc đã bị sửa đổi (Status=$($sig.Status)). Hủy cài chứng chỉ!"
    }
    if ($sig.SignerCertificate.Thumbprint.ToUpperInvariant() -ne $thumb) {
      throw "CẢNH BÁO BẢO MẬT: Chứng chỉ '$Cer' ($thumb) KHÔNG khớp chữ ký của '$Exe' ($($sig.SignerCertificate.Thumbprint)). Hủy cài đặt!"
    }
  } elseif (-not $expClean) {
    throw "Không tìm thấy 'Quản lý văn bản đến.exe' cạnh kịch bản để đối chiếu chứng chỉ. Hãy đặt chung thư mục với tệp .exe, hoặc truyền -Exe / -ExpectedThumbprint."
  }
}

$coRoot = Test-Path -LiteralPath "Cert:\LocalMachine\Root\$thumb"
$coPub  = Test-Path -LiteralPath "Cert:\LocalMachine\TrustedPublisher\$thumb"

Write-Host "Chứng chỉ : $subject"
Write-Host "Thumbprint: $thumb (hết hạn: $notAfter)"
Write-Host "Trạng thái: Root=$(if ($coRoot) { 'Đã cài' } else { 'Chưa' }) | TrustedPublisher=$(if ($coPub) { 'Đã cài' } else { 'Chưa' })"

if ($ChiKiemTra) {
  Write-Host "Kiểm tra đối chiếu hợp lệ (chế độ -ChiKiemTra, không ghi vào hệ thống)." -ForegroundColor Green
  exit 0
}

if (-not $GoBo -and $coRoot -and $coPub) {
  Write-Host "Máy này đã tin cậy chứng chỉ phần mềm sẵn rồi. Không cần thao tác thêm." -ForegroundColor Green
  exit 0
}
if ($GoBo -and -not $coRoot -and -not $coPub) {
  Write-Host "Chứng chỉ này không tồn tại trên máy. Không cần gỡ." -ForegroundColor Yellow
  exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
  if ($KhongTuongTac) {
    throw "Cần chạy với quyền Administrator (hoặc triển khai qua GPO Computer Startup Script)."
  }
  Write-Host "Đang yêu cầu quyền Quản trị viên (UAC) để cập nhật kho chứng chỉ máy..." -ForegroundColor Yellow
  $tmpErr = Join-Path $env:TEMP ("qlvb-tin-cay-err-" + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.txt')
  $elevArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Cer', "`"$Cer`"", '-LogLoi', "`"$tmpErr`"", '-KhongTuongTac')
  if ($Exe) { $elevArgs += @('-Exe', "`"$Exe`"") }
  if ($expClean) { $elevArgs += @('-ExpectedThumbprint', $expClean) }
  if ($GoBo) { $elevArgs += '-GoBo' }
  try {
    $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $elevArgs -Wait -PassThru
    if ($p.ExitCode -ne 0) {
      $chiTiet = if (Test-Path -LiteralPath $tmpErr) { ([IO.File]::ReadAllText($tmpErr, [Text.Encoding]::UTF8)).Trim() } else { '' }
      throw ("Thao tác với quyền Quản trị viên không thành công (mã $($p.ExitCode))" + $(if ($chiTiet) { ": $chiTiet" } else { '.' }))
    }
  } finally {
    if (Test-Path -LiteralPath $tmpErr) { Remove-Item -LiteralPath $tmpErr -Force -ErrorAction SilentlyContinue }
  }
  exit 0
}

try {
  if ($GoBo) {
    if ($coRoot) { Remove-Item -LiteralPath "Cert:\LocalMachine\Root\$thumb" -Force }
    if ($coPub)  { Remove-Item -LiteralPath "Cert:\LocalMachine\TrustedPublisher\$thumb" -Force }
    Write-Host "Đã gỡ sạch chứng chỉ ($thumb) khỏi máy này." -ForegroundColor Green
    exit 0
  }

  $certAdd = New-Object Security.Cryptography.X509Certificates.X509Certificate2($Cer)
  try {
    foreach ($storeName in @([Security.Cryptography.X509Certificates.StoreName]::Root, [Security.Cryptography.X509Certificates.StoreName]::TrustedPublisher)) {
      $st = New-Object Security.Cryptography.X509Certificates.X509Store($storeName, [Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine)
      $st.Open([Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
      try { $st.Add($certAdd) } finally { $st.Close() }
    }
  } finally { $certAdd.Dispose() }
  Write-Host "Đã cài đặt tin cậy chứng chỉ thành công cho máy này." -ForegroundColor Green

  if ($Exe) {
    $sigSau = Get-AuthenticodeSignature -LiteralPath $Exe
    Write-Host "Xác minh chữ ký '$Exe': $($sigSau.Status)" -ForegroundColor $(if ($sigSau.Status -eq 'Valid') { 'Green' } else { 'Yellow' })
    if ($sigSau.Status -ne 'Valid') {
      throw "Sau khi cài chứng chỉ, trạng thái chữ ký vẫn là '$($sigSau.Status)' ($($sigSau.StatusMessage))."
    }
  }
} catch {
  if ($LogLoi) { try { [IO.File]::WriteAllText($LogLoi, $_.Exception.Message, [Text.Encoding]::UTF8) } catch {} }
  throw
}
