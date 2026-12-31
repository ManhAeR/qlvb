# Hướng dẫn Chữ ký số Authenticode — Quản lý văn bản đến (QLVB)

Tài liệu này hướng dẫn quy trình ký số Windows Authenticode cho `Quản lý văn bản đến.exe` và triển khai tin cậy trên các máy mới trong mạng nội bộ (LAN) để hạn chế cảnh báo từ Windows SmartScreen / Windows Defender và các phần mềm diệt virus, mà vẫn giữ nguyên 100% tính toàn vẹn của cơ chế tự cập nhật (`phien-ban.json`).

> **Nguyên tắc bảo mật cốt lõi:** Tệp `.exe` chỉ được ký **1 lần duy nhất trên máy phát hành** (ngay sau `src\build.bat`, trước khi đóng gói `cong-cu\dong-goi.ps1`). Không bao giờ tự ký lại trên máy người dùng cuối và không bao giờ đưa tệp khóa riêng (`.pfx`, `.dpapi`) vào Git hoặc gửi sang máy khác.

---

## 1. Tạo chứng chỉ nội bộ lần đầu (0đ, làm 1 lần trên máy phát hành)

Chạy lệnh sau tại thư mục gốc dự án:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\tao-chung-chi-ky.ps1
```

Kết quả:
- **Khóa bí mật** (cô lập ngoài kho mã, chỉ tài khoản hiện tại có quyền đọc):
  - `%USERPROFILE%\.qlvb-khoa\chung-chi-ky.pfx`
  - `%USERPROFILE%\.qlvb-khoa\mat-khau-ky.dpapi` (mật khẩu ngẫu nhiên 32 byte, mã hóa DPAPI gắn với tài khoản Windows hiện tại)
- **Chứng chỉ công khai** (an toàn để phân phối, không chứa khóa bí mật):
  - `cong-cu\chung-chi-cong-khai.cer`

**Sao lưu bắt buộc:** Chép thư mục `%USERPROFILE%\.qlvb-khoa\` ra USB bảo quản riêng (giống `khoa-ky.xml`). Lưu ý tệp `mat-khau-ky.dpapi` chỉ giải mã được trên đúng tài khoản Windows đã tạo ra nó; khi chuyển máy phát hành mới, hãy tạo chứng chỉ mới hoặc xuất lại mật khẩu trước khi chuyển.

---

## 2. Biên dịch & phát hành (tự động ký số)

- **Biên dịch cục bộ (`src\build.bat`):** Sau khi `csc.exe` biên dịch xong, `build.bat` tự gọi `cong-cu\ky-exe.ps1` để ký `Quản lý văn bản đến.exe` (SHA-256 + dấu thời gian). Nếu máy phát triển khác chưa tạo chứng chỉ, `build.bat` vẫn biên dịch bình thường và chỉ in nhắc bỏ qua bước ký.
- **Đóng gói (`cong-cu\dong-goi.ps1`):** Tính SHA-256 trên tệp `.exe` **đã ký** vào `phien-ban.json`. Nếu `.exe` được ký bằng chứng chỉ nội bộ khớp `cong-cu\chung-chi-cong-khai.cer`, kịch bản tự động tạo thêm tệp đi kèm **`cai-tin-cay-may-moi.zip`** ngay cạnh gói cập nhật chính (không làm thay đổi cấu trúc gói cập nhật `CapNhat.cs`).
- **Phát hành (`cong-cu\phat-hanh.ps1`):** Bắt buộc ký số hợp lệ (`-BatBuoc`), chạy toàn bộ kiểm thử (bao gồm `kiem-tra-ky-so.ps1`), và đăng kèm `cai-tin-cay-may-moi.zip` lên GitHub Releases nếu có.

Kiểm tra nhanh chữ ký của tệp `.exe`:

```powershell
Get-AuthenticodeSignature "Quản lý văn bản đến.exe" | Format-List Status, StatusMessage, SignerCertificate, TimeStamperCertificate
```

---

## 3. Triển khai tin cậy 1 lần trên máy mới trong mạng LAN

### Cách A — Chạy tay trên từng máy mới (nhấp đúp 1 lần)
1. Giải nén `cai-tin-cay-may-moi.zip` vào cùng thư mục với `Quản lý văn bản đến.exe` (gồm `chung-chi-cong-khai.cer`, `cai-tin-cay-may-moi.ps1`, `cai-tin-cay-may-moi.bat`).
2. Nhấp đúp **`cai-tin-cay-may-moi.bat`** và bấm **Yes** khi Windows hỏi quyền Quản trị viên (UAC).
3. Công cụ tự đối chiếu `Thumbprint` giữa `.cer` và chữ ký trong `.exe` (chống tráo chứng chỉ giả), rồi cài `.cer` vào `LocalMachine\Root` và `LocalMachine\TrustedPublisher`. Từ lần chạy sau (kể cả khi phần mềm tự cập nhật lên phiên bản mới), không cần chạy lại.

### Cách B — Đẩy tự động cho toàn bộ cơ quan bằng Active Directory GPO
Quản trị viên Domain cấu hình **Computer Configuration → Policies → Windows Settings → Security Settings → Public Key Policies**:
- Nhập `chung-chi-cong-khai.cer` vào **Trusted Root Certification Authorities** và **Trusted Publishers**.
- Hoặc dùng Computer Startup Script:
  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File \\MAY-CHU\SYSVOL\qlvb\cai-tin-cay-may-moi.ps1 -Cer \\MAY-CHU\SYSVOL\qlvb\chung-chi-cong-khai.cer -ExpectedThumbprint "<THUMBPRINT>" -KhongTuongTac
  ```

