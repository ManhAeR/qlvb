# Ký số Authenticode (SHA-256 + dấu thời gian) cho tệp .exe.
# Hỗ trợ 3 chế độ (tự nhận theo biến môi trường hoặc tham số):
#   - pfx             : tệp .pfx + mật khẩu DPAPI (tự ký nội bộ hoặc CA xuất PFX)
#   - store           : chứng chỉ trong Windows Certificate Store / USB Token EV theo Thumbprint
#   - trusted-signing : Microsoft Trusted Signing (yêu cầu signtool.exe + Azure.CodeSigning.Dlib.dll)
# Biến môi trường tùy chọn: QLVB_SIGN_MODE, QLVB_SIGN_PFX, QLVB_SIGN_PASS, QLVB_SIGN_THUMBPRINT,
#   QLVB_TRUSTED_SIGNING_META, QLVB_TRUSTED_SIGNING_DLIB.
param(
  [Parameter(Mandatory)][string]$Exe,
  [ValidateSet('auto','pfx','store','trusted-signing')][string]$CheDo = 'auto',
  [string]$Pfx = $(if ($env:QLVB_SIGN_PFX) { $env:QLVB_SIGN_PFX } else { Join-Path $env:USERPROFILE '.qlvb-khoa\chung-chi-ky.pfx' }),
  [string]$TepMatKhau = (Join-Path $env:USERPROFILE '.qlvb-khoa\mat-khau-ky.dpapi'),
  [string]$Thumbprint = $env:QLVB_SIGN_THUMBPRINT,
  [string]$MetadataJson = $env:QLVB_TRUSTED_SIGNING_META,
  [string]$DlibPath = $env:QLVB_TRUSTED_SIGNING_DLIB,
  [string[]]$TimestampServers = @('http://timestamp.digicert.com', 'http://timestamp.sectigo.com'),
  [switch]$KhongTimestamp,
  [switch]$BatBuoc
)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Security

if (-not (Test-Path -LiteralPath $Exe)) { throw "Không tìm thấy tệp cần ký: $Exe" }
$Exe = (Resolve-Path -LiteralPath $Exe).ProviderPath

function BoQuaHoacLoi([string]$msg) {
  if ($BatBuoc) { throw $msg }
  Write-Host "Bỏ qua ký số: $msg" -ForegroundColor Yellow
  exit 0
}

function TimSignTool {
  $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
  if (Test-Path -LiteralPath $kits) {
    $tim = Get-ChildItem -LiteralPath $kits -Filter 'signtool.exe' -Recurse -ErrorAction SilentlyContinue |
      Where-Object { $_.DirectoryName -match '\\x64$' } |
      Sort-Object FullName -Descending | Select-Object -First 1
    if ($tim) { return $tim.FullName }
  }
  return $null
}

