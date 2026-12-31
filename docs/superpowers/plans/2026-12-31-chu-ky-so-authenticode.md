# Kế hoạch triển khai Chữ ký số Authenticode linh hoạt (Phương án 3) — QLVB

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bổ sung quy trình ký số Windows Authenticode (SHA-256 + dấu thời gian RFC 3161) linh hoạt ngay trong bước biên dịch/phát hành cho `Quản lý văn bản đến.exe` (tương thích cả chứng chỉ tự ký nội bộ 0đ lẫn chứng chỉ CA công cộng / USB Token EV / Microsoft Trusted Signing), kèm công cụ cài tin cậy `.cer` 1 lần an toàn cho máy mới trong mạng LAN mà không phá cơ chế tự cập nhật `phien-ban.json`.

**Architecture:** Tệp `Quản lý văn bản đến.exe` được ký Authenticode **một lần duy nhất trên máy phát hành** ngay sau `src\build.bat` và **trước** `cong-cu\dong-goi.ps1` (để mã băm SHA-256 trong `phien-ban.json` luôn khớp với tệp `.exe` đã ký). Khóa bí mật (`.pfx` + mật khẩu mã hóa DPAPI `CurrentUser`) lưu cô lập ngoài kho mã tại `%USERPROFILE%\.qlvb-khoa\` (giống `khoa-ky.xml`), không bao giờ đưa vào repo hay gói cài; gói phát hành chỉ đính kèm tệp chứng chỉ công khai `.cer` và kịch bản cài tin cậy 1 lần (`cai-tin-cay-may-moi.ps1` / `.bat`) có kiểm tra khớp `Thumbprint` và hỗ trợ triển khai tự động qua GPO.

**Tech Stack:** Windows PowerShell 5.1 (tích hợp sẵn `New-SelfSignedCertificate`, `Export-PfxCertificate`, `Set-AuthenticodeSignature`, `Get-AuthenticodeSignature`, .NET DPAPI `System.Security.Cryptography.ProtectedData`), tự động ưu tiên `signtool.exe` nếu máy có Windows SDK (cho EV Token / Trusted Signing), giữ nguyên C# 5 / `csc.exe` và không yêu cầu cài thêm thư viện ngoài.

**Spec:** Phương án 3 đã được người dùng duyệt trong phiên trò chuyện ngày 2026-12-31 (ký linh hoạt 1 lần ở máy build + công cụ cài tin cậy 1 lần cho máy mới LAN + hướng dẫn nộp duyệt False Positive cho AV).

## Global Constraints
- Không bao giờ tự sửa hay ký lại tệp `.exe` trên máy người dùng cuối (tránh lệch SHA-256 với `phien-ban.json` trong `src\CapNhat.cs` và tránh kích hoạt cảnh báo heuristic của Antivirus).
- Không bao giờ đưa khóa bí mật (`*.pfx`, `*.p12`, `*.pvk`, `*.dpapi`, `mat-khau-ky*`) vào kho Git hoặc vào gói `.zip` phát hành.
- Chạy được ngay trên Windows PowerShell 5.1 không cần cài thêm phần mềm/SDK (dùng `Set-AuthenticodeSignature` sẵn có; tự dùng `signtool.exe` nếu máy phát hành có cài).
- Không tự tắt, chỉnh sửa hay can thiệp lén vào Windows Defender / phần mềm diệt virus của người dùng.
- Giữ tương thích 100% với toàn bộ bộ kiểm thử hiện có (`chay-kiem-thu.ps1`, `kiem-tra-cap-nhat.ps1`, `kiem-tra-giao-dien.js`, `kiem-tra-cong-cu.js`) và dữ liệu thật trong `data/`.

## Review Focus
1. **Lệch thứ tự ký vs tính SHA-256 đóng gói:** Nếu ký `.exe` *sau* khi `dong-goi.ps1` tạo `phien-ban.json`, máy chủ/máy trạm sẽ từ chối cập nhật vì sai SHA-256 → luôn ký *trước* `dong-goi.ps1` và có test xác nhận hash trong `phien-ban.json` khớp `.exe` đã ký.
2. **Đứt mạng khi gọi máy chủ dấu thời gian (RFC 3161):** Máy phát hành mất mạng hoặc timestamp server tạm lỗi khiến build cục bộ bị đứng → hỗ trợ danh sách dự phòng timestamp server (`timestamp.digicert.com`, `timestamp.sectigo.com`), cho phép bỏ qua timestamp ở build cục bộ (`-KhongTimestamp` khi mất mạng) nhưng cảnh báo rõ và bắt buộc kiểm tra ở `phat-hanh.ps1` (trừ khi truyền `-KhongTimestamp`).
3. **Tráo tệp `.cer` giả trong gói cài trên máy mới:** Kẻ xấu thay `chung-chi-cong-khai.cer` để đánh lừa quản trị viên cài Root CA lạ → `cai-tin-cay-may-moi.ps1` bắt buộc đối chiếu `Thumbprint` SHA-1/SHA-256 của `.cer` với giá trị khớp từ tệp `.exe` đã ký (và kiểm tra `.exe` thực sự được ký bởi chính chứng chỉ đó) trước khi nhập vào `LocalMachine\Root` & `TrustedPublisher`.
4. **Quyền file khóa bí mật & lộ mật khẩu PFX:** Lưu mật khẩu dạng văn bản rõ hoặc quên chặn trong `.gitignore` → mã hóa mật khẩu bằng Windows DPAPI (`DataProtectionScope::CurrentUser`), khóa ACL thư mục bằng `icacls /inheritance:r` và bổ sung chặn toàn bộ đuôi khóa vào `.gitignore` + kiểm tra tự động trong `phat-hanh.ps1`.
5. **Máy phát triển khác chưa tạo chứng chỉ vẫn build được bình thường:** Người mới clone repo chạy `src\build.bat` không có `.pfx` → `build.bat` vẫn biên dịch thành công, chỉ in nhắc gọn chưa ký số; chỉ `phat-hanh.ps1` mới yêu cầu bắt buộc ký số (trừ cờ thử nghiệm).

---

## Tổng quan cấu trúc tệp sẽ tạo / sửa

| Tệp | Hành động | Trách nhiệm duy nhất |
|---|---|---|
| `.gitignore` | Sửa | Chặn tuyệt đối `*.pfx`, `*.p12`, `*.pvk`, `*.dpapi`, `mat-khau-ky*`, `chung-chi-ky*` |
| `cong-cu/tao-chung-chi-ky.ps1` | Tạo mới | Tạo chứng chỉ tự ký Code Signing (SHA-256, RSA 3072, hạn 5 năm), lưu `.pfx` + mật khẩu DPAPI tại `%USERPROFILE%\.qlvb-khoa\` (khóa ACL chủ sở hữu), xuất bản công khai `cong-cu\chung-chi-cong-khai.cer` |
| `cong-cu/ky-exe.ps1` | Tạo mới | Ký Authenticode cho 1 tệp `.exe`, hỗ trợ 3 chế độ (`pfx` nội bộ/CA, `store` USB Token/EV theo Thumbprint, `trusted-signing` Microsoft Trusted Signing), tự chọn `signtool.exe` hoặc `Set-AuthenticodeSignature`, gắn timestamp RFC 3161 + xác minh lại chữ ký ngay sau khi ký |
| `cong-cu/cai-tin-cay-may-moi.ps1` + `cong-cu/cai-tin-cay-may-moi.bat` | Tạo mới | Cài `.cer` công khai vào `LocalMachine\Root` & `TrustedPublisher` trên máy mới (idempotent, tự nâng quyền UAC, đối chiếu khớp chứng chỉ với `.exe`, hỗ trợ `-KhongTuongTac` cho GPO và `-GoBo` để gỡ sạch) |
| `src/build.bat` | Sửa | Sau khi `csc.exe` biên dịch xong, tự gọi `cong-cu\ky-exe.ps1` nếu máy đã cấu hình chứng chỉ (không làm hỏng build nếu chưa có chứng chỉ) |
| `cong-cu/dong-goi.ps1` | Sửa | Băm SHA-256 tệp `.exe` đã ký trong gói cập nhật chính (giữ nguyên chuẩn `CapNhat.cs`), và tự động xuất thêm gói đi kèm `cai-tin-cay-may-moi.zip` (gồm `.cer` + `cai-tin-cay-may-moi.ps1`/`.bat`) khi dùng chứng chỉ tự ký nội bộ |
| `cong-cu/phat-hanh.ps1` | Sửa | Thêm bước xác minh `.exe` đã được ký Authenticode hợp lệ trước `dong-goi.ps1`, bổ sung `kiem-tra-ky-so.ps1` vào danh sách bộ kiểm thử và chặn thêm `*.pfx`/`*.dpapi` khi commit |
| `cong-cu/kiem-thu/kiem-tra-ky-so.ps1` | Tạo mới | Bộ kiểm thử tự động trong thư mục tạm cô lập (tạo cert giả, ký exe, kiểm tra `Get-AuthenticodeSignature`, kiểm tra phát hiện sửa 1 byte `HashMismatch`, kiểm tra `dong-goi.ps1` khớp SHA-256, kiểm tra chặn `.cer` giả, kiểm tra `.gitignore`) |
| `HUONG-DAN-CHU-KY-SO.md` | Tạo mới | Hướng dẫn vận hành: tạo khóa lần đầu & sao lưu USB, cài tin cậy 1 lần / đẩy GPO Active Directory trên máy mới LAN, nâng cấp sang chứng chỉ CA công cộng / Microsoft Trusted Signing, và quy trình nộp mẫu *False Positive* tới Microsoft Defender / Kaspersky / BKAV / VirusTotal |

---

### Task 1: Bảo vệ khóa ký trong `.gitignore` và tạo bộ khung kiểm thử `kiem-tra-ky-so.ps1`

**Files:**
- Modify: `.gitignore`
- Create: `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`

**Interfaces:**
- Produces: Quy tắc ignore cho mọi tệp khóa riêng Authenticode (`*.pfx`, `*.p12`, `*.pvk`, `*.dpapi`, `mat-khau-ky*`, `chung-chi-ky*`) và kịch bản test `cong-cu/kiem-thu/kiem-tra-ky-so.ps1` thoát mã `0` khi mọi ca đạt.

- [ ] **Step 1: Viết kiểm tra `.gitignore` trong `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`**

```powershell
# Kiểm tra quy trình ký số Authenticode trong thư mục tạm (không chạm .qlvb-khoa thật hay Cert Store hệ thống)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$goc = Split-Path (Split-Path $PSScriptRoot)
$loi = 0; $dat = 0
function Check([bool]$ok, [string]$ten) {
  if ($ok) { $script:dat++; Write-Host "  ĐẠT  $ten" -ForegroundColor Green }
  else { $script:loi++; Write-Host "  SAI  $ten" -ForegroundColor Red }
}

