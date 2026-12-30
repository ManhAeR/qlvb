# =====================================================================================
#  BỘ KIỂM THỬ API – Quản lý văn bản
#  Chạy:  powershell -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1
#  Tùy chọn: -Exe <đường dẫn tệp exe>  (mặc định: "Quản lý văn bản đến.exe" của thư mục phần mềm)
#
#  An toàn với dữ liệu thật: bộ test chép tệp exe + www\ sang một thư mục TẠM trong %TEMP%,
#  chạy máy chủ ở đó với dữ liệu TRỐNG trên một cổng riêng, kiểm thử, rồi tắt máy chủ đó và xóa thư mục tạm.
#  Thư mục data\ thật và máy chủ đang chạy (cổng 8080) KHÔNG bị đụng tới.
#  Kết quả: mỗi mục ĐẠT / SAI; cuối cùng "TẤT CẢ ĐẠT" (mã thoát 0) hoặc số mục sai (mã thoát 1).
# =====================================================================================
param([string]$Exe = (Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'Quản lý văn bản đến.exe'))
$ErrorActionPreference = 'Stop'
$goc = Split-Path $Exe; $tenExe = Split-Path $Exe -Leaf
if (-not (Test-Path $Exe)) { throw "Không thấy $Exe" }

# ---------- Dựng máy chủ tạm ----------
$tmp = Join-Path $env:TEMP ('qlvb-kiem-thu-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
Copy-Item $Exe $tmp
Copy-Item (Join-Path $goc 'www') $tmp -Recurse
$usb = $tmp + '-o-khac'; New-Item -ItemType Directory $usb | Out-Null   # giả làm ổ USB cho "Sao lưu thêm" (ngoài thư mục phần mềm)
$port = Get-Random -Minimum 18100 -Maximum 18900
$p = Start-Process -FilePath (Join-Path $tmp $tenExe) -ArgumentList $port, 'local', '--khong-giao-dien', '--khong-mo-app', '--khong-bieu-tuong' `
  -WorkingDirectory $tmp -WindowStyle Hidden -PassThru
$B = "http://localhost:$port"

$sai = New-Object System.Collections.ArrayList
$dat = 0
function Check([bool]$ok, [string]$ten) {
  if ($ok) { $script:dat++; Write-Host "  ĐẠT  $ten" -ForegroundColor Green }
  else { [void]$script:sai.Add($ten); Write-Host "  SAI  $ten" -ForegroundColor Red }
}
function Nhom([string]$t) { Write-Host "`n== $t ==" -ForegroundColor Cyan }
# Gọi API; trả về @{ code; json; headers }. Mặc định gửi X-VBD: 1 (bắt buộc với yêu cầu khác GET)
function Api($sess, $m, $path, $body, [hashtable]$hdr = @{ 'X-VBD' = '1' }) {
  $a = @{ Uri = "$B$path"; Method = $m; WebSession = $sess; Headers = $hdr; UseBasicParsing = $true }
  if ($m -ne 'GET') { $a.ContentType = 'application/json; charset=utf-8'; $a.Body = [Text.Encoding]::UTF8.GetBytes(($(if ($null -eq $body) { @{} } else { $body }) | ConvertTo-Json -Depth 6 -Compress)) }
  try {
    $r = Invoke-WebRequest @a
    $j = $null; try { $j = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json } catch {}
    return @{ code = [int]$r.StatusCode; json = $j; headers = $r.Headers }
  } catch {
    $resp = $_.Exception.Response
    if ($null -eq $resp) { throw }
    $t = $_.ErrorDetails.Message; $j = $null; try { $j = $t | ConvertFrom-Json } catch {}
    return @{ code = [int]$resp.StatusCode; json = $j; text = $t; headers = $resp.Headers }
  }
}
function Phien { New-Object Microsoft.PowerShell.Commands.WebRequestSession }

try {
  # chờ máy chủ tạm sẵn sàng
  for ($i = 0; $i -lt 50; $i++) { try { Invoke-WebRequest "$B/api/me" -UseBasicParsing | Out-Null; break } catch { Start-Sleep -Milliseconds 200 } }
  Write-Host "Máy chủ thử: $B  (thư mục tạm $tmp)"
  $pw = 'Kt@' + [guid]::NewGuid().ToString('N').Substring(0, 10)   # mật khẩu ngẫu nhiên chỉ dùng cho lần chạy này

  Nhom 'Khởi tạo và đăng nhập'
  $an = Phien
  Check ((Api $an GET '/api/me').json.setup -eq $true) 'CSDL trống: /api/me báo cần khởi tạo'
  $pb = ([version][Diagnostics.FileVersionInfo]::GetVersionInfo($Exe).FileVersion).ToString(3)
  Check ($pb -match '^[1-9]\d*\.\d+\.\d+$' -and (Api $an GET '/api/me').json.phienBan -eq $pb) "/api/me trả số phiên bản của tệp exe ($pb)"
  # Trang Giới thiệu: lần cập nhật gần nhất (có ghi chú phát hành: xem kiem-tra-cap-nhat.ps1)
  $r = Api $an GET '/api/phien-ban'
  Check ($r.code -eq 200 -and $r.json.phienBan -eq $pb -and -not $r.json.ngay -and -not $r.json.ghiChu) 'chưa đăng nhập xem được phiên bản; không cài từ gói phát hành thì không có ngày, ghi chú'
  $tk = "$tmp\data\cap-nhat"; New-Item -ItemType Directory -Force $tk | Out-Null; Set-Content "$tmp\phien-ban.json" 'hỏng'
  $kqCn = foreach ($x in @('true', $pb), @('true', '0.0.9'), @('false', $pb)) { [IO.File]::WriteAllText("$tk\ket-qua.json", "{`"ok`":$($x[0]),`"tu`":`"0.0.8`",`"den`":`"$($x[1])`",`"loi`":null,`"luc`":`"2026-01-05 10:00:00`"}"); $r = Api $an GET '/api/phien-ban'; "$($r.code) $($r.json.ngay) $($r.json.tu)".Trim() }
  Check (($kqCn -join '|') -eq '200 2026-01-05 0.0.8|200|200') "chỉ lấy lần cập nhật thành công lên đúng bản đang chạy, tệp phien-ban.json hỏng không gây lỗi ($($kqCn -join '|'))"
  Remove-Item "$tk\ket-qua.json", "$tmp\phien-ban.json"
  $ad = Phien
  $r = Api $ad POST '/api/setup' @{ fullname = 'Quản Trị Thử'; username = 'quantri'; password = $pw }
  Check ($r.code -eq 200) 'POST /api/setup tạo quản trị viên đầu tiên'
  Check ((Api (Phien) POST '/api/setup' @{ fullname = 'X'; username = 'xyz'; password = $pw }).code -eq 403) 'khởi tạo lần 2 -> 403'
  # Gọi thẳng hàm với địa chỉ của máy khác (bộ thử chỉ có một máy); 203.0.113.0/24 là dải dành cho ví dụ, không máy nào có
  $asmS = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)); $rq = [Activator]::CreateInstance($asmS.GetType('Req')); $rq.Ip = '203.0.113.5'; $loiS = $null
  try { [void]$asmS.GetType('App').GetMethod('Setup', [Reflection.BindingFlags]'NonPublic,Static').Invoke($null, @($rq)) } catch { $loiS = $_.Exception.GetBaseException() }
  Check ($loiS.Status -eq 403 -and $loiS.Message -like '*máy chủ*') "tạo quản trị viên đầu tiên từ máy khác -> 403 (được $($loiS.GetType().Name): $($loiS.Message))"
  Check ((Api $an GET '/api/docs').code -eq 401) 'chưa đăng nhập -> 401'
  $r = Api (Phien) POST '/api/docs' @{} @{ 'X-Khac' = '1' }   # phiên mới: WebSession giữ lại header X-VBD của các lần gọi trước
  Check ($r.code -eq 403) "thiếu header X-VBD -> 403 (được $($r.code))"
  Check ((Api (Phien) POST '/api/login' @{ username = 'quantri'; password = 'sai-mat-khau' }).code -eq 401) 'sai mật khẩu -> 401'

  # Đổi cách băm mà ra kết quả khác là mọi người không đăng nhập được nữa
  $bam = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('App').GetMethod('HashPw', [Reflection.BindingFlags]'NonPublic,Static')
  $muoi = [byte[]](1..16); $khac = @('abc12345', 'Mật khẩu có dấu', '', ('dài ' * 30) | Where-Object { $k = New-Object Security.Cryptography.Rfc2898DeriveBytes($_, $muoi, 100000); [Convert]::ToBase64String($k.GetBytes(32)) -cne $bam.Invoke($null, @([string]$_, [Convert]::ToBase64String($muoi))) })
  Check ($khac.Count -eq 0) 'băm mật khẩu đúng chuẩn PBKDF2 (mật khẩu đã lưu của bản trước vẫn dùng được)'

  Nhom 'Tài khoản'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_vanthu_1'; fullname = 'Văn Thư Thử'; password = $pw; role = 'vanthu' }).code -eq 200) 'tạo tài khoản văn thư'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_canbo_1'; fullname = 'Cán Bộ Thử'; password = $pw; role = 'canbo' }).code -eq 200) 'tạo tài khoản cán bộ'
  Check ((Api $ad POST '/api/users' @{ username = 'SaiCauTruc'; fullname = 'Y'; password = $pw; role = 'canbo' }).code -eq 400) 'tên đăng nhập sai cấu trúc -> 400'
  # Nhập danh sách tài khoản từ Excel: giao diện gọi POST /api/users từng dòng với mật khẩu mặc định 123456
  Check ((Api $ad POST '/api/users' @{ username = 'tst_nhapds_1'; fullname = 'Người Nhập Danh Sách'; password = '123456'; role = 'vanthu'; toCongTac = 'Tổ Thử'; phaiDoiMatKhau = $true }).code -eq 200) 'nhập danh sách: tạo tài khoản với mật khẩu mặc định 123456, phải đổi mật khẩu'
  $nd = Phien; $r = Api $nd POST '/api/login' @{ username = 'tst_nhapds_1'; password = '123456' }
  Check ($r.code -eq 200 -and $r.json.user.doiMk -eq $true) 'tài khoản nhập theo danh sách đăng nhập bằng 123456, được báo phải đổi mật khẩu'
  Check ((Api $nd GET '/api/me').json.user.doiMk -eq $true) '/api/me báo phải đổi mật khẩu'
  Check ((Api $nd GET '/api/docs').code -eq 403) 'chưa đổi mật khẩu mặc định: xem danh sách văn bản -> 403'
  Check ((Api $nd GET '/api/names').code -eq 403) 'chưa đổi mật khẩu mặc định: các API khác -> 403'
  Check ((Api $nd GET '/api/theme').code -eq 200) 'chưa đổi mật khẩu mặc định: vẫn đọc được giao diện'
  Check ((Api $nd PUT '/api/theme' @{ s = @{} }).code -eq 403) 'chưa đổi mật khẩu mặc định: không sửa được giao diện mặc định'
  # Lần đăng nhập đầu: tự cập nhật thông tin cá nhân được (trước khi đổi mật khẩu), nhưng không sửa tài khoản khác
  $r = Api $nd PUT '/api/profile' @{ fullname = 'Người Nhập Danh Sách'; chucDanh = 'Chuyên viên'; soDienThoai = '0912345678' }
  Check ($r.code -eq 200 -and (Api $nd GET '/api/profile').json.chucDanh -eq 'Chuyên viên') 'chưa đổi mật khẩu mặc định: tự cập nhật thông tin cá nhân được'
  Check ((Api $nd PUT '/api/users/1' @{ fullname = 'X' }).code -eq 403) 'chưa đổi mật khẩu mặc định: không sửa được tài khoản khác'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_nhapqt_1'; fullname = 'Quản Trị Nhập'; password = '123456'; role = 'admin'; phaiDoiMatKhau = $true }).code -eq 400) 'không tạo Quản trị viên bằng mật khẩu mặc định -> 400'
  Check ((Api $nd POST '/api/password' @{ old = '123456'; new = '123456' }).code -eq 400) 'mật khẩu mới trùng mật khẩu mặc định -> 400'
  Check ((Api $nd POST '/api/password' @{ old = '123456'; new = $pw }).code -eq 200) 'đổi mật khẩu mặc định'
  Check ((Api $nd GET '/api/me').json.user.doiMk -eq $false -and (Api $nd GET '/api/docs').code -eq 200) 'đổi xong: dùng phần mềm bình thường'
  [void](Api $ad POST '/api/users' @{ username = 'tst_taotay_1'; fullname = 'Tạo Tay Thử'; password = $pw; role = 'canbo' })
  $tt = Phien; Check ((Api $tt POST '/api/login' @{ username = 'tst_taotay_1'; password = $pw }).json.user.doiMk -eq $false) 'tài khoản tạo từng người: không bắt đổi mật khẩu'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_nhapds_2'; fullname = 'người nhập  danh sách'; password = '123456'; role = 'canbo' }).code -eq 409) 'nhập danh sách: họ tên trùng (khác hoa/thường, khoảng trắng) -> 409'
  Check ((Api $nd POST '/api/users' @{ username = 'tst_nhapds_3'; fullname = 'Z'; password = '123456'; role = 'canbo' }).code -eq 403) 'văn thư tạo tài khoản -> 403'
  $vt = Phien; Check ((Api $vt POST '/api/login' @{ username = 'tst_vanthu_1'; password = $pw }).code -eq 200) 'văn thư đăng nhập'
  $cb = Phien; Check ((Api $cb POST '/api/login' @{ username = 'tst_canbo_1'; password = $pw }).code -eq 200) 'cán bộ đăng nhập'
  Check ((Api $cb GET '/api/users').code -eq 403) 'cán bộ xem danh sách tài khoản -> 403'
  $r = Api $cb GET '/api/names'
  $nm = @($r.json)
  Check ($r.code -eq 200 -and ($nm | Where-Object { $_.fullname -eq 'Cán Bộ Thử' -and $_.role -eq 'canbo' }) -and $nm[0].role -eq 'canbo') 'GET /api/names: danh sách cán bộ đang hoạt động, cán bộ xếp trước'
  Check (-not ($nm[0].PSObject.Properties.Name | Where-Object { $_ -in 'pwhash', 'salt', 'soDienThoai', 'email' })) 'GET /api/names không kèm mật khẩu / thông tin cá nhân'
  Check ((Api $an GET '/api/names').code -eq 401) 'GET /api/names khi chưa đăng nhập -> 401'
  $cbId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_canbo_1' }).id
  Check ((Api $ad PUT "/api/users/$cbId" @{ active = 'abc' }).code -eq 400) 'trạng thái hoạt động không hợp lệ -> 400'
  Check ((Api $ad GET "/api/users/$cbId").json.active -eq 1) 'tài khoản không bị khóa nhầm'
  Check ((Api $vt POST '/api/backup/pick').code -eq 403) 'văn thư mở cửa sổ chọn bản sao lưu -> 403'
  Check ((Api $vt POST '/api/backup/thu-muc').code -eq 403) 'văn thư mở thư mục sao lưu -> 403'

  Nhom 'Văn bản đến'
  $nam = (Get-Date).Year; $nay = (Get-Date).ToString('yyyy-MM-dd')
  $d1 = @{ soDen = 1; ngayDen = $nay; soKyHieu = '12/UBND-VP'; ngayVB = $nay; coQuan = 'UBND Xã Thử'; trichYeu = 'V/v kiểm thử'; nguoiXL = 'Cán Bộ Thử'; hanXL = $nay }
  $r = Api $vt POST '/api/docs' $d1
  Check ($r.code -eq 200 -and $r.json.id -gt 0) 'văn thư vào sổ văn bản'
  $id1 = $r.json.id
  Check ((Api $vt POST '/api/docs' $d1).code -eq 409) 'trùng số đến trong năm -> 409'
  Check ((Api $vt POST '/api/docs' @{ soDen = 2; ngayDen = $nay; soKyHieu = 'x'; coQuan = 'y' }).code -eq 400) 'thiếu trích yếu -> 400'
  $d5 = $d1.Clone(); $d5.soDen = 5
  Check ((Api $cb POST '/api/docs' $d5).code -eq 403) 'cán bộ vào sổ -> 403'
  Check ((Api $vt GET "/api/docs/next?nam=$nam").json.soDen -eq 2) 'số đến tiếp theo = 2'
  $r = Api $vt POST '/api/docs' @{ soDen = 2; ngayDen = $nay; soKyHieu = '99/BC'; coQuan = 'Sở Thử'; trichYeu = 'Không giao' }
  $id2 = $r.json.id
  Check ((Api $cb GET "/api/docs/$id2").code -eq 403) 'cán bộ xem văn bản không giao cho mình -> 403'
  Check ((Api $cb GET "/api/docs/$id1").code -eq 200) 'cán bộ xem văn bản được giao'
  Check (@((Api $cb GET '/api/docs').json).Count -eq 1) 'danh sách của cán bộ chỉ có văn bản được giao'
  $r = Api $cb PUT "/api/docs/$id1" @{ trangThai = 'Đang xử lý'; nguoiXL = 'Người Khác' }
  Check ($r.code -eq 200 -and $r.json.trangThai -eq 'Đang xử lý' -and $r.json.nguoiXL -eq 'Cán Bộ Thử') 'cán bộ sửa trạng thái, không đổi được người xử lý'

  Nhom 'Văn bản trùng (cảnh báo khi vào sổ)'
  $q = '/api/docs/trung?soKyHieu=' + [uri]::EscapeDataString(' 12/ubnd-vp ') + '&coQuan=' + [uri]::EscapeDataString('ubnd  xã thử') + "&ngayVB=$nay"
  $r = Api $vt GET $q
  Check (@($r.json).Count -eq 1 -and @($r.json)[0].id -eq $id1) 'tìm thấy văn bản trùng (không phân biệt hoa/thường, khoảng trắng)'
  Check (@((Api $vt GET "$q&id=$id1").json).Count -eq 0) 'bỏ qua chính văn bản đang sửa'
  Check (@((Api $vt GET ($q -replace 'ngayVB=[^&]*', 'ngayVB=2000-01-01')).json).Count -eq 0) 'khác ngày ban hành -> không trùng'
  Check ((Api $cb GET $q).code -eq 403) 'cán bộ gọi kiểm tra trùng -> 403'

  Nhom 'Lịch sử thay đổi'
  $r = Api $ad GET "/api/docs/$id1/lich-su"
  $acts = @($r.json | ForEach-Object { $_.action })
  Check ($r.code -eq 200 -and $acts -contains 'Vào sổ' -and $acts -contains 'Sửa') 'có "Vào sổ" và "Sửa"'
  Check ((@($r.json) | Where-Object { $_.action -eq 'Sửa' }).fullname -eq 'Cán Bộ Thử') 'ghi đúng họ tên người sửa'
  Check ((Api $cb GET "/api/docs/$id2/lich-su").code -eq 403) 'cán bộ xem lịch sử văn bản không giao -> 403'

  Nhom 'Ý kiến trao đổi'
  Check ((Api $cb POST "/api/docs/$id1/y-kien" @{ noiDung = '   ' }).code -eq 400) 'ý kiến rỗng -> 400'
  Check ((Api $cb POST "/api/docs/$id1/y-kien" @{ noiDung = ('x' * 2001) }).code -eq 400) 'ý kiến quá 2000 ký tự -> 400'
  $r = Api $cb POST "/api/docs/$id1/y-kien" @{ noiDung = 'Đã nhận, đang xử lý' }
  Check ($r.code -eq 200 -and @($r.json).Count -eq 1 -and @($r.json)[0].fullname -eq 'Cán Bộ Thử') 'cán bộ gửi ý kiến'
  $r = Api $vt POST "/api/docs/$id1/y-kien" @{ noiDung = 'Đề nghị báo cáo trước thứ Sáu' }
  $ykVt = @($r.json)[1].id; $ykCb = @($r.json)[0].id
  Check (@($r.json).Count -eq 2) 'văn thư trả lời'
  Check ((Api $cb POST "/api/docs/$id2/y-kien" @{ noiDung = 'x' }).code -eq 403) 'cán bộ gửi ý kiến vào văn bản không giao -> 403'
  Check ((Api $cb DELETE "/api/y-kien/$ykVt").code -eq 403) 'cán bộ xóa ý kiến của người khác -> 403'
  Check ((Api $cb DELETE "/api/y-kien/$ykCb").code -eq 200) 'cán bộ xóa ý kiến của mình'
  Check ((Api $ad DELETE "/api/y-kien/$ykVt").code -eq 200) 'quản trị viên xóa ý kiến bất kỳ'
  Check ((Api $ad POST "/api/docs/999999/y-kien" @{ noiDung = 'x' }).code -eq 404) 'văn bản không có -> 404'
  $r = Api $cb POST "/api/docs/$id1/y-kien" @{ khac = 'x' }
  Check ($r.code -eq 400) "gửi ý kiến thiếu trường noiDung -> 400 (được $($r.code))"
  $ykRac = @((Api $vt POST "/api/docs/$id2/y-kien" @{ noiDung = 'sẽ bị xóa cùng văn bản' }).json)[-1].id
  Nhom 'Thùng rác'
  $r = Api $ad DELETE "/api/docs/$id2"
  Check ($r.code -eq 200 -and $r.json.thungRac -eq $true) 'xóa lần 1: chuyển vào Thùng rác'
  Check (-not (@((Api $ad GET '/api/docs').json) | Where-Object { $_.id -eq $id2 })) 'văn bản trong Thùng rác không hiện ở danh sách'
  $r = Api $ad GET '/api/thung-rac'
  Check ($r.code -eq 200 -and (@($r.json.ds) | Where-Object { $_.id -eq $id2 }).xoaBoiTen -eq 'Quản Trị Thử') 'GET /api/thung-rac có văn bản, đúng người xóa'
  Check ((Api $vt GET '/api/thung-rac').code -eq 403) 'văn thư xem Thùng rác -> 403'
  Check ((Api $vt GET "/api/docs/$id2").code -eq 404) 'văn thư mở văn bản trong Thùng rác -> 404'
  Check ((Api $ad GET "/api/docs/$id2").code -eq 200) 'quản trị viên vẫn xem được'
  Check ((Api $ad PUT "/api/docs/$id2" @{ ghiChu = 'x' }).code -eq 400) 'sửa văn bản trong Thùng rác -> 400'
  Check ((Api $ad DELETE "/api/y-kien/$ykRac").code -eq 400) 'xóa ý kiến của văn bản trong Thùng rác -> 400'
  $r = Api $vt POST '/api/docs' @{ soDen = 2; ngayDen = $nay; soKyHieu = 'k'; coQuan = 'k'; trichYeu = 'k' }
  Check ($r.code -eq 409 -and $r.json.error -like '*Thùng rác*') 'số đến của văn bản trong Thùng rác vẫn giữ -> 409, có hướng dẫn'
  Check ((Api $vt POST "/api/docs/$id2/khoi-phuc").code -eq 404) 'văn thư khôi phục (không thấy văn bản trong Thùng rác) -> 404'
  Check ((Api $ad POST "/api/docs/$id2/khoi-phuc").code -eq 200) 'quản trị viên khôi phục'
  Check ((@((Api $ad GET '/api/docs').json) | Where-Object { $_.id -eq $id2 }) -ne $null) 'đã khôi phục: hiện lại ở danh sách'
  Check ((Api $ad POST "/api/docs/$id2/khoi-phuc").code -eq 400) 'khôi phục văn bản không ở Thùng rác -> 400'
  [void](Api $ad DELETE "/api/docs/$id2")
  Check ((Api $ad DELETE "/api/docs/$id2").code -eq 409) 'xóa lần nữa không chọn cách xử lý tệp (màn hình cũ) -> 409, không xóa hẳn'
  Check ((Api $ad GET "/api/docs/$id2").code -eq 200) 'văn bản vẫn còn trong Thùng rác'
  Check ((Api $ad DELETE "/api/docs/$($id2)?tep=xoa").code -eq 200) 'xóa văn bản đang ở Thùng rác (đã chọn cách xử lý tệp): xóa vĩnh viễn'
  Check ((Api $ad GET "/api/docs/$id2/y-kien").code -eq 404) 'ý kiến của văn bản đã xóa vĩnh viễn không còn'
  $acts = @((Api $ad GET '/api/log').json | Where-Object { $_.docId -eq $id2 } | ForEach-Object { $_.action })
  Check ($acts -contains 'Chuyển vào thùng rác' -and $acts -contains 'Khôi phục từ thùng rác' -and $acts -contains 'Xóa vĩnh viễn') 'nhật ký ghi đủ các bước Thùng rác'

  Nhom 'Chống ghi đè khi hai người cùng sửa'
  $cu = (Api $vt GET "/api/docs/$id1").json.capNhat
  Check ((Api $ad PUT "/api/docs/$id1" @{ ghiChu = 'A sửa'; _capNhat = $cu }).code -eq 200) 'người A lưu (đúng bản đang mở)'
  $r = Api $vt PUT "/api/docs/$id1" @{ ghiChu = 'B sửa trên bản cũ'; _capNhat = $cu }
  Check ($r.code -eq 409 -and $r.json.error -like '*Quản Trị Thử*') 'người B lưu trên bản cũ -> 409, báo tên người vừa sửa'
  Check ((Api $vt GET "/api/docs/$id1").json.ghiChu -eq 'A sửa') 'thay đổi của A được giữ nguyên'
  Check ((Api $vt PUT "/api/docs/$id1" @{ ghiChu = 'B sửa lại'; _capNhat = (Api $vt GET "/api/docs/$id1").json.capNhat }).code -eq 200) 'B mở lại rồi lưu -> 200'
  Check ((Api $vt PUT "/api/docs/$id1" @{ ghiChu = 'không gửi capNhat' }).code -eq 200) 'không gửi _capNhat (bản cũ) vẫn lưu được'

  Nhom 'Tệp đính kèm'
  function Tai($sess, $ten) {
    try { $r = Invoke-WebRequest "$B/api/docs/$id1/files?name=$([uri]::EscapeDataString($ten))" -Method POST -WebSession $sess -Headers @{ 'X-VBD' = '1' } -Body ([Text.Encoding]::UTF8.GetBytes('noi dung thu')) -ContentType 'application/octet-stream' -UseBasicParsing
      return @{ code = [int]$r.StatusCode; json = ($r.Content | ConvertFrom-Json) } }
    catch { return @{ code = [int]$_.Exception.Response.StatusCode; text = $_.ErrorDetails.Message } }
  }
  $r = Tai $vt 'hoa-don.pdf.exe'
  Check ($r.code -eq 400 -and $r.text -like '*mã độc*') 'tệp chương trình (.exe) -> 400'
  foreach ($t in 'msc', 'chm', 'application', 'msp', 'url', 'xll', 'appinstaller', 'settingcontent-ms') { Check ((Tai $vt "tai-lieu.$t").code -eq 400) "tệp chạy được khi bấm đúp (.$t) -> 400" }
  Check ((Tai $vt 'macro.VBS').code -eq 400) 'đuôi viết hoa (.VBS) cũng bị chặn'
  $r = Tai $vt 'cong van.pdf'
  Check ($r.code -eq 200 -and $r.json.id -gt 0) 'tệp PDF tải lên được'
  $fid = $r.json.id
  $r = Api $vt GET "/api/files/$fid"
  Check ($r.code -eq 200 -and $r.headers['Content-Disposition'] -like 'inline*') 'tải về PDF: mở xem trực tiếp'
  Check ((Api $cb DELETE "/api/files/$fid").code -eq 403) 'cán bộ xóa tệp người khác tải lên -> 403'
  $r = Api $vt DELETE "/api/files/$fid"
  Check ($r.code -eq 200 -and $null -eq $r.json.canhBao) 'văn thư xóa tệp (xóa được cả tệp trên đĩa, không cảnh báo)'
  Check (@(Get-ChildItem (Join-Path $tmp 'data\files') -Recurse -File -Filter '*cong_van.pdf').Count -eq 0) 'tệp đã xóa không còn trong data\files'
  $r = Tai $vt 'bao "cao" <A|B>.pdf'
  Check ($r.code -eq 200 -and $r.json.name -eq 'bao _cao_ _A_B_.pdf') "tên tệp có ký tự cấm của Windows -> 200, đổi thành '_' (được $($r.code) $($r.json.name))"
  [void](Api $vt DELETE "/api/files/$($r.json.id)")
  Check ((Api $ad POST '/api/files/999999/thu-muc').code -eq 404) 'mở thư mục của tệp không có -> 404'
  Check ((Api $an POST '/api/files/1/thu-muc').code -eq 401) 'mở thư mục tệp khi chưa đăng nhập -> 401'
  $r = Api $vt POST '/api/docs' @{ soDen = 7; ngayDen = $nay; soKyHieu = '7/TM'; coQuan = 'Sở Thử'; trichYeu = 'Tệp không giao' }
  $id7 = $r.json.id
  $r = Invoke-WebRequest "$B/api/docs/$id7/files?name=rieng.pdf" -Method POST -WebSession $vt -Headers @{ 'X-VBD' = '1' } -Body ([Text.Encoding]::UTF8.GetBytes('x')) -ContentType 'application/octet-stream' -UseBasicParsing
  $f7 = ($r.Content | ConvertFrom-Json).id
  Check ((Api $cb POST "/api/files/$f7/thu-muc").code -eq 403) 'cán bộ mở thư mục tệp của văn bản không giao -> 403'
  [void](Api $ad DELETE "/api/docs/$id7"); [void](Api $ad DELETE "/api/docs/$($id7)?tep=xoa")

  Nhom 'Đã xem'
  [void](Api $cb GET "/api/docs/$id1")
  $x = @((Api $ad GET "/api/docs/$id1").json.xem)
  Check ($x.Count -eq 1 -and $x[0].fullname -eq 'Cán Bộ Thử' -and $x[0].at) 'chi tiết văn bản: cán bộ được giao đã xem, có thời điểm'
  $uid = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_canbo_1' }).id
  $ykMoi = @((Api $cb POST "/api/docs/$id1/y-kien" @{ noiDung = 'trước khi đổi tên đăng nhập' }).json)[-1].id
  Check ((Api $ad PUT "/api/users/$uid" @{ username = 'tst_canbo_2' }).code -eq 200) 'đổi tên đăng nhập cán bộ'
  Check ([bool]@((Api $ad GET "/api/docs/$id1").json.xem)[0].at) 'sau khi đổi tên đăng nhập: vẫn tính đã xem'
  Check ((Api $cb DELETE "/api/y-kien/$ykMoi").code -eq 200) 'sau khi đổi tên đăng nhập: vẫn xóa được ý kiến của mình'
  [void](Api $ad PUT "/api/users/$uid" @{ username = 'tst_canbo_1' })
  $cu = (Api $vt GET "/api/docs/$id1").json.capNhat   # văn thư đang mở biểu mẫu sửa
  [void](Api $ad PUT "/api/users/$uid" @{ fullname = 'Cán Bộ Đổi Tên' })
  Check ((Api $vt GET "/api/docs/$id1").json.nguoiXL -like '*Cán Bộ Đổi Tên*') 'đổi họ tên cán bộ: văn bản đã giao đổi theo tên mới'
  Check ((Api $vt PUT "/api/docs/$id1" @{ nguoiXL = 'Cán Bộ Thử'; ghiChu = 'biểu mẫu mở trước khi đổi tên'; _capNhat = $cu }).code -eq 409) 'lưu biểu mẫu mở trước khi đổi họ tên -> 409, không ghi tên cũ đè lên'
  Check ((Api $vt GET "/api/docs/$id1").json.nguoiXL -like '*Cán Bộ Đổi Tên*') 'người xử lý vẫn là tên mới'
  [void](Api $ad PUT "/api/users/$uid" @{ fullname = 'Cán Bộ Thử' })
  $xlCu = (Api $ad GET "/api/docs/$id1").json.nguoiXL
  [void](Api $ad POST '/api/users' @{ username = 'tst_xemthu_1'; fullname = 'Người Xem Thử'; password = $pw; role = 'canbo' })
  [void](Api $ad PUT "/api/docs/$id1" @{ nguoiXL = "$xlCu, Người Xem Thử" })
  $xs = Phien; [void](Api $xs POST '/api/login' @{ username = 'tst_xemthu_1'; password = $pw }); [void](Api $xs GET "/api/docs/$id1")
  $ykXoa = @((Api $xs POST "/api/docs/$id1/y-kien" @{ noiDung = 'ý kiến của người sẽ bị xóa tài khoản' }).json)[-1].id
  $xid = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_xemthu_1' }).id
  [void](Api $ad DELETE "/api/users/$xid")
  Check ((Api $ad GET "/api/docs/$id1").json.nguoiXL -like '*Người Xem Thử (đã xóa tài khoản)*') 'xóa tài khoản: văn bản đã giao ghi "(đã xóa tài khoản)" sau họ tên'
  [void](Api $ad POST '/api/users' @{ username = 'tst_xemthu_1'; fullname = 'Người Xem Thử'; password = $pw; role = 'canbo' })
  $xs3 = Phien; [void](Api $xs3 POST '/api/login' @{ username = 'tst_xemthu_1'; password = $pw })
  Check ((Api $xs3 GET "/api/docs/$id1").code -eq 403) 'tài khoản mới trùng họ tên người đã xóa KHÔNG tự thấy văn bản đã giao cho người cũ'
  Check (@((Api $xs3 GET '/api/docs').json).Count -eq 0) 'danh sách văn bản của tài khoản mới đó rỗng'
  [void](Api $ad PUT "/api/docs/$id1" @{ nguoiXL = "$xlCu, Người Xem Thử" })   # giao lại cho tài khoản mới
  $nx = @((Api $ad GET "/api/docs/$id1").json.xem) | Where-Object { $_.fullname -eq 'Người Xem Thử' }
  Check ($nx -and -not $nx.at) 'xóa tài khoản rồi tạo lại cùng tên đăng nhập: tài khoản mới chưa xem'
  $yk = @((Api $ad GET "/api/docs/$id1/y-kien").json) | Where-Object { $_.id -eq $ykXoa }
  Check ($yk.fullname -eq 'Người Xem Thử (đã xóa tài khoản)') 'ý kiến của tài khoản đã xóa ghi rõ "(đã xóa tài khoản)"'
  $xs2 = Phien; [void](Api $xs2 POST '/api/login' @{ username = 'tst_xemthu_1'; password = $pw })
  Check ((Api $xs2 DELETE "/api/y-kien/$ykXoa").code -eq 403) 'tài khoản mới trùng tên đăng nhập không xóa được ý kiến của người cũ'
  Check ((Api $ad DELETE "/api/y-kien/$ykXoa").code -eq 200) 'quản trị viên vẫn xóa được ý kiến đó'
  [void](Api $ad PUT "/api/docs/$id1" @{ nguoiXL = $xlCu })
  [void](Api $ad DELETE "/api/users/$((@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_xemthu_1' }).id)")

  Nhom 'Tải danh sách nhanh (ETag 304, nén gzip)'
  $r = Api $ad GET '/api/docs'
  $et = $r.headers['ETag']
  Check ($r.code -eq 200 -and $et) 'GET /api/docs có ETag'
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $et }).code -eq 304) 'không đổi gì -> 304'
  [void](Api $cb GET "/api/docs/$id1"); [void](Api (Phien) POST '/api/login' @{ username = 'tst_canbo_1'; password = $pw }); [void](Api $cb POST '/api/thong-bao/da-doc'); [void](Api $cb PUT '/api/theme/me' @{})
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $et }).code -eq 304) 'người khác chỉ mở xem, đăng nhập, đánh dấu đã đọc, đổi giao diện: sổ không đổi -> vẫn 304'
  [void](Api $vt PUT "/api/docs/$id1" @{ ghiChu = 'đổi để ETag đổi' })
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $et }).code -eq 200) 'có thay đổi -> 200 dữ liệu mới'
  Check ((Api $cb GET '/api/docs' $null @{ 'If-None-Match' = $et }).code -eq 200) 'ETag riêng từng tài khoản'
  # Trình duyệt luôn nhận bản nén (dùng chung cho mọi người xem cả sổ): phải đúng bằng bản không nén, kể cả ngay sau khi có người lưu
  function So($w, [switch]$Nen) {
    $q = [Net.HttpWebRequest]::Create("$B/api/docs"); $q.CookieContainer = $w.Cookies; if ($Nen) { $q.AutomaticDecompression = 'GZip' }
    $k = $q.GetResponse(); try { (New-Object IO.StreamReader($k.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } finally { $k.Close() }
  }
  $s1 = So $ad -Nen
  Check ($s1.StartsWith('[{') -and $s1 -ceq (So $ad) -and (So $vt -Nen) -ceq $s1) 'danh sách nén giống hệt bản không nén, văn thư nhận cùng cả sổ'
  [void](Api $vt PUT "/api/docs/$id1" @{ ghiChu = 'đổi để bản nén đổi' })
  $s2 = So $ad -Nen; Check ($s2.Contains('đổi để bản nén đổi') -and $s2 -ceq (So $ad)) 'lưu xong: danh sách nén là dữ liệu mới'
  # Danh sách dùng chung trong bộ nhớ: xem chuông không được để lại dấu vết trong đó
  $cot = { (@((Api $ad GET '/api/docs').json)[0].PSObject.Properties.Name | Sort-Object) -join ',' }; $truoc = & $cot
  [void](Api $cb GET '/api/thong-bao'); [void](Api $vt GET '/api/thong-bao'); Check ((& $cot) -eq $truoc) 'xem chuông không làm đổi danh sách văn bản'
  $r = Api $ad GET '/' $null @{ 'Accept-Encoding' = 'gzip' }
  Check ($r.headers['Content-Encoding'] -eq 'gzip') 'trang chính được nén gzip'

  Nhom 'Thông tin liên hệ'
  Check ((Api $ad PUT '/api/contact' @{ coQuan = @{ ten = '  ' }; vanThu = @{} }).code -eq 400) 'thiếu tên cơ quan -> 400'
  Check ((Api $ad PUT '/api/contact' @{ coQuan = @{ ten = 'Đơn vị thử' }; vanThu = @{} }).code -eq 200) 'lưu thông tin liên hệ'
  Check ((Api (Phien) GET '/api/contact').json.coQuan.ten -eq 'Đơn vị thử') 'GET /api/contact: ai cũng đọc được, kể cả chưa đăng nhập'
  Check ((Api $vt PUT '/api/contact' @{ coQuan = @{ ten = 'X' }; vanThu = @{} }).code -eq 403) 'văn thư sửa liên hệ -> 403'

  Nhom 'Sao lưu'
  $r = Api $ad POST '/api/backup'
  Check ($r.code -eq 200 -and $r.json.kiemTra.ok -eq $true -and $r.json.kiemTra.soVB -eq 1) 'sao lưu + kiểm tra bản sao đạt'
  Check ((Api $vt POST '/api/backup').code -eq 403) 'văn thư sao lưu -> 403'
  Check ((Api $ad POST '/api/backup/noi-them' @{ path = (Join-Path $tmp 'www') }).code -eq 400) 'nơi sao lưu thêm trong thư mục phần mềm -> 400'
  $r = Api $ad POST '/api/backup/noi-them' @{ path = $usb }
  Check ($r.code -eq 200) 'đặt nơi sao lưu thêm'
  for ($i = 0; $i -lt 50 -and (Api $ad GET '/api/backups').json.them.dangChep; $i++) { Start-Sleep -Milliseconds 200 }
  Check (@(Get-ChildItem (Join-Path $usb 'QLVB_Sao_luu') -Filter '*_Ban_sao_luu_vao_luc_*_ngay_*.db').Count -ge 1) 'bản sao lưu có ở nơi sao lưu thêm (tên kiểu mới)'
  Check ((Api $ad DELETE '/api/backup/noi-them').code -eq 200) 'bỏ nơi sao lưu thêm'
  # Đánh số tiếp: mất tệp đếm thì lấy số lớn nhất trong tên tệp (cả tên kiểu cũ "Sao_luu_..._STT.db" lẫn kiểu mới "STT_Ban_sao_luu_...")
  $bkd = Join-Path $tmp 'data\backup'
  $cu = Join-Path $bkd 'Sao_luu_00-00-00_01-01-2020_500.db'; Set-Content $cu 'x'; (Get-Item $cu).LastWriteTime = (Get-Date).AddDays(-100)
  Remove-Item (Join-Path $bkd 'so_thu_tu.txt')
  $f1 = (Api $ad POST '/api/backup').json.file
  Check ($f1 -match '^501_Ban_sao_luu_vao_luc_\d\d-\d\d-\d\d_ngay_\d\d-\d\d-\d{4}\.db$') "tên kiểu mới, đánh số tiếp từ tên kiểu cũ ($f1)"
  Remove-Item (Join-Path $bkd 'so_thu_tu.txt'), $cu
  $f2 = (Api $ad POST '/api/backup').json.file
  Check ($f2 -like '502_*') "đánh số tiếp từ tên kiểu mới ($f2)"

  Nhom 'Nhật ký, cảnh báo, tên máy chủ'
  $r = Api $ad GET '/api/log'
  Check (@($r.json | Where-Object { $_.action -eq 'Đăng nhập sai' -and $_.username -eq 'quantri' }).Count -ge 1) 'đăng nhập sai được ghi vào nhật ký'
  Check (@((Api $ad GET "/api/log?tu=$nay&den=$nay").json).Count -ge 1) 'lọc nhật ký theo ngày hôm nay'
  Check (@((Api $ad GET '/api/log?tu=2000-01-01&den=2000-01-02').json).Count -eq 0) 'khoảng ngày không có thao tác -> rỗng'
  Check ((Api $ad GET '/api/log?tu=abc').code -eq 400) 'ngày lọc sai -> 400'
  Check ((Api $vt GET '/api/log').code -eq 403) 'văn thư xem nhật ký -> 403'
  $r = Api $ad GET '/api/me'
  Check ($r.json.mayChu -and $r.json.PSObject.Properties.Name -contains 'canhBao') '/api/me: tên máy chủ + cảnh báo sao lưu (quản trị viên)'
  Check (-not ((Api $vt GET '/api/me').json.PSObject.Properties.Name -contains 'canhBao')) 'văn thư không nhận cảnh báo sao lưu'
  Check ((Get-Content (Join-Path $tmp 'data\nhat-ky-may-chu.txt') -Raw -Encoding UTF8) -like '*Khởi động máy chủ*') 'nhật ký máy chủ ghi ra tệp data\nhat-ky-may-chu.txt'

  Nhom 'Thông tin cá nhân, mật khẩu, giao diện, khôi phục'
  Check ((Api $cb GET '/api/profile').json.username -eq 'tst_canbo_1') 'xem thông tin cá nhân'
  Check ((Api $cb GET '/api/profile').json.phienBan -match '^\d+\.\d+\.\d+$') 'có số phiên bản cho tiêu đề cửa sổ'
  Check ((Api $cb POST '/api/password' @{ old = 'sai'; new = 'abcdef12' }).code -eq 400) 'đổi mật khẩu, sai mật khẩu cũ -> 400'
  Check ((Api $cb POST '/api/password' @{ old = $pw; new = '123' }).code -eq 400) 'mật khẩu mới quá ngắn -> 400'
  $th = @{ pri = '#15803d'; mode = 'light'; fs = '14'; width = 'none'; density = 'normal'; radius = '6'; header = 'color'; sticky = 'off'; footer = 'fixed' }
  Check ((Api $cb PUT '/api/theme/me' @{ s = $th }).code -eq 200 -and $null -eq (Api $cb GET '/api/theme').json.me.s.style) 'giao diện cá nhân không có "Kiểu giao diện" (máy bản cũ) -> 200, không tự ghi Kiểu'
  $th.style = 'modern'
  Check ((Api $cb PUT '/api/theme/me' @{ s = $th }).code -eq 200 -and (Api $cb GET '/api/theme').json.me.s.style -eq 'modern') 'lưu Kiểu giao diện "Hiện đại"'
  $th.style = 'bento'
  Check ((Api $cb PUT '/api/theme/me' @{ s = $th }).code -eq 200 -and (Api $cb GET '/api/theme').json.me.s.style -eq 'bento') 'lưu Kiểu giao diện "Bento kính"'
  $th.style = 'la'
  Check ((Api $cb PUT '/api/theme/me' @{ s = $th }).code -eq 400) 'Kiểu giao diện không hợp lệ -> 400'
  Check ((Api $cb PUT '/api/theme/me' @{}).code -eq 200) 'về giao diện mặc định (cá nhân)'
  Check ((Api $vt PUT '/api/theme' @{}).code -eq 403) 'văn thư sửa giao diện mặc định -> 403'
  Check ((Api $ad POST '/api/restore' @{ name = 'khong-co.db' }).code -eq 404) 'khôi phục từ tệp không có -> 404'
  Check ((Api $ad POST '/api/restore' @{ name = '..\vanban.db' }).code -eq 400) 'khôi phục với tên có đường dẫn -> 400'
  Check ((Api $vt POST '/api/restore' @{ name = 'x.db' }).code -eq 403) 'văn thư khôi phục -> 403'

  Nhom 'Chủ trì / phối hợp, gia hạn, chuông thông báo'
  $tenCb = (Api $cb GET '/api/profile').json.fullname
  Check ((Api $ad POST '/api/users' @{ username = 'tst_phoihop_1'; fullname = 'Người Phối Hợp'; password = $pw; role = 'canbo' }).code -eq 200) 'tạo tài khoản người phối hợp'
  $ph = Phien; [void](Api $ph POST '/api/login' @{ username = 'tst_phoihop_1'; password = $pw })
  $han1 = (Get-Date).AddDays(10).ToString('yyyy-MM-dd'); $han2 = (Get-Date).AddDays(20).ToString('yyyy-MM-dd')
  $r = Api $vt POST '/api/docs' @{ soDen = 900; ngayDen = $nay; soKyHieu = '900/KH-THU'; coQuan = 'Đơn vị Thử'; trichYeu = 'Văn bản thử phối hợp'; nguoiXL = "$tenCb, Người Phối Hợp"; hanXL = $han1 }
  $idp = $r.json.id
  Check ($r.code -eq 200 -and $r.json.phoiHop.Count -eq 1 -and $r.json.phoiHop[0].fullname -eq 'Người Phối Hợp' -and $null -eq $r.json.phoiHop[0].xongLuc) 'người đầu tiên chủ trì, người sau là phối hợp (chưa báo xong)'
  $tb = (Api $ph GET '/api/thong-bao').json
  Check (@($tb.ds | Where-Object { $_.loai -eq 'giao' -and $_.docId -eq $idp }).Count -eq 1) 'chuông: báo văn bản mới giao, chưa mở'
  [void](Api $ph GET "/api/docs/$idp"); [void](Api $cb GET "/api/docs/$idp")
  Check (@((Api $ph GET '/api/thong-bao').json.ds | Where-Object { $_.docId -eq $idp }).Count -eq 0) 'chuông: mở văn bản rồi thì hết báo'
  Start-Sleep -Milliseconds 1100   # mốc thời gian lưu theo giây
  Check ((Api $cb POST "/api/docs/$idp/phoi-hop" @{ xong = $true }).code -eq 403) 'chủ trì báo xong phần phối hợp -> 403'
  Check ((Api $vt POST "/api/docs/$idp/phoi-hop" @{ xong = $true }).code -eq 403) 'người không phối hợp báo xong -> 403'
  $r = Api $ph POST "/api/docs/$idp/phoi-hop" @{ xong = $true }
  Check ($r.code -eq 200 -and $r.json.phoiHop[0].xongLuc) 'người phối hợp báo xong phần mình'
  Check (@((Api $cb GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'phoiHop' -and $_.docId -eq $idp }).Count -eq 1) 'chuông: chủ trì được báo người phối hợp đã xong'
  Check ((Api $vt PUT "/api/docs/$idp" @{ hanXL = $han2; lyDoGiaHan = ('x' * 501) }).code -eq 400) 'lý do gia hạn quá 500 ký tự -> 400'
  $r = Api $vt PUT "/api/docs/$idp" @{ hanXL = $han2; lyDoGiaHan = 'Chờ ý kiến lãnh đạo' }
  Check ($r.code -eq 200 -and $r.json.hanXL -eq $han2 -and $r.json.giaHan.Count -eq 1 -and $r.json.giaHan[0].hanCu -eq $han1 -and $r.json.giaHan[0].hanMoi -eq $han2 -and $r.json.giaHan[0].lyDo -eq 'Chờ ý kiến lãnh đạo') 'gia hạn: lưu hạn cũ, hạn mới, lý do'
  Check (@((Api $vt GET "/api/docs/$idp/lich-su").json | Where-Object { $_.detail -like '*Lý do đổi hạn: Chờ ý kiến lãnh đạo*' }).Count -eq 1) 'gia hạn: lịch sử thay đổi ghi lý do'
  Check (@((Api $ph GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'giaHan' -and $_.docId -eq $idp }).Count -eq 1) 'chuông: người xử lý được báo gia hạn'
  [void](Api $vt POST "/api/docs/$idp/y-kien" @{ noiDung = 'Đề nghị khẩn trương' })
  Check (@((Api $cb GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'yKien' -and $_.docId -eq $idp }).Count -eq 1) 'chuông: báo ý kiến mới của người khác'
  Check (@((Api $vt GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'yKien' -and $_.docId -eq $idp }).Count -eq 0) 'chuông: không báo ý kiến của chính mình'
  Check ((Api $cb POST '/api/thong-bao/da-doc').code -eq 200 -and (Api $cb GET '/api/thong-bao').json.soMoi -eq 0) 'chuông: đánh dấu đã đọc'
  $tbCu = (Api $cb GET '/api/thong-bao').json.cu
  Check ((@($tbCu | Where-Object { $_.loai -eq 'yKien' -and $_.docId -eq $idp }).Count -eq 1) -and (@($tbCu | Where-Object { $_.loai -eq 'phoiHop' -and $_.docId -eq $idp }).Count -eq 1)) 'chuông: thông báo đã đọc vẫn xem lại được (mục cu)'
  Check (@((Api $ph GET '/api/thong-bao').json.cu | Where-Object { $_.loai -eq 'giao' -and $_.docId -eq $idp }).Count -eq 1) 'chuông: văn bản giao đã mở nằm trong thông báo cũ'
  # Ý kiến đến sau khi danh sách đã hiện, trước lúc bấm "Đánh dấu đã đọc": người bấm chưa thấy nên phải còn là mới
  Start-Sleep -Milliseconds 1100; $tbLuc = (Api $cb GET '/api/thong-bao').json.luc   # không chờ: ý kiến đến ngay trong cùng một giây cũng không được mất
  [void](Api $vt POST "/api/docs/$idp/y-kien" @{ noiDung = 'Đến sau khi mở chuông' })
  $r = Api $cb POST '/api/thong-bao/da-doc' @{ luc = $tbLuc }
  Check ($r.code -eq 200 -and @((Api $cb GET '/api/thong-bao').json.ds | Where-Object { $_.noiDung -eq 'Đến sau khi mở chuông' }).Count -eq 1) 'chuông: đánh dấu đã đọc không xóa ý kiến đến sau khi danh sách hiện'
  Check ((Api $cb POST '/api/thong-bao/da-doc' @{ luc = 'abc' }).code -eq 400) 'chuông: mốc đã đọc sai dạng -> 400'
  [void](Api $cb POST '/api/thong-bao/da-doc' @{ luc = '2099-01-01 00:00:00' }); Start-Sleep -Milliseconds 1100
  [void](Api $vt POST "/api/docs/$idp/y-kien" @{ noiDung = 'Sau mốc tương lai' })
  Check ((Api $cb GET '/api/thong-bao').json.soMoi -eq 1) 'chuông: mốc ở tương lai không che thông báo mới'
  $r = Api $ph POST "/api/docs/$idp/phoi-hop" @{ xong = $false }
  Check ($r.code -eq 200 -and $null -eq $r.json.phoiHop[0].xongLuc) 'người phối hợp bỏ báo xong'
  Check ((Api $ph PUT "/api/docs/$idp" @{ hanXL = $han1 }).code -eq 200 -and (Api $ph GET "/api/docs/$idp").json.giaHan.Count -eq 2) 'đổi hạn ở biểu mẫu (không lý do) cũng ghi lịch sử gia hạn'
  [void](Api $ph POST "/api/docs/$idp/phoi-hop" @{ xong = $true })
  [void](Api $vt PUT "/api/docs/$idp" @{ nguoiXL = $tenCb })
  $r = Api $vt PUT "/api/docs/$idp" @{ nguoiXL = "$tenCb, Người Phối Hợp" }
  Check ($r.code -eq 200 -and $null -eq $r.json.phoiHop[0].xongLuc) 'bỏ người phối hợp rồi giao lại: không giữ trạng thái "đã xong" cũ'

  Nhom 'Tìm theo chữ trong tệp PDF đính kèm'
  # PDF tối giản kiểu Word/Edge xuất ra: phông Type0 + bảng ToUnicode (mỗi ký tự một mã 2 byte), nội dung nén Flate
  function TaoPdf([string]$chu) {
    $ma = New-Object 'System.Collections.Generic.Dictionary[char,int]'
    foreach ($c in $chu.ToCharArray()) { if (-not $ma.ContainsKey($c)) { $ma[$c] = $ma.Count + 1 } }
    $hex = -join ($chu.ToCharArray() | ForEach-Object { '{0:X4}' -f $ma[$_] })
    $cmap = "/CIDInit /ProcSet findresource begin 12 dict begin begincmap /CMapName /T def 1 begincodespacerange <0000> <FFFF> endcodespacerange $($ma.Count) beginbfchar`n" +
      (-join ($ma.Keys | ForEach-Object { "<{0:X4}> <{1:X4}>`n" -f $ma[$_], [int]$_ })) + "endbfchar endcmap end end"
    $ms = New-Object IO.MemoryStream; $ms.WriteByte(0x78); $ms.WriteByte(0x9C)
    $z = New-Object IO.Compression.DeflateStream($ms, [IO.Compression.CompressionMode]::Compress, $true)
    $b = [Text.Encoding]::ASCII.GetBytes("BT /F1 12 Tf 50 700 Td <$hex> Tj ET"); $z.Write($b, 0, $b.Length); $z.Close()
    $nd = $ms.ToArray(); $l1 = [Text.Encoding]::GetEncoding(28591); $o = New-Object IO.MemoryStream
    $ghi = { param($t) $x = $l1.GetBytes($t); $o.Write($x, 0, $x.Length) }
    & $ghi "%PDF-1.4`n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj`n2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj`n"
    & $ghi "3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >> endobj`n"
    & $ghi "4 0 obj << /Type /Font /Subtype /Type0 /BaseFont /Thu /Encoding /Identity-H /ToUnicode 6 0 R >> endobj`n"
    & $ghi "5 0 obj << /Length $($nd.Length) /Filter /FlateDecode >>`nstream`n"; $o.Write($nd, 0, $nd.Length); & $ghi "`nendstream endobj`n"
    & $ghi "6 0 obj << /Length $($cmap.Length) >>`nstream`n$cmap`nendstream endobj`ntrailer << /Root 1 0 R >>`n%%EOF"
    return $o.ToArray()
  }
  function TaiPdf($sess, $docId, $ten, [byte[]]$data) {
    $r = Invoke-WebRequest "$B/api/docs/$docId/files?name=$([uri]::EscapeDataString($ten))" -Method POST -WebSession $sess -Headers @{ 'X-VBD' = '1' } -Body $data -ContentType 'application/octet-stream' -UseBasicParsing
    return [int]$r.StatusCode
  }
  Check ((TaiPdf $vt $idp 'ke-hoach.pdf' (TaoPdf 'Kế hoạch diễn tập phòng cháy chữa cháy tại khu dân cư Đồng Tâm')) -eq 200) 'tải PDF có chữ tiếng Việt lên'
  $kq = $null
  for ($i = 0; $i -lt 40; $i++) { $kq = @((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString('dien tap PHONG chay'))").json); if ($kq.Count) { break }; Start-Sleep -Milliseconds 250 }
  Check ($kq.Count -eq 1 -and $kq[0].docId -eq $idp -and $kq[0].name -eq 'ke-hoach.pdf' -and $kq[0].trich -like '*diễn tập phòng cháy*') 'tìm không dấu, không phân biệt hoa thường: thấy đúng tệp, kèm đoạn trích có dấu'
  Check (@((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString('Đồng Tâm'))").json).Count -eq 1) 'tìm có dấu'
  Check (@((Api $vt GET "/api/docs/tim-tep?q=khongcochunay").json).Count -eq 0) 'chữ không có trong tệp: không thấy'
  Check (@((Api $vt GET "/api/docs/tim-tep?q=k").json).Count -eq 0) 'tìm 1 ký tự: không tìm'
  Check (@((Api $ph GET "/api/docs/tim-tep?q=dong%20tam").json).Count -eq 1) 'cán bộ được giao văn bản: tìm thấy'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_khonggiao_1'; fullname = 'Không Được Giao'; password = $pw; role = 'canbo' }).code -eq 200) 'tạo cán bộ không được giao'
  $kg = Phien; [void](Api $kg POST '/api/login' @{ username = 'tst_khonggiao_1'; password = $pw })
  Check (@((Api $kg GET "/api/docs/tim-tep?q=dong%20tam").json).Count -eq 0) 'cán bộ không được giao: không thấy tệp của văn bản đó'
  Check ((Api $an GET "/api/docs/tim-tep?q=dong%20tam").code -eq 401) 'chưa đăng nhập tìm trong tệp -> 401'

  Nhom 'Sửa tài khoản: báo lỗi thì không ghi gì'
  [void](Api $ad POST '/api/users' @{ username = 'tst_ghimot_1'; fullname = 'Ghi Một Phần'; password = $pw; role = 'canbo' })
  $gm = Phien; [void](Api $gm POST '/api/login' @{ username = 'tst_ghimot_1'; password = $pw })
  $gmId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_ghimot_1' }).id
  $idg = (Api $vt POST '/api/docs' @{ soDen = 910; ngayDen = $nay; soKyHieu = '910/T'; coQuan = 'Đơn vị Thử'; trichYeu = 'Thử sửa tài khoản'; nguoiXL = 'Ghi Một Phần'; hanXL = $han1 }).json.id
  $ykg = @((Api $gm POST "/api/docs/$idg/y-kien" @{ noiDung = 'của tôi' }).json)[-1].id
  Check ((Api $ad PUT "/api/users/$gmId" @{ username = 'tst_ghimot_2'; soDienThoai = 'abc' }).code -eq 400) 'đổi tên đăng nhập kèm số điện thoại sai -> 400'
  Check ((Api $gm DELETE "/api/y-kien/$ykg").code -eq 200) 'lần lưu bị lỗi không chuyển ý kiến sang tên đăng nhập mới (vẫn xóa được ý kiến của mình)'
  Check ((Api $ad PUT "/api/users/$gmId" @{ chucDanh = 'Không được ghi'; password = '12' }).code -eq 400) 'sửa chức danh kèm mật khẩu quá ngắn -> 400'
  Check (-not (Api $ad GET "/api/users/$gmId").json.chucDanh) 'lần lưu bị lỗi không ghi chức danh'

  # Quản trị viên tự đổi cả hai tên trong một lần lưu: "sửa gần nhất" phải theo tên đăng nhập mới
  [void](Api $ad POST '/api/users' @{ username = 'tst_tudoi_1'; fullname = 'Quản Trị Tự Đổi'; password = $pw; role = 'admin' })
  $td = Phien; [void](Api $td POST '/api/login' @{ username = 'tst_tudoi_1'; password = $pw })
  $tdId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_tudoi_1' }).id
  $idt = (Api $vt POST '/api/docs' @{ soDen = 914; ngayDen = $nay; soKyHieu = '914/T'; coQuan = 'Đơn vị Thử'; trichYeu = 'Thử tự đổi tên'; nguoiXL = 'Quản Trị Tự Đổi' }).json.id
  $s3 = So $cb -Nen; Check ((So $ad -Nen).Contains('Thử tự đổi tên') -and -not $s3.Contains('Thử tự đổi tên') -and $s3 -ceq (So $cb)) 'danh sách nén của cán bộ không có văn bản của người khác'
  $r = Api $td PUT "/api/users/$tdId" @{ username = 'tst_tudoi_2'; fullname = 'Quản Trị Tên Mới' }
  $x = (Api $ad GET "/api/docs/$idt").json
  Check ($r.code -eq 200 -and $x.nguoiXL -eq 'Quản Trị Tên Mới' -and $x.capNhatBoiTen -eq 'Quản Trị Tên Mới') "tự đổi cả tên đăng nhập lẫn họ tên: văn bản hiện đúng người sửa gần nhất (được $($x.capNhatBoiTen))"
  [void](Api $ad DELETE "/api/docs/$idt"); [void](Api $ad DELETE "/api/docs/$($idt)?tep=xoa"); [void](Api $ad DELETE "/api/users/$tdId")

  Nhom 'Họ tên có dấu phẩy, tên trong lịch sử gia hạn'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_dauphay_1'; fullname = 'Nguyễn A, Trần B'; password = $pw; role = 'canbo' }).code -eq 400) 'tạo tài khoản có họ tên chứa dấu phẩy -> 400'
  Check ((Api $gm PUT '/api/profile' @{ fullname = 'Ghi Một Phần, Không Được Giao' }).code -eq 400) 'tự đổi họ tên thêm dấu phẩy (kèm tên người khác) -> 400'
  Check ((Api $ad PUT "/api/users/$gmId" @{ fullname = 'Ghi, Một' }).code -eq 400) 'quản trị viên đổi họ tên có dấu phẩy -> 400'
  Check ((Api $ad GET "/api/docs/$idg").json.nguoiXL -eq 'Ghi Một Phần') 'người xử lý không bị chèn thêm tên'
  [void](Api $ad POST '/api/users' @{ username = 'tst_giahan_1'; fullname = 'Người Gia Hạn'; password = $pw; role = 'vanthu' })
  $gh = Phien; [void](Api $gh POST '/api/login' @{ username = 'tst_giahan_1'; password = $pw })
  $ghId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_giahan_1' }).id
  [void](Api $gh PUT "/api/docs/$idg" @{ hanXL = $han2; lyDoGiaHan = 'thử' })
  [void](Api $ad PUT "/api/users/$ghId" @{ username = 'tst_giahan_2' })
  Check (@((Api $ad GET "/api/docs/$idg").json.giaHan)[0].fullname -eq 'Người Gia Hạn') 'đổi tên đăng nhập: lịch sử gia hạn vẫn hiện họ tên'
  [void](Api $ad DELETE "/api/users/$ghId")
  Check (@((Api $ad GET "/api/docs/$idg").json.giaHan)[0].fullname -eq 'Người Gia Hạn (đã xóa tài khoản)') 'xóa tài khoản: lịch sử gia hạn ghi "(đã xóa tài khoản)"'

  Nhom 'Đuôi tệp cấm có dấu chấm / khoảng trắng ở cuối'
  foreach ($t in 'virus.exe.', 'virus.exe .', 'virus.exe. .') { Check ((Tai $vt $t).code -eq 400) "tệp ""$t"" -> 400 (Windows bỏ dấu chấm cuối nên vẫn là .exe)" }
  foreach ($m in 0x00A0, 0x3000, 0x2003) { Check ((Tai $vt ('virus.exe' + [char]$m + '.')).code -eq 400) ('tệp "virus.exe" + khoảng trắng U+{0:X4} + dấu chấm -> 400' -f $m) }
  $r = Tai $vt 'bao cao.pdf.'
  Check ($r.code -eq 200 -and $r.json.name -eq 'bao cao.pdf') 'tệp hợp lệ có dấu chấm thừa ở cuối: nhận, bỏ dấu chấm'
  if ($r.json.id) { [void](Api $vt DELETE "/api/files/$($r.json.id)") }

  Nhom 'Chuông: chỉ báo "văn bản mới giao" khi được giao'
  [void](Api $ad POST '/api/users' @{ username = 'tst_chuong_1'; fullname = 'Người Nghe Chuông'; password = $pw; role = 'canbo' })
  $nc = Phien; [void](Api $nc POST '/api/login' @{ username = 'tst_chuong_1'; password = $pw })
  $idc = (Api $vt POST '/api/docs' @{ soDen = 911; ngayDen = $nay; soKyHieu = '911/T'; coQuan = 'Đơn vị Thử'; trichYeu = 'Thử chuông'; nguoiXL = 'Người Nghe Chuông' }).json.id
  Start-Sleep -Milliseconds 1100
  [void](Api $nc POST '/api/thong-bao/da-doc'); Start-Sleep -Milliseconds 1100
  [void](Api $vt PUT "/api/docs/$idc" @{ ghiChu = 'chỉ sửa ghi chú' })
  Check (@((Api $nc GET '/api/thong-bao').json.ds | Where-Object { $_.docId -eq $idc }).Count -eq 0) 'đã đánh dấu đã đọc, người khác chỉ sửa ghi chú: không báo giao lại'
  [void](Api $vt PUT "/api/docs/$idc" @{ nguoiXL = 'Không Được Giao' }); [void](Api $vt PUT "/api/docs/$idc" @{ nguoiXL = 'Không Được Giao, Người Nghe Chuông' })
  Check (@((Api $nc GET '/api/thong-bao').json.ds | Where-Object { $_.docId -eq $idc -and $_.loai -eq 'giao' }).Count -eq 1) 'bỏ ra rồi giao lại: có báo'

  Nhom 'Chuông: văn thư chuyển thành cán bộ xử lý'
  [void](Api $ad POST '/api/users' @{ username = 'tst_vtcu_1'; fullname = 'Văn Thư Cũ'; password = $pw; role = 'vanthu' })
  $vc = Phien; [void](Api $vc POST '/api/login' @{ username = 'tst_vtcu_1'; password = $pw })
  $idv = (Api $vc POST '/api/docs' @{ soDen = 913; ngayDen = $nay; soKyHieu = '913/T'; coQuan = 'Đơn vị Thử'; trichYeu = 'Thử đổi vai trò'; nguoiXL = 'Người Nghe Chuông' }).json.id
  Start-Sleep -Milliseconds 1100; [void](Api $nc POST "/api/docs/$idv/y-kien" @{ noiDung = 'Ý kiến nội bộ' })
  function CoBao($sess, $docId) { $x = (Api $sess GET '/api/thong-bao').json; @(@($x.ds) + @($x.cu) | Where-Object { $_.docId -eq $docId }).Count }
  Check ((CoBao $vc $idv) -eq 1) 'văn thư: được báo ý kiến mới trên văn bản mình vào sổ'
  $vcId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_vtcu_1' }).id
  [void](Api $ad PUT "/api/users/$vcId" @{ role = 'canbo' })
  Check ((Api $vc GET "/api/docs/$idv").code -eq 403 -and (CoBao $vc $idv) -eq 0) 'đổi thành cán bộ xử lý: không xem được văn bản thì chuông cũng không báo'

  Nhom 'Chuông, Đã xem: tính riêng từng người'
  [void](Api $ad POST '/api/users' @{ username = 'tst_chuong_2'; fullname = 'Người Thứ Hai'; password = $pw; role = 'canbo' })
  $n2 = Phien; [void](Api $n2 POST '/api/login' @{ username = 'tst_chuong_2'; password = $pw })
  function SoGiao($sess, $docId) { @((Api $sess GET '/api/thong-bao').json.ds | Where-Object { $_.docId -eq $docId -and $_.loai -eq 'giao' }).Count }
  $idr = (Api $vt POST '/api/docs' @{ soDen = 912; ngayDen = $nay; soKyHieu = '912/T'; coQuan = 'Đơn vị Thử'; trichYeu = 'Thử từng người'; nguoiXL = 'Người Nghe Chuông, Người Thứ Hai' }).json.id
  Start-Sleep -Milliseconds 1100
  [void](Api $nc GET "/api/docs/$idr")
  $xem = @((Api $ad GET "/api/docs/$idr").json.xem)
  Check (($xem | Where-Object { $_.fullname -eq 'Người Nghe Chuông' }).at -and -not ($xem | Where-Object { $_.fullname -eq 'Người Thứ Hai' }).at) 'một người mở văn bản: chỉ người đó tính đã xem, người kia vẫn chưa xem'
  Check ((SoGiao $nc $idr) -eq 0 -and (SoGiao $n2 $idr) -eq 1) 'chuông: người đã mở hết báo, người chưa mở vẫn báo'
  [void](Api $n2 POST '/api/thong-bao/da-doc'); Start-Sleep -Milliseconds 1100
  [void](Api $vt PUT "/api/docs/$idr" @{ nguoiXL = 'Người Nghe Chuông, Người Thứ Hai, Không Được Giao' })
  Check ((SoGiao $kg $idr) -eq 1) 'giao thêm người: người mới được báo'
  Check ((SoGiao $n2 $idr) -eq 0 -and (SoGiao $nc $idr) -eq 0) 'giao thêm người: người cũ không bị báo lại'
  [void](Api $vt PUT "/api/docs/$idr" @{ nguoiXL = 'Người Thứ Hai, Không Được Giao' })
  [void](Api $nc POST '/api/thong-bao/da-doc'); Start-Sleep -Milliseconds 1100
  [void](Api $vt PUT "/api/docs/$idr" @{ nguoiXL = 'Người Thứ Hai, Không Được Giao, Người Nghe Chuông' })
  Check ((SoGiao $nc $idr) -eq 1 -and (SoGiao $n2 $idr) -eq 0) 'đã xem, bị bỏ ra rồi giao lại: chỉ người đó được báo lại'
  $ncId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_chuong_1' }).id
  [void](Api $ad PUT "/api/users/$ncId" @{ fullname = 'Người Nghe Chuông Mới' })
  Check ((SoGiao $nc $idr) -eq 1) 'đổi họ tên: thông báo giao chưa xem vẫn còn'
  Start-Sleep -Milliseconds 1100; [void](Api $nc GET "/api/docs/$idr")
  Check ((SoGiao $nc $idr) -eq 0 -and (SoGiao $kg $idr) -eq 1) 'mở văn bản: người đó hết báo, người khác chưa mở vẫn báo'

  Nhom 'Tệp tĩnh: trình duyệt giữ lại, chỉ tải khi có thay đổi'
  $st = Phien; $r = Api $st GET '/assets/theme.css'; $et = $r.headers['ETag']
  Check ($et -and $r.headers['Cache-Control'] -like '*no-cache*') 'tệp tĩnh có ETag, Cache-Control no-cache'
  $h304 = @{ 'If-None-Match' = $(if ($et) { $et } else { '"x"' }) }
  Check ((Api $st GET '/assets/theme.css' $null $h304).code -eq 304) 'tệp không đổi -> 304'
  Add-Content (Join-Path $tmp 'www\assets\theme.css') '/* đổi */' -Encoding UTF8
  Check ((Api $st GET '/assets/theme.css' $null $h304).code -eq 200) 'tệp vừa sửa -> 200, tải bản mới'

  Nhom 'Địa chỉ máy chủ nhập trên máy trạm'
  $nu = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('Launcher').GetMethod('NormalizeUrl')   # nạp từ bộ nhớ: không khóa tệp exe
  Check ($nu.Invoke($null, @('192.168.1.10')) -ceq 'http://192.168.1.10:8080') 'thiếu http và cổng: tự thêm'
  Check ($nu.Invoke($null, @('HTTP://192.168.1.10')) -ceq 'http://192.168.1.10:8080') 'HTTP:// viết hoa: vẫn giữ địa chỉ'
  Check ($nu.Invoke($null, @('Http://may-chu:9000/')) -ceq 'http://may-chu:9000') 'Http://tên máy:cổng: giữ nguyên cổng'

  Check ($nu.Invoke($null, @('http://may-chu:8080/khung/?p=/lien-he/')) -ceq 'http://may-chu:8080') 'dán cả địa chỉ trang: chỉ lấy máy chủ và cổng'
  Check ($nu.Invoke($null, @('192.168.1.10 : 8080')) -ceq 'http://192.168.1.10:8080') 'thừa khoảng trắng: vẫn nhận đúng'
  $ts = $nu.DeclaringType.GetMethod('TestServer')
  Check ($ts.Invoke($null, @($B))) 'nhận ra máy chủ Quản lý văn bản'
  $tm = $nu.DeclaringType.GetMethod('TimMayChu')
  $thay = @(); if ($tm) { $thay = $tm.Invoke($null, @([Net.IPAddress[]]@('127.0.0.1', '127.0.0.9', '169.254.1.1'), [int]$port)) }
  Check ($thay.Count -eq 1 -and $thay[0][0] -eq "127.0.0.1:$port" -and $thay[0][1] -eq (Api $an GET '/api/me').json.mayChu) 'tự tìm máy chủ trong mạng: ra địa chỉ kèm tên máy, mỗi máy chủ một lần'
  $hl = New-Object Net.HttpListener; $hl.Prefixes.Add("http://localhost:$($port + 1)/"); $hl.Start()
  $ps = [PowerShell]::Create().AddScript({ param($h) $c = $h.GetContext(); $c.Response.StatusCode = 404; $c.Response.Close() }).AddArgument($hl); [void]$ps.BeginInvoke()
  Check (-not $ts.Invoke($null, @("http://localhost:$($port + 1)"))) 'phần mềm khác trả lời ở cổng đó: không nhận là máy chủ của mình'
  Check ($tm -and $tm.Invoke($null, @([Net.IPAddress[]]@('127.0.0.1'), [int]($port + 2))).Count -eq 0) 'không có máy chủ nào: danh sách rỗng, không báo lỗi'
  $hl.Stop(); $ps.Dispose()

  Nhom 'Thư mục phần mềm có dấu, hai máy chủ chung dữ liệu'
  $lt = Join-Path $tmp 'Lối tắt thử'
  $cd = Join-Path $tmp 'Phần mềm văn bản'; New-Item -ItemType Directory $cd | Out-Null; Copy-Item $Exe $cd; New-Item -ItemType Directory (Join-Path $cd 'www') | Out-Null
  $p2 = Start-Process (Join-Path $cd $tenExe) -ArgumentList ($port + 2), 'local', '--khong-giao-dien', '--khong-mo-app', "`"--thu-muc=$lt`"" -WorkingDirectory $cd -WindowStyle Hidden -PassThru
  $l = Join-Path $lt 'Quản lý văn bản.lnk'; for ($i = 0; $i -lt 50 -and -not (Test-Path -LiteralPath $l); $i++) { Start-Sleep -Milliseconds 200 }
  Check ((Test-Path -LiteralPath $l) -and (New-Object -ComObject Shell.Application).Namespace($lt).ParseName('Quản lý văn bản.lnk').GetLink.Path -eq (Join-Path $cd $tenExe)) 'thư mục có dấu tiếng Việt: tạo được biểu tượng trỏ đúng phần mềm'
  $p3 = Start-Process (Join-Path $cd $tenExe) -ArgumentList ($port + 3), 'local', '--khong-giao-dien', '--khong-mo-app', '--khong-bieu-tuong' -WorkingDirectory $cd -WindowStyle Hidden -PassThru
  Check ($p3.WaitForExit(8000)) 'máy chủ thứ hai (cổng khác) trên cùng thư mục dữ liệu: không chạy'
  # Bấm đúp phần mềm lần nữa (cùng cổng): chỉ mở cửa sổ, không ghi nhật ký "Khởi động máy chủ", không đụng dữ liệu của máy chủ đang chạy
  $nk = Join-Path $cd 'data\nhat-ky-may-chu.txt'; $truoc = Get-Content -LiteralPath $nk -Raw
  $p5 = Start-Process (Join-Path $cd $tenExe) -ArgumentList ($port + 2), 'local', '--khong-giao-dien', '--khong-mo-app', '--khong-bieu-tuong' -WorkingDirectory $cd -WindowStyle Hidden -PassThru
  Check ($p5.WaitForExit(8000) -and (Get-Content -LiteralPath $nk -Raw) -ceq $truoc) 'mở phần mềm lần hai cùng cổng: tự thoát, không ghi gì vào nhật ký'
  $p2, $p3, $p5 | ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch {} }
  $mt = Join-Path $tmp 'Máy trạm thử'; New-Item -ItemType Directory $mt | Out-Null; Copy-Item $Exe $mt
  Set-Content (Join-Path $lt 'Quản lý văn bản.url') 'x'   # lối tắt Internet của bản cũ
  $p4 = Start-Process (Join-Path $mt $tenExe) -ArgumentList 'may-tram', "localhost:$port", '--khong-giao-dien', '--khong-mo', "`"--thu-muc=$lt`"" -WorkingDirectory $mt -WindowStyle Hidden -PassThru
  $xong = $p4.WaitForExit(20000); if (-not $xong) { Stop-Process -Id $p4.Id -Force }
  $k = (New-Object -ComObject Shell.Application).Namespace($lt).ParseName('Quản lý văn bản.lnk').GetLink
  Check ($xong -and $k.Path -eq (Join-Path $mt $tenExe) -and $k.Arguments -like 'mo-app http://*') 'máy trạm: biểu tượng trỏ đúng phần mềm, kèm địa chỉ máy chủ'
  Check (-not (Test-Path (Join-Path $lt '*.url'))) 'máy trạm: dọn lối tắt Internet của bản cũ'

  Nhom 'PDF có dãy chữ số rất dài'
  $l1 = [Text.Encoding]::GetEncoding(28591)
  $xau = [byte[]]($l1.GetBytes("%PDF-1.4`n" + ('1' * 60000) + "`n") + (TaoPdf 'Chuỗi chữ số bất thường'))
  [void](TaiPdf $vt $idp 'contents-dai.pdf' ([byte[]]$l1.GetBytes("%PDF-1.4`n3 0 obj << /Type /Page /Contents [" + ('1' * 400000) + "] >> endobj")))   # đọc trước, không được chặn tệp sau
  [void](TaiPdf $vt $idp 'chu-so-dai.pdf' $xau)
  $kq = @()
  for ($i = 0; $i -lt 32 -and -not $kq.Count; $i++) { $kq = @((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString('chữ số bất thường'))").json); Start-Sleep -Milliseconds 250 }
  Check ($kq.Count -eq 1) 'đọc xong trong vài giây, không treo phần đọc chữ'

  Nhom 'PDF kiểu LibreOffice, Ghostscript'
  # Độ dài stream ghi ở đối tượng khác ("/Length 12 0 R"); Contents trỏ tới một đối tượng là mảng
  function DoiPdf([byte[]]$b, $tu, $den, $them) { return [byte[]]$l1.GetBytes(([regex]$tu).Replace($l1.GetString($b), $den, 1).Replace('trailer', "$them`ntrailer")) }
  [void](TaiPdf $vt $idp 'do-dai-gian-tiep.pdf' (DoiPdf (TaoPdf 'Độ dài gián tiếp') '/Length \d+ /Filter' '/Length 12 0 R /Filter' '12 0 obj 999 endobj'))
  [void](TaiPdf $vt $idp 'noi-dung-mang.pdf' (DoiPdf (TaoPdf 'Nội dung dạng mảng') '/Contents 5 0 R' '/Contents 17 0 R' '17 0 obj [5 0 R] endobj'))
  foreach ($c in 'Độ dài gián tiếp', 'Nội dung dạng mảng') {
    $kq = @(); for ($i = 0; $i -lt 20 -and -not $kq.Count; $i++) { $kq = @((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString($c))").json); Start-Sleep -Milliseconds 150 }
    Check ($kq.Count -eq 1) "tìm thấy chữ ""$c"""
  }

  # PDF độc: một mã ký tự ứng với chuỗi rất dài (nhân bộ nhớ) -> bỏ mã đó, vẫn đọc phần còn lại
  $doc = DoiPdf (DoiPdf (TaoPdf 'Xin chào') '6 0 obj << /Length \d+' '6 0 obj << /Length 999999' '') '<0001> <0058>' ('<0001> <' + '0041' * 5000 + '>') ''
  $chu = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('PdfText').GetMethod('Extract').Invoke($null, @(, [byte[]]$doc))
  Check ($chu -eq 'in chào') "PDF có mã ký tự ứng với chuỗi rất dài: bỏ mã đó ($($chu.Length) ký tự)"
  # Một mảng TJ chứa rất nhiều chuỗi: phải dừng ở giới hạn chung, không dồn hết vào bộ nhớ
  $tPdf = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('PdfText'); $dem = [Text.StringBuilder]::new()
  $phong = [Activator]::CreateInstance([Collections.Generic.Dictionary`2].MakeGenericType([string], $tPdf.GetNestedType('Font', 'NonPublic')))
  [void]$tPdf.GetMethod('DocNoiDung', [Reflection.BindingFlags]'NonPublic,Static').Invoke($null, [object[]]@(('[' + ('(' + 'a' * 10000 + ')') * 100 + '] TJ'), $phong, $dem))
  Check ($dem.Length -gt 300000 -and $dem.Length -le 310000) "PDF có mảng chữ rất dài: dừng ở giới hạn chung ($($dem.Length) ký tự)"

  # PDF sửa rồi lưu nối tiếp (trang nằm trong object stream): phải đọc trang của bản sau, không phải bản đầu
  $trang = { param($n, $nd) $o = "3 0 << /Type /Page /Contents $nd 0 R >>"; "$n 0 obj << /Type /ObjStm /N 1 /First 4 /Length $($o.Length) >>`nstream`n$o`nendstream endobj`n" }
  $chuT = { param($n, $c) $o = "BT /F1 12 Tf ($c) Tj ET"; "$n 0 obj << /Length $($o.Length) >>`nstream`n$o`nendstream endobj`n" }
  $noi = [byte[]]$l1.GetBytes("%PDF-1.5`n" + (& $chuT 4 'ban dau') + (& $trang 9 4) + (& $chuT 6 'ban sua') + (& $trang 8 6))
  $doc = $tPdf.GetMethod('Extract').Invoke($null, @(, $noi)); Check ("$doc" -like '*ban sua*') "PDF sửa nối tiếp: đọc chữ của bản sau ($doc)"
  # Rất nhiều số và dấu ] không có lệnh vẽ: phải bỏ qua nhanh, không chiếm máy chủ
  $nd = '1 ' * 300000 + ']' * 300000
  $xau = [byte[]]$l1.GetBytes("%PDF-1.4`n3 0 obj << /Type /Page /Contents 4 0 R >> endobj`n4 0 obj << /Length $($nd.Length) >>`nstream`n$nd`nendstream endobj`n")
  $dh = [Diagnostics.Stopwatch]::StartNew(); try { [void]$tPdf.GetMethod('Extract').Invoke($null, @(, $xau)) } catch {}
  Check ($dh.ElapsedMilliseconds -lt 3000) "PDF có hàng trăm nghìn số không kèm lệnh: xong ngay ($($dh.ElapsedMilliseconds) ms)"

  Nhom 'Máy chủ: nhiều kết nối, yêu cầu quá lớn, khóa đăng nhập'
  $treo = 1..60 | ForEach-Object { New-Object Net.Sockets.TcpClient('127.0.0.1', $port) }   # trình duyệt hay mở sẵn kết nối rồi để không
  Start-Sleep -Milliseconds 300
  $dh = [Diagnostics.Stopwatch]::StartNew(); [void](Api $vt GET '/api/me'); $ms = $dh.ElapsedMilliseconds
  $treo | ForEach-Object { $_.Close() }
  Check ($ms -lt 3000) "60 kết nối để không: máy chủ vẫn trả lời ngay ($ms ms)"
  # Tệp quá lớn: máy chủ từ chối khi chưa nhận hết dữ liệu nhưng trình duyệt vẫn đọc được lý do
  $doc = 0
  foreach ($lan in 1..3) {
    $k = New-Object Net.Sockets.TcpClient('127.0.0.1', $port); $k.ReceiveTimeout = 8000; $s = $k.GetStream()
    $h = [Text.Encoding]::ASCII.GetBytes("POST /api/docs/1/files?name=to.pdf HTTP/1.1`r`nX-VBD: 1`r`nContent-Length: 200000000`r`n`r`n")
    $khoi = New-Object byte[] 1048576
    try { $s.Write($h, 0, $h.Length); foreach ($i in 1..8) { $s.Write($khoi, 0, $khoi.Length) }; Start-Sleep -Milliseconds 200
      $rd = New-Object IO.StreamReader($s); if ($rd.ReadLine() -like '*413*') { $doc++ } } catch {}
    $k.Close()
  }
  Check ($doc -eq 3) "tệp quá lớn: đọc được trả lời 413, không bị ngắt kết nối ($doc/3 lần)"
  $kh = Phien; $ma = @(1..6 | ForEach-Object { (Api $kh POST '/api/login' @{ username = 'tst_khoa_1'; password = "sai$_" }).code })
  Check (($ma -join ',') -eq '401,401,401,401,401,429') "sai 5 lần thì khóa đăng nhập ($($ma -join ','))"
  Check ((Api $vt GET '/api/me').json.user.username -eq 'tst_vanthu_1') 'tài khoản khác không bị ảnh hưởng'
  # Gửi nhiều mật khẩu sai CÙNG LÚC: vẫn chỉ được thử 5 lần
  [void](Api $ad POST '/api/users' @{ username = 'tst_khoa_2'; fullname = 'Người Thử Khóa'; password = $pw; role = 'canbo' })
  Add-Type -AssemblyName System.Net.Http; [Net.ServicePointManager]::DefaultConnectionLimit = 50
  $hc = New-Object Net.Http.HttpClient; $hc.DefaultRequestHeaders.Add('X-VBD', '1')
  $viec = @(1..30 | ForEach-Object { $hc.PostAsync("$B/api/login", (New-Object Net.Http.StringContent("{""username"":""tst_khoa_2"",""password"":""sai$_""}", [Text.Encoding]::UTF8, 'application/json'))) })
  [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$viec); $thu = @($viec | Where-Object { [int]$_.Result.StatusCode -eq 401 }).Count; $hc.Dispose()
  Check ($thu -eq 5) "30 mật khẩu sai gửi cùng lúc: chỉ 5 lần được thử, còn lại bị khóa ($thu lần)"
  [void](Api $ad POST '/api/users' @{ username = 'tst_khoa_3'; fullname = 'Người Nhớ Muộn'; password = $pw; role = 'canbo' })
  foreach ($i in 1..4) { [void](Api $kh POST '/api/login' @{ username = 'tst_khoa_3'; password = "sai$i" }) }
  Check ((Api $kh POST '/api/login' @{ username = 'tst_khoa_3'; password = $pw }).code -eq 200 -and (Api $kh POST '/api/login' @{ username = 'tst_khoa_3'; password = 'sai' }).code -eq 401) 'sai 4 lần rồi nhập đúng: vào được, đếm lại từ đầu'
  # Dò nhiều tên đăng nhập từ một máy (địa chỉ 127.0.0.2: không ảnh hưởng các phép thử khác)
  function GuiDn($ip, $ten, $mk) {
    $c = New-Object Net.Sockets.TcpClient (New-Object Net.IPEndPoint ([Net.IPAddress]::Parse($ip)), 0); $c.Connect('127.0.0.1', $port); $s = $c.GetStream()
    $nd = "{""username"":""$ten"",""password"":""$mk""}"; $h = [Text.Encoding]::ASCII.GetBytes("POST /api/login HTTP/1.1`r`nX-VBD: 1`r`nContent-Length: $($nd.Length)`r`n`r`n$nd"); $s.Write($h, 0, $h.Length); $c
  }
  function NhanDn($c) { $x = (New-Object IO.StreamReader $c.GetStream()).ReadLine(); $c.Close(); [int]($x -split ' ')[1] }
  function DangNhapTu($ip, $ten, $mk) { NhanDn (GuiDn $ip $ten $mk) }
  $gui = @(1..19 | ForEach-Object { GuiDn '127.0.0.2' $(if ($_ -le 16) { "do_ten_$_" } else { '' }) 'sai' }); $ma = @($gui | ForEach-Object { NhanDn $_ })   # gửi cùng lúc cho nhanh; 3 lần tên trống
  $ma += (DangNhapTu '127.0.0.2' 'tst_khoa_3' $pw), (DangNhapTu '127.0.0.2' 'do_ten_20' 'sai'), (DangNhapTu '127.0.0.2' 'do_ten_21' 'sai')
  Check ("$ma" -eq ((@(401) * 19 + 200, 401, 429) -join ' ')) "một máy dò nhiều tên: sai 20 lần thì khóa máy đó, đăng nhập đúng xen giữa không xóa bộ đếm ($($ma[-3..-1] -join ','))"
  Check ((DangNhapTu '127.0.0.2' 'tst_khoa_3' $pw) -eq 429 -and (DangNhapTu '127.0.0.3' 'tst_khoa_3' $pw) -eq 200) 'máy khác vẫn đăng nhập bình thường'

  $tg = @{}; foreach ($t in 'tst_canbo_1', 'khong_co_1') { $tg[$t] = @(1..3 | ForEach-Object { $dh = [Diagnostics.Stopwatch]::StartNew(); [void](DangNhapTu '127.0.0.4' $t 'sai'); $dh.Elapsed.TotalMilliseconds } | Sort-Object)[1] }
  Check ($tg.khong_co_1 -gt $tg.tst_canbo_1 / 3) "thời gian trả lời không để lộ tên đăng nhập có tồn tại ($([int]$tg.tst_canbo_1) ms / không có: $([int]$tg.khong_co_1) ms)"

  Nhom 'Mã số văn bản, tài khoản đã xóa không dùng lại'
  $idx = (Api $vt POST '/api/docs' @{ soDen = 920; ngayDen = $nay; soKyHieu = '920/MẬT'; coQuan = 'X'; trichYeu = 'Nội dung mật đã xóa' }).json.id
  [void](Api $ad DELETE "/api/docs/$idx"); [void](Api $ad DELETE "/api/docs/$($idx)?tep=xoa")
  foreach ($x in "$idx", "$idx/lich-su", "$idx/y-kien") { Check ((Api $nc GET "/api/docs/$x").code -eq 404) "cán bộ mở văn bản đã xóa vĩnh viễn ($($x -replace '^\d+', 'mã')) -> 404" }
  $r = Api $vt POST '/api/docs' @{ soDen = 921; ngayDen = $nay; soKyHieu = '921/T'; coQuan = 'X'; trichYeu = 'Văn bản mới'; nguoiXL = 'Người Nghe Chuông Mới, người nghe chuông mới ,, Không Được Giao' }
  $idm = $r.json.id
  Check (-not (@((Api $nc GET "/api/docs/$idm/lich-su").json) | Where-Object { $_.detail -like '*920/MẬT*' })) 'văn bản mới không hiện lịch sử của văn bản đã xóa vĩnh viễn'
  Check ($r.json.nguoiXL -ceq 'Người Nghe Chuông Mới, Không Được Giao') "tên người xử lý lặp lại / để trống được bỏ ($($r.json.nguoiXL))"
  [void](Api $ad POST '/api/users' @{ username = 'tst_dunglai_1'; fullname = 'Người Cũ'; password = $pw; role = 'canbo' })
  $dl = Phien; [void](Api $dl POST '/api/login' @{ username = 'tst_dunglai_1'; password = $pw })
  [void](Api $vt PUT "/api/docs/$idm" @{ nguoiXL = 'Người Cũ' })
  $tepCu = (Invoke-WebRequest "$B/api/docs/$idm/files?name=cua-nguoi-cu.txt" -Method POST -WebSession $dl -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing).Content | ConvertFrom-Json
  [void](Api $ad DELETE "/api/users/$((@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_dunglai_1' }).id)")
  Start-Sleep -Milliseconds 1100
  [void](Api $ad POST '/api/users' @{ username = 'tst_dunglai_1'; fullname = 'Người Mới Vào'; password = $pw; role = 'canbo' })
  [void](Api $vt PUT "/api/docs/$idm" @{ nguoiXL = 'Người Mới Vào' })
  $dl = Phien; [void](Api $dl POST '/api/login' @{ username = 'tst_dunglai_1'; password = $pw })
  Check ((Api $dl DELETE "/api/files/$($tepCu.id)").code -eq 403) 'tài khoản mới trùng tên đăng nhập không xóa được tệp của người cũ'
  $ls = @((Api $vt GET "/api/docs/$idm/lich-su").json) | Where-Object { $_.action -eq 'Đính kèm' }
  Check ($ls.fullname -ne 'Người Mới Vào') "lịch sử không ghi việc của người cũ cho người mới ($($ls.fullname))"

  Nhom 'Tệp đính kèm: tên dài, tệp đang bị khóa'
  $ten = ('Báo cáo kết quả thực hiện ' * 6) + '.pdf'
  $r = (Invoke-WebRequest "$B/api/docs/$idm/files?name=$([uri]::EscapeDataString($ten))" -Method POST -WebSession $vt -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing).Content | ConvertFrom-Json
  $td = Get-ChildItem (Join-Path $tmp 'data\files') -Recurse -File | Sort-Object LastWriteTime | Select-Object -Last 1
  Check ($td.Name.Length -le 104 -and $td.Name -like '*.pdf') "tên tệp dài: tên lưu trên đĩa ngắn lại, giữ phần mở rộng ($($td.Name.Length) ký tự)"
  $khoa = [IO.File]::Open($td.FullName, 'Open', 'Read', 'None')
  $fid = $r.id; $r = $null; try { $r = Api $vt GET "/api/files/$fid" } catch {} finally { $khoa.Close() }
  Check ($r.code -eq 500 -and $r.json.error -like '*đang bị phần mềm khác giữ*' -and $r.json.error -notlike '*:\*') "tệp đang bị phần mềm khác giữ: báo lỗi tiếng Việt, không lộ đường dẫn ($($r.json.error))"
  # Phần mềm diệt virus xóa tệp trong data\files
  $tep = [IO.File]::ReadAllBytes($td.FullName); Remove-Item -LiteralPath $td.FullName
  $r = Api $vt GET "/api/files/$fid"; Check ($r.code -eq 404 -and $r.json.error -like '*không còn trên máy chủ*') 'tệp bị xóa khỏi máy chủ: nói rõ và báo quản trị viên'
  Check ((Api $ad GET '/api/backups').json.tep.thieu -eq 1) 'bảng Sao lưu: đếm tệp bị thiếu'
  [void](Api $ad POST '/api/backup'); Check ("$((Api $ad GET '/api/me').json.canhBao)" -like '*1 tệp đính kèm không còn*') 'Trang chính: cảnh báo quản trị viên có tệp bị thiếu'
  [void](New-Item -ItemType Directory -Force $td.DirectoryName); [IO.File]::WriteAllBytes($td.FullName, $tep)
  Check ((Api $ad GET '/api/backups').json.tep.thieu -eq 0 -and "$((Api $ad GET '/api/me').json.canhBao)" -notlike '*không còn*') 'chép tệp về: hết cảnh báo'
  # Tệp gốc bị sửa ngay trên đĩa (Mở đường dẫn rồi sửa, mã độc, ổ đĩa lỗi): sao lưu không được làm mất bản trước đó
  $sao = Join-Path $tmp ('data\backup\Tep_dinh_kem' + $td.FullName.Substring((Join-Path $tmp 'data\files').Length))
  function BanGiu { Get-ChildItem (Split-Path $sao) -File | Where-Object { $_.Name -like "$($td.Name).cu-*" } }
  [void](Api $ad POST '/api/backup'); [IO.File]::WriteAllText($td.FullName, 'bị sửa ngoài phần mềm'); [void](Api $ad POST '/api/backup')
  $giu = @(BanGiu)
  Check ([IO.File]::ReadAllText($sao) -eq 'bị sửa ngoài phần mềm' -and $giu.Count -eq 1 -and [IO.File]::ReadAllText($giu[0].FullName) -eq 'abc') 'tệp gốc bị sửa: bản sao lưu trước đó vẫn còn'
  # USB (FAT, exFAT) ghi giờ tệp thô hơn ổ cứng: bản sao cũ hơn chưa tới 2 giây vẫn là một tệp, không chép lại mỗi giờ
  (Get-Item -LiteralPath $sao).LastWriteTimeUtc = (Get-Item -LiteralPath $td.FullName).LastWriteTimeUtc.AddSeconds(-1.5); [void](Api $ad POST '/api/backup')
  Check (@(BanGiu).Count -eq 1) 'giờ tệp lệch dưới 2 giây: không chép lại, không sinh thêm bản giữ'
  # Chỉ đổi giờ (chép dữ liệu sang máy khác bằng công cụ không giữ giờ tệp), nội dung y nguyên: không chép lại, không giữ thêm bản
  (Get-Item -LiteralPath $td.FullName).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddMinutes(5); [void](Api $ad POST '/api/backup')
  Check (@(BanGiu).Count -eq 1 -and (Get-Item -LiteralPath $sao).LastWriteTimeUtc -eq (Get-Item -LiteralPath $td.FullName).LastWriteTimeUtc) 'tệp chỉ đổi giờ, nội dung y nguyên: không sinh thêm bản giữ'
  # Cùng dung lượng nhưng nội dung khác: vẫn phải chép và giữ bản trước
  Start-Sleep -Milliseconds 1100; [IO.File]::WriteAllText($td.FullName, 'BỊ sửa ngoài phần mềm'); (Get-Item -LiteralPath $td.FullName).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddMinutes(10); [void](Api $ad POST '/api/backup')
  Check ([IO.File]::ReadAllText($sao) -ceq 'BỊ sửa ngoài phần mềm' -and @(BanGiu).Count -eq 2) 'cùng dung lượng, khác nội dung: vẫn sao lưu và giữ bản trước'
  # Không sao lưu được CSDL (tệp đếm số bị khóa ghi): tệp đính kèm mới vẫn phải được chép vào nơi sao lưu
  $stt = Get-Item (Join-Path $tmp 'data\backup\so_thu_tu.txt'); $stt.IsReadOnly = $true
  [void](Tai $ad 'khi-sao-luu-loi.pdf'); $ma = (Api $ad POST '/api/backup').code; $stt.IsReadOnly = $false
  Check ($ma -eq 500 -and @(Get-ChildItem (Join-Path $tmp 'data\backup\Tep_dinh_kem') -Recurse -Filter '*khi-sao-luu-loi.pdf').Count -eq 1) "sao lưu CSDL lỗi ($ma): tệp đính kèm mới vẫn được sao lưu"
  [IO.File]::WriteAllBytes($td.FullName, $tep)
  # Đính kèm mà không ghi được nhật ký (ổ đầy đúng lúc đó): không được lưu nửa chừng, nếu không người dùng tải lại sẽ thành hai tệp
  $asm = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)); $tDb = $asm.GetType('Db')
  $db = [Activator]::CreateInstance($tDb, [object[]]@([string](Join-Path $tmp 'data\vanban.db')))
  $sql = { param($c) [void]$tDb.GetMethod('Exec').Invoke($db, @($c, [object[]]@())) }
  $soTep = { @(Get-ChildItem (Join-Path $tmp 'data\files') -Recurse -File).Count; @((Api $vt GET "/api/docs/$idm").json.files).Count }
  $truoc = "$(& $soTep)"; & $sql "CREATE TRIGGER thu_loi BEFORE INSERT ON log WHEN new.action='Đính kèm' BEGIN SELECT RAISE(FAIL, 'thu'); END"
  $ma = $(try { [int](Invoke-WebRequest "$B/api/docs/$idm/files?name=do.txt" -Method POST -WebSession $vt -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing).StatusCode } catch { [int]$_.Exception.Response.StatusCode })
  & $sql 'DROP TRIGGER thu_loi'; $tDb.GetMethod('Close').Invoke($db, @())
  Check ($ma -eq 500 -and "$(& $soTep)" -eq $truoc) "đính kèm lỗi giữa chừng: không để lại tệp ($truoc -> $(& $soTep))"
  # Lỗi hệ thống hay gặp: báo tiếng Việt
  $loiRo = $asm.GetType('App').GetMethod('LoiRo', [Reflection.BindingFlags]'NonPublic,Public,Static')
  $ro = { param($e) if ($loiRo) { $loiRo.Invoke($null, [object[]]@($e.PSObject.BaseObject)) } }
  Check ((& $ro ([Activator]::CreateInstance($asm.GetType('DbError'), [object[]]@(13, 'database or disk is full')))) -like 'Ổ đĩa*đã đầy*' -and
    (& $ro (New-Object IO.IOException 'x', 0x80070070)) -like 'Ổ đĩa*đã đầy*' -and (& $ro (New-Object UnauthorizedAccessException 'C:\x')) -like '*không có quyền*' -and
    $null -eq (& $ro (New-Object Exception 'x'))) 'ổ đĩa đầy, không có quyền ghi: báo lỗi tiếng Việt'

  Nhom 'Dữ liệu lạ: ký tự hỏng, số và ngày vô lý'
  $r = Api $vt POST '/api/docs' @{ soDen = 922; ngayDen = $nay; soKyHieu = '922/T'; coQuan = 'X'; trichYeu = 'T'; nguoiXL = ('Tên hỏng' + [char]0xFFFF) }
  Check ($r.code -eq 200 -and (Api $nc GET '/api/docs').code -eq 200 -and (Api $nc GET '/api/thong-bao').code -eq 200) 'ký tự hỏng trong ô người xử lý: cán bộ vẫn mở được danh sách và chuông'
  foreach ($q in ([char]::ConvertFromUtf32(0x1F600) + 'ab'), ('ab' + [char]0xFFFF)) { Check ((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString($q))").code -eq 200) 'tìm trong tệp với ký tự đặc biệt -> không lỗi' }
  [void](TaiPdf $vt $idp 'bang-ma-hong.pdf' (TaoPdf ('Dòng chữ cạnh ký tự hỏng ' + [char]0xFFFF)))
  $kq = @(); for ($i = 0; $i -lt 20 -and -not $kq.Count; $i++) { $kq = @((Api $vt GET "/api/docs/tim-tep?q=$([uri]::EscapeDataString('cạnh ký tự hỏng'))").json); Start-Sleep -Milliseconds 250 }
  Check ($kq.Count -eq 1) 'PDF có một ký tự hỏng trong bảng mã: vẫn đọc được phần chữ còn lại'
  Check ((Api $vt POST '/api/docs' @{ soDen = '9223372036854775807'; ngayDen = $nay; soKyHieu = 'a'; coQuan = 'X'; trichYeu = 'T' }).code -eq 400) 'số đến quá lớn -> 400'
  Check ((Api $vt GET "/api/docs/next?nam=$($nay.Substring(0,4))").code -eq 200) 'vẫn lấy được số đến tiếp theo'
  Check ((Api $cb GET '/api/docs/next?nam=2026').code -eq 403) 'cán bộ lấy số đến tiếp theo -> 403 (không vào sổ được)'
  foreach ($n in '0202-12-01', '9999-12-31') { Check ((Api $vt POST '/api/docs' @{ soDen = 923; ngayDen = $n; soKyHieu = 'a'; coQuan = 'X'; trichYeu = 'T' }).code -eq 400) "ngày nhận $n -> 400" }
  Check ((Api $vt PUT "/api/docs/$idm" @{ hanXL = '0026-12-31' }).code -eq 400) 'hạn xử lý năm 0026 -> 400'

  Nhom 'Ngày chuyển, số văn bản trả lời'
  $dong = { param($id) @((Api $vt GET '/api/docs').json) | Where-Object { $_.id -eq $id } }
  $idn = (Api $vt POST '/api/docs' @{ soDen = 930; ngayDen = $nay; soKyHieu = '930/T'; coQuan = 'X'; trichYeu = 'Thử ngày chuyển' }).json.id
  Check (-not (& $dong $idn).ngayChuyen) 'chưa giao ai: chưa có ngày chuyển'
  [void](Api $vt PUT "/api/docs/$idn" @{ nguoiXL = 'Cán Bộ Thử' }); $nc1 = (& $dong $idn).ngayChuyen
  Check ("$nc1" -like "$nay *") "giao xong: có ngày chuyển ($nc1)"
  Start-Sleep -Milliseconds 1100; [void](Api $vt PUT "/api/docs/$idn" @{ nguoiXL = 'Cán Bộ Thử, Không Được Giao' })
  Check ((& $dong $idn).ngayChuyen -eq $nc1) 'giao thêm người: ngày chuyển vẫn là lần chuyển đầu'
  [void](Api $vt PUT "/api/docs/$idn" @{ nguoiXL = 'Không Được Giao' })
  Check ("$((& $dong $idn).ngayChuyen)" -gt $nc1) 'đổi hẳn sang người khác: ngày chuyển theo người đang giữ văn bản'
  $r = Api $kg PUT "/api/docs/$idn" @{ soTraLoi = '15/CV-MNT' }
  Check ($r.code -eq 200 -and $r.json.soTraLoi -eq '15/CV-MNT') 'cán bộ được giao ghi số, ký hiệu văn bản trả lời'
  Check (@((Api $vt GET "/api/docs/$idn/lich-su").json | Where-Object { $_.detail -like '*Số, ký hiệu văn bản trả lời: * 15/CV-MNT*' }).Count -eq 1) 'lịch sử thay đổi ghi số văn bản trả lời'

  Nhom 'Tệp của văn bản mật: cảnh báo, người đính kèm xác nhận'
  $r = Api $vt GET '/api/kiem-tra-internet'
  Check ($r.code -eq 200 -and $r.json.mayChu -in 'co', 'khong', 'khongRo' -and $r.json.tren -eq $true) "kiểm tra Internet của máy chủ ($($r.json.mayChu)), biết đang ngồi tại máy chủ"
  Check ((Api $an GET '/api/kiem-tra-internet').code -eq 401) 'chưa đăng nhập -> 401'
  function TaiMat($docId, $them) {
    try { return [int](Invoke-WebRequest "$B/api/docs/$docId/files?name=mat.txt$them" -Method POST -WebSession $vt -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing).StatusCode }
    catch { $script:loiMat = $_.ErrorDetails.Message; return [int]$_.Exception.Response.StatusCode }
  }
  $idmat = (Api $vt POST '/api/docs' @{ soDen = 931; ngayDen = $nay; soKyHieu = '931/T'; coQuan = 'X'; trichYeu = 'Thử độ mật'; doMat = 'Tối mật' }).json.id
  Check ((TaiMat $idmat '') -eq 409 -and $loiMat -like '*Tối mật*' -and @((Api $vt GET "/api/docs/$idmat").json.files).Count -eq 0) 'đính kèm vào văn bản mật khi chưa xác nhận cảnh báo -> 409, không lưu tệp'
  Check ((TaiMat $idmat '&xacNhan=1') -eq 200) 'người đính kèm đã xác nhận: vẫn đính kèm được'
  Check (@((Api $vt GET "/api/docs/$idmat/lich-su").json | Where-Object { $_.action -eq 'Đính kèm' -and $_.detail -like '*Tối mật*đã xác nhận cảnh báo*' }).Count -eq 1) 'nhật ký ghi độ mật và việc xác nhận'
  $idth = (Api $vt POST '/api/docs' @{ soDen = 932; ngayDen = $nay; soKyHieu = '932/T'; coQuan = 'X'; trichYeu = 'Nâng độ mật'; doMat = 'Thường' }).json.id
  Check ((Api $vt PUT "/api/docs/$idth" @{ doMat = 'Mật' }).code -eq 200) 'chưa có tệp: nâng độ mật không cần xác nhận'
  [void](Api $vt PUT "/api/docs/$idth" @{ doMat = 'Thường' })
  Check ((TaiMat $idth '') -eq 200) 'văn bản thường: đính kèm như cũ, không hỏi'
  Check ((Api $vt PUT "/api/docs/$idth" @{ doMat = 'Mật' }).code -eq 409 -and (Api $vt GET "/api/docs/$idth").json.doMat -eq 'Thường') 'đã có tệp: nâng lên Mật khi chưa xác nhận -> 409'
  Check ((Api $vt PUT "/api/docs/$idth" @{ doMat = 'Mật'; _xacNhanMat = $true }).code -eq 200) 'đã xác nhận: nâng được độ mật'

  Nhom 'Nhắc báo cáo định kỳ'
  $tApp = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('App'); $mHan = $tApp.GetMethod('HanBaoCao', [Reflection.BindingFlags]'NonPublic,Public,Static')
  $hbc = { param($l, $v, $n) if ($mHan) { @($mHan.Invoke($null, [object[]]@([string]$l, [string]$v, [datetime]$n)) | ForEach-Object { $_.ToString('yyyy-MM-dd') }) -join ' ' } }
  foreach ($x in @('bcThang', '31', '2027-02-10', '2027-01-31 2027-02-28'), @('bcThang', '25', '2026-12-25', '2026-11-25 2026-12-25'), @('bcQuy', '15/3', '2026-12-25', '2026-12-15 2027-03-15'),
    @('bc6Thang', '10/1', '2026-12-25', '2026-07-10 2027-01-10'), @('bcNam', '29/2', '2027-01-05', '2026-02-28 2027-02-28')) {
    $kq = & $hbc $x[0] $x[1] $x[2]; Check ($kq -eq $x[3]) "hạn trước và hạn tới của $($x[0]) ngày $($x[1]), tính tại $($x[2]) ($kq)"
  }
  $toi = (Get-Date).AddDays(2); $qua = (Get-Date).AddDays(-1); $xa = (Get-Date).AddDays(12)
  $bcMau = @{ ngayDen = $nay; coQuan = 'X'; trichYeu = 'Báo cáo định kỳ'; loai = 'Báo cáo'; nguoiXL = 'Cán Bộ Thử' }
  $idb = (Api $vt POST '/api/docs' ($bcMau + @{ soDen = 945; soKyHieu = '945/T'; bcThang = 'Trước ngày 15'; nhacThang = "$($toi.Day)" })).json.id
  $r = & $dong $idb
  Check (@($r.baoCao).Count -eq 1 -and $r.baoCao[0].loai -eq 'bcThang' -and $r.baoCao[0].han -eq $toi.ToString('yyyy-MM-dd') -and -not $r.baoCao[0].tre -and $r.bcThang -eq 'Trước ngày 15') 'còn 2 ngày tới hạn báo cáo tháng: có nhắc, ô chữ cũ giữ nguyên'
  Check (@((Api $cb GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'baoCao' -and $_.docId -eq $idb }).Count -eq 1) 'chuông: người được giao được nhắc'
  Check ((Api $kg POST "/api/docs/$idb/bao-cao" @{ loai = 'bcThang'; han = $r.baoCao[0].han }).code -eq 403) 'người không được giao báo đã nộp -> 403'
  Check ((Api $cb POST "/api/docs/$idb/bao-cao" @{ loai = 'bcThang'; han = '2020-01-01' }).code -eq 400) 'báo đã nộp cho kỳ không có -> 400'
  Check ((Api $cb POST "/api/docs/$idb/bao-cao" @{ loai = 'bcThang'; han = $r.baoCao[0].han }).code -eq 200 -and @((& $dong $idb).baoCao).Count -eq 0) 'báo đã nộp: hết nhắc kỳ này'
  Check (@((Api $cb GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq 'baoCao' -and $_.docId -eq $idb }).Count -eq 0) 'báo đã nộp: chuông hết nhắc'
  [void](Api $vt PUT "/api/docs/$idb" @{ nhacThang = "$($xa.Day)" })
  Check (@((& $dong $idb).baoCao).Count -eq 0) 'còn 12 ngày: chưa nhắc'
  $bcMau.ngayDen = (Get-Date).AddDays(-3).ToString('yyyy-MM-dd')
  $idb2 = (Api $vt POST '/api/docs' ($bcMau + @{ soDen = 946; soKyHieu = '946/T'; nhacThang = "$($qua.Day)"; trangThai = 'Đã xử lý' })).json.id
  Check (@((& $dong $idb2).baoCao | Where-Object { $_.tre }).Count -eq 1) 'qua hạn 1 ngày chưa nộp: báo trễ, kể cả khi văn bản đã xử lý'
  foreach ($x in @('nhacThang', '32'), @('nhacQuy', '15/4'), @('nhacQuy', '15'), @('nhacNam', '31/13'), @('nhac6Thang', 'abc')) { Check ((Api $vt PUT "/api/docs/$idb" @{ $x[0] = $x[1] }).code -eq 400) "$($x[0]) = $($x[1]) -> 400" }
  $r = Api $vt PUT "/api/docs/$idb" @{ loai = 'Công văn' }; Check (-not $r.json.nhacThang) 'đổi sang loại khác Báo cáo: bỏ ngày nhắc'

  Nhom 'Danh mục hồ sơ'
  Check ((Api $cb POST '/api/ho-so' @{ so = '01/TH-2026'; tieuDe = 'Hồ sơ tổng hợp' }).code -eq 403) 'cán bộ thêm hồ sơ -> 403'
  Check ((Api $vt POST '/api/ho-so' @{ so = '01/TH-2026' }).code -eq 400) 'thiếu tiêu đề hồ sơ -> 400'
  $r = Api $vt POST '/api/ho-so' @{ so = ' 01/TH-2026 '; tieuDe = 'Hồ sơ tổng hợp'; thoiHan = '10 năm'; nguoiLap = 'Văn Thư Thử' }
  $hs = @($r.json)[0]; Check ($r.code -eq 200 -and $hs.so -eq '01/TH-2026' -and $hs.thoiHan -eq '10 năm') 'văn thư thêm hồ sơ'
  Check ((Api $vt POST '/api/ho-so' @{ so = '01/th-2026'; tieuDe = 'Trùng' }).code -eq 409) 'trùng số hồ sơ (khác hoa thường) -> 409'
  Check (@((Api $cb GET '/api/ho-so').json).Count -eq 1 -and (Api $an GET '/api/ho-so').code -eq 401) 'mọi tài khoản xem được danh mục để chọn; chưa đăng nhập -> 401'
  [void](Api $vt PUT "/api/docs/$idn" @{ hoSo = '01/TH-2026' })
  Check ((Api $vt PUT "/api/ho-so/$($hs.id)" @{ so = '02/TH-2026'; tieuDe = 'Hồ sơ đổi số' }).code -eq 200 -and (Api $vt GET "/api/docs/$idn").json.hoSo -eq '02/TH-2026') 'đổi số hồ sơ: văn bản trong hồ sơ đổi theo'
  Check ((Api $vt PUT '/api/ho-so/99999' @{ so = 'x'; tieuDe = 'y' }).code -eq 404 -and (Api $cb DELETE "/api/ho-so/$($hs.id)").code -eq 403) 'sửa hồ sơ không có -> 404; cán bộ xóa -> 403'
  Check ((Api $vt DELETE "/api/ho-so/$($hs.id)").code -eq 200 -and @((Api $vt GET '/api/ho-so').json).Count -eq 0 -and (Api $vt GET "/api/docs/$idn").json.hoSo -eq '02/TH-2026') 'xóa khỏi danh mục: văn bản giữ nguyên số hồ sơ'

  function SuaCsdl($c) { $x = [Activator]::CreateInstance($tDb, [object[]]@([string](Join-Path $tmp 'data\vanban.db'))); [void]$tDb.GetMethod('Exec').Invoke($x, @($c, [object[]]@())); [void]$tDb.GetMethod('Close').Invoke($x, @()) }
  Nhom 'Lãnh đạo: trình, cho ý kiến, gia hạn'
  $khacCb = (Api $vt POST '/api/docs' @{ soDen = 950; ngayDen = $nay; soKyHieu = '950/T'; coQuan = 'X'; trichYeu = 'Vào sổ trước khi có lãnh đạo'; hanXL = $han1 }).json
  Check (-not $khacCb.trinhLuc) 'chưa có tài khoản lãnh đạo: vào sổ như cũ, không trình'
  Check ((Api $vt POST "/api/docs/$($khacCb.id)/trinh").code -eq 400) 'chưa có lãnh đạo: trình -> 400'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_lanhdao_1'; fullname = 'Lãnh Đạo Thử'; password = $pw; role = 'lanhdao' }).code -eq 200) 'tạo tài khoản lãnh đạo'
  $ldId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_lanhdao_1' }).id
  $ld = Phien; [void](Api $ld POST '/api/login' @{ username = 'tst_lanhdao_1'; password = $pw })
  function Chuong($sess, $loai, $docId) { @((Api $sess GET '/api/thong-bao').json.ds | Where-Object { $_.loai -eq $loai -and $_.docId -eq $docId }).Count }
  Check (@((Api $ld GET '/api/docs').json).Count -eq @((Api $vt GET '/api/docs').json).Count) 'lãnh đạo xem toàn bộ sổ'
  foreach ($x in @('GET', '/api/users'), @('GET', '/api/log'), @('POST', '/api/backup'), @('POST', '/api/docs'), @('DELETE', "/api/docs/$idn"), @('GET', '/api/thung-rac'), @('POST', '/api/ho-so')) { Check ((Api $ld $x[0] $x[1]).code -eq 403) "lãnh đạo $($x[0]) $($x[1] -replace '\d+$', 'mã') -> 403" }
  $dl2 = @{ soDen = 951; ngayDen = $nay; soKyHieu = '951/T'; coQuan = 'X'; trichYeu = 'Văn bản trình' }
  $r = Api $vt POST '/api/docs' ($dl2 + @{ nguoiXL = 'Cán Bộ Thử' }); Check ($r.code -eq 403 -and $r.json.error -like '*trình lãnh đạo*') 'có lãnh đạo: vào sổ kèm người xử lý -> 403, phải trình trước'
  $r = Api $vt POST '/api/docs' ($dl2 + @{ hanXL = $han1; nguoiXL = '' }); $idl = $r.json.id
  Check ($r.code -eq 200 -and $r.json.trinhLuc -and -not $r.json.ykLuc) 'vào sổ xong tự trình lãnh đạo'
  Check ((Chuong $ld 'trinh' $idl) -eq 1) 'chuông: lãnh đạo được báo văn bản trình'
  foreach ($x in @('nguoiXL', 'Cán Bộ Thử'), @('yKien', 'Tự ghi'), @('trangThai', 'Đã xử lý')) { Check ((Api $vt PUT "/api/docs/$idl" @{ $x[0] = $x[1] }).code -eq 403 -and (Api $ad PUT "/api/docs/$idl" @{ $x[0] = $x[1] }).code -eq 403) "đang chờ ý kiến: văn thư, quản trị viên sửa $($x[0]) -> 403" }
  Check ((Api $vt PUT "/api/docs/$idl" @{ ghiChu = 'sửa ghi chú'; nguoiXL = ''; yKien = ''; trangThai = 'Chờ xử lý' }).code -eq 200) 'đang chờ ý kiến: văn thư sửa mục khác vẫn được'
  Check ((Api $ld PUT "/api/docs/$idl" @{ hanXL = $han2 }).code -eq 400) 'lãnh đạo chưa ghi ý kiến, chưa chọn người xử lý -> 400'
  Start-Sleep -Milliseconds 1100
  $r = Api $ld PUT "/api/docs/$idl" @{ yKien = 'Giao Cán Bộ Thử chủ trì'; nguoiXL = 'Cán Bộ Thử'; hanXL = $han1; trichYeu = 'Lãnh đạo không sửa mục này' }
  Check ($r.code -eq 200 -and $r.json.ykLuc -and $r.json.ykBoiTen -eq 'Lãnh Đạo Thử' -and $r.json.trichYeu -eq 'Văn bản trình') 'lãnh đạo cho ý kiến, giao người xử lý; không sửa phần đăng ký của văn thư'
  Check ((Chuong $cb 'giao' $idl) -eq 1 -and (Chuong $vt 'chiDao' $idl) -eq 1 -and (Chuong $ld 'trinh' $idl) -eq 0) 'chuông: người được giao, văn thư được báo; lãnh đạo hết nhắc'
  Check ((Api $vt PUT "/api/docs/$idl" @{ yKien = 'Sửa ý kiến' }).code -eq 403) 'văn thư sửa ý kiến lãnh đạo đã ghi -> 403'
  Check ((Api $cb PUT "/api/docs/$idl" @{ hanXL = $han2 }).code -eq 403 -and (Api $cb PUT "/api/docs/$idl" @{ yKien = 'x' }).code -eq 403) 'cán bộ tự đổi hạn, sửa ý kiến chỉ đạo -> 403'
  Check ((Api $cb PUT "/api/docs/$idl" @{ trangThai = 'Đang xử lý'; hanXL = $han1 }).code -eq 200) 'cán bộ cập nhật trạng thái vẫn được'
  Check ((Api $vt POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han2; lyDo = 'x' }).code -eq 403) 'văn thư xin gia hạn -> 403 (sửa hạn trực tiếp)'
  Check ((Api $cb POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $nay; lyDo = 'x' }).code -eq 400 -and (Api $cb POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han2 }).code -eq 400) 'xin gia hạn: hạn không sau hạn hiện tại, thiếu lý do -> 400'
  $r = Api $cb POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han2; lyDo = 'Chờ số liệu' }; $xin = @($r.json.xinGiaHan)[-1]
  Check ($r.code -eq 200 -and $r.json.hanXL -eq $han1 -and $xin.hanMoi -eq $han2 -and -not $xin.duyetLuc) 'cán bộ xin gia hạn: hạn chưa đổi, chờ duyệt'
  Check ((Api $cb POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han2; lyDo = 'lần nữa' }).code -eq 409) 'đang có đề nghị chờ duyệt -> 409'
  Check ((Chuong $ld 'xinHan' $idl) -eq 1 -and (Chuong $vt 'xinHan' $idl) -eq 1) 'chuông: lãnh đạo, văn thư được báo đề nghị gia hạn'
  Check ((Api $cb POST "/api/docs/$idl/duyet-gia-han" @{ id = $xin.id; dongY = $true }).code -eq 403) 'cán bộ tự duyệt -> 403'
  Start-Sleep -Milliseconds 1100
  $r = Api $ld POST "/api/docs/$idl/duyet-gia-han" @{ id = $xin.id; dongY = $true }
  Check ($r.code -eq 200 -and $r.json.hanXL -eq $han2 -and @($r.json.giaHan)[-1].lyDo -like 'Chờ số liệu*Cán Bộ Thử*' -and (Chuong $cb 'kqHan' $idl) -eq 1 -and (Chuong $cb 'giaHan' $idl) -eq 0) 'lãnh đạo đồng ý: đổi hạn, ghi lịch sử gia hạn, báo người xin'
  Check ((Api $ld POST "/api/docs/$idl/duyet-gia-han" @{ id = $xin.id; dongY = $true }).code -eq 409) 'duyệt lần hai -> 409'
  $han3 = (Get-Date).AddDays(30).ToString('yyyy-MM-dd'); $xin = @((Api $cb POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han3; lyDo = 'Thêm' }).json.xinGiaHan)[-1]
  $r = Api $vt POST "/api/docs/$idl/duyet-gia-han" @{ id = $xin.id; dongY = $false; lyDo = 'Đã gia hạn một lần' }
  Check ($r.code -eq 200 -and $r.json.hanXL -eq $han2 -and @($r.json.xinGiaHan)[-1].lyDoDuyet -eq 'Đã gia hạn một lần') 'văn thư không đồng ý: giữ hạn, ghi lý do'
  # Đề nghị gia hạn không còn hợp lệ thì tự đóng
  function DangCho($docId) { @((Api $vt GET "/api/docs/$docId").json.xinGiaHan | Where-Object { $_ -and -not $_.duyetLuc }).Count }
  function XinHan($sess, $han) { Api $sess POST "/api/docs/$idl/xin-gia-han" @{ hanMoi = $han; lyDo = 'Thử' } }
  $han4 = (Get-Date).AddDays(40).ToString('yyyy-MM-dd'); $xin = @((XinHan $cb $han3).json.xinGiaHan)[-1]
  [void](Api $ld PUT "/api/docs/$idl" @{ hanXL = $han4 })
  Check ((Api $vt POST "/api/docs/$idl/duyet-gia-han" @{ id = $xin.id; dongY = $true }).code -eq 409 -and (Api $vt GET "/api/docs/$idl").json.hanXL -eq $han4) 'lãnh đạo đã đặt hạn dài hơn: đồng ý đề nghị cũ không kéo hạn về'
  Check ((DangCho $idl) -eq 0) 'hạn mới đã đủ dài: đề nghị tự đóng'
  [void](Api $ld PUT "/api/docs/$idl" @{ hanXL = '' }); $hq = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
  Check ((XinHan $cb '0001-01-01').code -eq 400 -and (XinHan $cb $hq).code -eq 400 -and (DangCho $idl) -eq 0) 'văn bản chưa có hạn: xin hạn trong quá khứ -> 400'
  Check ((XinHan $cb $nay).code -eq 200 -and (DangCho $idl) -eq 1) 'xin hạn từ hôm nay trở đi: được'
  $cu40 = (Get-Date).AddDays(-40).ToString('yyyy-MM-dd HH:mm:ss'); SuaCsdl "UPDATE xin_gia_han SET at='$cu40' WHERE docId=$idl AND duyetLuc IS NULL"
  $x = (Api $ld GET '/api/thong-bao').json; Check (@(@($x.ds) + @($x.cu) | Where-Object { $_.loai -eq 'xinHan' -and $_.docId -eq $idl }).Count -eq 1) 'đề nghị chờ quá 30 ngày: vẫn còn trong chuông'
  $phTen = (Api $ph GET '/api/me').json.user.fullname; $r = Api $vt PUT "/api/docs/$idl" @{ nguoiXL = $phTen }
  Check ($r.code -eq 200 -and (DangCho $idl) -eq 0 -and @((Api $vt GET "/api/docs/$idl/lich-su").json)[0].detail -like '*gia hạn*Cán Bộ Thử*') 'người xin không còn được giao: đề nghị tự đóng, có ghi lịch sử'
  Check ((XinHan $ph $han2).code -eq 200) 'người mới được giao xin gia hạn được'
  Check ((Api $vt PUT "/api/docs/$idl" @{ trangThai = 'Đã xử lý' }).code -eq 200 -and (DangCho $idl) -eq 0) 'văn bản đã xử lý xong: đề nghị tự đóng'
  [void](Api $vt PUT "/api/docs/$idl" @{ trangThai = 'Đang xử lý'; hanXL = $han2 })
  [void](Api $ad POST '/api/users' @{ username = 'tst_xinhan_1'; fullname = 'Người Xin Rồi Nghỉ'; password = $pw; role = 'canbo' })
  [void](Api $vt PUT "/api/docs/$idl" @{ nguoiXL = 'Cán Bộ Thử, Người Xin Rồi Nghỉ' }); $xh = Phien; [void](Api $xh POST '/api/login' @{ username = 'tst_xinhan_1'; password = $pw }); [void](XinHan $xh $han3)
  $truoc = DangCho $idl; [void](Api $ad DELETE "/api/users/$((@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_xinhan_1' }).id)")
  Check ($truoc -eq 1 -and (DangCho $idl) -eq 0) 'xóa tài khoản người xin: đề nghị tự đóng'
  [void](Api $vt PUT "/api/docs/$idl" @{ nguoiXL = 'Cán Bộ Thử' })
  Check ((Api $cb POST "/api/docs/$idl/trinh").code -eq 403) 'cán bộ trình -> 403'
  $r = Api $vt POST "/api/docs/$idl/trinh"; Check ($r.code -eq 200 -and -not $r.json.ykLuc -and $r.json.nguoiXL -eq 'Cán Bộ Thử') 'văn thư trình lại: chờ ý kiến, người đang xử lý vẫn giữ văn bản'
  Check ((Api $vt POST "/api/docs/$idl/trinh").code -eq 409) 'đang chờ ý kiến mà trình nữa -> 409'
  Check ((Api $vt PUT "/api/docs/$idl" @{ trangThai = 'Đã xử lý' }).json.error -like '*đang chờ lãnh đạo cho ý kiến*') 'đã trình rồi: thông báo khóa ô nói đang chờ ý kiến, không bảo trình lại'
  Check ([bool](Api $ld PUT "/api/docs/$idl" @{ yKien = 'Giao Cán Bộ Thử chủ trì' }).json.ykLuc) 'lãnh đạo giữ nguyên ý kiến cũ: vẫn tính là đã cho ý kiến'
  Check ((Api $vt PUT "/api/docs/$($khacCb.id)" @{ nguoiXL = 'Cán Bộ Thử' }).code -eq 200) 'văn bản vào sổ trước khi có lãnh đạo: văn thư giao như cũ'
  [void](Api $ad PUT "/api/users/$ldId" @{ username = 'tst_lanhdao_2' })
  Check ((Api $vt GET "/api/docs/$idl").json.ykBoiTen -eq 'Lãnh Đạo Thử') 'đổi tên đăng nhập lãnh đạo: vẫn hiện đúng người cho ý kiến'
  $idc2 = (Api $vt POST '/api/docs' @{ soDen = 952; ngayDen = $nay; soKyHieu = '952/T'; coQuan = 'X'; trichYeu = 'Đang trình thì khóa lãnh đạo' }).json.id
  [void](Api $ad PUT "/api/users/$ldId" @{ active = $false })
  Check ((Api $vt PUT "/api/docs/$idc2" @{ nguoiXL = 'Cán Bộ Thử'; yKien = 'Như hiện tại' }).code -eq 200 -and (Api $cb PUT "/api/docs/$idc2" @{ hanXL = $han2 }).code -eq 200) 'không còn lãnh đạo đang hoạt động: mọi thao tác như cũ, văn bản đang trình không bị kẹt'
  $idc3 = (Api $vt POST '/api/docs' @{ soDen = 953; ngayDen = $nay; soKyHieu = '953/T'; coQuan = 'X'; trichYeu = 'Chưa ai giao' }).json.id; SuaCsdl "UPDATE docs SET trinhLuc='$nay 00:00:00' WHERE id=$idc3"
  [void](Api $ad PUT "/api/users/$ldId" @{ active = $true })
  $r = Api $vt PUT "/api/docs/$idc2" @{ trangThai = 'Đang xử lý' }
  Check ($r.code -eq 200 -and -not $r.json.trinhLuc) 'mở lại tài khoản lãnh đạo: văn bản đã giao trong lúc không có lãnh đạo không quay về chờ ý kiến'
  Check ((Api $vt PUT "/api/docs/$idc3" @{ nguoiXL = 'Cán Bộ Thử' }).code -eq 403) 'mở lại tài khoản lãnh đạo: văn bản chưa ai giao vẫn chờ ý kiến'
  [void](Api $ad DELETE "/api/users/$ldId")
  Check ((Api $vt GET "/api/docs/$idl").json.ykBoiTen -eq 'Lãnh Đạo Thử (đã xóa tài khoản)') 'xóa tài khoản lãnh đạo: ý kiến ghi "(đã xóa tài khoản)"'

  Nhom 'Ghi dữ liệu và nhật ký: cùng có hoặc cùng không'
  $gd = (Api $vt POST '/api/docs' @{ soDen = 960; ngayDen = $nay; soKyHieu = '960/T'; coQuan = 'X'; trichYeu = 'Thử nhật ký'; nguoiXL = "Cán Bộ Thử, $phTen" }).json.id
  $xoa = (Api $vt POST '/api/docs' @{ soDen = 961; ngayDen = $nay; soKyHieu = '961/T'; coQuan = 'X'; trichYeu = 'Thử thùng rác' }).json.id; [void](Api $ad DELETE "/api/docs/$xoa")
  $yk = @((Api $vt POST "/api/docs/$gd/y-kien" @{ noiDung = 'giữ lại' }).json)[-1].id
  SuaCsdl "CREATE TRIGGER thu_loi BEFORE INSERT ON log WHEN new.action IN ('Thêm ý kiến','Xóa ý kiến','Báo xong phần phối hợp','Chuyển vào thùng rác','Khôi phục từ thùng rác','Đổi mật khẩu','Tạo tài khoản') BEGIN SELECT RAISE(FAIL, 'thu'); END"
  $ma = @((Api $vt POST "/api/docs/$gd/y-kien" @{ noiDung = 'hỏng' }), (Api $vt DELETE "/api/y-kien/$yk"), (Api $ph POST "/api/docs/$gd/phoi-hop" @{ xong = $true }), (Api $ad DELETE "/api/docs/$gd"), (Api $ad POST "/api/docs/$xoa/khoi-phuc"),
    (Api $cb POST '/api/password' @{ old = $pw; new = 'KhongDoi@1' }), (Api $ad POST '/api/users' @{ username = 'tst_hong_1'; fullname = 'Tạo Hỏng'; password = $pw; role = 'canbo' }) | ForEach-Object { $_.code })
  SuaCsdl 'DROP TRIGGER thu_loi'
  $dg = Api $vt GET "/api/docs/$gd"; $dsYk = @((Api $vt GET "/api/docs/$gd/y-kien").json)
  Check ("$ma" -eq '500 500 500 500 500 500 500') "không ghi được nhật ký -> 500 ($ma)"
  Check ($dsYk.Count -eq 1 -and $dsYk[0].noiDung -eq 'giữ lại') 'ý kiến: không thêm, không xóa nửa chừng'
  Check ($dg.code -eq 200 -and -not $dg.json.xoaLuc -and -not @($dg.json.phoiHop | Where-Object { $_.xongLuc })) 'báo xong phối hợp, chuyển thùng rác: không đổi nửa chừng'
  Check (@((Api $ad GET '/api/thung-rac').json.ds | Where-Object { $_.id -eq $xoa }).Count -eq 1) 'khôi phục từ thùng rác: không đổi nửa chừng'
  Check ((Api (Phien) POST '/api/login' @{ username = 'tst_canbo_1'; password = $pw }).code -eq 200 -and -not @((Api $ad GET '/api/users').json | Where-Object { $_.username -eq 'tst_hong_1' })) 'đổi mật khẩu, tạo tài khoản: không đổi nửa chừng'
  $loiThua = ''; try { SuaCsdl 'SELECT 1' ; [void]$tDb.GetMethod('Exec').Invoke(($x = [Activator]::CreateInstance($tDb, [object[]]@([string](Join-Path $tmp 'data\vanban.db')))), @('SELECT ?', [object[]]@(1, 2))) } catch { $loiThua = "$($_.Exception.GetBaseException().GetType().Name)" } finally { $tDb.GetMethod('Close').Invoke($x, @()) }
  Check ($loiThua -eq 'DbError') 'gán tham số SQL sai: báo lỗi, không chạy tiếp với dữ liệu thiếu'

  Nhom 'Đổi họ tên có dấu; dò mật khẩu cũ'
  [void](Api $ad POST '/api/users' @{ username = 'tst_dau_1'; fullname = 'Đỗ Ứng Ấn'; password = $pw; role = 'canbo' }); $dau = Phien; [void](Api $dau POST '/api/login' @{ username = 'tst_dau_1'; password = $pw })
  [void](Api $vt PUT "/api/docs/$gd" @{ nguoiXL = 'Cán Bộ Thử, ĐỖ ỨNG ẤN' }); [void](Api $dau POST "/api/docs/$gd/phoi-hop" @{ xong = $true })
  [void](Api $ad PUT "/api/users/$((@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_dau_1' }).id)" @{ fullname = 'Đỗ Ứng Ân' })
  $r = @((Api $vt GET "/api/docs/$gd").json.phoiHop); Check ($r.Count -eq 1 -and $r[0].fullname -eq 'Đỗ Ứng Ân' -and $r[0].xongLuc) 'tên ghi khác hoa/thường có dấu: đổi họ tên vẫn giữ dấu đã xong phối hợp'
  $ma = @(1..6 | ForEach-Object { (Api $dau POST '/api/password' @{ old = "sai$_"; new = 'MatKhau@9' }).code })
  Check ("$ma" -eq '400 400 400 400 400 429' -and (Api $dau POST '/api/password' @{ old = $pw; new = 'MatKhau@9' }).code -eq 429) "đổi mật khẩu: sai mật khẩu hiện tại 5 lần thì tạm khóa 5 phút ($ma)"

  Nhom 'Đăng xuất'
  Check ((Api $cb POST '/api/logout').code -eq 200) 'đăng xuất'
  Check ((Api $cb GET '/api/docs').code -eq 401) 'sau đăng xuất -> 401'

  Nhom 'Khôi phục thật (kèm tệp đính kèm)'
  $fk = (Tai $ad 'tep-khoi-phuc.pdf').json.id
  $bk = (Api $ad POST '/api/backup').json.file
  $tt = (Api $ad GET '/api/backups').json.tep
  Check ($tt.soTep -eq $tt.goc -and $tt.goc -gt 0) 'tình trạng tệp đính kèm: đếm đúng từng tệp đã sao lưu'
  [void](Api $ad DELETE "/api/files/$fk")
  $r = Api $ad POST '/api/restore' @{ name = $bk }
  Check ($r.code -eq 200 -and $r.json.tepKhoiPhuc -ge 1 -and $r.json.tepThieu -eq 0) 'khôi phục: lấy lại tệp đính kèm đã xóa sau lần sao lưu'
  Check ((Api $ad GET '/api/docs').code -eq 401) 'sau khôi phục mọi người phải đăng nhập lại'
  [void](Api $ad POST '/api/login' @{ username = 'quantri'; password = $pw })
  Check ((Api $ad GET "/api/files/$fk").code -eq 200) 'tệp đính kèm của văn bản khôi phục tải về được'
  Check ((@((Api $ad GET '/api/log').json | Where-Object { $_.action -eq 'Khôi phục dữ liệu' -and $_.detail -like '*lấy lại 1 tệp*' })).Count -ge 1) 'nhật ký ghi lần khôi phục, kèm số tệp lấy lại'

  Nhom 'Khôi phục bản sao lưu rất cũ (chưa ghi đường dẫn tệp)'
  Add-Type -Namespace Thu -Name Sq -MemberDefinition '[DllImport("winsqlite3.dll")] public static extern int sqlite3_open(byte[] f, out System.IntPtr db); [DllImport("winsqlite3.dll")] public static extern int sqlite3_exec(System.IntPtr db, byte[] sql, System.IntPtr a, System.IntPtr b, System.IntPtr c); [DllImport("winsqlite3.dll")] public static extern int sqlite3_close(System.IntPtr db);'
  $vbc = (Api $ad POST '/api/docs' @{ soDen = 940; ngayDen = $nay; soKyHieu = '940/T'; coQuan = 'X'; trichYeu = 'Thử sao lưu cũ' }).json.id
  $gui = { param($ten, $nd) (Invoke-RestMethod "$B/api/docs/$vbc/files?name=$([uri]::EscapeDataString($ten))" -Method Post -WebSession $ad -Headers @{ 'X-VBD' = '1' } -Body ([Text.Encoding]::UTF8.GetBytes($nd))).id }
  $c1 = & $gui 'bản cũ.txt' 'AAA'; $c2 = & $gui 'bản cũ.txt' 'BBB'; $c3 = & $gui 'đã xóa.txt' 'CCC'; $c4 = & $gui 'lẫn.txt' 'DDD'
  $bk = (Api $ad POST '/api/backup').json.file
  $dbh = [IntPtr]::Zero; $z = [IntPtr]::Zero
  [void][Thu.Sq]::sqlite3_open([Text.Encoding]::UTF8.GetBytes((Join-Path $bkd $bk) + [char]0), [ref]$dbh)
  $kqSql = [Thu.Sq]::sqlite3_exec($dbh, [Text.Encoding]::UTF8.GetBytes('ALTER TABLE files DROP COLUMN path; DROP TABLE file_seq;' + [char]0), $z, $z, $z); [void][Thu.Sq]::sqlite3_close($dbh)
  [void](Api $ad DELETE "/api/files/$c3")          # đã xóa khỏi data\files, chỉ còn trong data\backup
  [void](& $gui 'lẫn.txt' 'EEE')                    # cùng ngày, cùng tên, cùng dung lượng: không biết tệp nào là của bản sao lưu
  $r = Api $ad POST '/api/restore' @{ name = $bk }
  Check ($kqSql -eq 0 -and $r.code -eq 200) 'khôi phục bản sao lưu chưa có cột đường dẫn tệp'
  [void](Api $ad POST '/api/login' @{ username = 'quantri'; password = $pw })
  $doc = { param($id) try { [Text.Encoding]::UTF8.GetString((Invoke-WebRequest "$B/api/files/$id" -WebSession $ad -UseBasicParsing).RawContentStream.ToArray()) } catch { [int]$_.Exception.Response.StatusCode } }
  Check ((& $doc $c1) -eq 'AAA' -and (& $doc $c2) -eq 'BBB') 'tìm lại đúng tệp đính kèm, hai tệp trùng tên không bị lẫn'
  Check ((& $doc $c3) -eq 'CCC') 'tệp đã xóa sau đó: lấy lại từ thư mục sao lưu'
  Check ((& $doc $c4) -eq 404 -and $r.json.tepThieu -ge 1) 'không chắc tệp nào thì báo thiếu, không gắn nhầm'

  Nhom 'Khởi động lại: tự sao lưu, tự dọn Thùng rác'
  $t31, $t29 = 931, 929 | ForEach-Object { (Api $ad POST '/api/docs' @{ soDen = $_; ngayDen = $nay; soKyHieu = "$_/T"; coQuan = 'X'; trichYeu = 'Thử dọn thùng rác' }).json.id }
  $t31, $t29 | ForEach-Object { [void](Api $ad DELETE "/api/docs/$_") }
  # Đồng hồ máy từng chạy nhanh: có bản sao lưu ghi giờ ở tương lai, các bản khác đã cũ 5 ngày
  Get-ChildItem $bkd -Filter '*.db' | ForEach-Object { $_.LastWriteTime = (Get-Date).AddDays(-5) }
  (Get-ChildItem $bkd -Filter '*.db')[0].LastWriteTime = (Get-Date).AddDays(10)
  Check ("$((Api $ad GET '/api/me').json.canhBao)" -like '*5 ngày chưa có bản sao lưu*') 'bản sao lưu ghi giờ ở tương lai: vẫn cảnh báo lâu chưa sao lưu'
  Stop-Process -Id $p.Id -Force; $p.WaitForExit()
  $tDb = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe)).GetType('Db'); $db = [Activator]::CreateInstance($tDb, [object[]]@([string](Join-Path $tmp 'data\vanban.db')))
  foreach ($x in @($t31, -31), @($t29, -29)) { [void]$tDb.GetMethod('Exec').Invoke($db, @('UPDATE docs SET xoaLuc=? WHERE id=?', [object[]]@((Get-Date).AddDays($x[1]).ToString('yyyy-MM-dd HH:mm:ss'), $x[0]))) }
  # Như CSDL của bản trước: tệp PDF nhiều trang chỉ đọc được trang đầu
  [void]$tDb.GetMethod('Exec').Invoke($db, @("UPDATE files SET noiDung='trang 1' WHERE name='ke-hoach.pdf'", [object[]]@()))
  [void]$tDb.GetMethod('Exec').Invoke($db, @("DELETE FROM settings WHERE key='docLaiPdf'", [object[]]@()))
  $tDb.GetMethod('Close').Invoke($db, @())
  function ChayLai { $script:p = Start-Process -FilePath (Join-Path $tmp $tenExe) -ArgumentList $port, 'local', '--khong-giao-dien', '--khong-mo-app', '--khong-bieu-tuong' -WorkingDirectory $tmp -WindowStyle Hidden -PassThru
    for ($i = 0; $i -lt 50; $i++) { try { Invoke-WebRequest "$B/api/me" -UseBasicParsing | Out-Null; break } catch { Start-Sleep -Milliseconds 200 } } }
  Set-Content (Join-Path $bkd '999_Ban_sao_luu_do.db.dang-chep') 'x'   # như khi mất điện giữa lúc sao lưu
  $truoc = @(Get-ChildItem $bkd -Filter '*.db').Count
  ChayLai
  Check ((Api $ad GET '/api/docs').code -eq 200) 'khởi động lại: phiên đăng nhập vẫn còn'
  $kq = @(); for ($i = 0; $i -lt 20 -and -not $kq.Count; $i++) { $kq = @((Api $ad GET '/api/docs/tim-tep?q=dien%20tap').json); Start-Sleep -Milliseconds 150 }
  Check ($kq.Count -ge 1) 'nâng cấp từ bản trước: đọc lại các tệp PDF đọc sót chữ'
  $tr = @(); for ($i = 0; $i -lt 25; $i++) { $tr = @((Api $ad GET '/api/thung-rac').json.ds | ForEach-Object { $_.id }); if ($tr -notcontains $t31) { break }; Start-Sleep -Milliseconds 200 }
  Check ($tr -notcontains $t31 -and $tr -contains $t29) 'Thùng rác: quá 30 ngày thì tự xóa, 29 ngày vẫn giữ'
  Check (@(Get-ChildItem $bkd -Filter '*.db').Count -eq $truoc + 1) 'bản sao lưu ghi giờ ở tương lai: vẫn tự sao lưu mới'
  Check (-not (Test-Path (Join-Path $bkd '*.dang-chep'))) 'bản sao lưu dở của lần mất điện được dọn'

  Nhom 'PDF đang đọc thì máy chủ tắt; tìm trong nhiều tệp'
  $timDt = { @((Api $ad GET '/api/docs/tim-tep?q=dien%20tap').json).Count }
  # char(1): đang đọc dở lần đầu -> đọc lại; char(2): đọc lại cũng dở (tệp làm sập máy chủ) -> thôi
  $kq = foreach ($dau in 1, 2) {
    Stop-Process -Id $p.Id -Force; $p.WaitForExit(); SuaCsdl "UPDATE files SET noiDung=char($dau) WHERE name='ke-hoach.pdf'"; ChayLai
    $n = 0; for ($i = 0; $i -lt 12 -and -not $n; $i++) { $n = & $timDt; Start-Sleep -Milliseconds 200 }; $n
  }
  Check ($kq[0] -ge 1) 'tệp PDF đang đọc dở lúc tắt máy chủ: lần sau đọc lại'
  Check ($kq[1] -eq 0) 'đọc dở hai lần liền: không đọc nữa, tránh sập máy chủ lặp lại'
  SuaCsdl "INSERT INTO files(docId,name,size,uploadedAt,path,noiDung) WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c WHERE x<400) SELECT $idp,'lon'||x||'.pdf',1,'2026-01-01 00:00:00','khong-co',replace(hex(zeroblob(150000)),'00','ab') FROM c"
  $p.Refresh(); $r0 = $p.PeakWorkingSet64; $dh = [Diagnostics.Stopwatch]::StartNew(); $r = Api $ad GET '/api/docs/tim-tep?q=khongcochunay'; $ms = $dh.ElapsedMilliseconds; $p.Refresh(); $mb = [int](($p.PeakWorkingSet64 - $r0) / 1MB)
  Check ($r.code -eq 200 -and $mb -lt 120) "tìm trong 400 tệp PDF dài: không nạp hết vào bộ nhớ (thêm $mb MB, $ms ms)"

  Nhom 'Đợt 1.1: Trình đích danh Lãnh đạo'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_ld_1'; fullname = 'Lãnh Đạo Một'; password = $pw; role = 'lanhdao' }).code -eq 200) 'tạo tst_ld_1'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_ld_2'; fullname = 'Lãnh Đạo Hai'; password = $pw; role = 'lanhdao' }).code -eq 200) 'tạo tst_ld_2'
  $dsU = @((Api $ad GET '/api/users').json)
  $ld1Id = ($dsU | Where-Object { $_.username -eq 'tst_ld_1' }).id
  $ld2Id = ($dsU | Where-Object { $_.username -eq 'tst_ld_2' }).id
  $ld1 = Phien; [void](Api $ld1 POST '/api/login' @{ username = 'tst_ld_1'; password = $pw })
  $ld2 = Phien; [void](Api $ld2 POST '/api/login' @{ username = 'tst_ld_2'; password = $pw })
  $r = Api $ad POST '/api/docs' @{ soDen = 970; ngayDen = $nay; soKyHieu = '970/T'; coQuan = 'X'; trichYeu = 'Trình đích danh LD1'; trinhCho = 'tst_ld_1' }
  $idTd = $r.json.id
  $gTd = (Api $ad GET "/api/docs/$idTd").json
  Check ($r.code -eq 200 -and $gTd.trinhCho -eq 'tst_ld_1' -and $gTd.trinhChoTen -eq 'Lãnh Đạo Một') 'vào sổ với trinhCho=tst_ld_1: GET /api/docs/{id} trả trinhCho và trinhChoTen đúng'
  Check ((@((Api $ad GET '/api/docs').json | Where-Object { $_.id -eq $idTd })[0].trinhCho) -eq 'tst_ld_1') 'GET /api/docs trả trinhCho'
  Check ((Chuong $ld1 'trinh' $idTd) -eq 1 -and (Chuong $ld2 'trinh' $idTd) -eq 0) 'chuông: chỉ tst_ld_1 có thông báo trinh, tst_ld_2 không có'
  Check ((Api $ad POST '/api/docs' @{ soDen = 971; ngayDen = $nay; soKyHieu = '971/T'; coQuan = 'X'; trichYeu = 'Sai vai trò'; trinhCho = 'quantri' }).code -eq 400) 'trinhCho trỏ tài khoản không phải lanhdao -> 400'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_ld_9'; fullname = 'Lãnh Đạo Khóa'; password = $pw; role = 'lanhdao' }).code -eq 200) 'tạo tst_ld_9 để khóa thử'
  $ld9Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_ld_9' }).id
  [void](Api $ad PUT "/api/users/$ld9Id" @{ active = $false })
  Check ((Api $ad POST '/api/docs' @{ soDen = 972; ngayDen = $nay; soKyHieu = '972/T'; coQuan = 'X'; trichYeu = 'LD bị khóa'; trinhCho = 'tst_ld_9' }).code -eq 400) 'trinhCho trỏ lãnh đạo bị khóa -> 400'
  [void](Api $ad DELETE "/api/users/$ld9Id")
  $r = Api $ld2 PUT "/api/docs/$idTd" @{ yKien = 'LD2 cho ý kiến thay' }
  Check ($r.code -eq 200 -and $r.json.ykBoi -eq 'tst_ld_2' -and $r.json.trinhCho -eq 'tst_ld_1') 'tst_ld_2 vẫn cho ý kiến thay được, giữ nguyên trinhCho=tst_ld_1'
  [void](Api $ad POST '/api/users' @{ username = 'tst_cb_9'; fullname = 'Cán Bộ Trình'; password = $pw; role = 'canbo' })
  $cb9Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_cb_9' }).id
  $cbTr = Phien; [void](Api $cbTr POST '/api/login' @{ username = 'tst_cb_9'; password = $pw })
  [void](Api $ld2 PUT "/api/docs/$idTd" @{ nguoiXL = 'Cán Bộ Trình' })
  $r = Api $ad POST "/api/docs/$idTd/trinh" @{ trinhCho = 'tst_ld_2' }
  Check ($r.code -eq 200 -and $r.json.trinhCho -eq 'tst_ld_2' -and $r.json.trinhChoTen -eq 'Lãnh Đạo Hai') 'POST /api/docs/{id}/trinh với trinhCho=tst_ld_2'
  Check ((Chuong $ld2 'trinh' $idTd) -eq 1 -and (Chuong $ld1 'trinh' $idTd) -eq 0) 'chuông sau trình lại: chuyển sang tst_ld_2, không báo tst_ld_1'
  $r = Api $cbTr PUT "/api/docs/$idTd" @{ ghiChu = 'cb sua'; trinhCho = 'tst_ld_1' }
  Check ($r.code -eq 200 -and $r.json.trinhCho -eq 'tst_ld_2' -and $r.json.ghiChu -eq 'cb sua') 'cán bộ sửa văn bản đang trình kèm trinhCho khác: trinhCho không đổi'
  [void](Api $ad DELETE "/api/users/$cb9Id")
  [void](Api $ad PUT "/api/users/$ld2Id" @{ active = $false })
  $gTd = (Api $ad GET "/api/docs/$idTd").json
  Check ((-not $gTd.trinhCho) -and (Chuong $ld1 'trinh' $idTd) -eq 1) 'khóa tst_ld_2: văn bản tự mở trinhCho rỗng, xuất hiện trên chuông tst_ld_1'
  $r = Api $ad PUT "/api/docs/$idTd" @{ trinhCho = 'tst_ld_1' }
  Check ($r.code -eq 200 -and $r.json.trinhCho -eq 'tst_ld_1') 'PUT /api/docs/{id} chỉ đổi trinhCho khi đang chờ ý kiến'
  [void](Api $ad PUT "/api/users/$ld1Id" @{ username = 'tst_ld_3' })
  $gTd = (Api $ad GET "/api/docs/$idTd").json
  Check ($gTd.trinhCho -eq 'tst_ld_3' -and $gTd.trinhChoTen -eq 'Lãnh Đạo Một') 'đổi username tst_ld_1 -> tst_ld_3: trinhCho tự đổi theo'
  Stop-Process -Id $p.Id -Force; $p.WaitForExit()
  $boCot = $false; try { SuaCsdl 'ALTER TABLE docs DROP COLUMN trinhCho'; $boCot = $true } catch {}
  ChayLai
  $r = Api $ad GET "/api/docs/$idTd"
  $r2 = Api $ad POST '/api/docs' @{ soDen = 973; ngayDen = $nay; soKyHieu = '973/T'; coQuan = 'X'; trichYeu = 'Sau nâng cấp CSDL'; trinhCho = 'tst_ld_3' }
  Check ($boCot -and $r.code -eq 200 -and $r2.code -eq 200 -and $r2.json.trinhCho -eq 'tst_ld_3') 'CSDL cũ thiếu cột trinhCho: InitSchema tự bổ sung, API chạy bình thường'
  [void](Api $ad DELETE "/api/users/$ld1Id")
  [void](Api $ad DELETE "/api/users/$ld2Id")
  Check (-not (Api $ad GET "/api/docs/$($r2.json.id)").json.trinhCho) 'xóa lãnh đạo đang được trình: văn bản tự mở trinhCho rỗng'

  Nhom 'Đợt 1.2: Liên kết văn bản liên quan'
  $vtLk = Phien; [void](Api $vtLk POST '/api/login' @{ username = 'tst_vanthu_1'; password = $pw })
  $cbLk = Phien; [void](Api $cbLk POST '/api/login' @{ username = 'tst_canbo_1'; password = $pw })
  $idA = (Api $ad POST '/api/docs' @{ soDen = 980; ngayDen = $nay; soKyHieu = '980/LK'; coQuan = 'X'; trichYeu = 'VB gốc A'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $idB = (Api $ad POST '/api/docs' @{ soDen = 981; ngayDen = $nay; soKyHieu = '981/LK'; coQuan = 'X'; trichYeu = 'VB đích B' }).json.id
  $idC = (Api $ad POST '/api/docs' @{ soDen = 982; ngayDen = $nay; soKyHieu = '982/LK'; coQuan = 'X'; trichYeu = 'VB C của cán bộ'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $etLk = (Api $ad GET '/api/docs').headers['ETag']
  $rLk = Api $ad POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idB; loai = 'Đôn đốc' }
  Check ($rLk.code -eq 200 -and @($rLk.json | Where-Object { $_.docId -eq $idB }).Count -eq 1) 'POST /api/docs/{idA}/lien-ket tạo liên kết Đôn đốc -> 200'
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etLk }).code -eq 304) 'thêm liên kết không phá ETag của GET /api/docs (ExecPhu)'
  $lkId = @($rLk.json | Where-Object { $_.docId -eq $idB })[0].id
  $lkA = @((Api $ad GET "/api/docs/$idA").json.lienKet | Where-Object { $_.docId -eq $idB })
  $lkB = @((Api $ad GET "/api/docs/$idB").json.lienKet | Where-Object { $_.docId -eq $idA })
  Check ($lkA.Count -eq 1 -and $lkA[0].chieu -eq 'di' -and $lkA[0].nhan -eq 'Đôn đốc' -and $lkA[0].taoBoi -eq 'quantri') 'GET /api/docs/{idA}: lienKet chứa idB chiều đi, nhãn Đôn đốc'
  Check ($lkB.Count -eq 1 -and $lkB[0].chieu -eq 'den' -and $lkB[0].nhan -eq 'Được đôn đốc bởi') 'GET /api/docs/{idB}: lienKet chứa idA chiều đến, nhãn Được đôn đốc bởi'
  Check ((Api $ad POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idA; loai = 'Liên quan' }).code -eq 400) 'tự liên kết -> 400'
  Check ((Api $ad POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idB; loai = 'Không hợp lệ' }).code -eq 400) 'loại liên kết sai -> 400'
  Check ((Api $ad POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idB; loai = 'Liên quan' }).code -eq 409) 'trùng chiều thuận (idA -> idB) -> 409'
  Check ((Api $ad POST "/api/docs/$idB/lien-ket" @{ lienQuanId = $idA; loai = 'Liên quan' }).code -eq 409) 'trùng chiều ngược (idB -> idA) -> 409'
  $rCbGetA = Api $cbLk GET "/api/docs/$idA"
  $rCbPutA = Api $cbLk PUT "/api/docs/$idA" @{ ghiChu = 'cb kiểm tra cô lập' }
  $cbGetA = @($rCbGetA.json.lienKet | Where-Object { $_.docId -eq $idB })
  $cbPutA = @($rCbPutA.json.lienKet | Where-Object { $_.docId -eq $idB })
  Check ($rCbGetA.code -eq 200 -and $rCbPutA.code -eq 200 -and $cbGetA.Count -eq 0 -and $cbPutA.Count -eq 0) 'cô lập canbo: GET và PUT idA không lộ idB chưa được giao'
  Check ((Api $cbLk POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idB; loai = 'Liên quan' }).code -eq 403) 'cô lập canbo: POST liên kết tới idB chưa được giao -> 403'
  Check ((Api $ad DELETE "/api/docs/$idB").code -eq 200) 'chuyển idB vào Thùng rác'
  Check (@((Api $ad GET "/api/docs/$idA").json.lienKet | Where-Object { $_.docId -eq $idB }).Count -eq 0) 'idB trong Thùng rác: không hiện trong lienKet của idA'
  Check ((Api $ad POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idB; loai = 'Liên quan' }).code -eq 404) 'admin liên kết tới văn bản trong Thùng rác -> 404'
  Check ((Api $ad POST "/api/docs/$idB/khoi-phuc").code -eq 200) 'khôi phục idB khỏi Thùng rác'
  Check (@((Api $ad GET "/api/docs/$idA").json.lienKet | Where-Object { $_.docId -eq $idB }).Count -eq 1) 'khôi phục idB: liên kết hiện lại ở idA'
  Check ((Api $cbLk DELETE "/api/lien-ket/$lkId").code -eq 403) 'canbo không tạo liên kết thử xóa -> 403'
  $etLk2 = (Api $ad GET '/api/docs').headers['ETag']
  $rDelLk = Api $vtLk DELETE "/api/lien-ket/$lkId"
  Check ($rDelLk.code -eq 200 -and @($rDelLk.json | Where-Object { $_.docId -eq $idB }).Count -eq 0) 'văn thư xóa liên kết -> 200'
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etLk2 }).code -eq 304) 'xóa liên kết không phá ETag của GET /api/docs (ExecPhu)'
  Check (@((Api $ad GET "/api/docs/$idA").json.lienKet | Where-Object { $_.docId -eq $idB }).Count -eq 0 -and @((Api $ad GET "/api/docs/$idB").json.lienKet | Where-Object { $_.docId -eq $idA }).Count -eq 0) 'liên kết biến mất ở cả hai chiều sau khi xóa'
  $rLkCb = Api $cbLk POST "/api/docs/$idA/lien-ket" @{ lienQuanId = $idC; loai = 'Thay thế' }
  $lkCbId = @($rLkCb.json | Where-Object { $_.docId -eq $idC })[0].id
  $lkC = @((Api $cbLk GET "/api/docs/$idC").json.lienKet | Where-Object { $_.docId -eq $idA })
  Check ($rLkCb.code -eq 200 -and $lkC.Count -eq 1 -and $lkC[0].nhan -eq 'Bị thay thế bởi') 'canbo tạo liên kết Thay thế giữa 2 VB được giao; chiều đến nhãn Bị thay thế bởi'
  Check ((Api $cbLk DELETE "/api/lien-ket/$lkCbId").code -eq 200) 'người tạo (canbo) tự xóa liên kết của mình -> 200'

  Nhom 'Đợt 1.3: Ghim văn bản theo dõi'
  $idG1 = (Api $vtLk POST '/api/docs' @{ soDen = 990; ngayDen = $nay; soKyHieu = '990/GH'; coQuan = 'X'; trichYeu = 'VB ghim 1' }).json.id
  $idG2 = (Api $vtLk POST '/api/docs' @{ soDen = 991; ngayDen = $nay; soKyHieu = '991/GH'; coQuan = 'X'; trichYeu = 'VB ghim 2 của CB'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $etGhim = (Api $ad GET '/api/docs').headers['ETag']
  $rG1 = Api $vtLk POST "/api/docs/$idG1/ghim" @{ ghim = $true }
  $dsVtG = Api $vtLk GET '/api/ghim'
  Check ($rG1.code -eq 200 -and $rG1.json.ok -eq $true -and @($rG1.json.ids | Where-Object { $_ -eq $idG1 }).Count -eq 1 -and $dsVtG.code -eq 200 -and @($dsVtG.json | Where-Object { $_ -eq $idG1 }).Count -eq 1) 'văn thư ghim văn bản -> 200, ids và GET /api/ghim chứa docId'
  $dsAdG = Api $ad GET '/api/ghim'
  $etGhimSau = (Api $ad GET '/api/docs').headers['ETag']
  Check ($dsAdG.code -eq 200 -and @($dsAdG.json | Where-Object { $_ -eq $idG1 }).Count -eq 0 -and $etGhimSau -eq $etGhim -and (Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etGhim }).code -eq 304) 'admin không thấy ghim của văn thư; ETag GET /api/docs không đổi (ExecPhu)'
  $rBoG = Api $vtLk POST "/api/docs/$idG1/ghim" @{ ghim = $false }
  $dsVtG2 = Api $vtLk GET '/api/ghim'
  Check ($rBoG.code -eq 200 -and @($rBoG.json.ids | Where-Object { $_ -eq $idG1 }).Count -eq 0 -and @($dsVtG2.json | Where-Object { $_ -eq $idG1 }).Count -eq 0) 'bỏ ghim -> GET /api/ghim không còn docId'
  Check ((Api $vtLk POST "/api/docs/$idG1/ghim" @{ ghim = 'abc' }).code -eq 400) 'gửi ghim không phải bool -> 400'
  Check ((Api $cbLk POST "/api/docs/$idG1/ghim" @{ ghim = $true }).code -eq 403) 'canbo ghim văn bản không được giao -> 403'
  $rCbG = Api $cbLk POST "/api/docs/$idG2/ghim" @{ ghim = $true }
  Check ($rCbG.code -eq 200 -and @((Api $cbLk GET '/api/ghim').json | Where-Object { $_ -eq $idG2 }).Count -eq 1) 'canbo ghim văn bản được giao -> 200'
  [void](Api $vtLk PUT "/api/docs/$idG2" @{ nguoiXL = '' })
  $dsCbSau = Api $cbLk GET '/api/ghim'
  Check ($dsCbSau.code -eq 200 -and @($dsCbSau.json | Where-Object { $_ -eq $idG2 }).Count -eq 0) 'văn thư gỡ tên canbo khỏi văn bản -> GET /api/ghim của canbo không còn docId'
  Check ((Api $ad POST '/api/users' @{ username = 'tst_ghim_1'; fullname = 'Thử Ghim Một'; password = $pw; role = 'vanthu' }).code -eq 200) 'tạo tst_ghim_1'
  $gh1Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_ghim_1' }).id
  $gh1 = Phien; [void](Api $gh1 POST '/api/login' @{ username = 'tst_ghim_1'; password = $pw })
  Check ((Api $gh1 POST "/api/docs/$idG1/ghim" @{ ghim = $true }).code -eq 200) 'tst_ghim_1 ghim idG1'
  [void](Api $ad PUT "/api/users/$gh1Id" @{ username = 'tst_ghim_2' })
  $dsGh1 = Api $gh1 GET '/api/ghim'
  Check ($dsGh1.code -eq 200 -and @($dsGh1.json | Where-Object { $_ -eq $idG1 }).Count -eq 1) 'đổi username tst_ghim_1 -> tst_ghim_2 giữ nguyên ghim'
  [void](Api $ad DELETE "/api/users/$gh1Id")
  Check ((Api $ad POST '/api/users' @{ username = 'tst_ghim_2'; fullname = 'Thử Ghim Mới'; password = $pw; role = 'vanthu' }).code -eq 200) 'tạo lại tài khoản mới cùng username tst_ghim_2'
  $gh2Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_ghim_2' }).id
  $gh2 = Phien; [void](Api $gh2 POST '/api/login' @{ username = 'tst_ghim_2'; password = $pw })
  $dsGh2 = Api $gh2 GET '/api/ghim'
  Check ($dsGh2.code -eq 200 -and @($dsGh2.json | Where-Object { $null -ne $_ }).Count -eq 0) 'tạo lại cùng username -> GET /api/ghim rỗng (không kế thừa ghim cũ)'
  [void](Api $ad DELETE "/api/users/$gh2Id")

  Nhom 'QA Fix Wave A: bảo mật LAN, đồng thời đăng nhập, RBAC H7 và toàn vẹn dữ liệu'
  function GuiTho($raw) {
    $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $port); $c.ReceiveTimeout = 5000; $s = $c.GetStream()
    $b = [Text.Encoding]::ASCII.GetBytes($raw); $s.Write($b, 0, $b.Length)
    $dong = (New-Object IO.StreamReader($s)).ReadLine(); $c.Close()
    if ($dong -match '^HTTP/\S+\s+(\d{3})') { return [int]$matches[1] } else { return 0 }
  }
  function LayCk($sess) { return $sess.Cookies.GetCookies($B)['vbd'].Value }
  function DemCsdl($sql) {
    $x = [Activator]::CreateInstance($tDb, [object[]]@([string](Join-Path $tmp 'data\vanban.db')))
    $kq = $tDb.GetMethod('Scalar').Invoke($x, @($sql, [object[]]@()))
    [void]$tDb.GetMethod('Close').Invoke($x, @())
    return [int64]$kq
  }
  # L1: Content-Length âm, trùng lặp, Transfer-Encoding
  Check ((GuiTho "POST /api/login HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: -5`r`n`r`n") -eq 400) 'L1: Content-Length âm -> 400'
  Check ((GuiTho "POST /api/login HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 2`r`nContent-Length: 2`r`n`r`n{}") -eq 400) 'L1: Content-Length trùng lặp -> 400'
  Check ((GuiTho "POST /api/login HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nTransfer-Encoding: chunked`r`n`r`n0`r`n`r`n") -eq 400) 'L1: Transfer-Encoding -> 400'

  # C1: 8 đăng nhập đúng đồng thời từ cùng IP đều 200
  [void](Api $ad POST '/api/users' @{ username = 'tst_wac_1'; fullname = 'Thử Wave A C1'; password = $pw; role = 'canbo' })
  $waC1Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wac_1' }).id
  $hcWa = New-Object Net.Http.HttpClient; $hcWa.DefaultRequestHeaders.Add('X-VBD', '1')
  $viecC1 = @(1..8 | ForEach-Object { $hcWa.PostAsync("$B/api/login", (New-Object Net.Http.StringContent("{""username"":""tst_wac_1"",""password"":""$pw""}", [Text.Encoding]::UTF8, 'application/json'))) })
  [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$viecC1)
  $okC1 = @($viecC1 | Where-Object { [int]$_.Result.StatusCode -eq 200 }).Count; $hcWa.Dispose()
  Check ($okC1 -eq 8) "C1: 8 đăng nhập đúng đồng thời cùng tài khoản/IP đều 200 ($okC1/8)"
  [void](Api $ad DELETE "/api/users/$waC1Id")

  # C2: Chặn upload >2MB trước khi cấp phát RAM với chưa đăng nhập / thiếu X-VBD / doiMk=1 / canbo
  $ckCb = LayCk $cbLk; $ckAd = LayCk $ad
  Check ((GuiTho "POST /api/cap-nhat/tep HTTP/1.1`r`nHost: localhost`r`nContent-Length: 3000000`r`nCookie: vbd=$ckAd`r`n`r`n") -eq 403) 'C2: upload >2MB thiếu X-VBD -> 403'
  Check ((GuiTho "POST /api/cap-nhat/tep HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 3000000`r`n`r`n") -eq 401) 'C2: upload >2MB chưa đăng nhập -> 401'
  Check ((GuiTho "POST /api/cap-nhat/tep HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 3000000`r`nCookie: vbd=$ckCb`r`n`r`n") -eq 403) 'C2: canbo upload >2MB vào /api/cap-nhat/tep -> 403'
  Check ((GuiTho "POST /api/cap-nhat/tep HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 160000000`r`nCookie: vbd=$ckAd`r`n`r`n") -eq 413) 'C2: gói cập nhật >150MB -> 413'
  [void](Api $ad POST '/api/users' @{ username = 'tst_wadmk_1'; fullname = 'Thử Đổi MK'; password = $pw; role = 'admin' })
  $waDmkId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wadmk_1' }).id
  $waDmk = Phien; [void](Api $waDmk POST '/api/login' @{ username = 'tst_wadmk_1'; password = $pw })
  SuaCsdl "UPDATE users SET doiMk=1 WHERE id=$waDmkId"
  $ckDmk = LayCk $waDmk
  Check ((GuiTho "POST /api/cap-nhat/tep HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 3000000`r`nCookie: vbd=$ckDmk`r`n`r`n") -eq 403) 'C2: tài khoản doiMk=1 upload >2MB -> 403'
  [void](Api $ad DELETE "/api/users/$waDmkId")

  # H1 + H7: Siết CANBO_FIELDS và khóa trangThai khi ChoYKien
  $idH7 = (Api $ad POST '/api/docs' @{ soDen = 1001; ngayDen = $nay; soKyHieu = '1001/H7'; coQuan = 'CQ Gốc'; trichYeu = 'Nội dung gốc'; doMat = 'Thường'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $rH7 = Api $cbLk PUT "/api/docs/$idH7" @{ soDen = 1999; soKyHieu = 'GIA/999'; trichYeu = 'Bị sửa'; doMat = 'Mật'; coQuan = 'CQ Giả'; trangThai = 'Đang xử lý'; ketQua = 'Đã soạn dự thảo'; soTraLoi = '1001/TL'; hoSo = 'HS-01'; ghiChu = 'GC CB' }
  Check ($rH7.code -eq 200 -and $rH7.json.soDen -eq 1001 -and $rH7.json.soKyHieu -eq '1001/H7' -and $rH7.json.trichYeu -eq 'Nội dung gốc' -and $rH7.json.doMat -eq 'Thường' -and $rH7.json.coQuan -eq 'CQ Gốc' -and $rH7.json.trangThai -eq 'Đang xử lý' -and $rH7.json.ketQua -eq 'Đã soạn dự thảo' -and $rH7.json.soTraLoi -eq '1001/TL' -and $rH7.json.hoSo -eq 'HS-01' -and $rH7.json.ghiChu -eq 'GC CB') 'H7: canbo không sửa được trường đăng ký gốc, vẫn sửa được trường xử lý'

  # M2 + H1 + L2: Có lãnh đạo -> trình lại / khóa lãnh đạo / xóa lãnh đạo làm mới trinhLuc, khóa trangThai và xin gia hạn
  [void](Api $ad POST '/api/users' @{ username = 'tst_wald_1'; fullname = 'LD Wave A 1'; password = $pw; role = 'lanhdao' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_wald_2'; fullname = 'LD Wave A 2'; password = $pw; role = 'lanhdao' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_wald_3'; fullname = 'LD Wave A 3'; password = $pw; role = 'lanhdao' })
  $waLd1Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wald_1' }).id
  $waLd2Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wald_2' }).id
  $waLd3Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wald_3' }).id
  $waLd1 = Phien; [void](Api $waLd1 POST '/api/login' @{ username = 'tst_wald_1'; password = $pw })
  $waLd2 = Phien; [void](Api $waLd2 POST '/api/login' @{ username = 'tst_wald_2'; password = $pw })
  $rTrH7 = Api $ad POST "/api/docs/$idH7/trinh" @{ trinhCho = 'tst_wald_1' }
  Check ($rTrH7.code -eq 200) 'trình lại văn bản đã giao để thử H1 và M2'
  $rH1 = Api $cbLk PUT "/api/docs/$idH7" @{ trangThai = 'Đã xử lý' }
  Check ($rH1.code -eq 403 -and $rH1.json.error -like '*chờ lãnh đạo*') 'H1: canbo đổi trangThai khi đang ChoYKien -> 403'
  Check ((Api $cbLk POST "/api/docs/$idH7/xin-gia-han" @{ hanMoi = $han2; lyDo = 'Xin sớm' }).code -eq 400) 'L2: xin gia hạn khi đang ChoYKien -> 400'
  [void](Api $waLd2 POST '/api/thong-bao/da-doc')
  Start-Sleep -Milliseconds 1100
  [void](Api $ad PUT "/api/docs/$idH7" @{ trinhCho = 'tst_wald_2' })
  Check ((Api $waLd2 GET '/api/thong-bao').json.soMoi -ge 1) 'M2: chuyển trinhCho làm mới trinhLuc -> lãnh đạo mới thấy soMoi >= 1'
  [void](Api $waLd1 POST '/api/thong-bao/da-doc')
  Start-Sleep -Milliseconds 1100
  [void](Api $ad PUT "/api/users/$waLd2Id" @{ active = $false })
  Check ((Api $waLd1 GET '/api/thong-bao').json.soMoi -ge 1) 'M2: khóa lãnh đạo đang được trình làm mới trinhLuc -> lãnh đạo còn lại thấy soMoi >= 1'
  [void](Api $ad PUT "/api/docs/$idH7" @{ trinhCho = 'tst_wald_3' })
  [void](Api $waLd1 POST '/api/thong-bao/da-doc')
  Start-Sleep -Milliseconds 1100
  [void](Api $ad DELETE "/api/users/$waLd3Id")
  Check ((Api $waLd1 GET '/api/thong-bao').json.soMoi -ge 1) 'M2: xóa lãnh đạo đang được trình làm mới trinhLuc -> lãnh đạo còn lại thấy soMoi >= 1'
  # L2: xin gia hạn trước ngayVB -> 400
  $ngayVbSau = (Get-Date).AddDays(10).ToString('yyyy-MM-dd')
  $hanTruocVb = (Get-Date).AddDays(2).ToString('yyyy-MM-dd')
  [void](Api $waLd1 PUT "/api/docs/$idH7" @{ yKien = 'Đã xem'; nguoiXL = 'Cán Bộ Thử' })
  [void](Api $ad PUT "/api/docs/$idH7" @{ ngayVB = $ngayVbSau; hanXL = '' })
  $rL2 = Api $cbLk POST "/api/docs/$idH7/xin-gia-han" @{ hanMoi = $hanTruocVb; lyDo = 'Trước ngày BH' }
  Check ($rL2.code -eq 400 -and $rL2.json.error -like '*Ngày ban hành*') 'L2: xin gia hạn trước ngayVB -> 400'
  [void](Api $ad DELETE "/api/users/$waLd1Id")
  [void](Api $ad DELETE "/api/users/$waLd2Id")

  # M1: XoaLienKet kiểm tra cả 2 đầu + tham số ?tu=
  $idM1A = (Api $ad POST '/api/docs' @{ soDen = 1002; ngayDen = $nay; soKyHieu = '1002/M1'; coQuan = 'X'; trichYeu = 'M1 A'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $idM1B = (Api $ad POST '/api/docs' @{ soDen = 1003; ngayDen = $nay; soKyHieu = '1003/M1'; coQuan = 'X'; trichYeu = 'M1 B'; nguoiXL = 'Cán Bộ Thử' }).json.id
  $idM1C = (Api $ad POST '/api/docs' @{ soDen = 1004; ngayDen = $nay; soKyHieu = '1004/M1'; coQuan = 'X'; trichYeu = 'M1 C' }).json.id
  $rM1Cb = Api $cbLk POST "/api/docs/$idM1A/lien-ket" @{ lienQuanId = $idM1B; loai = 'Liên quan' }
  $lkM1Cb = @($rM1Cb.json | Where-Object { $_.docId -eq $idM1B })[0].id
  [void](Api $ad PUT "/api/docs/$idM1B" @{ nguoiXL = '' })
  Check ((Api $cbLk DELETE "/api/lien-ket/$lkM1Cb").code -eq 403) 'M1: canbo xóa liên kết có đầu lienQuanId không còn được giao -> 403'
  [void](Api $ad DELETE "/api/docs/$idM1B")
  Check ((Api $ad DELETE "/api/lien-ket/$lkM1Cb").code -eq 400) 'M1: xóa liên kết có đầu lienQuanId trong Thùng rác -> 400'
  [void](Api $ad POST "/api/docs/$idM1B/khoi-phuc")
  [void](Api $ad POST "/api/docs/$idM1B/lien-ket" @{ lienQuanId = $idM1C; loai = 'Liên quan' })
  $rM1Tu = Api $ad DELETE "/api/lien-ket/${lkM1Cb}?tu=$idM1B"
  Check ($rM1Tu.code -eq 200 -and @($rM1Tu.json | Where-Object { $_.docId -eq $idM1C }).Count -eq 1 -and @($rM1Tu.json | Where-Object { $_.docId -eq $idM1B }).Count -eq 0) 'M1: DELETE /api/lien-ket/{id}?tu=idM1B trả về danh sách liên kết theo góc nhìn idM1B'

  # M3: IsBaoCao gộp khoảng trắng giữa
  $rM3 = Api $ad POST '/api/docs' @{ soDen = 1005; ngayDen = $nay; soKyHieu = '1005/M3'; loai = 'Báo  cáo'; coQuan = 'X'; trichYeu = 'M3'; bcThang = 'Ngày 5'; nhacThang = '2' }
  Check ($rM3.code -eq 200 -and $rM3.json.bcThang -eq 'Ngày 5' -and $rM3.json.nhacThang -eq '2') 'M3: loại "Báo  cáo" có 2 khoảng trắng vẫn giữ bcThang/nhacThang'

  # M5: Nâng độ mật Mật -> Tối mật khi đã có tệp cần _xacNhanMat
  $idM5 = (Api $ad POST '/api/docs' @{ soDen = 1006; ngayDen = $nay; soKyHieu = '1006/M5'; coQuan = 'X'; trichYeu = 'M5'; doMat = 'Mật' }).json.id
  [void](Invoke-WebRequest "$B/api/docs/$idM5/files?name=m5.txt&xacNhan=1" -Method POST -WebSession $ad -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing)
  Check ((Api $ad PUT "/api/docs/$idM5" @{ doMat = 'Tối mật' }).code -eq 409) 'M5: nâng Mật -> Tối mật khi đã có tệp, chưa xác nhận -> 409'
  Check ((Api $ad PUT "/api/docs/$idM5" @{ doMat = 'Tối mật'; _xacNhanMat = $true }).code -eq 200) 'M5: nâng Mật -> Tối mật có _xacNhanMat -> 200'

  # M7: RenameAssignee không để lại dòng mồ côi trong phoi_hop/giao_viec
  [void](Api $ad POST '/api/users' @{ username = 'tst_wam_7'; fullname = 'Tên Cũ M7'; password = $pw; role = 'canbo' })
  $waM7Id = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_wam_7' }).id
  $idM7 = (Api $ad POST '/api/docs' @{ soDen = 1007; ngayDen = $nay; soKyHieu = '1007/M7'; coQuan = 'X'; trichYeu = 'M7'; nguoiXL = 'Cán Bộ Thử, Tên Cũ M7, Tên Mới M7' }).json.id
  [void](Api $ad PUT "/api/users/$waM7Id" @{ fullname = 'Tên Mới M7' })
  $orphanPh = DemCsdl "SELECT COUNT(*) FROM phoi_hop WHERE docId=$idM7 AND fullname='Tên Cũ M7'"
  $orphanGv = DemCsdl "SELECT COUNT(*) FROM giao_viec WHERE docId=$idM7 AND fullname='Tên Cũ M7'"
  Check ($orphanPh -eq 0 -and $orphanGv -eq 0) "M7: RenameAssignee không để lại dòng mồ côi (phoi_hop=$orphanPh, giao_viec=$orphanGv)"
  [void](Api $ad DELETE "/api/users/$waM7Id")

  # L3: ket-qua.json thiếu khóa không gây 500 ở /api/phien-ban
  $kqDir = Join-Path $tmp 'data\cap-nhat'; New-Item -ItemType Directory $kqDir -Force | Out-Null
  $kqFile = Join-Path $kqDir 'ket-qua.json'
  [IO.File]::WriteAllText($kqFile, '{}', [Text.Encoding]::UTF8)
  $rL3 = Api $ad GET '/api/phien-ban'
  Remove-Item $kqFile -Force -ErrorAction SilentlyContinue
  Check ($rL3.code -eq 200 -and $rL3.json.phienBan) 'L3: ket-qua.json dạng {} vẫn trả /api/phien-ban 200'

  # L5: chặn phần mở rộng mới (.docm, .iso)
  foreach ($ext in 'macro.docm', 'disk.iso') {
    $maL5 = 0
    try { $maL5 = [int](Invoke-WebRequest "$B/api/docs/$idH7/files?name=$ext" -Method POST -WebSession $ad -Headers @{ 'X-VBD' = '1' } -Body 'abc' -UseBasicParsing).StatusCode }
    catch { $maL5 = [int]$_.Exception.Response.StatusCode }
    Check ($maL5 -eq 400) "L5: chặn tệp $ext -> 400"
  }

  Nhom 'Đợt 2.1: Thao tác hàng loạt'
  $hlIds201 = @(1..201)
  $han3 = (Get-Date).AddDays(30).ToString('yyyy-MM-dd')
  $idHl1 = (Api $ad POST '/api/docs' @{ soDen = 2001; ngayDen = $nay; soKyHieu = '2001/HL'; coQuan = 'CQ HL'; trichYeu = 'Hàng loạt 1' }).json.id
  $idHl2 = (Api $ad POST '/api/docs' @{ soDen = 2002; ngayDen = $nay; soKyHieu = '2002/HL'; coQuan = 'CQ HL'; trichYeu = 'Hàng loạt 2' }).json.id
  $idHl3 = (Api $ad POST '/api/docs' @{ soDen = 2003; ngayDen = $nay; soKyHieu = '2003/HL'; coQuan = 'CQ HL'; trichYeu = 'Hàng loạt 3' }).json.id

  # 1. Phân quyền và kiểm tra đầu vào cơ bản
  Check ((Api $cbLk POST '/api/docs/hang-loat' @{ ids = @($idHl1); hanhDong = 'giao'; nguoiXL = 'Cán Bộ Thử' }).code -eq 403) 'canbo gọi POST /api/docs/hang-loat -> 403'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = @(); hanhDong = 'giao'; nguoiXL = 'Cán Bộ Thử' }).code -eq 400) 'ids rỗng -> 400'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = $hlIds201; hanhDong = 'giao'; nguoiXL = 'Cán Bộ Thử' }).code -eq 400) 'ids > 200 -> 400'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1); hanhDong = 'sai' }).code -eq 400) 'hanhDong không hợp lệ -> 400'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1); hanhDong = 'giao' }).code -eq 400) 'giao thiếu cả nguoiXL, hanXL, yKien -> 400'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1); hanhDong = 'hoSo'; hoSo = '' }).code -eq 400) 'hoSo rỗng -> 400'

  # 2. vanthu giao hàng loạt (chế độ thay) khi chưa có lãnh đạo đang hoạt động
  $rHlGiao = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1, $idHl2, $idHl3, $idHl1); hanhDong = 'giao'; cheDoNguoiXL = 'thay'; nguoiXL = 'Cán Bộ Thử'; hanXL = $han1; yKien = 'Giao hàng loạt' }
  $dHl1 = (Api $vtLk GET "/api/docs/$idHl1").json
  $dHl2 = (Api $vtLk GET "/api/docs/$idHl2").json
  $dHl3 = (Api $vtLk GET "/api/docs/$idHl3").json
  $soGvHl = DemCsdl "SELECT COUNT(*) FROM giao_viec WHERE docId IN ($idHl1,$idHl2,$idHl3) AND fullname='Cán Bộ Thử'"
  $lsHl1 = @((Api $vtLk GET "/api/docs/$idHl1/lich-su").json | Where-Object { $_.action -eq 'Sửa hàng loạt' }).Count
  $lsHl2 = @((Api $vtLk GET "/api/docs/$idHl2/lich-su").json | Where-Object { $_.action -eq 'Sửa hàng loạt' }).Count
  $lsHl3 = @((Api $vtLk GET "/api/docs/$idHl3/lich-su").json | Where-Object { $_.action -eq 'Sửa hàng loạt' }).Count
  Check ($rHlGiao.code -eq 200 -and $rHlGiao.json.ok -eq $true -and $rHlGiao.json.soCapNhat -eq 3 -and $dHl1.nguoiXL -eq 'Cán Bộ Thử' -and $dHl2.hanXL -eq $han1 -and $dHl3.yKien -eq 'Giao hàng loạt' -and $soGvHl -eq 3 -and $lsHl1 -ge 1 -and $lsHl2 -ge 1 -and $lsHl3 -ge 1) "vanthu giao hàng loạt 3 VB (loại trùng ids) -> 200, đủ giao_viec ($soGvHl) và lịch sử"

  # 3. cheDoNguoiXL='them' nối thêm người phối hợp, giữ chủ trì, không lặp tên; bỏ trống hanXL giữ nguyên hanXL cũ
  $rHlThem = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1, $idHl2); hanhDong = 'giao'; cheDoNguoiXL = 'them'; nguoiXL = 'cán bộ thử, Phối Hợp HL, phối hợp hl' }
  $dHl1T = (Api $vtLk GET "/api/docs/$idHl1").json
  $dHl2T = (Api $vtLk GET "/api/docs/$idHl2").json
  Check ($rHlThem.code -eq 200 -and $dHl1T.nguoiXL -eq 'Cán Bộ Thử, Phối Hợp HL' -and $dHl1T.hanXL -eq $han1 -and $dHl2T.nguoiXL -eq 'Cán Bộ Thử, Phối Hợp HL' -and $dHl2T.hanXL -eq $han1) 'cheDoNguoiXL=them giữ chủ trì, không lặp tên, bỏ trống hanXL giữ nguyên hạn cũ'

  # 4. Đổi hanXL đã có -> ghi gia_han và tự đóng xin_gia_han cũ
  $rHlXin = Api $cbLk POST "/api/docs/$idHl1/xin-gia-han" @{ hanMoi = $han2; lyDo = 'Xin gia hạn trước HL' }
  Check ($rHlXin.code -eq 200) 'chuẩn bị xin_gia_han cho idHl1'
  $rHlHan = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1, $idHl2); hanhDong = 'giao'; hanXL = $han3; lyDoGiaHan = 'Đổi hạn hàng loạt' }
  $ghHlCnt = DemCsdl "SELECT COUNT(*) FROM gia_han WHERE docId=$idHl1 AND hanCu='$han1' AND hanMoi='$han3' AND lyDo='Đổi hạn hàng loạt'"
  $xghHlCon = DemCsdl "SELECT COUNT(*) FROM xin_gia_han WHERE docId=$idHl1 AND duyetLuc IS NULL"
  Check ($rHlHan.code -eq 200 -and $ghHlCnt -eq 1 -and $xghHlCon -eq 0) "đổi hanXL hàng loạt ghi gia_han ($ghHlCnt) và tự đóng xin_gia_han chờ ($xghHlCon)"

  # 5. hanhDong='hoSo' cập nhật số hồ sơ hàng loạt
  $rHlHoSo = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1, $idHl2); hanhDong = 'hoSo'; hoSo = 'HS-HL-01' }
  $dHl1Hs = (Api $vtLk GET "/api/docs/$idHl1").json
  $dHl2Hs = (Api $vtLk GET "/api/docs/$idHl2").json
  Check ($rHlHoSo.code -eq 200 -and $rHlHoSo.json.soCapNhat -eq 2 -and $dHl1Hs.hoSo -eq 'HS-HL-01' -and $dHl2Hs.hoSo -eq 'HS-HL-01') 'hanhDong=hoSo cập nhật lưu hồ sơ số hàng loạt -> 200'

  # 6. hanhDong='luuHoSo' chuyển trực tiếp từ Chờ xử lý -> Lưu hồ sơ, tự điền ngayXong=Today() và đặt hoSo
  $rHlLuu = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1, $idHl2); hanhDong = 'luuHoSo'; hoSo = 'HS-LUU-01' }
  $dHl1L = (Api $vtLk GET "/api/docs/$idHl1").json
  $dHl2L = (Api $vtLk GET "/api/docs/$idHl2").json
  Check ($rHlLuu.code -eq 200 -and $dHl1L.trangThai -eq 'Lưu hồ sơ' -and $dHl1L.ngayXong -eq $nay -and $dHl1L.hoSo -eq 'HS-LUU-01' -and $dHl2L.trangThai -eq 'Lưu hồ sơ' -and $dHl2L.ngayXong -eq $nay) 'hanhDong=luuHoSo chuyển thẳng sang Lưu hồ sơ, tự điền ngayXong=hôm nay và gán hoSo'

  # 7. Nguyên tử + trình lãnh đạo + lãnh đạo cho ý kiến hàng loạt
  $idHlA = (Api $ad POST '/api/docs' @{ soDen = 2004; ngayDen = $nay; soKyHieu = '2004/HL'; coQuan = 'CQ HL'; trichYeu = 'HL Nguyên tử A'; ngayVB = $nay }).json.id
  $idHlB = (Api $ad POST '/api/docs' @{ soDen = 2005; ngayDen = $nay; soKyHieu = '2005/HL'; coQuan = 'CQ HL'; trichYeu = 'HL Nguyên tử B'; ngayVB = $nay }).json.id
  $ngayVbSauHl = (Get-Date).AddDays(15).ToString('yyyy-MM-dd')
  $idHlC = (Api $ad POST '/api/docs' @{ soDen = 2006; ngayDen = $nay; soKyHieu = '2006/HL'; coQuan = 'CQ HL'; trichYeu = 'HL Nguyên tử C'; ngayVB = $ngayVbSauHl }).json.id
  $hanTruocVbHl = (Get-Date).AddDays(5).ToString('yyyy-MM-dd')

  # 7a. Nguyên tử khi VB #3 có hanXL < ngayVB -> 400 và VB #1, #2 giữ nguyên
  $rHlAtomVb = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHlA, $idHlB, $idHlC); hanhDong = 'giao'; nguoiXL = 'Cán Bộ Thử'; hanXL = $hanTruocVbHl }
  $dHlAAfter1 = (Api $vtLk GET "/api/docs/$idHlA").json
  $dHlBAfter1 = (Api $vtLk GET "/api/docs/$idHlB").json
  Check ($rHlAtomVb.code -eq 400 -and $dHlAAfter1.nguoiXL -eq '' -and $dHlAAfter1.hanXL -eq '' -and $dHlBAfter1.nguoiXL -eq '' -and $dHlBAfter1.hanXL -eq '') 'nguyên tử: VB #3 có hanXL < ngayVB -> 400, VB #1 và #2 hoàn tác nguyên vẹn'

  # 7b. Tạo lãnh đạo tạm để kiểm tra trình hàng loạt, nguyên tử ChoYKien và lãnh đạo cho ý kiến hàng loạt
  $rHlTaoLd = Api $ad POST '/api/users' @{ username = 'tst_hl_1'; fullname = 'LD Hàng Loạt'; password = $pw; role = 'lanhdao' }
  Check ($rHlTaoLd.code -eq 200) 'tạo tài khoản lãnh đạo tạm tst_hl_1'
  $hlLdId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_hl_1' }).id
  $hlLd = Phien; [void](Api $hlLd POST '/api/login' @{ username = 'tst_hl_1'; password = $pw })
  [void](Api $hlLd POST '/api/thong-bao/da-doc')
  Start-Sleep -Milliseconds 1100

  # Trình hàng loạt (chỉ định trinhCho)
  $rHlTrinh = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHlC, $idHl3); hanhDong = 'trinh'; trinhCho = 'tst_hl_1' }
  $dHlCTr = (Api $vtLk GET "/api/docs/$idHlC").json
  $tbHlLd = (Api $hlLd GET '/api/thong-bao').json
  Check ($rHlTrinh.code -eq 200 -and $rHlTrinh.json.soCapNhat -eq 2 -and $dHlCTr.trinhCho -eq 'tst_hl_1' -and $dHlCTr.trinhLuc -ne '' -and $tbHlLd.soMoi -ge 1) 'hanhDong=trinh với trinhCho -> 200, gắn trinhCho/trinhLuc và thông báo lãnh đạo đích'
  Check ((Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHl1); hanhDong = 'trinh'; trinhCho = 'tst_hl_1' }).code -eq 400) 'trinh văn bản đã Lưu hồ sơ -> 400'
  Check ((Api $hlLd POST '/api/docs/hang-loat' @{ ids = @($idHlA); hanhDong = 'trinh' }).code -eq 403) 'lanhdao gọi hanhDong=trinh -> 403'

  # Bỏ trình idHlA, idHlB (hoặc tạo VB mới khi chưa có lãnh đạo) -> để kiểm tra nguyên tử khi #1, #2 đã được giao xong (không ChoYKien) còn #3 (idHlC) đang ChoYKien
  [void](Api $hlLd PUT "/api/docs/$idHlA" @{ yKien = 'Đã phân công A'; nguoiXL = 'Cán Bộ Thử' })
  [void](Api $hlLd PUT "/api/docs/$idHlB" @{ yKien = 'Đã phân công B'; nguoiXL = 'Cán Bộ Thử' })
  $rHlAtomYk = Api $vtLk POST '/api/docs/hang-loat' @{ ids = @($idHlA, $idHlB, $idHlC); hanhDong = 'giao'; nguoiXL = 'Người Mới Atom' }
  $dHlAAfter2 = (Api $vtLk GET "/api/docs/$idHlA").json
  $dHlBAfter2 = (Api $vtLk GET "/api/docs/$idHlB").json
  Check ($rHlAtomYk.code -eq 403 -and $dHlAAfter2.nguoiXL -eq 'Cán Bộ Thử' -and $dHlBAfter2.nguoiXL -eq 'Cán Bộ Thử') 'nguyên tử: vanthu gửi 3 VB trong đó VB #3 đang ChoYKien -> 403, VB #1 và #2 giữ nguyên'

  # lanhdao giao hàng loạt trên các VB đang ChoYKien -> đóng dấu ykLuc/ykBoi và ghi nhật ký "Lãnh đạo cho ý kiến (hàng loạt)"
  $rHlLdGiao = Api $hlLd POST '/api/docs/hang-loat' @{ ids = @($idHlC, $idHl3); hanhDong = 'giao'; nguoiXL = 'Cán Bộ Thử'; yKien = 'Chỉ đạo hàng loạt' }
  $dHlCLd = (Api $hlLd GET "/api/docs/$idHlC").json
  $dHl3Ld = (Api $hlLd GET "/api/docs/$idHl3").json
  $lsLdHl = @((Api $hlLd GET "/api/docs/$idHlC/lich-su").json | Where-Object { $_.action -eq 'Lãnh đạo cho ý kiến (hàng loạt)' }).Count
  Check ($rHlLdGiao.code -eq 200 -and $dHlCLd.ykBoi -eq 'tst_hl_1' -and $dHlCLd.ykLuc -ne '' -and $dHl3Ld.ykBoi -eq 'tst_hl_1' -and $lsLdHl -ge 1) 'lanhdao giao hàng loạt VB đang ChoYKien -> 200, đóng dấu ykLuc/ykBoi và ghi nhật ký'

  # Dọn tài khoản lãnh đạo tạm
  [void](Api $ad DELETE "/api/users/$hlLdId")

  Nhom 'Đợt 2.2: Bàn giao công việc'
  [void](Api $ad POST '/api/users' @{ username = 'tst_bg_1'; fullname = 'Cán Bộ BG A'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_bg_2'; fullname = 'Cán Bộ BG B'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_bg_3'; fullname = 'Cán Bộ BG C'; password = $pw; role = 'canbo' })
  $bgAId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bg_1' }).id
  $bgBId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bg_2' }).id
  $bgCId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bg_3' }).id
  [void](Api $ad PUT "/api/users/$bgCId" @{ active = $false })
  $bgA = Phien; [void](Api $bgA POST '/api/login' @{ username = 'tst_bg_1'; password = $pw })
  $bgB = Phien; [void](Api $bgB POST '/api/login' @{ username = 'tst_bg_2'; password = $pw })

  # 1. Phân quyền và kiểm tra đầu vào
  Check ((Api $bgA GET '/api/ban-giao?tu=C%C3%A1n%20B%E1%BB%99%20BG%20A').code -eq 403 -and (Api $bgA POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B' }).code -eq 403) 'canbo gọi GET/POST /api/ban-giao -> 403'
  Check ((Api $vtLk GET '/api/ban-giao?tu=').code -eq 400) 'GET /api/ban-giao thiếu tu -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = ''; sang = 'Cán Bộ BG B' }).code -eq 400) 'POST thiếu tu -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = '' }).code -eq 400) 'POST thiếu sang -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'cán bộ bg a' }).code -eq 400) 'POST sang trùng tu -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Không Tồn Tại' }).code -eq 400) 'POST sang không tồn tại -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG C' }).code -eq 400) 'POST sang bị khóa (active=0) -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; docIds = @() }).code -eq 400) 'POST docIds rỗng -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; ghiChu = ('x' * 501) }).code -eq 400) 'POST ghiChu > 500 ký tự -> 400'

  # 2. Tạo dữ liệu bàn giao: trùng chủ trì/phối hợp, đã báo xong phối hợp, đang xin gia hạn, VB đã hoàn thành/lưu hồ sơ
  $idBg1 = (Api $ad POST '/api/docs' @{ soDen = 3001; ngayDen = $nay; soKyHieu = '3001/BG'; coQuan = 'CQ BG'; trichYeu = 'BG chủ trì sang phối hợp'; nguoiXL = 'Cán Bộ BG A, Cán Bộ BG B'; hanXL = $han1 }).json.id
  $idBg2 = (Api $ad POST '/api/docs' @{ soDen = 3002; ngayDen = $nay; soKyHieu = '3002/BG'; coQuan = 'CQ BG'; trichYeu = 'BG đã xử lý'; nguoiXL = 'Cán Bộ BG A'; trangThai = 'Đã xử lý'; ngayXong = $nay }).json.id
  $idBg3 = (Api $ad POST '/api/docs' @{ soDen = 3003; ngayDen = $nay; soKyHieu = '3003/BG'; coQuan = 'CQ BG'; trichYeu = 'BG lưu hồ sơ'; nguoiXL = 'Cán Bộ BG A'; trangThai = 'Lưu hồ sơ'; ngayXong = $nay }).json.id
  $idBg4 = (Api $ad POST '/api/docs' @{ soDen = 3004; ngayDen = $nay; soKyHieu = '3004/BG'; coQuan = 'CQ BG'; trichYeu = 'BG giữ phối hợp khác'; nguoiXL = 'Cán Bộ BG A, Cán Bộ Thử' }).json.id
  Check ((Api $bgB POST "/api/docs/$idBg1/phoi-hop" @{ xong = $true }).code -eq 200) 'chuẩn bị Cán Bộ BG B đã báo xong phối hợp idBg1'
  Check ((Api $bgA POST "/api/docs/$idBg1/xin-gia-han" @{ hanMoi = $han2; lyDo = 'Xin trước khi bàn giao' }).code -eq 200) 'chuẩn bị Cán Bộ BG A đang xin gia hạn idBg1'

  # 3. GET /api/ban-giao loại bỏ VB đã xử lý / lưu hồ sơ và ghi đúng vaiTro
  $tuAEnc = [uri]::EscapeDataString('Cán Bộ BG A')
  $tuBEnc = [uri]::EscapeDataString('Cán Bộ BG B')
  $rBgGetA = Api $vtLk GET "/api/ban-giao?tu=$tuAEnc"
  $idsBgGetA = @($rBgGetA.json.ds | ForEach-Object { $_.id })
  $bg1Item = @($rBgGetA.json.ds | Where-Object { $_.id -eq $idBg1 })[0]
  $rBgGetB = Api $vtLk GET "/api/ban-giao?tu=$tuBEnc"
  $bg1ItemB = @($rBgGetB.json.ds | Where-Object { $_.id -eq $idBg1 })[0]
  Check ($rBgGetA.code -eq 200 -and ($idsBgGetA -contains $idBg1) -and ($idsBgGetA -contains $idBg4) -and -not ($idsBgGetA -contains $idBg2) -and -not ($idsBgGetA -contains $idBg3) -and $bg1Item.vaiTro -eq 'Chủ trì' -and $bg1ItemB.vaiTro -eq 'Phối hợp') 'GET /api/ban-giao chỉ lấy VB chưa xong, đúng vaiTro Chủ trì/Phối hợp'

  # 4. Chặn bàn giao VB đã xong hoặc không thuộc người bàn giao
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; docIds = @($idBg2) }).code -eq 400) 'POST bàn giao VB Đã xử lý -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; docIds = @($idBg3) }).code -eq 400) 'POST bàn giao VB Lưu hồ sơ -> 400'
  Check ((Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG B'; sang = 'Cán Bộ BG A'; docIds = @($idBg4) }).code -eq 400) 'POST bàn giao VB không giao cho tu -> 400'

  # 5. Bàn giao idBg1 (A chủ trì, B phối hợp đã xong) từ A -> b (khác hoa/thường): thăng B làm chủ trì, không lặp, dọn phoi_hop, cập nhật giao_viec, đóng xin_gia_han, ghi lịch sử
  [void](Api $bgB POST '/api/thong-bao/da-doc')
  Start-Sleep -Milliseconds 1100
  $rBg1 = Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'cán bộ bg b'; docIds = @($idBg1); ghiChu = 'Nghỉ phép' }
  $dBg1After = (Api $vtLk GET "/api/docs/$idBg1").json
  $dBg4Still = (Api $vtLk GET "/api/docs/$idBg4").json
  $phBg1 = DemCsdl "SELECT COUNT(*) FROM phoi_hop WHERE docId=$idBg1"
  $gvBg1 = DemCsdl "SELECT COUNT(*) FROM giao_viec WHERE docId=$idBg1 AND fullname='Cán Bộ BG B'"
  $xghBg1 = DemCsdl "SELECT COUNT(*) FROM xin_gia_han WHERE docId=$idBg1 AND duyetLuc IS NULL"
  $lsBg1 = @((Api $vtLk GET "/api/docs/$idBg1/lich-su").json | Where-Object { $_.action -eq 'Bàn giao công việc' -and $_.detail -like '*Cán Bộ BG A*Cán Bộ BG B*Nghỉ phép*' }).Count
  $tbBgB = @((Api $bgB GET '/api/thong-bao').json.ds | Where-Object { $_.docId -eq $idBg1 }).Count
  Check ($rBg1.code -eq 200 -and $rBg1.json.ok -eq $true -and $rBg1.json.soVanBan -eq 1 -and $rBg1.json.boQuaChoYKien -eq 0 -and $dBg1After.nguoiXL -eq 'Cán Bộ BG B' -and $dBg4Still.nguoiXL -eq 'Cán Bộ BG A, Cán Bộ Thử' -and $phBg1 -eq 0 -and $gvBg1 -eq 1 -and $xghBg1 -eq 0 -and $lsBg1 -ge 1 -and $tbBgB -ge 1) "bàn giao A->B thăng B chủ trì không lặp, dọn phoi_hop ($phBg1), đóng xin_gia_han ($xghBg1), ghi giao_viec ($gvBg1)/thông báo ($tbBgB)/lịch sử ($lsBg1)"

  # 6. Có lãnh đạo đang hoạt động: kiểm tra KiemTraKhoa & nguyên tử với VB ChoYKien
  $idBg5 = (Api $ad POST '/api/docs' @{ soDen = 3005; ngayDen = $nay; soKyHieu = '3005/BG'; coQuan = 'CQ BG'; trichYeu = 'BG đang chờ ý kiến'; nguoiXL = 'Cán Bộ BG A' }).json.id
  $idBg6 = (Api $ad POST '/api/docs' @{ soDen = 3006; ngayDen = $nay; soKyHieu = '3006/BG'; coQuan = 'CQ BG'; trichYeu = 'BG thường khi có LD'; nguoiXL = 'Cán Bộ BG A' }).json.id
  [void](Api $ad POST '/api/users' @{ username = 'tst_bg_4'; fullname = 'LD Bàn Giao'; password = $pw; role = 'lanhdao' })
  $bgLdId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bg_4' }).id
  $bgLd = Phien; [void](Api $bgLd POST '/api/login' @{ username = 'tst_bg_4'; password = $pw })
  Check ((Api $vtLk POST "/api/docs/$idBg5/trinh" @{ trinhCho = 'tst_bg_4' }).code -eq 200) 'chuẩn bị idBg5 đang ChoYKien'

  $rBgVtGet = Api $vtLk GET "/api/ban-giao?tu=$tuAEnc"
  $idsBgVtDs = @($rBgVtGet.json.ds | ForEach-Object { $_.id })
  $idsBgVtSkip = @($rBgVtGet.json.boQuaChoYKien | ForEach-Object { $_.id })
  $rBgLdGet = Api $bgLd GET "/api/ban-giao?tu=$tuAEnc"
  $idsBgLdDs = @($rBgLdGet.json.ds | ForEach-Object { $_.id })
  Check (($idsBgVtDs -contains $idBg4) -and ($idsBgVtDs -contains $idBg6) -and -not ($idsBgVtDs -contains $idBg5) -and ($idsBgVtSkip -contains $idBg5) -and ($idsBgLdDs -contains $idBg5) -and @($rBgLdGet.json.boQuaChoYKien).Count -eq 0) 'GET: vanthu thấy idBg5 ở boQuaChoYKien; lanhdao thấy đủ trong ds'

  # Nguyên tử: vanthu gửi docIds có idBg5 (ChoYKien) -> 403 và hoàn tác idBg4, idBg6
  $rBgAtom = Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; docIds = @($idBg4, $idBg6, $idBg5) }
  $dBg4Atom = (Api $vtLk GET "/api/docs/$idBg4").json
  $dBg6Atom = (Api $vtLk GET "/api/docs/$idBg6").json
  $dBg5Atom = (Api $vtLk GET "/api/docs/$idBg5").json
  Check ($rBgAtom.code -eq 403 -and $dBg4Atom.nguoiXL -eq 'Cán Bộ BG A, Cán Bộ Thử' -and $dBg6Atom.nguoiXL -eq 'Cán Bộ BG A' -and $dBg5Atom.nguoiXL -eq 'Cán Bộ BG A') 'nguyên tử: vanthu bàn giao docIds gồm VB ChoYKien -> 403, hoàn tác toàn bộ'

  # vanthu bàn giao toàn bộ (không docIds): bỏ qua idBg5, chuyển idBg4 và idBg6, không chạm idBg2/idBg3
  $rBgAllVt = Api $vtLk POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; ghiChu = 'Chuyển công tác' }
  $dBg4All = (Api $vtLk GET "/api/docs/$idBg4").json
  $dBg6All = (Api $vtLk GET "/api/docs/$idBg6").json
  $dBg5All = (Api $vtLk GET "/api/docs/$idBg5").json
  $dBg2All = (Api $vtLk GET "/api/docs/$idBg2").json
  $dBg3All = (Api $vtLk GET "/api/docs/$idBg3").json
  Check ($rBgAllVt.code -eq 200 -and $rBgAllVt.json.soVanBan -eq 2 -and $rBgAllVt.json.boQuaChoYKien -eq 1 -and $dBg4All.nguoiXL -eq 'Cán Bộ BG B, Cán Bộ Thử' -and $dBg6All.nguoiXL -eq 'Cán Bộ BG B' -and $dBg5All.nguoiXL -eq 'Cán Bộ BG A' -and $dBg2All.nguoiXL -eq 'Cán Bộ BG A' -and $dBg3All.nguoiXL -eq 'Cán Bộ BG A') 'vanthu bàn giao không docIds: chuyển idBg4/idBg6, bỏ qua idBg5 (boQuaChoYKien=1), giữ nguyên VB đã xong'

  # lanhdao bàn giao idBg5 đang ChoYKien -> 200
  $rBgAllLd = Api $bgLd POST '/api/ban-giao' @{ tu = 'Cán Bộ BG A'; sang = 'Cán Bộ BG B'; ghiChu = 'Lãnh đạo bàn giao' }
  $dBg5Ld = (Api $bgLd GET "/api/docs/$idBg5").json
  $lsBg5 = @((Api $bgLd GET "/api/docs/$idBg5/lich-su").json | Where-Object { $_.action -eq 'Bàn giao công việc' }).Count
  Check ($rBgAllLd.code -eq 200 -and $rBgAllLd.json.soVanBan -eq 1 -and $rBgAllLd.json.boQuaChoYKien -eq 0 -and $dBg5Ld.nguoiXL -eq 'Cán Bộ BG B' -and $lsBg5 -ge 1) 'lanhdao bàn giao VB ChoYKien -> 200 và ghi nhật ký'

  # Dọn tài khoản tạm
  [void](Api $ad DELETE "/api/users/$bgLdId")
  [void](Api $ad DELETE "/api/users/$bgAId")
  [void](Api $ad DELETE "/api/users/$bgBId")
  [void](Api $ad DELETE "/api/users/$bgCId")

  Nhom 'Đợt 2.3: Mở rộng GET /api/names (toCongTac & tatCa=1)'
  [void](Api $ad POST '/api/users' @{ username = 'tst_to_1'; fullname = 'Cán Bộ Tổ A'; password = $pw; role = 'canbo'; toCongTac = 'Tổ Nghiệp Vụ' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_to_2'; fullname = 'Cán Bộ Tổ B'; password = $pw; role = 'canbo'; toCongTac = 'Tổ Lưu Trữ' })
  $toAId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_to_1' }).id
  $toBId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_to_2' }).id
  [void](Api $ad PUT "/api/users/$toBId" @{ active = $false })

  $rNames = Api $vtLk GET '/api/names'
  $nmAct = @($rNames.json)
  $uAct = @($nmAct | Where-Object { $_.username -eq 'tst_to_1' })[0]
  $uLockInDef = @($nmAct | Where-Object { $_.username -eq 'tst_to_2' })
  $nhayCamDef = @($uAct.PSObject.Properties.Name | Where-Object { $_ -in 'pwhash', 'salt', 'soDienThoai', 'email', 'noiO', 'ngaySinh' })
  Check ($rNames.code -eq 200 -and $null -ne $uAct -and $uAct.toCongTac -eq 'Tổ Nghiệp Vụ' -and $uLockInDef.Count -eq 0 -and $nhayCamDef.Count -eq 0) 'GET /api/names trả về toCongTac của tài khoản active, loại tài khoản khóa và không kèm thông tin nhạy cảm'

  $rNamesAll = Api $vtLk GET '/api/names?tatCa=1'
  $nmAll = @($rNamesAll.json)
  $uAllAct = @($nmAll | Where-Object { $_.username -eq 'tst_to_1' })[0]
  $uAllLock = @($nmAll | Where-Object { $_.username -eq 'tst_to_2' })[0]
  $nhayCamAll = @($uAllLock.PSObject.Properties.Name | Where-Object { $_ -in 'pwhash', 'salt', 'soDienThoai', 'email', 'noiO', 'ngaySinh' })
  Check ($rNamesAll.code -eq 200 -and $null -ne $uAllAct -and $uAllAct.active -eq 1 -and $uAllAct.toCongTac -eq 'Tổ Nghiệp Vụ' -and $null -ne $uAllLock -and $uAllLock.active -eq 0 -and $uAllLock.toCongTac -eq 'Tổ Lưu Trữ' -and $nhayCamAll.Count -eq 0) 'GET /api/names?tatCa=1 trả về cả tài khoản hoạt động/bị khóa kèm active, toCongTac và không kèm thông tin nhạy cảm'

  # Dọn tài khoản tạm
  [void](Api $ad DELETE "/api/users/$toAId")
  [void](Api $ad DELETE "/api/users/$toBId")

  Nhom 'Đợt 3.1: Tự điền gợi ý từ PDF'
  $asmPdf = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Exe))
  $tPdfPt = $asmPdf.GetType('PdfPhanTich')
  $mPdfPt = $null
  if ($null -ne $tPdfPt) { $mPdfPt = $tPdfPt.GetMethod('PhanTich', [Reflection.BindingFlags]'Public,Static') }
  Check ($null -ne $mPdfPt) 'tồn tại hàm PdfPhanTich.PhanTich(string)'
  if ($null -ne $mPdfPt) {
    $mauCv = "ỦY BAN NHÂN DÂN TỈNH ABC`nCỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM`nĐộc lập - Tự do - Hạnh phúc`nSố: 123/UBND-TH`nngày 15 tháng 03 năm 2026`nKHẨN`nV/v triển khai kế hoạch chuyển đổi số`nKính gửi: Các sở, ban, ngành"
    $kqCv = $mPdfPt.Invoke($null, [object[]]@($mauCv))
    $gCv = $kqCv['goiY']
    Check ($kqCv['coChu'] -eq $true -and $gCv['soKyHieu'] -eq '123/UBND-TH' -and $gCv['ngayVB'] -eq '2026-03-15' -and $gCv['loai'] -eq 'Công văn' -and $gCv['coQuan'] -eq 'ỦY BAN NHÂN DÂN TỈNH ABC' -and $gCv['trichYeu'] -like '*triển khai kế hoạch chuyển đổi số*' -and $gCv['doKhan'] -eq 'Khẩn') 'mẫu Công văn: bóc tách đủ soKyHieu, ngayVB, loai, coQuan, trichYeu, doKhan'

    $mauQd = "SỞ NỘI VỤ`nSố: 45/QĐ-SNV`nngày 02 tháng 04 năm 2026`nQUYẾT ĐỊNH`nVề việc ban hành quy chế làm việc`nCăn cứ Luật Tổ chức chính quyền địa phương"
    $kqQd = $mPdfPt.Invoke($null, [object[]]@($mauQd))
    $gQd = $kqQd['goiY']
    Check ($kqQd['coChu'] -eq $true -and $gQd['loai'] -eq 'Quyết định' -and $gQd['soKyHieu'] -eq '45/QĐ-SNV' -and $gQd['ngayVB'] -eq '2026-04-02' -and $gQd['coQuan'] -eq 'SỞ NỘI VỤ' -and $gQd['trichYeu'].StartsWith('Về việc ban hành quy chế làm việc')) 'mẫu Quyết định: bóc tách đủ loai, soKyHieu, ngayVB, coQuan, trichYeu'

    $mauKhongNham = "ỦY BAN NHÂN DÂN XÃ XYZ`nSố: 9/TB-UBND`nngày 10 tháng 05 năm 2026`nTHÔNG BÁO`nV/v khẩn trương giữ gìn bí mật hồ sơ nhân sự"
    $kqKn = $mPdfPt.Invoke($null, [object[]]@($mauKhongNham))
    $gKn = $kqKn['goiY']
    Check ($kqKn['coChu'] -eq $true -and $gKn['loai'] -eq 'Thông báo' -and $gKn['doKhan'] -eq '' -and $gKn['doMat'] -eq '') 'không nhận nhầm "khẩn trương" thành doKhan và "bí mật" thành doMat'
  }

  function GuiPdfGoiY($sess, [byte[]]$data) {
    try {
      $r = Invoke-WebRequest "$B/api/docs/goi-y-pdf" -Method POST -WebSession $sess -Headers @{ 'X-VBD' = '1' } -Body $data -ContentType 'application/pdf' -UseBasicParsing
      $j = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
      return @{ code = [int]$r.StatusCode; json = $j }
    } catch {
      $resp = $_.Exception.Response
      if ($null -eq $resp) { throw }
      $t = $_.ErrorDetails.Message; $j = $null; try { $j = $t | ConvertFrom-Json } catch {}
      return @{ code = [int]$resp.StatusCode; json = $j }
    }
  }
  function TaoPdfAscii([string]$txt) {
    $stream = "BT /F1 12 Tf 50 700 Td ($txt) Tj ET"
    $pdfTxt = "%PDF-1.4`n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj`n2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj`n3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >> endobj`n4 0 obj << /Length $($stream.Length) >>`nstream`n$stream`nendstream endobj`ntrailer << /Root 1 0 R >>`n%%EOF"
    return [Text.Encoding]::ASCII.GetBytes($pdfTxt)
  }

  $pdfOk = TaoPdfAscii 'So: 88/CV-TEST ngay 10 thang 05 nam 2026'
  $rGoiYOk = GuiPdfGoiY $vtLk $pdfOk
  Check ($rGoiYOk.code -eq 200 -and $rGoiYOk.json.coChu -eq $true -and $rGoiYOk.json.goiY.soKyHieu -eq '88/CV-TEST' -and $rGoiYOk.json.goiY.ngayVB -eq '2026-05-10') 'vanthu gửi PDF có chữ -> 200, bóc tách soKyHieu và ngayVB'

  $pdfRong = [Text.Encoding]::ASCII.GetBytes("%PDF-1.4`n%%EOF")
  $rGoiYRong = GuiPdfGoiY $vtLk $pdfRong
  Check ($rGoiYRong.code -eq 200 -and $rGoiYRong.json.coChu -eq $false) 'vanthu gửi PDF rỗng không chữ -> 200, coChu=false'

  $rGoiYBad = GuiPdfGoiY $vtLk ([Text.Encoding]::ASCII.GetBytes('hello world'))
  Check ($rGoiYBad.code -eq 400) 'dữ liệu không phải PDF -> 400'

  $rGoiYCb = GuiPdfGoiY $cbLk $pdfOk
  Check ($rGoiYCb.code -eq 403) 'canbo gọi POST /api/docs/goi-y-pdf -> 403'

  $ckVtLk = LayCk $vtLk
  Check ((GuiTho "POST /api/docs/goi-y-pdf HTTP/1.1`r`nHost: localhost`r`nX-VBD: 1`r`nContent-Length: 22000000`r`nCookie: vbd=$ckVtLk`r`n`r`n") -eq 413) 'gửi Content-Length > 20 MB vào /api/docs/goi-y-pdf -> 413 trước khi cấp phát'

  Nhom 'Đợt 3.2: Danh mục gợi ý chuẩn hóa'
  $rDmInit = Api $cbLk GET '/api/danh-muc'
  Check ($rDmInit.code -eq 200 -and $null -ne $rDmInit.json.chuan -and @($rDmInit.json.chuan.yKienMau).Count -ge 3 -and @($rDmInit.json.chuan.coQuan).Count -eq 0 -and @($rDmInit.json.chuan.nguoiKy).Count -eq 0) 'GET /api/danh-muc ban đầu trả 200 kèm yKienMau mặc định (>= 3 mục)'

  $etDm = (Api $ad GET '/api/docs').headers['ETag']
  $rDmSave = Api $vtLk PUT '/api/danh-muc' @{
    coQuan   = @('  Sở   Nội Vụ ', 'sở nội vụ', 'UBND Tỉnh A', '')
    nguoiKy  = @('Nguyễn Văn A', '  nguyễn   văn a ', 'Trần Thị B')
    yKienMau = @('Giao phòng TH xử lý', 'giao phòng TH  xử lý', 'Lưu hồ sơ theo dõi')
  }
  $rDmGetSau = Api $vtLk GET '/api/danh-muc'
  $etDmSau = (Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etDm }).code
  Check ($rDmSave.code -eq 200 -and $rDmSave.json.ok -eq $true -and @($rDmSave.json.chuan.coQuan).Count -eq 2 -and $rDmSave.json.chuan.coQuan[0] -eq 'Sở Nội Vụ' -and @($rDmSave.json.chuan.nguoiKy).Count -eq 2 -and @($rDmSave.json.chuan.yKienMau).Count -eq 2 -and @($rDmGetSau.json.chuan.coQuan).Count -eq 2 -and $etDmSau -eq 304) 'vanthu PUT /api/danh-muc lưu & khử trùng hoa/thường/khoảng trắng, không phá ETag GET /api/docs'

  $rDmKeep = Api $vtLk PUT '/api/danh-muc' @{ coQuan = @('Sở Nội Vụ', 'Sở Tài Chính') }
  Check ($rDmKeep.code -eq 200 -and @($rDmKeep.json.chuan.coQuan).Count -eq 2 -and @($rDmKeep.json.chuan.nguoiKy).Count -eq 2 -and @($rDmKeep.json.chuan.yKienMau).Count -eq 2) 'PUT /api/danh-muc bỏ qua khóa nào thì giữ nguyên khóa đó'

  [void](Api $ad POST '/api/users' @{ username = 'tst_dmld_1'; fullname = 'LD Danh Mục'; password = $pw; role = 'lanhdao' })
  $dmLdId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_dmld_1' }).id
  $dmLd = Phien; [void](Api $dmLd POST '/api/login' @{ username = 'tst_dmld_1'; password = $pw })
  Check ($null -ne $dmLdId -and (Api $cbLk PUT '/api/danh-muc' @{ coQuan = @('X') }).code -eq 403 -and (Api $dmLd PUT '/api/danh-muc' @{ coQuan = @('X') }).code -eq 403) 'canbo và lanhdao gọi PUT /api/danh-muc -> 403'
  [void](Api $ad DELETE "/api/users/$dmLdId")

  Check ((Api $vtLk PUT '/api/danh-muc' @{ coQuan = 'không phải mảng' }).code -eq 400) 'PUT /api/danh-muc với kiểu không phải mảng -> 400'
  Check ((Api $vtLk PUT '/api/danh-muc' @{ coQuan = @('A' * 201) }).code -eq 400) 'mục danh mục > 200 ký tự -> 400'
  $ds301 = 1..301 | ForEach-Object { "Cơ quan $_" }
  Check ((Api $vtLk PUT '/api/danh-muc' @{ coQuan = $ds301 }).code -eq 400) 'nhóm danh mục > 300 mục -> 400'

  # Cô lập dữ liệu canbo trên lichSu (Review Focus #4)
  [void](Api $vtLk POST '/api/docs' @{ soDen = 3201; ngayDen = $nay; soKyHieu = '3201/DM'; coQuan = 'Cơ Quan Bí Mật QA'; nguoiKy = 'Ông Ký Bí Mật'; trichYeu = 'VB mật không giao canbo'; nguoiXL = 'Văn Thư Thử' })
  [void](Api $vtLk POST '/api/docs' @{ soDen = 3202; ngayDen = $nay; soKyHieu = '3202/DM'; coQuan = 'Cơ Quan Của Cán Bộ'; nguoiKy = 'Ông Ký Của Cán Bộ'; trichYeu = 'VB giao cho canbo'; nguoiXL = 'Cán Bộ Thử' })
  $dmVtLs = (Api $vtLk GET '/api/danh-muc').json
  $dmCbLs = (Api $cbLk GET '/api/danh-muc').json
  $vtCq = @($dmVtLs.lichSu.coQuan); $vtNk = @($dmVtLs.lichSu.nguoiKy)
  $cbCq = @($dmCbLs.lichSu.coQuan); $cbNk = @($dmCbLs.lichSu.nguoiKy)
  Check (($vtCq -contains 'Cơ Quan Bí Mật QA') -and ($vtNk -contains 'Ông Ký Bí Mật') -and ($vtCq -contains 'Cơ Quan Của Cán Bộ') -and ($cbCq -notcontains 'Cơ Quan Bí Mật QA') -and ($cbNk -notcontains 'Ông Ký Bí Mật') -and ($cbCq -contains 'Cơ Quan Của Cán Bộ') -and ($cbNk -contains 'Ông Ký Của Cán Bộ') -and (@($dmCbLs.chuan.coQuan) -contains 'Sở Tài Chính')) 'cô lập lịch sử canbo: vanthu thấy Cơ Quan Bí Mật QA, canbo chỉ thấy Cơ Quan Của Cán Bộ + chuan'

  Nhom 'Đợt 3.3: Bộ lọc lưu sẵn'
  [void](Api $ad POST '/api/users' @{ username = 'tst_bl_1'; fullname = 'Bộ Lọc User A'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_bl_2'; fullname = 'Bộ Lọc User B'; password = $pw; role = 'canbo' })
  $blAId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bl_1' }).id
  $blBId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bl_2' }).id
  $blA = Phien; [void](Api $blA POST '/api/login' @{ username = 'tst_bl_1'; password = $pw })
  $blB = Phien; [void](Api $blB POST '/api/login' @{ username = 'tst_bl_2'; password = $pw })

  Check ((Api $blA GET '/api/bo-loc').code -eq 200 -and @((Api $blA GET '/api/bo-loc').json).Count -eq 0) 'GET /api/bo-loc ban đầu rỗng'

  $etBl = (Api $ad GET '/api/docs').headers['ETag']
  $rBl1 = Api $blA POST '/api/bo-loc' @{
    ten = '  Hồ sơ   khẩn  '
    cauHinh = @{ q = 'công văn'; nam = '2026'; khan = 'Khẩn'; cuaToi = $true; laKey = 'bị bỏ qua' }
  }
  $rBlGetA = Api $blA GET '/api/bo-loc'
  $etBlSau = (Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etBl }).code
  $blItem1 = @($rBlGetA.json)[0]
  Check ($rBl1.code -eq 200 -and @($rBl1.json).Count -eq 1 -and $rBlGetA.code -eq 200 -and @($rBlGetA.json).Count -eq 1 -and $blItem1.ten -eq 'Hồ sơ khẩn' -and $blItem1.cauHinh.q -eq 'công văn' -and $blItem1.cauHinh.khan -eq 'Khẩn' -and $blItem1.cauHinh.cuaToi -eq $true -and $null -eq $blItem1.cauHinh.laKey -and $etBlSau -eq 304) 'POST /api/bo-loc tạo thành công, trả cauHinh đã lọc whitelist, không phá ETag GET /api/docs'

  Check ((Api $blA POST '/api/bo-loc' @{ ten = 'hồ   sơ KHẨN'; cauHinh = @{ q = 'x' } }).code -eq 409) 'trùng tên bộ lọc (không phân biệt hoa/thường/khoảng trắng) -> 409'
  Check ((Api $blA POST '/api/bo-loc' @{ ten = '   '; cauHinh = @{ q = 'x' } }).code -eq 400) 'tên bộ lọc rỗng -> 400'
  Check ((Api $blA POST '/api/bo-loc' @{ ten = ('A' * 51); cauHinh = @{ q = 'x' } }).code -eq 400) 'tên bộ lọc > 50 ký tự -> 400'
  Check ((Api $blA POST '/api/bo-loc' @{ ten = 'Lỗi cấu hình'; cauHinh = 'chuỗi' }).code -eq 400) 'cauHinh không phải object -> 400'
  Check ((Api $blA POST '/api/bo-loc' @{ ten = 'Cấu hình quá dài'; cauHinh = @{ q = ('x' * 2001) } }).code -eq 400) 'cauHinh JSON > 2000 ký tự -> 400'

  $blId1 = $blItem1.id
  $rBlGetB = Api $blB GET '/api/bo-loc'
  Check ($rBlGetB.code -eq 200 -and @($rBlGetB.json).Count -eq 0) 'User B không thấy bộ lọc của User A'
  Check ((Api $blB DELETE "/api/bo-loc/$blId1").code -eq 404) 'User B xóa bộ lọc của User A -> 404'

  for ($k = 2; $k -le 8; $k++) {
    [void](Api $blA POST '/api/bo-loc' @{ ten = "Lọc $k"; cauHinh = @{ q = "k$k" } })
  }
  Check (@((Api $blA GET '/api/bo-loc').json).Count -eq 8) 'User A lưu tối đa 8 bộ lọc'
  Check ((Api $blA POST '/api/bo-loc' @{ ten = 'Lọc 9'; cauHinh = @{ q = 'k9' } }).code -eq 400) 'tạo bộ lọc thứ 9 -> 400'

  $rBlDel = Api $blA DELETE "/api/bo-loc/$blId1"
  Check ($rBlDel.code -eq 200 -and @($rBlDel.json).Count -eq 7 -and @((Api $blA GET '/api/bo-loc').json).Count -eq 7) 'User A tự xóa bộ lọc của mình -> 200, còn 7 mục'

  # Đổi tên đăng nhập giữ nguyên bộ lọc đã lưu
  Check ((Api $ad PUT "/api/users/$blAId" @{ username = 'tst_bl_3' }).code -eq 200) 'đổi username tst_bl_1 -> tst_bl_3'
  $blA3 = Phien; [void](Api $blA3 POST '/api/login' @{ username = 'tst_bl_3'; password = $pw })
  Check (@((Api $blA3 GET '/api/bo-loc').json).Count -eq 7) 'đổi username vẫn giữ nguyên 7 bộ lọc đã lưu'

  # Xóa tài khoản và tạo lại đúng username đó -> bộ lọc rỗng (Review Focus #2)
  Check ((Api $ad DELETE "/api/users/$blAId").code -eq 200) 'xóa tài khoản tst_bl_3'
  [void](Api $ad POST '/api/users' @{ username = 'tst_bl_3'; fullname = 'Bộ Lọc User A Mới'; password = $pw; role = 'canbo' })
  $blA3NewId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_bl_3' }).id
  $blA3New = Phien; [void](Api $blA3New POST '/api/login' @{ username = 'tst_bl_3'; password = $pw })
  $rBlNewGet = Api $blA3New GET '/api/bo-loc'
  Check ($rBlNewGet.code -eq 200 -and @($rBlNewGet.json).Count -eq 0) 'tạo lại đúng username đã xóa không kế thừa bộ lọc cũ'

  [void](Api $ad DELETE "/api/users/$blA3NewId")
  [void](Api $ad DELETE "/api/users/$blBId")

  Nhom 'Đợt 4.1: Sức khỏe dữ liệu'
  [void](Api $ad POST '/api/users' @{ username = 'tst_sk_1'; fullname = 'Lãnh Đạo SK'; password = $pw; role = 'lanhdao' })
  $skLdId = (@((Api $ad GET '/api/users').json) | Where-Object { $_.username -eq 'tst_sk_1' }).id
  $skLd = Phien; [void](Api $skLd POST '/api/login' @{ username = 'tst_sk_1'; password = $pw })
  Check ((Api $vtLk GET '/api/suc-khoe').code -eq 403) 'vanthu gọi GET /api/suc-khoe -> 403'
  Check ((Api $cbLk GET '/api/suc-khoe').code -eq 403) 'canbo gọi GET /api/suc-khoe -> 403'
  Check ((Api $skLd GET '/api/suc-khoe').code -eq 403) 'lanhdao gọi GET /api/suc-khoe -> 403'
  [void](Api $ad DELETE "/api/users/$skLdId")

  $rSk0 = Api $ad GET '/api/suc-khoe'
  $sk0 = $rSk0.json
  $coNamNay = @($sk0.tepTheoNam | Where-Object { $_.nam -eq "$nam" -and $_.soTep -ge 1 -and $_.dungLuongBytes -gt 0 }).Count -ge 1
  Check ($rSk0.code -eq 200 -and $sk0.oDia.tongBytes -gt 0 -and $sk0.csdlBytes -gt 0 -and $sk0.tongSoTep -ge 1 -and $sk0.tongTepBytes -gt 0 -and $coNamNay -and $sk0.soBanSaoLuu -ge 1 -and $sk0.saoLuuBytes -gt 0) 'admin GET /api/suc-khoe -> 200, đủ oDia, csdlBytes, tepTheoNam năm hiện tại, saoLuu'

  # Kiểm tra thungRac chính xác khi đưa 1 văn bản vào thùng rác
  $skRacTruoc = [int64]$sk0.thungRac
  $docSkRac = (Api $ad POST '/api/docs' @{ soDen = 4101; ngayDen = $nay; soKyHieu = '4101/SK'; coQuan = 'CQ SK'; trichYeu = 'VB thử thùng rác SK' }).json.id
  [void](Api $ad DELETE "/api/docs/$docSkRac")
  $skSauRac = (Api $ad GET '/api/suc-khoe').json
  Check ([int64]$skSauRac.thungRac -eq ($skRacTruoc + 1)) 'thungRac tăng đúng +1 sau khi xóa mềm 1 văn bản'

  # Kiểm tra chuaLuuHoSo: Đã xử lý quá 30 ngày, hoSo rỗng
  $ngay45 = (Get-Date).AddDays(-45).ToString('yyyy-MM-dd')
  $ngay10 = (Get-Date).AddDays(-10).ToString('yyyy-MM-dd')
  $hsTruoc = [int64]$skSauRac.chuaLuuHoSo.tong
  $rSkCu = Api $ad POST '/api/docs' @{ soDen = 4102; ngayDen = $ngay45; soKyHieu = '4102/SK'; coQuan = 'CQ SK'; trichYeu = 'VB quá 30 ngày chưa lập HS'; trangThai = 'Đã xử lý'; ngayXong = $ngay45; hoSo = '' }
  $docSkCu = $rSkCu.json.id
  [void](Api $ad POST '/api/docs' @{ soDen = 4103; ngayDen = $ngay10; soKyHieu = '4103/SK'; coQuan = 'CQ SK'; trichYeu = 'VB mới xong 10 ngày'; trangThai = 'Đã xử lý'; ngayXong = $ngay10; hoSo = '' })
  [void](Api $ad POST '/api/docs' @{ soDen = 4104; ngayDen = $ngay45; soKyHieu = '4104/SK'; coQuan = 'CQ SK'; trichYeu = 'VB cũ đã có số HS'; trangThai = 'Đã xử lý'; ngayXong = $ngay45; hoSo = 'HS-01' })
  $rSkHs1 = Api $ad GET '/api/suc-khoe'
  $skHs1 = $rSkHs1.json
  Check ($rSkCu.code -eq 200 -and $rSkHs1.code -eq 200 -and [int64]$skHs1.chuaLuuHoSo.tong -eq ($hsTruoc + 1) -and @($skHs1.chuaLuuHoSo.ds | Where-Object { $_.id -eq $docSkCu }).Count -eq 1) 'chuaLuuHoSo chỉ tính VB Đã xử lý quá 30 ngày và hoSo rỗng (+1)'

  [void](Api $ad PUT "/api/docs/$docSkCu" @{ trangThai = 'Lưu hồ sơ'; hoSo = 'HS-4102' })
  $rSkHs2 = Api $ad GET '/api/suc-khoe'
  $skHs2 = $rSkHs2.json
  Check ($rSkHs2.code -eq 200 -and [int64]$skHs2.chuaLuuHoSo.tong -eq $hsTruoc -and @($skHs2.chuaLuuHoSo.ds | Where-Object { $_.id -eq $docSkCu }).Count -eq 0) 'chuyển sang Lưu hồ sơ / điền hoSo thì chuaLuuHoSo giảm lại đúng 1'

  # Review Focus #1: sau khi khôi phục một bản sao lưu DB, GET /api/suc-khoe trả 200 cleanly
  $bkSk = (Api $ad POST '/api/backup').json.file
  $rRestSk = Api $ad POST '/api/restore' @{ name = $bkSk }
  [void](Api $ad POST '/api/login' @{ username = 'quantri'; password = $pw })
  $rSkRest = Api $ad GET '/api/suc-khoe'
  Check ($rRestSk.code -eq 200 -and $rSkRest.code -eq 200 -and $rSkRest.json.oDia.tongBytes -gt 0 -and $rSkRest.json.csdlBytes -gt 0) 'sau khôi phục sao lưu DB, GET /api/suc-khoe trả 200 cleanly'

  Nhom 'Đợt 4.2: API nhắc việc Máy trạm'
  [void](Api $ad POST '/api/users' @{ username = 'tst_tramcb_1'; fullname = 'Cán Bộ Trạm Thử'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_tramvt_1'; fullname = 'Văn Thư Trạm Thử'; password = $pw; role = 'vanthu' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_tramdmk_1'; fullname = 'Người Đổi MK Trạm'; password = '123456'; role = 'canbo'; phaiDoiMatKhau = $true })
  [void](Api $ad POST '/api/users' @{ username = 'tst_tramlk_1'; fullname = 'Thử Khóa Trạm'; password = $pw; role = 'canbo' })
  $trUsers = @((Api $ad GET '/api/users').json)
  $trCbId = ($trUsers | Where-Object { $_.username -eq 'tst_tramcb_1' }).id
  $trVtId = ($trUsers | Where-Object { $_.username -eq 'tst_tramvt_1' }).id
  $trDmkId = ($trUsers | Where-Object { $_.username -eq 'tst_tramdmk_1' }).id
  $trLockId = ($trUsers | Where-Object { $_.username -eq 'tst_tramlk_1' }).id

  Check ((Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw } @{ 'X-Khac' = '1' }).code -eq 403) 'dang-nhap thiếu X-VBD -> 403'
  Check ((Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = 'sai-mat-khau' }).code -eq 401) 'dang-nhap sai mật khẩu -> 401'
  Check ((Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramdmk_1'; password = '123456' }).code -eq 403) 'dang-nhap tài khoản doiMk=1 -> 403'

  $etTram0 = (Api $ad GET '/api/docs').headers['ETag']
  $rTrCb1 = Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw; tenMay = 'MAY-CB-01' }
  $rTrCb2 = Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw; tenMay = 'MAY-CB-02' }
  $rTrVt1 = Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramvt_1'; password = $pw; tenMay = 'MAY-VT-01' }
  $etTramDn = (Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etTram0 }).code
  $tokCb1 = $rTrCb1.json.token
  $tokCb2 = $rTrCb2.json.token
  $tokVt1 = $rTrVt1.json.token
  Check ($rTrCb1.code -eq 200 -and $tokCb1 -match '^[0-9a-f]{64}$' -and $rTrCb1.json.fullname -eq 'Cán Bộ Trạm Thử' -and $rTrCb1.json.role -eq 'canbo' -and $rTrCb1.json.phienBan -eq $pb -and $etTramDn -eq 304) 'dang-nhap hợp lệ -> 200, token 64-hex, fullname, role, phienBan, không phá ETag GET /api/docs'

  $rVtBase = Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVt1 }
  $vtBaseQuaHan = [int]$rVtBase.json.quaHan
  $vtBaseDenHan = [int]$rVtBase.json.denHan
  $qua = (Get-Date).AddDays(-2).ToString('yyyy-MM-dd')
  [void](Api $ad POST '/api/docs' @{ soDen = 4201; ngayDen = $nay; soKyHieu = '4201/TR'; coQuan = 'CQ TR'; trichYeu = 'TRAM_SECRET_ASSIGNED_OVERDUE'; nguoiXL = 'Cán Bộ Trạm Thử'; hanXL = $qua })
  [void](Api $ad POST '/api/docs' @{ soDen = 4202; ngayDen = $nay; soKyHieu = '4202/TR'; coQuan = 'CQ TR'; trichYeu = 'TRAM_SECRET_ASSIGNED_TODAY'; nguoiXL = 'Cán Bộ Trạm Thử'; hanXL = $nay })
  [void](Api $ad POST '/api/docs' @{ soDen = 4203; ngayDen = $nay; soKyHieu = '4203/TR'; coQuan = 'CQ TR'; trichYeu = 'TRAM_SECRET_UNASSIGNED_OVERDUE'; nguoiXL = 'Văn Thư Trạm Thử'; hanXL = $qua })
  [void](Api $ad POST '/api/docs' @{ soDen = 4204; ngayDen = $nay; soKyHieu = '4204/TR'; coQuan = 'CQ TR'; trichYeu = 'TRAM_SECRET_DONE_OVERDUE'; nguoiXL = 'Cán Bộ Trạm Thử'; hanXL = $qua; trangThai = 'Đã xử lý'; ngayXong = $nay })

  $etTram1 = (Api $ad GET '/api/docs').headers['ETag']
  $rTtCb = Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCb1 }
  $rTtVt = Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVt1 }
  $ttCbJson = ($rTtCb.json | ConvertTo-Json -Compress)
  Check ($rTtCb.code -eq 200 -and $rTtCb.json.fullname -eq 'Cán Bộ Trạm Thử' -and $rTtCb.json.phienBan -eq $pb -and [int]$rTtCb.json.quaHan -eq 1 -and [int]$rTtCb.json.denHan -eq 1 -and [int]$rTtCb.json.soMoi -ge 2 -and $rTtCb.json.mucMoiNhat.Length -gt 0 -and -not $ttCbJson.Contains('trichYeu') -and -not $ttCbJson.Contains('TRAM_SECRET')) 'canbo GET /api/tram-nhac/tom-tat đếm đúng VB được giao, không lộ trichYeu/nội dung'
  Check ($rTtVt.code -eq 200 -and [int]$rTtVt.json.quaHan -eq ($vtBaseQuaHan + 2) -and [int]$rTtVt.json.denHan -eq ($vtBaseDenHan + 1)) 'vanthu GET /api/tram-nhac/tom-tat đếm toàn cơ quan'

  # Token trạm là read-only scope: không dùng được ở API khác
  Check ((Api (Phien) GET '/api/docs' $null @{ 'X-VBD-Tram' = $tokVt1 }).code -eq 401) 'X-VBD-Tram gọi GET /api/docs không cookie -> 401'
  Check ((Api (Phien) POST '/api/docs' @{ soDen = 4299; ngayDen = $nay; trichYeu = 'X' } @{ 'X-VBD' = '1'; 'X-VBD-Tram' = $tokVt1 }).code -eq 401) 'X-VBD-Tram gọi POST /api/docs không cookie -> 401'
  Check ((Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = ('0' * 64) }).code -eq 401) 'token trạm sai -> 401'

  # Ghi tram_token dùng ExecPhu: không phá ETag của GET /api/docs (so với sau khi tạo VB)
  $rDelTok1 = Api (Phien) DELETE '/api/tram-nhac' $null @{ 'X-VBD' = '1'; 'X-VBD-Tram' = $tokCb1 }
  $etTram2 = (Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etTram1 }).code
  Check ($rDelTok1.code -eq 200 -and [int]$rDelTok1.json.daThuHoi -eq 1 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCb1 }).code -eq 401 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCb2 }).code -eq 200 -and $etTram2 -eq 304) 'DELETE bằng X-VBD-Tram thu hồi đúng 1 token, không phá ETag GET /api/docs'
  Check ((Api $ad GET '/api/docs' $null @{ 'If-None-Match' = $etTram0 }).code -eq 200) 'ETag ban đầu đã thay đổi do thêm VB (xác nhận kiểm tra ETag hoạt động)'

  # Thu hồi qua cookie và phân quyền admin ?userId=
  $sessTrCb = Phien; [void](Api $sessTrCb POST '/api/login' @{ username = 'tst_tramcb_1'; password = $pw })
  $tokCb3 = (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw; tenMay = 'MAY-CB-03' }).json.token
  Check ((Api $sessTrCb DELETE "/api/tram-nhac?userId=$trVtId").code -eq 403) 'canbo thu hồi token người khác -> 403'
  $rDelSelf = Api $sessTrCb DELETE '/api/tram-nhac'
  Check ($rDelSelf.code -eq 200 -and [int]$rDelSelf.json.daThuHoi -eq 2 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCb2 }).code -eq 401 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCb3 }).code -eq 401 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVt1 }).code -eq 200) 'DELETE bằng cookie tự thu hồi toàn bộ token của mình, không ảnh hưởng người khác'
  $rDelAd = Api $ad DELETE "/api/tram-nhac?userId=$trVtId"
  Check ($rDelAd.code -eq 200 -and [int]$rDelAd.json.daThuHoi -eq 1 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVt1 }).code -eq 401) 'admin DELETE ?userId= thu hồi toàn bộ token của người khác'

  # Đổi mật khẩu và khóa tài khoản thu hồi ngay tram_token
  $tokCbPw = (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw; tenMay = 'MAY-CB-PW' }).json.token
  $pw2 = $pw + '9'
  $rChgPw = Api $sessTrCb POST '/api/password' @{ old = $pw; new = $pw2 }
  Check ($rChgPw.code -eq 200 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCbPw }).code -eq 401) 'đổi mật khẩu thu hồi ngay tram_token'

  $tokCbLock = (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramcb_1'; password = $pw2; tenMay = 'MAY-CB-LK' }).json.token
  $rLock = Api $ad PUT "/api/users/$trCbId" @{ active = $false }
  Check ($rLock.code -eq 200 -and (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokCbLock }).code -eq 401) 'khóa tài khoản thu hồi ngay tram_token'

  # Chia sẻ khóa brute-force giữa /api/tram-nhac/dang-nhap và /api/login (QA Wave A C1)
  $sai5 = @(1..5 | ForEach-Object { (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramlk_1'; password = 'sai' }).code })
  Check (($sai5 -join ',') -eq '401,401,401,401,401' -and (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramlk_1'; password = $pw }).code -eq 429 -and (Api (Phien) POST '/api/login' @{ username = 'tst_tramlk_1'; password = $pw }).code -eq 429) 'sai 5 lần trên dang-nhap máy trạm -> 429 chung với /api/login'

  # Khôi phục sao lưu phải xóa sạch tram_token để không hồi sinh token cũ
  $tokVtRestore = (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_tramvt_1'; password = $pw; tenMay = 'MAY-VT-RS' }).json.token
  $okTruocRs = (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVtRestore }).code
  $bkTram = (Api $ad POST '/api/backup').json.file
  $rRestTram = Api $ad POST '/api/restore' @{ name = $bkTram }
  [void](Api $ad POST '/api/login' @{ username = 'quantri'; password = $pw })
  $codeSauRs = (Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $tokVtRestore }).code
  Check ($okTruocRs -eq 200 -and $rRestTram.code -eq 200 -and $codeSauRs -eq 401) 'khôi phục sao lưu DB xóa sạch tram_token (token cũ -> 401)'

  [void](Api $ad DELETE "/api/users/$trCbId")
  [void](Api $ad DELETE "/api/users/$trVtId")
  [void](Api $ad DELETE "/api/users/$trDmkId")
  [void](Api $ad DELETE "/api/users/$trLockId")

  Nhom 'Khay nhắc việc máy trạm – mã hóa DPAPI'
  $khayType = $asmS.GetType('KhayMayTram')
  $tokMau = 'TOK_SECRET_DPAPI_9876543210'
  $mauJson = "{`"url`":`"http://127.0.0.1:8080`",`"token`":`"$tokMau`",`"fullname`":`"Cán Bộ Thử DPAPI`"}"
  $plainBytes = [Text.Encoding]::UTF8.GetBytes($mauJson)
  $cipherBytes = [byte[]]$khayType.GetMethod('MaHoaDpapi').Invoke($null, @(,$plainBytes))
  $decBytes = [byte[]]$khayType.GetMethod('GiaiMaDpapi').Invoke($null, @(,$cipherBytes))
  $cipherUtf8 = [Text.Encoding]::UTF8.GetString($cipherBytes)
  $cipherUni = [Text.Encoding]::Unicode.GetString($cipherBytes)
  $decText = [Text.Encoding]::UTF8.GetString($decBytes)
  Check ($cipherBytes.Length -gt $plainBytes.Length -and -not $cipherUtf8.Contains($tokMau) -and -not $cipherUni.Contains($tokMau) -and $decText -eq $mauJson) 'KhayMayTram.MaHoaDpapi/GiaiMaDpapi mã hóa khứ hồi đúng và bản mã không lộ token'
  $chuanUrl = $khayType.GetMethod('ChuanHoaUrlAnToan')
  $normUrl = $asmS.GetType('Launcher').GetMethod('NormalizeUrl')
  $uBad1 = $normUrl.Invoke($null, @('http://127.0.0.1:8080"calc.exe'))
  $uBad2 = $normUrl.Invoke($null, @('http://127.0.0.1:8080\'))
  $uBad3 = $chuanUrl.Invoke($null, @('http://127.0.0.1:8080"calc.exe'))
  $uBad4 = $chuanUrl.Invoke($null, @('http://127.0.0.1:8080\'))
  $uOk1 = $chuanUrl.Invoke($null, @('http://127.0.0.1:8080'))
  $uOk2 = $chuanUrl.Invoke($null, @('http://[::1]:8080'))
  $uHttps = $normUrl.Invoke($null, @('https://qlvb.donvi.gov.vn'))
  Check ($uBad1 -eq '' -and $uBad2 -eq '' -and $uBad3 -eq '' -and $uBad4 -eq '' -and $uOk1 -ceq 'http://127.0.0.1:8080' -and $uOk2 -ceq 'http://[::1]:8080' -and $uHttps -ceq 'https://qlvb.donvi.gov.vn') 'NormalizeUrl/ChuanHoaUrlAnToan chặn dấu ngoặc kép & gạch chéo ngược, giữ nguyên https:// chuẩn 443'

  Nhom 'Hồi quy QA sau 4 đợt (Gói 1)'
  # C1: Liên kết VB mật không lộ trích yếu qua lich-su cho canbo
  [void](Api $ad POST '/api/users' @{ username = 'tst_qacb_1'; fullname = 'Cán Bộ QA Một'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_qacb_2'; fullname = 'Cán Bộ QA Hai'; password = $pw; role = 'canbo' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_qald_1'; fullname = 'Lãnh Đạo QA Một'; password = $pw; role = 'lanhdao' })
  [void](Api $ad POST '/api/users' @{ username = 'tst_qald_2'; fullname = 'Lãnh Đạo QA Hai'; password = $pw; role = 'lanhdao' })
  $qaUsers = @((Api $ad GET '/api/users').json)
  $qaCb1Id = ($qaUsers | Where-Object { $_.username -eq 'tst_qacb_1' }).id
  $qaCb2Id = ($qaUsers | Where-Object { $_.username -eq 'tst_qacb_2' }).id
  $qaLd1Id = ($qaUsers | Where-Object { $_.username -eq 'tst_qald_1' }).id
  $qaLd2Id = ($qaUsers | Where-Object { $_.username -eq 'tst_qald_2' }).id
  $qaCb1 = Phien; [void](Api $qaCb1 POST '/api/login' @{ username = 'tst_qacb_1'; password = $pw })
  $qaLd1 = Phien; [void](Api $qaLd1 POST '/api/login' @{ username = 'tst_qald_1'; password = $pw })

  $qaDocA = (Api $ad POST '/api/docs' @{ soDen = 4901; ngayDen = $nay; soKyHieu = '4901/QA-A'; coQuan = 'CQ QA'; trichYeu = 'VB công khai QA' }).json.id
  [void](Api $qaLd1 PUT "/api/docs/$qaDocA" @{ nguoiXL = 'Cán Bộ QA Một' })
  $qaDocB = (Api $ad POST '/api/docs' @{ soDen = 4902; ngayDen = $nay; soKyHieu = '4902/TM-BI-MAT'; coQuan = 'CQ QA'; trichYeu = 'BI_MAT_KHONG_DUOC_LO_QA'; doMat = 'Tuyệt mật' }).json.id
  [void](Api $qaLd1 PUT "/api/docs/$qaDocB" @{ nguoiXL = 'Cán Bộ QA Hai' })
  [void](Api $ad POST "/api/docs/$qaDocA/lien-ket" @{ lienQuanId = $qaDocB; loai = 'Liên quan' })
  $qaLs = @((Api $qaCb1 GET "/api/docs/$qaDocA/lich-su").json)
  $qaLo = @($qaLs | Where-Object { $_.detail -like '*4902/TM-BI-MAT*' -or $_.detail -like '*BI_MAT_KHONG_DUOC_LO_QA*' }).Count
  Check ($qaLo -eq 0) 'C1: lịch sử liên kết không làm lộ số ký hiệu/trích yếu VB mật cho cán bộ không được giao'

  # C2: DELETE /api/tram-nhac gửi X-VBD-Tram sai kèm cookie web -> 401, không xóa token thiết bị thật
  $qaTok = (Api (Phien) POST '/api/tram-nhac/dang-nhap' @{ username = 'tst_qacb_1'; password = $pw; tenMay = 'MAY-QA-1' }).json.token
  $qaDelBad = Api $qaCb1 DELETE '/api/tram-nhac' $null @{ 'X-VBD' = '1'; 'X-VBD-Tram' = ('a' * 64) }
  $qaStillOk = Api (Phien) GET '/api/tram-nhac/tom-tat' $null @{ 'X-VBD-Tram' = $qaTok }
  Check ($qaDelBad.code -eq 401 -and $qaStillOk.code -eq 200 -and $qaStillOk.json.mucMoiNhat -match '^[^|]+\|\d+\|') 'C2 & M2: DELETE X-VBD-Tram sai không rơi xuống cookie web xóa máy khác; mucMoiNhat có khóa loai|docId|at'

  # C3: HangLoat trinh chặn 409 khi VB đang ChoYKien
  $qaDocC = (Api $ad POST '/api/docs' @{ soDen = 4903; ngayDen = $nay; soKyHieu = '4903/QA-C'; coQuan = 'CQ QA'; trichYeu = 'VB chờ ý kiến QA'; trinhCho = 'tst_qald_1' }).json.id
  $qaHlTr = Api $ad POST '/api/docs/hang-loat' @{ ids = @($qaDocC); hanhDong = 'trinh'; trinhCho = 'tst_qald_2' }
  Check ($qaHlTr.code -eq 409) 'C3: thao tác hàng loạt trình lãnh đạo chặn 409 khi văn bản đang chờ ý kiến'

  # M5: BanGiao từ B sang A (A đã có trong nguoiXL) không ghi đè ngayChuyen
  $qaDocD = (Api $ad POST '/api/docs' @{ soDen = 4904; ngayDen = $nay; soKyHieu = '4904/QA-D'; coQuan = 'CQ QA'; trichYeu = 'VB giao 2 người QA' }).json.id
  [void](Api $qaLd1 PUT "/api/docs/$qaDocD" @{ nguoiXL = 'Cán Bộ QA Một, Cán Bộ QA Hai' })
  $ngChTruoc = ((Api $ad GET '/api/docs').json | Where-Object { $_.id -eq $qaDocD }).ngayChuyen
  Start-Sleep -Seconds 2
  $qaBg = Api $ad POST '/api/ban-giao' @{ tu = 'Cán Bộ QA Hai'; sang = 'Cán Bộ QA Một'; docIds = @($qaDocD) }
  $ngChSau = ((Api $ad GET '/api/docs').json | Where-Object { $_.id -eq $qaDocD }).ngayChuyen
  Check ($qaBg.code -eq 200 -and $ngChTruoc -eq $ngChSau) 'M5: bàn giao sang người đã có trong nguoiXL không ghi đè ngayChuyen'

  # M6: PdfPhanTich không bắt nhầm ngày/trích dẫn TỐI MẬT/HỎA TỐC/V/v
  $qaPdfTxt = "ỦY BAN NHÂN DÂN TỈNH QA`nSố 05/03/2026`nQUYẾT ĐỊNH`nVề việc ban hành quy chế nội bộ`nCăn cứ công văn V/v hướng dẫn khác`nLưu ý tài liệu TỐI MẬT và gửi HỎA TỐC"
  $qaPtRes = $mPdfPt.Invoke($null, [object[]]@($qaPdfTxt))
  $qaGy = $qaPtRes['goiY']
  Check ($qaGy['soKyHieu'] -eq '' -and $qaGy['doKhan'] -eq '' -and $qaGy['doMat'] -eq '' -and $qaGy['trichYeu'] -eq 'Về việc ban hành quy chế nội bộ') 'M6: PdfPhanTich không nhận nhầm ngày thành số ký hiệu, không nhận nhầm TỐI MẬT/HỎA TỐC/V/v trong nội dung'

  # L2: LocDanhMuc & TaoBoLoc chặn object/array không hợp lệ -> 400
  Check ((Api $ad PUT '/api/danh-muc' @{ coQuan = @(@{ bad = 1 }); nguoiKy = @(); yKienMau = @() }).code -eq 400) 'L2: PUT /api/danh-muc chặn mục không phải chuỗi -> 400'
  Check ((Api $ad POST '/api/bo-loc' @{ ten = 'Lọc lỗi'; cauHinh = @{ q = @{ nested = 1 } } }).code -eq 400) 'L2: POST /api/bo-loc chặn giá trị cấu hình lồng object -> 400'

  # Hồi quy QA Vòng 2 (Gói A): R2-M2, R2-L1, R2-L3
  $qaDocE = (Api $ad POST '/api/docs' @{ soDen = 4905; ngayDen = $nay; soKyHieu = '4905/QA-E'; coQuan = 'CQ QA'; trichYeu = 'VB kiểm tra khóa trangThai rỗng' }).json.id
  [void](Api $qaLd1 PUT "/api/docs/$qaDocE" @{ nguoiXL = 'Cán Bộ QA Một'; trangThai = 'Đang xử lý' })
  [void](Api $ad POST "/api/docs/$qaDocE/trinh" @{ trinhCho = 'tst_qald_1' })
  $rBypassTt = Api $qaCb1 PUT "/api/docs/$qaDocE" @{ trangThai = '' }
  $dEAfter = (Api $ad GET "/api/docs/$qaDocE").json
  Check ($rBypassTt.code -eq 403 -and $dEAfter.trangThai -eq 'Đang xử lý') 'R2-M2: gửi trangThai rỗng khi đang ChoYKien bị chặn 403, không đổi về Chờ xử lý'
  $cleanName = $asmS.GetType('App').GetMethod('CleanName', [Reflection.BindingFlags]'NonPublic,Static')
  $cnBidi = $cleanName.Invoke($null, @("baocao" + [char]0x202E + "fdp.docx"))
  Check ($cnBidi -ceq 'baocaofdp.docx') 'R2-L1: CleanName lọc bỏ ký tự đảo chiều Unicode Bidi (U+202E)'
  Check ((Api $ad POST '/api/backup/noi-them' @{ path = 'D:' }).code -eq 400) 'R2-L3: DatNoiThem từ chối đường dẫn tương đối theo ổ đĩa (D:)'

  # Hồi quy QA Vòng 3 (Gói 3A): PDF nhiều dòng thật qua POST /api/docs/goi-y-pdf, thứ tự /Pages /Kids, CMap bfrange > 4096, dấu cũ PdfPhanTich
  $streamMulti = "BT /F1 12 Tf 50 750 Td (UBND TINH QA) Tj 0 -16 Td (So: 12/2026/ CV-STC) Tj 0 -16 Td (ngay 15 thang 03 nam 2026) Tj 0 -16 Td (V/v trien khai du toan nam 2026) Tj ET"
  $pdfMulti = [Text.Encoding]::ASCII.GetBytes("%PDF-1.4`n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj`n2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj`n3 0 obj << /Type /Page /Parent 2 0 R /Contents 4 0 R >> endobj`n4 0 obj << /Length $($streamMulti.Length) >>`nstream`n$streamMulti`nendstream endobj`ntrailer << /Root 1 0 R >>`n%%EOF")
  $rMulti = GuiPdfGoiY $ad $pdfMulti
  Check ($rMulti.code -eq 200 -and $rMulti.json.coChu -eq $true -and $rMulti.json.goiY.soKyHieu -eq '12/2026/CV-STC' -and $rMulti.json.goiY.loai -eq 'Công văn' -and $rMulti.json.goiY.coQuan -eq 'UBND TINH QA' -and $rMulti.json.goiY.trichYeu -like '*trien khai du toan*') "R3-N1: POST /api/docs/goi-y-pdf giữ xuống dòng Td trong trang thật (so=$($rMulti.json.goiY.soKyHieu), cq=$($rMulti.json.goiY.coQuan), ty=$($rMulti.json.goiY.trichYeu))"

  $mPdfExt = $asmS.GetType('PdfText').GetMethod('Extract', [Reflection.BindingFlags]'Public,Static')
  $pdfKids = [Text.Encoding]::ASCII.GetBytes("%PDF-1.4`n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj`n2 0 obj << /Type /Pages /Kids [5 0 R 3 0 R] /Count 2 >> endobj`n3 0 obj << /Type /Page /Parent 2 0 R /Contents 4 0 R >> endobj`n4 0 obj << /Length 28 >>`nstream`nBT (PAGE TWO TEXT) Tj ET`nendstream endobj`n5 0 obj << /Type /Page /Parent 2 0 R /Contents 6 0 R >> endobj`n6 0 obj << /Length 28 >>`nstream`nBT (PAGE ONE TEXT) Tj ET`nendstream endobj`ntrailer << /Root 1 0 R >>`n%%EOF")
  $txtKids = $mPdfExt.Invoke($null, @(,$pdfKids))
  Check ($txtKids -eq "PAGE ONE TEXT`nPAGE TWO TEXT") "R3-C4: PdfText.Extract đọc đúng thứ tự /Pages /Kids ($txtKids)"

  $qaOldTone = "SỞ NỘI VỤ`nCỘNG HOÀ XÃ HỘI`nCHỦ NGHĨA VIỆT NAM`nSố: 12/2026/ BC-SNV`nHOẢ TỐC`nBÁO CÁO`nTình hình thực hiện"
  $rOldTone = $mPdfPt.Invoke($null, [object[]]@($qaOldTone))['goiY']
  Check ($rOldTone['coQuan'] -eq 'SỞ NỘI VỤ' -and $rOldTone['soKyHieu'] -eq '12/2026/BC-SNV' -and $rOldTone['doKhan'] -eq 'Hỏa tốc') 'R3-M4: PdfPhanTich nhận diện đúng dấu cũ CỘNG HOÀ/HOẢ TỐC và số có khoảng trắng sau / thứ hai'

  # Hồi quy QA Vòng 3 (Gói 3B): giới hạn độ dài trường SaveDoc (R3-C6), ngayXong < ngayDen (R3-L4), body chưa đăng nhập > 64KB (R3-C5)
  $rDai = Api $ad POST '/api/docs' @{ soDen = 4910; ngayDen = $nay; soKyHieu = ('A' * 250); coQuan = 'CQ QA'; trichYeu = 'Kiểm tra độ dài' }
  Check ($rDai.code -eq 400) 'R3-C6: SaveDoc chặn soKyHieu dài quá 200 ký tự -> 400'
  $rNx = Api $ad POST '/api/docs' @{ soDen = 4911; ngayDen = $nay; soKyHieu = '4911/QA'; coQuan = 'CQ QA'; trichYeu = 'Kiểm tra ngayXong'; trangThai = 'Đã xử lý'; ngayXong = '2020-01-01' }
  Check ($rNx.code -eq 400) 'R3-L4: SaveDoc chặn ngayXong trước ngayDen -> 400'
  $rAnBig = Api $an POST '/api/login' @{ username = 'admin'; password = ('x' * 70000) }
  Check ($rAnBig.code -eq 413) 'R3-C5: Yêu cầu JSON chưa đăng nhập vượt 64 KB bị chặn 413'

  [void](Api $ad DELETE "/api/users/$qaCb1Id")
  [void](Api $ad DELETE "/api/users/$qaCb2Id")
  [void](Api $ad DELETE "/api/users/$qaLd1Id")
  [void](Api $ad DELETE "/api/users/$qaLd2Id")
}
finally {
  try { Stop-Process -Id $p.Id -Force -ErrorAction Stop } catch {}
  Start-Sleep -Milliseconds 500
  Remove-Item $tmp, $usb -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($sai.Count -eq 0) { Write-Host "TẤT CẢ ĐẠT ($dat mục)" -ForegroundColor Green; exit 0 }
Write-Host "CÓ $($sai.Count) MỤC SAI (đạt $dat):" -ForegroundColor Red
$sai | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
exit 1