function DocMatKhauPfx {
  if (-not [string]::IsNullOrEmpty($env:QLVB_SIGN_PASS)) { return $env:QLVB_SIGN_PASS }
  if (-not (Test-Path -LiteralPath $TepMatKhau)) {
    throw "Thiếu tệp mật khẩu DPAPI '$TepMatKhau' và không có biến môi trường QLVB_SIGN_PASS."
  }
  $raw = [Security.Cryptography.ProtectedData]::Unprotect(
    [IO.File]::ReadAllBytes($TepMatKhau), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
  return [Text.Encoding]::UTF8.GetString($raw)
}

function KyBangSetAuthenticode([Security.Cryptography.X509Certificates.X509Certificate2]$cert) {
  $safePath = [Management.Automation.WildcardPattern]::Escape($Exe)
  if ($KhongTimestamp) {
    $r = Set-AuthenticodeSignature -FilePath $safePath -Certificate $cert -HashAlgorithm SHA256
    if ($null -eq $r.SignerCertificate -or $r.Status -in @('NotSigned', 'HashMismatch')) { throw "Ký Authenticode thất bại: $($r.Status) - $($r.StatusMessage)" }
    return
  }
  $lastMsg = ''
  foreach ($ts in $TimestampServers) {
    $r = Set-AuthenticodeSignature -FilePath $safePath -Certificate $cert -HashAlgorithm SHA256 -TimestampServer $ts
    if ($r.SignerCertificate -ne $null -and $r.Status -notin @('NotSigned', 'HashMismatch') -and $r.TimeStamperCertificate -ne $null) {
      return
    }
    $lastMsg = "$($r.Status): $($r.StatusMessage)"
    if ($r.SignerCertificate -eq $null -and $r.StatusMessage -and ($r.StatusMessage -notmatch 'time\s*-?\s*stamp')) {
      throw "Ký Authenticode thất bại: $lastMsg"
    }
  }
  if ($BatBuoc) {
    throw "Không gắn được dấu thời gian từ các máy chủ timestamp ($($TimestampServers -join ', ')). Chi tiết: $lastMsg"
  }
  Write-Host "Cảnh báo: không kết nối được máy chủ dấu thời gian, ký cục bộ không kèm timestamp." -ForegroundColor Yellow
  $r = Set-AuthenticodeSignature -FilePath $safePath -Certificate $cert -HashAlgorithm SHA256
  if ($null -eq $r.SignerCertificate -or $r.Status -in @('NotSigned', 'HashMismatch')) { throw "Ký Authenticode thất bại: $($r.Status) - $($r.StatusMessage)" }
}

function KyBangSignTool([string]$signTool, [string[]]$baseArgs) {
  if ($KhongTimestamp) {
    & $signTool @($baseArgs + @($Exe))
    if ($LASTEXITCODE -ne 0) { throw "signtool.exe thất bại (mã $LASTEXITCODE)" }
    return
  }
  foreach ($ts in $TimestampServers) {
    & $signTool @($baseArgs + @('/tr', $ts, '/td', 'SHA256', $Exe))
    if ($LASTEXITCODE -eq 0) { return }
  }
  if ($BatBuoc) {
    throw "signtool.exe không gắn được dấu thời gian RFC 3161 từ ($($TimestampServers -join ', '))."
  }
  Write-Host "Cảnh báo: không kết nối được máy chủ dấu thời gian, ký cục bộ không kèm timestamp." -ForegroundColor Yellow
  & $signTool @($baseArgs + @($Exe))
  if ($LASTEXITCODE -ne 0) { throw "signtool.exe thất bại (mã $LASTEXITCODE)" }
}

# Xác định chế độ ký
if ($CheDo -eq 'auto') {
  if ($env:QLVB_SIGN_MODE) {
    if ($env:QLVB_SIGN_MODE -notin @('pfx', 'store', 'trusted-signing')) {
      throw "Biến môi trường QLVB_SIGN_MODE='$($env:QLVB_SIGN_MODE)' không hợp lệ (chỉ chấp nhận: pfx, store, trusted-signing)."
    }
    $CheDo = $env:QLVB_SIGN_MODE
  }
  elseif ($MetadataJson -and (Test-Path -LiteralPath $MetadataJson)) { $CheDo = 'trusted-signing' }
  elseif ($Thumbprint) { $CheDo = 'store' }
  elseif ($Pfx -and (Test-Path -LiteralPath $Pfx)) { $CheDo = 'pfx' }
  else { BoQuaHoacLoi "Chưa cấu hình chứng chỉ ký số (chạy cong-cu\tao-chung-chi-ky.ps1 để tạo chứng chỉ nội bộ)." }
}

$signTool = TimSignTool

switch ($CheDo) {
  'pfx' {
    if (-not $Pfx -or -not (Test-Path -LiteralPath $Pfx)) {
      BoQuaHoacLoi "Không tìm thấy tệp chứng chỉ PFX: $Pfx"
    }
    $Pfx = (Resolve-Path -LiteralPath $Pfx).ProviderPath
    $pass = DocMatKhauPfx
    # Nạp chứng chỉ trong bộ nhớ và ký qua Set-AuthenticodeSignature để KHÔNG lộ mật khẩu PFX trên dòng lệnh tiến trình
    $cert = New-Object Security.Cryptography.X509Certificates.X509Certificate2(
      $Pfx, $pass, [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet)
    try { KyBangSetAuthenticode $cert } finally { $cert.Dispose() }
  }
  'store' {
    if (-not $Thumbprint) { BoQuaHoacLoi 'Chế độ store yêu cầu -Thumbprint hoặc biến QLVB_SIGN_THUMBPRINT.' }
    $cleanThumb = ($Thumbprint -replace '\s+', '').ToUpperInvariant()
    if ($signTool) {
      KyBangSignTool $signTool @('sign', '/fd', 'SHA256', '/sha1', $cleanThumb)
    } else {
      $cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$cleanThumb" -ErrorAction SilentlyContinue
      if (-not $cert) { $cert = Get-Item -LiteralPath "Cert:\LocalMachine\My\$cleanThumb" -ErrorAction SilentlyContinue }
      if (-not $cert) { throw "Không tìm thấy chứng chỉ Thumbprint '$cleanThumb' trong Cert:\CurrentUser\My hoặc Cert:\LocalMachine\My." }
      KyBangSetAuthenticode $cert
    }
  }
  'trusted-signing' {
    if (-not $signTool) { throw 'Chế độ trusted-signing yêu cầu Windows SDK (signtool.exe).' }
    if (-not $MetadataJson -or -not (Test-Path -LiteralPath $MetadataJson)) {
      throw "Thiếu tệp metadata.json của Microsoft Trusted Signing ($MetadataJson)."
    }
    if (-not $DlibPath -or -not (Test-Path -LiteralPath $DlibPath)) {
      throw "Thiếu Azure.CodeSigning.Dlib.dll (đặt biến QLVB_TRUSTED_SIGNING_DLIB hoặc -DlibPath)."
    }
    & $signTool sign /v /fd SHA256 /tr 'http://timestamp.acs.microsoft.com' /td SHA256 /dlib $DlibPath /dmdf $MetadataJson $Exe
    if ($LASTEXITCODE -ne 0) { throw "Ký Microsoft Trusted Signing thất bại (mã $LASTEXITCODE)." }
  }
}

# Xác minh ngay sau khi ký
$sig = Get-AuthenticodeSignature -LiteralPath $Exe
if ($null -eq $sig.SignerCertificate -or $sig.Status -in @('NotSigned', 'HashMismatch')) {
  throw "Xác minh sau khi ký không đạt: Status=$($sig.Status), Message=$($sig.StatusMessage)"
}
$tsInfo = if ($sig.TimeStamperCertificate) { $sig.TimeStamperCertificate.Subject } else { 'không có' }
Write-Host "Đã ký Authenticode ($CheDo): $($sig.SignerCertificate.Subject)" -ForegroundColor Green
Write-Host "  Thumbprint : $($sig.SignerCertificate.Thumbprint)"
Write-Host "  Trạng thái : $($sig.Status) | Dấu thời gian: $tsInfo"