Write-Host "`n== Chặn tệp khóa trong .gitignore =="
foreach ($mau in @('test.pfx', 'test.p12', 'test.pvk', 'mat-khau-ky.dpapi', 'chung-chi-ky.pfx')) {
  cmd /c "git -C `"$goc`" check-ignore -q `"$mau`""
  Check ($LASTEXITCODE -eq 0) ".gitignore chặn $mau"
}
if ($loi) { Write-Host "`nCÓ $loi MỤC SAI (đạt $dat)" -ForegroundColor Red; exit 1 }
Write-Host "`nTẤT CẢ ĐẠT ($dat mục)" -ForegroundColor Green
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận fail trước khi sửa `.gitignore`**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: `SAI` trên cả 5 mẫu khóa (exit code 1).

- [ ] **Step 3: Bổ sung các mẫu khóa Authenticode vào `.gitignore`**

Trong nhóm `# Khóa ký bản cập nhật` ở đầu `.gitignore`, thêm:
`*.pfx`, `*.p12`, `*.pvk`, `*.dpapi`, `mat-khau-ky*`, `chung-chi-ky*`.

- [ ] **Step 4: Chạy lại `kiem-tra-ky-so.ps1` xác nhận 5/5 ĐẠT**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: `TẤT CẢ ĐẠT (5 mục)`, exit code 0.