### Gỡ bỏ chứng chỉ nội bộ (khi nâng cấp sang chứng chỉ CA công cộng hoặc ngừng dùng)
Chạy tại thư mục giải nén bộ cài tin cậy (nếu chạy trong kho mã thì thêm `cong-cu\` phía trước):
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File cai-tin-cay-may-moi.ps1 -GoBo
```
> **Lưu ý ổ mạng ánh xạ (`Z:\`):** Nếu đang mở thư mục phần mềm qua ổ mạng ánh xạ, hãy chép bộ cài tin cậy về ổ cục bộ (ví dụ `C:\Temp`) trước khi nhấp đúp để Windows UAC đọc được tệp.

---

## 4. Nâng cấp sau này sang chứng chỉ CA công cộng / USB Token EV / Microsoft Trusted Signing

`cong-cu\ky-exe.ps1` hỗ trợ sẵn 3 chế độ mà **không cần sửa mã nguồn**:

| Chế độ | Khi nào dùng | Cấu hình biến môi trường trên máy phát hành |
|---|---|---|
| `pfx` (mặc định) | Chứng chỉ tự ký nội bộ hoặc chứng chỉ CA công cộng xuất tệp `.pfx` | `QLVB_SIGN_PFX` (đường dẫn `.pfx`), `QLVB_SIGN_PASS` (hoặc dùng `mat-khau-ky.dpapi`) |
| `store` | Chứng chỉ OV/EV trên USB Token hoặc Windows Cert Store (khuyến nghị cài thêm Windows SDK để có `signtool.exe`) | `QLVB_SIGN_MODE=store`, `QLVB_SIGN_THUMBPRINT=<SHA1_THUMBPRINT>` |
| `trusted-signing` | **Microsoft Trusted Signing** (~10 USD/tháng, tin cậy ngay trên mọi Windows mà không cần cài `.cer` hay mua USB Token) | `QLVB_SIGN_MODE=trusted-signing`, `QLVB_TRUSTED_SIGNING_META=<path\metadata.json>`, `QLVB_TRUSTED_SIGNING_DLIB=<path\Azure.CodeSigning.Dlib.dll>` |

Khi chuyển sang chứng chỉ CA công cộng hoặc Microsoft Trusted Signing, `dong-goi.ps1` sẽ tự nhận biết `Thumbprint` khác chứng chỉ tự ký nội bộ và **tự động bỏ qua** việc tạo `cai-tin-cay-may-moi.zip`.

---

## 5. Xử lý báo nhầm (False Positive) với Windows Defender và hãng diệt virus

Nếu bản phát hành mới bị một phần mềm diệt virus nhận nhầm (đặc biệt khi dùng chứng chỉ tự ký nội bộ hoặc bản mới chưa có danh tiếng SmartScreen), xử lý theo quy trình chính thống:
1. **Kiểm tra chéo trên VirusTotal** (`https://www.virustotal.com`) để biết chính xác hãng nào báo nhầm và tên mã nhận diện.
2. **Nộp mẫu cho Microsoft Defender Security Intelligence (miễn phí, thường phản hồi trong 12–48 giờ):**
   - Truy cập: `https://www.microsoft.com/en-us/wdsi/filesubmission`
   - Chọn **Software developer** → tải lên `Quản lý văn bản đến.exe` (đã ký Authenticode) → chọn *"Incorrectly detected as malware/malicious"* → ghi rõ tên phần mềm và mục đích sử dụng nội bộ.
3. **Nộp mẫu cho hãng diệt virus khác nếu bị báo nhầm:**
   - Kaspersky: `https://opentip.kaspersky.com` (mục *Reanalyze / False positive*).
   - ESET: gửi mẫu kèm mật khẩu `infected` tới `samples@eset.com` (ghi rõ False Positive).
   - BKAV / Avast / Bitdefender: gửi trực tiếp qua cổng hỗ trợ False Positive chính thức của hãng.
4. **Hạn chế lâu dài:** Khi phát hành rộng ra nhiều máy ngoài mạng nội bộ không cài sẵn `.cer`, nên chuyển sang **Microsoft Trusted Signing** hoặc chứng chỉ **Code Signing OV/EV** ở Mục 4 để tự động đạt mức tin cậy cao ngay khi tải về.
