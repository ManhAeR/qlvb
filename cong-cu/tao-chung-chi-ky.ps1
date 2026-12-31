# Tạo chứng chỉ tự ký Authenticode nội bộ (RSA 3072, SHA-256).
# Khóa bí mật (.pfx) và mật khẩu mã hóa DPAPI lưu ngoài kho mã tại $ThuMucKhoa; chỉ tệp công khai (.cer) được xuất ra để cài tin cậy trên máy mới LAN.
# Đã có chứng chỉ và không truyền -GhiDe thì giữ nguyên và trả lại Thumbprint hiện tại.
param(
  [string]$TenChuThe = 'CN=Quan Ly Van Ban Den (Noi Bo)',
  [int]$SoNam = 5,
  [string]$ThuMucKhoa = (Join-Path $env:USERPROFILE '.qlvb-khoa'),
  [string]$TepCer = (Join-Path (Split-Path $PSScriptRoot) 'cong-cu\chung-chi-cong-khai.cer'),
  [switch]$GhiDe
)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Security

$pfxPath = Join-Path $ThuMucKhoa 'chung-chi-ky.pfx'
$dpapiPath = Join-Path $ThuMucKhoa 'mat-khau-ky.dpapi'

if ((Test-Path -LiteralPath $pfxPath) -and -not $GhiDe) {
  if (-not (Test-Path -LiteralPath $dpapiPath)) {
    throw "Đã có $pfxPath nhưng thiếu tệp mật khẩu $dpapiPath. Hãy khôi phục đủ cặp tệp hoặc chạy lại với -GhiDe."
  }
  $rawPass = [Security.Cryptography.ProtectedData]::Unprotect(
    [IO.File]::ReadAllBytes($dpapiPath), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
  $pass = [Text.Encoding]::UTF8.GetString($rawPass)
  $c = New-Object Security.Cryptography.X509Certificates.X509Certificate2(
    $pfxPath, $pass, [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet)
  try {
    $thumb = $c.Thumbprint
    if ($c.NotAfter -lt (Get-Date)) {
      Write-Host "CẢNH BÁO: Chứng chỉ ký số hiện tại đã HẾT HẠN ($($c.NotAfter.ToString('yyyy-MM-dd'))). Nên chạy lại với -GhiDe để gia hạn." -ForegroundColor Yellow
    }
    $canXuatCer = -not (Test-Path -LiteralPath $TepCer)
    if (-not $canXuatCer) {
      try {
        $cerCu = New-Object Security.Cryptography.X509Certificates.X509Certificate2($TepCer)
        try { if ($cerCu.Thumbprint -ne $thumb) { $canXuatCer = $true } } finally { $cerCu.Dispose() }
      } catch { $canXuatCer = $true }
    }
    if ($canXuatCer) {
      $cerDir = Split-Path -Parent $TepCer
      if ($cerDir) { New-Item -ItemType Directory -Force $cerDir | Out-Null }
      [IO.File]::WriteAllBytes($TepCer, $c.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert))
      Write-Host "Đã đồng bộ lại tệp chứng chỉ công khai: $TepCer" -ForegroundColor Yellow
    }
    Write-Host "Đã có chứng chỉ ký số nội bộ (Thumbprint: $thumb, hết hạn: $($c.NotAfter.ToString('yyyy-MM-dd')))."
    $thumb
    return
  } finally {
    $c.Dispose()
  }
}

New-Item -ItemType Directory -Force $ThuMucKhoa | Out-Null
icacls $ThuMucKhoa /inheritance:r /grant:r "$([Security.Principal.WindowsIdentity]::GetCurrent().Name):(OI)(CI)F" /T | Out-Null
if ($LASTEXITCODE) { throw "Không đặt được quyền truy cập riêng cho thư mục khóa $ThuMucKhoa" }

$rng = New-Object Security.Cryptography.RNGCryptoServiceProvider
$buf = New-Object byte[] 32
try { $rng.GetBytes($buf) } finally { $rng.Dispose() }
$pass = [Convert]::ToBase64String($buf)
$encPass = [Security.Cryptography.ProtectedData]::Protect(
  [Text.Encoding]::UTF8.GetBytes($pass), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
$secPass = ConvertTo-SecureString -String $pass -AsPlainText -Force

$cert = New-SelfSignedCertificate -Type CodeSigningCert `
  -Subject $TenChuThe `
  -KeyAlgorithm RSA `
  -KeyLength 3072 `
  -HashAlgorithm SHA256 `
  -CertStoreLocation 'Cert:\CurrentUser\My' `
  -NotAfter (Get-Date).AddYears($SoNam) `
  -KeyExportPolicy Exportable `
  -FriendlyName 'QLVB Code Signing'

$thumb = $cert.Thumbprint
$pfxTmp = "$pfxPath.tmp"
$dpapiTmp = "$dpapiPath.tmp"
try {
  Export-PfxCertificate -Cert $cert -FilePath $pfxTmp -Password $secPass -Force | Out-Null
  [IO.File]::WriteAllBytes($dpapiTmp, $encPass)
  Move-Item -LiteralPath $pfxTmp -Destination $pfxPath -Force
  Move-Item -LiteralPath $dpapiTmp -Destination $dpapiPath -Force
  $cerDir = Split-Path -Parent $TepCer
  if ($cerDir) { New-Item -ItemType Directory -Force $cerDir | Out-Null }
  Export-Certificate -Cert $cert -FilePath $TepCer -Type CERT -Force | Out-Null
} finally {
  Remove-Item -LiteralPath $pfxTmp -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $dpapiTmp -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath "Cert:\CurrentUser\My\$thumb" -Force -ErrorAction SilentlyContinue
}

Write-Host "Đã tạo chứng chỉ ký số nội bộ mới (Thumbprint: $thumb, hết hạn: $($cert.NotAfter.ToString('yyyy-MM-dd')))."
Write-Host "  Khóa bí mật : $pfxPath (nhớ sao lưu ra USB an toàn, KHÔNG đưa lên Git)"
Write-Host "  Chứng chỉ CK: $TepCer"
$thumb