- [ ] **Step 5: Commit**

```bash
git add .gitignore cong-cu/kiem-thu/kiem-tra-ky-so.ps1
git commit -m "chore(sign): chan tep khoa Authenticode trong .gitignore va tao test kiem-tra-ky-so"
```

---

### Task 2: Script tạo chứng chỉ nội bộ (`cong-cu/tao-chung-chi-ky.ps1`)

**Files:**
- Create: `cong-cu/tao-chung-chi-ky.ps1`
- Test: `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`

**Interfaces:**
- Produces: `cong-cu/tao-chung-chi-ky.ps1` với tham số:
  - `[string]$TenChuThe = 'CN=Quan Ly Van Ban Den (Noi Bo)'`
  - `[int]$SoNam = 5`
  - `[string]$ThuMucKhoa = (Join-Path $env:USERPROFILE '.qlvb-khoa')`
  - `[string]$TepCer = (Join-Path (Split-Path $PSScriptRoot) 'cong-cu\chung-chi-cong-khai.cer')`
  - `[switch]$GhiDe`
  - Đầu ra: tạo `chung-chi-ky.pfx` + `mat-khau-ky.dpapi` (mã hóa DPAPI `CurrentUser`) trong `$ThuMucKhoa` (khóa ACL chủ sở hữu bằng `icacls /inheritance:r`), xuất bản công khai `$TepCer`, xóa chứng chỉ tạm khỏi `Cert:\CurrentUser\My` sau khi export PFX, và trả đối tượng/chuỗi `Thumbprint`.

