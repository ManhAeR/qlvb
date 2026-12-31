# Đóng gói và ký một bản cập nhật: tạo <Ra>\phien-ban.json và <Ra>\quan-ly-van-ban-den-<phiên bản>.zip
# Gói gồm tệp exe, www\, HUONG-DAN.txt và phien-ban.json (danh sách SHA-256 của mọi tệp, có chữ ký). Máy chủ kiểm tra trong src\CapNhat.cs.
param([Parameter(Mandatory)][string]$Exe, [Parameter(Mandatory)][string]$Goc, [Parameter(Mandatory)][string]$Ra, [string]$GhiChu = '',
  [string]$Khoa = (Join-Path $env:USERPROFILE '.qlvb-khoa\khoa-ky.xml'),
  [string]$Cer = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$Goc = (Resolve-Path -LiteralPath $Goc).ProviderPath.TrimEnd('\')
$Exe = (Resolve-Path -LiteralPath $Exe).ProviderPath
$Khoa = (Resolve-Path -LiteralPath $Khoa).ProviderPath
$pb = ([version][Diagnostics.FileVersionInfo]::GetVersionInfo($Exe).FileVersion).ToString(3)
$tep = [ordered]@{ 'Quản lý văn bản đến.exe' = $Exe; 'HUONG-DAN.txt' = "$Goc\HUONG-DAN.txt" }
Get-ChildItem -LiteralPath "$Goc\www" -Recurse -File | Sort-Object FullName | ForEach-Object { $tep[$_.FullName.Substring($Goc.Length + 1).Replace('\', '/')] = $_.FullName }
$bam = [ordered]@{}; foreach ($k in $tep.Keys) { $bam[$k] = (Get-FileHash -LiteralPath $tep[$k] -Algorithm SHA256).Hash }
$nd = [Text.Encoding]::UTF8.GetBytes(([ordered]@{ phanMem = 'quan-ly-van-ban-den'; phienBan = $pb; ngay = (Get-Date -Format 'yyyy-MM-dd'); ghiChu = $GhiChu; tep = $bam } | ConvertTo-Json -Compress))
$rsa = New-Object Security.Cryptography.RSACryptoServiceProvider; $rsa.PersistKeyInCsp = $false
$rsa.FromXmlString([IO.File]::ReadAllText($Khoa))
$tt = [ordered]@{ noiDung = [Convert]::ToBase64String($nd); chuKy = [Convert]::ToBase64String($rsa.SignData($nd, 'SHA256')) } | ConvertTo-Json -Compress
New-Item -ItemType Directory -Force $Ra | Out-Null; $Ra = (Resolve-Path -LiteralPath $Ra).ProviderPath
[IO.File]::WriteAllText("$Ra\phien-ban.json", $tt)
$zip = "$Ra\quan-ly-van-ban-den-$pb.zip"; if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
$z = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
  [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, "$Ra\phien-ban.json", 'phien-ban.json')
  foreach ($k in $tep.Keys) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $tep[$k], $k) }
} finally { $z.Dispose() }
if (-not $Cer) { $Cer = Join-Path $Goc 'cong-cu\chung-chi-cong-khai.cer' }
$trustZip = "$Ra\cai-tin-cay-may-moi.zip"
if (Test-Path -LiteralPath $trustZip) { Remove-Item -LiteralPath $trustZip -Force }
if (Test-Path -LiteralPath $Cer) {
  $Cer = (Resolve-Path -LiteralPath $Cer).ProviderPath
  $sigExe = Get-AuthenticodeSignature -LiteralPath $Exe
  $cerObj = New-Object Security.Cryptography.X509Certificates.X509Certificate2($Cer)
  try { $cerThumb = $cerObj.Thumbprint } finally { $cerObj.Dispose() }
  if ($sigExe.SignerCertificate -and $sigExe.Status -notin @('NotSigned', 'HashMismatch') -and $sigExe.SignerCertificate.Thumbprint -eq $cerThumb) {
    $zt = [IO.Compression.ZipFile]::Open($trustZip, 'Create')
    try {
      [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zt, $Cer, 'chung-chi-cong-khai.cer')
      [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zt, "$Goc\cong-cu\cai-tin-cay-may-moi.ps1", 'cai-tin-cay-may-moi.ps1')
      [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zt, "$Goc\cong-cu\cai-tin-cay-may-moi.bat", 'cai-tin-cay-may-moi.bat')
    } finally { $zt.Dispose() }
  }
}
$zip