- [ ] **Step 1: Bổ sung ca kiểm thử `tao-chung-chi-ky.ps1` vào `kiem-tra-ky-so.ps1`**

Thêm khối kiểm thử chạy `tao-chung-chi-ky.ps1` vào thư mục tạm `$tmp\khoa` và `$tmp\cong-khai.cer`:
- Kiểm tra tồn tại `chung-chi-ky.pfx`, `mat-khau-ky.dpapi`, `cong-khai.cer`.
- Kiểm tra `cong-khai.cer` nạp được bằng `X509Certificate2` và **`HasPrivateKey -eq $false`** (tuyệt đối không chứa khóa riêng).
- Kiểm tra gọi lại lần 2 không truyền `-GhiDe` thì giữ nguyên cùng `Thumbprint` (không vô tình tạo lại khóa mới).

- [ ] **Step 2: Chạy `kiem-tra-ky-so.ps1` xác nhận ca mới FAIL**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: FAIL vì chưa có `cong-cu/tao-chung-chi-ky.ps1`.

- [ ] **Step 3: Viết `cong-cu/tao-chung-chi-ky.ps1`**

Logic chính:
1. Nếu đã có `chung-chi-ky.pfx` và không có `-GhiDe`: chỉ đảm bảo xuất lại `$TepCer` (nếu thiếu) và in `Thumbprint` hiện tại.
2. Tạo thư mục `$ThuMucKhoa`, đặt quyền chỉ tài khoản hiện tại bằng `icacls /inheritance:r /grant:r ...:(OI)(CI)F` (giống `tao-khoa.ps1`).
3. Sinh mật khẩu ngẫu nhiên 32 byte (`RNGCryptoServiceProvider` → Base64), lưu bản mã hóa DPAPI (`[Security.Cryptography.ProtectedData]::Protect(..., $null, 'CurrentUser')`) vào `mat-khau-ky.dpapi`.
4. Gọi `New-SelfSignedCertificate -Type CodeSigningCert -Subject $TenChuThe -KeyAlgorithm RSA -KeyLength 3072 -HashAlgorithm SHA256 -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears($SoNam) -KeyExportPolicy Exportable -FriendlyName 'QLVB Code Signing'`.
5. Xuất PFX ra `chung-chi-ky.pfx` (`Export-PfxCertificate`), xuất chứng chỉ công khai DER ra `$TepCer` (`Export-Certificate`), rồi xóa chứng chỉ vừa sinh khỏi `Cert:\CurrentUser\My` để khóa riêng chỉ nằm duy nhất trong `.pfx`.

- [ ] **Step 4: Chạy lại `kiem-tra-ky-so.ps1` xác nhận PASS**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: Toàn bộ ca đạt, exit code 0.

- [ ] **Step 5: Commit**

```bash
git add cong-cu/tao-chung-chi-ky.ps1 cong-cu/kiem-thu/kiem-tra-ky-so.ps1
git commit -m "feat(sign): them script tao chung chi tu ky noi bo voi khoa PFX va mat khau DPAPI"
```

---

### Task 3: Script ký Authenticode linh hoạt 3 chế độ (`cong-cu/ky-exe.ps1`)

**Files:**
- Create: `cong-cu/ky-exe.ps1`
- Test: `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`

**Interfaces:**
- Consumes: `chung-chi-ky.pfx` + `mat-khau-ky.dpapi` (chế độ `pfx`) hoặc biến môi trường `QLVB_SIGN_MODE`, `QLVB_SIGN_PFX`, `QLVB_SIGN_PASS`, `QLVB_SIGN_THUMBPRINT`, `QLVB_TRUSTED_SIGNING_META`.
- Produces: `cong-cu/ky-exe.ps1` với tham số:
  - `[Parameter(Mandatory)][string]$Exe`
  - `[ValidateSet('auto','pfx','store','trusted-signing')][string]$CheDo = 'auto'`
  - `[string]$Pfx = (Join-Path $env:USERPROFILE '.qlvb-khoa\chung-chi-ky.pfx')`
  - `[string]$TepMatKhau = (Join-Path $env:USERPROFILE '.qlvb-khoa\mat-khau-ky.dpapi')`
  - `[string]$Thumbprint = $env:QLVB_SIGN_THUMBPRINT`
  - `[string]$MetadataJson = $env:QLVB_TRUSTED_SIGNING_META`
  - `[string[]]$TimestampServers = @('http://timestamp.digicert.com', 'http://timestamp.sectigo.com')`
  - `[switch]$KhongTimestamp`
  - `[switch]$BatBuoc` (nếu thiếu cấu hình chứng chỉ thì báo lỗi exit 1; không có cờ này thì in thông báo bỏ qua và exit 0 cho build dev).

- [ ] **Step 1: Bổ sung ca kiểm thử ký + phát hiện sửa đổi 1 byte vào `kiem-tra-ky-so.ps1`**

Trong thư mục tạm `$tmp`:
- Sao chép `Quản lý văn bản đến.exe` sang `$tmp\test-app.exe`.
- Gọi `cong-cu\ky-exe.ps1 -Exe "$tmp\test-app.exe" -CheDo pfx -Pfx "$tmp\khoa\chung-chi-ky.pfx" -TepMatKhau "$tmp\khoa\mat-khau-ky.dpapi" -KhongTimestamp -BatBuoc`.
- Kiểm tra `Get-AuthenticodeSignature "$tmp\test-app.exe"`:
  - `SignerCertificate.Thumbprint` khớp chứng chỉ vừa tạo.
  - `SignerCertificate.SignatureAlgorithm.FriendlyName` chứa `sha256`.
  - `Status` là `Valid` hoặc `UnknownError` (do cert test tự ký chưa cài Root — không phải `NotSigned` hay `HashMismatch`).
- Sửa 1 byte ở cuối `$tmp\test-app.exe` → kiểm tra `Get-AuthenticodeSignature` trả về `Status -eq 'HashMismatch'` (chứng minh chữ ký bảo vệ toàn vẹn tệp thật sự).
- Gọi `ky-exe.ps1` với đường dẫn PFX không tồn tại, không có `-BatBuoc` → thoát mã `0`; có `-BatBuoc` → thoát mã khác `0`.

- [ ] **Step 2: Chạy `kiem-tra-ky-so.ps1` xác nhận FAIL**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: FAIL vì chưa có `cong-cu/ky-exe.ps1`.

- [ ] **Step 3: Viết `cong-cu/ky-exe.ps1`**

Logic chính:
1. Chế độ `auto`: ưu tiên `QLVB_SIGN_MODE` nếu có → nếu có `$MetadataJson` dùng `trusted-signing` → nếu có `$Thumbprint` dùng `store` → nếu có `$Pfx` dùng `pfx` → nếu không có gì: `if ($BatBuoc) { throw ... } else { Write-Host 'Chua cau hinh chung chi ky so, bo qua.'; exit 0 }`.
2. Tìm `signtool.exe` (trong `Windows Kits\10\bin\*\x64\signtool.exe` hoặc `PATH`).
   - Chế độ `pfx`: đọc mật khẩu từ `$env:QLVB_SIGN_PASS` hoặc giải mã DPAPI từ `$TepMatKhau`. Nếu có `signtool.exe`, dùng `signtool sign /fd SHA256 /f ... /p ... [/tr <ts> /td SHA256]`; nếu không có, nạp `X509Certificate2` và gọi `Set-AuthenticodeSignature -HashAlgorithm SHA256 [-TimestampServer <ts>]`.
   - Chế độ `store`: tìm cert trong `Cert:\CurrentUser\My\$Thumbprint` hoặc `Cert:\LocalMachine\My\$Thumbprint`, ký bằng `signtool /sha1` (hoặc `Set-AuthenticodeSignature`).
   - Chế độ `trusted-signing`: gọi `signtool.exe sign /v /fd SHA256 /tr http://timestamp.acs.microsoft.com /td SHA256 /dlib <Azure.CodeSigning.Dlib.dll> /dmdf $MetadataJson $Exe`.
3. Cơ chế timestamp dự phòng: nếu không truyền `-KhongTimestamp`, thử lần lượt từng URL trong `$TimestampServers`; nếu máy mất mạng, báo cảnh báo rõ (khi `-BatBuoc` thì ném lỗi yêu cầu kết nối mạng hoặc truyền rõ `-KhongTimestamp`).
4. Sau khi ký, luôn gọi `Get-AuthenticodeSignature` kiểm tra `SignerCertificate -ne $null` và `Status -ne 'HashMismatch' -and Status -ne 'NotSigned'`.

- [ ] **Step 4: Chạy lại `kiem-tra-ky-so.ps1` xác nhận PASS**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: Toàn bộ ca đạt, exit code 0.

- [ ] **Step 5: Commit**

```bash
git add cong-cu/ky-exe.ps1 cong-cu/kiem-thu/kiem-tra-ky-so.ps1
git commit -m "feat(sign): them script ky Authenticode linh hoat 3 che do (pfx/store/trusted-signing)"
```

---

### Task 4: Công cụ cài tin cậy 1 lần cho máy mới trong LAN (`cai-tin-cay-may-moi.ps1` & `.bat`)

**Files:**
- Create: `cong-cu/cai-tin-cay-may-moi.ps1`
- Create: `cong-cu/cai-tin-cay-may-moi.bat`
- Test: `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`

**Interfaces:**
- Consumes: `chung-chi-cong-khai.cer` và `Quản lý văn bản đến.exe` nằm cùng thư mục gói cài đặt.
- Produces:
  - `cong-cu/cai-tin-cay-may-moi.ps1` với tham số:
    - `[string]$Cer` (mặc định `chung-chi-cong-khai.cer` cạnh script)
    - `[string]$Exe` (mặc định `Quản lý văn bản đến.exe` cạnh script hoặc thư mục cha)
    - `[switch]$ChiKiemTra` (chỉ đối chiếu `.cer` với `.exe` và trạng thái Cert Store, không ghi hệ thống — dùng để test an toàn)
    - `[switch]$KhongTuongTac` (chế độ im lặng cho GPO Active Directory / quản trị IT)
    - `[switch]$GoBo` (gỡ chứng chỉ theo đúng `Thumbprint` khỏi `LocalMachine\Root` & `TrustedPublisher`)
  - `cong-cu/cai-tin-cay-may-moi.bat`: nhấp đúp chạy `.ps1` (hiển thị tiếng Việt UTF-8 rõ ràng, tự nhắc UAC nếu cần).

- [ ] **Step 1: Bổ sung ca kiểm thử chống tráo `.cer` giả vào `kiem-tra-ky-so.ps1`**

Thêm vào `kiem-tra-ky-so.ps1`:
- Gọi `cai-tin-cay-may-moi.ps1 -Cer "$tmp\cong-khai.cer" -Exe "$tmp\test-app.exe" -ChiKiemTra` (khớp chứng chỉ) → thoát mã `0` (hoặc trạng thái hợp lệ, không báo lỗi tráo cert).
- Tạo thêm 1 chứng chỉ giả thứ 2 `$tmp\gia.cer` → gọi `cai-tin-cay-may-moi.ps1 -Cer "$tmp\gia.cer" -Exe "$tmp\test-app.exe" -ChiKiemTra` → **phải từ chối** (exit code khác `0`, báo lệch `Thumbprint`).
- Kiểm tra tệp `.cer` hợp lệ nhưng `.exe` đã bị sửa 1 byte (`HashMismatch`) → **phải từ chối** cài chứng chỉ.

- [ ] **Step 2: Chạy `kiem-tra-ky-so.ps1` xác nhận FAIL**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: FAIL vì chưa có `cai-tin-cay-may-moi.ps1`.

- [ ] **Step 3: Viết `cong-cu/cai-tin-cay-may-moi.ps1` và `cong-cu/cai-tin-cay-may-moi.bat`**

Logic an toàn của `.ps1`:
1. Kiểm tra tồn tại `$Cer` và `$Exe`; nạp `$cert = New-Object X509Certificate2($Cer)` và kiểm tra `$cert.HasPrivateKey -eq $false`.
2. Kiểm tra `Get-AuthenticodeSignature $Exe`:
   - Bắt buộc `SignerCertificate -ne $null` và `Status -ne 'HashMismatch' -and Status -ne 'NotSigned'`.
   - Bắt buộc `$sig.SignerCertificate.Thumbprint -eq $cert.Thumbprint` (chống tráo `.cer` giả!).
3. Nếu `-ChiKiemTra`: in thông tin `Subject`, `Thumbprint`, `NotAfter` và trạng thái đã có trong `LocalMachine\Root`/`TrustedPublisher` hay chưa rồi `exit 0`.
4. Nếu chưa `-GoBo` và đã có sẵn ở cả `Cert:\LocalMachine\Root` lẫn `Cert:\LocalMachine\TrustedPublisher`: báo `"Máy này đã tin cậy chứng chỉ phần mềm sẵn rồi"` và `exit 0` (idempotent, không đòi UAC thừa!).
5. Nếu cần ghi (`Install` / `-GoBo`) mà chưa phải Admin: tự nâng quyền bằng `Start-Process powershell -Verb RunAs` (nếu không ở chế độ `-KhongTuongTac`), nếu là `-KhongTuongTac` mà thiếu quyền thì báo lỗi exit 1.
6. Thực hiện `Import-Certificate` vào `Cert:\LocalMachine\Root` và `Cert:\LocalMachine\TrustedPublisher` (hoặc `Remove-Item` khi `-GoBo`), sau đó chạy `Get-AuthenticodeSignature $Exe` xác nhận `Status -eq 'Valid'`.

- [ ] **Step 4: Chạy lại `kiem-tra-ky-so.ps1` xác nhận PASS**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: Toàn bộ ca đạt, exit code 0.

- [ ] **Step 5: Commit**

```bash
git add cong-cu/cai-tin-cay-may-moi.ps1 cong-cu/cai-tin-cay-may-moi.bat cong-cu/kiem-thu/kiem-tra-ky-so.ps1
git commit -m "feat(sign): them cong cu cai tin cay 1 lan cho may moi LAN va ho tro GPO"
```

---

### Task 5: Tích hợp vào `src/build.bat`, `cong-cu/dong-goi.ps1`, `cong-cu/phat-hanh.ps1` và tài liệu vận hành

**Files:**
- Modify: `src/build.bat`
- Modify: `cong-cu/dong-goi.ps1`
- Modify: `cong-cu/phat-hanh.ps1`
- Create: `HUONG-DAN-CHU-KY-SO.md`
- Test: `cong-cu/kiem-thu/kiem-tra-ky-so.ps1`

**Interfaces:**
- Consumes: `cong-cu/ky-exe.ps1`, `cong-cu/chung-chi-cong-khai.cer` (nếu có), `cong-cu/cai-tin-cay-may-moi.ps1` & `.bat`.
- Produces: Chuỗi phát hành liền mạch `csc.exe` → `ky-exe.ps1` → `dong-goi.ps1` (hash `.exe` đã ký + kèm bộ cài tin cậy nếu tự ký) → kiểm thử toàn bộ (bao gồm `kiem-tra-ky-so.ps1`).

- [ ] **Step 1: Bổ sung ca kiểm thử tích hợp `dong-goi.ps1` với `.exe` đã ký vào `kiem-tra-ky-so.ps1`**

Trong thư mục tạm `$tmp`:
- Tạo khóa cập nhật giả `$tmp\khoa-cap-nhat.xml`, chạy `cong-cu\dong-goi.ps1 -Exe "$tmp\test-app.exe" -Goc "$goc" -Ra "$tmp\out" -Khoa "$tmp\khoa-cap-nhat.xml" -Cer "$tmp\cong-khai.cer"`.
- Giải nén `phien-ban.json`, kiểm tra:
  - SHA-256 của `Quản lý văn bản đến.exe` trong `phien-ban.json` khớp **100%** với `(Get-FileHash "$tmp\test-app.exe" -Algorithm SHA256).Hash` (tệp đã ký Authenticode).
  - Gói cập nhật chính `quan-ly-van-ban-den-<pb>.zip` giữ nguyên cấu trúc chuẩn của `CapNhat.cs` (chỉ có `Quản lý văn bản đến.exe`, `HUONG-DAN.txt`, `phien-ban.json`, `www/...`), **KHÔNG** chứa `.pfx` / `.dpapi` / `.xml` hay tệp lạ.
  - Gói đi kèm `cai-tin-cay-may-moi.zip` được xuất ngay cạnh gói cập nhật chính, chứa `chung-chi-cong-khai.cer`, `cai-tin-cay-may-moi.ps1`, `cai-tin-cay-may-moi.bat` (chỉ tạo khi `.exe` được ký bởi chứng chỉ tự ký khớp `$Cer`).

- [ ] **Step 2: Chạy `kiem-tra-ky-so.ps1` xác nhận ca tích hợp FAIL**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
Expected: FAIL vì `dong-goi.ps1` chưa hỗ trợ tham số `-Cer` và chưa xuất `cai-tin-cay-may-moi.zip`.

- [ ] **Step 3: Cập nhật `src/build.bat`, `cong-cu/dong-goi.ps1`, `cong-cu/phat-hanh.ps1` và tạo `HUONG-DAN-CHU-KY-SO.md`**

- `src/build.bat`: ngay sau khi `csc.exe` biên dịch thành công (trước `pause`), gọi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\ky-exe.ps1 -Exe "%TEN%"` (không có `-BatBuoc`, nên máy dev chưa tạo chứng chỉ vẫn build bình thường).
- `cong-cu/dong-goi.ps1`: thêm tham số tùy chọn `[string]$Cer = (Join-Path $Goc 'cong-cu\chung-chi-cong-khai.cer')`.
  - Giữ **nguyên 100%** cấu trúc gói cập nhật `quan-ly-van-ban-den-<pb>.zip` (chỉ tính SHA-256 trên tệp `.exe` đã ký Authenticode; không nhét thêm tệp lạ vào gốc `.zip` để tránh bị `src/CapNhat.cs` và test *"gói tệp lạ ra ngoài thư mục"* của `kiem-tra-cap-nhat.ps1` từ chối).
  - Nếu `$Cer` tồn tại **và** `.exe` được ký bởi chính chứng chỉ đó (khớp `Thumbprint`, tức chế độ chứng chỉ nội bộ; tự động bỏ qua nếu sau này ký bằng CA công cộng), tạo thêm tệp đi kèm `cai-tin-cay-may-moi.zip` ngay cạnh gói phát hành trong thư mục `$Ra`, chứa `chung-chi-cong-khai.cer`, `cai-tin-cay-may-moi.ps1`, `cai-tin-cay-may-moi.bat`.
- `cong-cu/phat-hanh.ps1`:
  - Ngay sau bước dựng exe: gọi `cong-cu\ky-exe.ps1 -Exe $exe -BatBuoc` (nếu có `-Thu` thì cho phép `-KhongTimestamp`).
  - Thêm `cong-cu\kiem-thu\kiem-tra-ky-so.ps1` vào danh sách chạy song song ở bước `Kiểm thử`.
  - Mở rộng regex chặn tệp nhạy cảm lúc commit thành `/data/|\.exe$|\.db$|khoa-ky|\.pfx$|\.p12$|\.dpapi$|mat-khau-ky`.
- `HUONG-DAN-CHU-KY-SO.md`: hướng dẫn từng bước ngắn gọn (1) Tạo chứng chỉ nội bộ & sao lưu `.qlvb-khoa` ra USB, (2) Cài tin cậy 1 lần trên máy mới / đẩy GPO Active Directory cho cả đơn vị, (3) Đổi sang chứng chỉ CA công cộng hoặc Microsoft Trusted Signing khi phát hành rộng, (4) Gửi mẫu *False Positive* tới Microsoft Defender Security Intelligence (`microsoft.com/wdsi/filesubmission`) và các hãng AV phổ biến.

- [ ] **Step 4: Chạy toàn bộ bộ kiểm thử xác nhận 100% ĐẠT**

Run tuần tự:
1. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-ky-so.ps1`
2. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1` (608/608)
3. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-cap-nhat.ps1` (10/10 nhóm)
4. `node cong-cu\kiem-thu\kiem-tra-giao-dien.js` (120/120)

- [ ] **Step 5: Commit**

```bash
git add src/build.bat cong-cu/dong-goi.ps1 cong-cu/phat-hanh.ps1 HUONG-DAN-CHU-KY-SO.md cong-cu/kiem-thu/kiem-tra-ky-so.ps1
git commit -m "feat(sign): tich hop ky so Authenticode vao build/dong-goi/phat-hanh va bo sung huong dan"
```
