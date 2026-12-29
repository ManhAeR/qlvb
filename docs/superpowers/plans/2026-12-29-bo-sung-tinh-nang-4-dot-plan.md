# Nâng cấp Quản lý văn bản đến (4 đợt) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bổ sung trọn gói 4 đợt tính năng nâng cấp cho phần mềm **Quản lý văn bản đến** (Phối hợp & Lịch hạn; Thao tác hàng loạt, Bàn giao, Tổ công tác & Phiếu bàn giao giấy; Tự điền PDF NĐ 30, Danh mục gợi ý & Bộ lọc lưu sẵn; Sức khỏe dữ liệu & Khay nhắc việc Máy trạm) theo hướng cuốn chiếu, mỗi đợt biên dịch và kiểm thử xanh độc lập.

**Architecture:** Mở rộng máy chủ C# (.NET Framework 4.x, `winsqlite3.dll`, không NuGet) bằng các bảng/cột SQLite tự nâng cấp trong `InitSchema()` cùng 2 tệp nguồn C# tách riêng (`src/PdfPhanTich.cs`, `src/KhayMayTram.cs`) thêm vào `src/build.bat`. Giao diện giữ nguyên kiến trúc HTML/CSS/JS thuần (không bước build, không CDN), tách phần Lịch hạn thành `www/assets/lich-han.js` để không làm phình `www/index.html` và giữ nguyên cấu trúc cột `#docTable` + cache nén dùng chung `nenSo`.

**Tech Stack:** C# (.NET Framework 4.5+, biên dịch bằng `csc.exe` 64-bit), SQLite (`winsqlite3.dll`), WinForms (`NotifyIcon`, DPAPI qua P/Invoke `crypt32.dll`), Vanilla HTML/CSS/JS, PowerShell 5.1 (`chay-kiem-thu.ps1`, `kiem-tra-cap-nhat.ps1`, `kiem-tra-cua-so.ps1`), Node.js + Edge headless (`kiem-tra-giao-dien.js`).

**Spec:** [2026-12-29-bo-sung-tinh-nang-4-dot-design.md](file:///D:/Projects/cac-du-an-cua-toi/qlvb/docs/superpowers/specs/2026-12-29-bo-sung-tinh-nang-4-dot-design.md)

---

## Global Constraints

1. Biên dịch bằng `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe` trong `src\build.bat`, chỉ tham chiếu 5 assembly hệ thống có sẵn (`System.Web.Extensions`, `System.Windows.Forms`, `System.Drawing`, `System.IO.Compression`, `System.IO.Compression.FileSystem`). Không NuGet, không thư viện ngoài, không CDN.
2. Mọi câu SQL dùng tham số `?`; mọi cột/bảng mới tự nâng cấp an toàn trong `InitSchema()` bằng `CREATE TABLE IF NOT EXISTS` và `PRAGMA table_info` + `ALTER TABLE` để bản sao lưu `vanban.db` cũ khôi phục vẫn chạy.
3. Cache `GET /api/docs` (`nenSo` / `KhoaSo`): dữ liệu thay đổi sổ gọi `db.Exec`; dữ liệu phụ trợ/riêng từng tài khoản gọi `db.ExecPhu` và **không** gắn dữ liệu riêng từng tài khoản vào phản hồi `GET /api/docs`.
4. Mọi yêu cầu khác `GET` tới `/api/*` yêu cầu header `X-VBD: 1` (riêng `GET /api/tram-nhac/tom-tat` xác thực bằng `X-VBD-Tram: <token>` chỉ đọc). Mọi thay đổi dữ liệu ghi nhật ký bằng `Log(u, "<hành động>", docId, "<chi tiết>")`. Lỗi người dùng ném `HttpError(status, "<thông báo tiếng Việt>")`.
5. Mọi cột/bảng mới lưu `username` phải đồng bộ khi đổi `username` (`SaveProfile`) và khi xóa tài khoản (`DeleteUser`) giống `COT_TAI_KHOAN`.
6. Giao diện tiếng Việt hoàn toàn, ngày dạng `dd/mm/yyyy`, chạy đúng với 3 kiểu (Bento kính, Cổ điển, Hiện đại), sáng/tối, cỡ chữ, mật độ bảng, độ rộng Hẹp/Vừa màn hình; giữ `--cao-o` và đồng bộ menu `Khác` giữa `www/assets/theme.js` với `www/huong-dan/index.html` để vượt qua `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`.
7. Không sửa/xóa dữ liệu thật trong `data\`; không thêm phân hệ văn bản đi; không OCR bản scan ảnh. Trước mỗi commit cần dựng exe, tăng phiên bản qua `sh cong-cu/tang-phien-ban.sh` (khi phát hành) và giữ sạch `data/`, `*.exe`, `khoa-ky*`.

## Review Focus

1. **Khôi phục bản sao lưu CSDL cũ lên bản mới (`Restore` → `InitSchema`)**: Khôi phục tệp `.db` thiếu cột `trinhCho` và các bảng `lien_ket`, `ghim`, `bo_loc`, `tram_token` không được gây lỗi 500; mọi API mới phải trả rỗng sạch sau khôi phục. *(Kiểm thử ở Task 1 và Task 14)*
2. **Đổi tên đăng nhập, khóa, hoặc xóa tài khoản đang gắn dữ liệu mới**: Khóa/xóa lãnh đạo đang có văn bản `ChoYKien` trỏ `trinhCho` tới mình phải tự mở `trinhCho = ''` để tránh kẹt duyệt; xóa tài khoản phải dọn sạch `ghim`, `bo_loc`, `tram_token` để tài khoản tạo lại cùng `username` không kế thừa dữ liệu người cũ. *(Kiểm thử ở Task 1, Task 3, Task 12, Task 15)*
3. **Tính nguyên tử (rollback toàn bộ) ở thao tác hàng loạt và bàn giao**: Danh sách 3–5 văn bản có 1 bản ghi vi phạm `KiemTraKhoa` (`ChoYKien`) hoặc `CheckAfterNgayVB` (`hanXL < ngayVB`) ở cuối mảng phải từ chối cả gói, không có bản ghi đầu nào bị thay đổi dở dang. *(Kiểm thử ở Task 5 và Task 6)*
4. **Cô lập quyền vai trò `canbo` và không ô nhiễm cache `nenSo`**: `canbo` không được thấy văn bản không giao cho mình qua `lienKet`, `GET /api/danh-muc` (`lichSu`), `POST /api/docs/{id}/ghim`, hay `GET /api/tram-nhac/tom-tat`; ghim hoặc lưu bộ lọc của tài khoản A không bao giờ làm thay đổi nội dung `GET /api/docs` của tài khoản B. *(Kiểm thử ở Task 2, Task 3, Task 11, Task 15)*
5. **Tệp PDF lỗi/mã hóa/quá cỡ gửi `POST /api/docs/goi-y-pdf` và khóa tệp `.exe.cu` khi `khay-tram` tự cập nhật**: Gửi PDF không có chữ, tệp giả không phải `%PDF`, hoặc thân > 20 MB trả về kết quả sạch (`coChu: false` / `400` / `413`), không treo máy chủ; khi `CapNhat.MayTram` thay exe, `khay-tram` phải tự khởi chạy bản exe mới và thoát bản cũ để nhả khóa `.exe.cu`. *(Kiểm thử ở Task 10 và Task 16)*

---

## File Structure

| Tệp | Hành động | Trách nhiệm |
| :--- | :--- | :--- |
| `src/Server.cs` | Sửa | Schema `InitSchema()`, các API Đợt 1–4, `COT_TAI_KHOAN`, `ThongBao`, `CanhBaoSaoLuu`, nhánh lệnh `khay-tram` và câu hỏi bật nhắc việc trong `Launcher.Setup`. |
| `src/PdfPhanTich.cs` | Tạo mới | Lớp tĩnh `PdfPhanTich` bóc tách gợi ý thể thức NĐ 30 từ chuỗi chữ của `PdfText.Extract` (Đợt 3). |
| `src/KhayMayTram.cs` | Tạo mới | Ứng dụng khay hệ thống nhắc việc nền cho Máy trạm, lưu/đọc token bằng Windows DPAPI (`crypt32.dll`), chu kỳ hỏi `/api/tram-nhac/tom-tat`, tự khởi động lại sau cập nhật (Đợt 4). |
| `src/CapNhat.cs` | Sửa | Đổi `CapNhat.MayTram(string url)` trả về `bool` (đã thay exe hay chưa) và dọn `.exe.cu` an toàn khi khởi động `khay-tram` (Đợt 4). |
| `src/build.bat` | Sửa | Thêm `src\PdfPhanTich.cs` (Đợt 3) và `src\KhayMayTram.cs` (Đợt 4) vào lệnh biên dịch `csc.exe`. |
| `www/assets/lich-han.js` | Tạo mới | Module vẽ chế độ xem Lịch hạn (Tuần/Tháng) từ danh sách văn bản đang lọc và sự kiện mở chi tiết văn bản (Đợt 1). |
| `www/assets/theme.js` | Sửa | Thêm mục mới vào `VbdTheme.menuKhac` (`Bàn giao công việc`, `In phiếu bàn giao`, `Danh mục gợi ý`) và icon nút mới nếu cần. |
| `www/assets/theme.css` | Sửa | Kiểu dùng chung cho thanh thao tác hàng loạt, dải chip bộ lọc lưu sẵn, lịch hạn, thanh tiến trình sức khỏe dữ liệu (tương thích 3 kiểu giao diện + sáng/tối). |
| `www/index.html` | Sửa | Giao diện & logic Đợt 1–4 trên Trang chính, biểu mẫu Vào sổ/Sửa, Chi tiết văn bản, Thống kê, Quản lý tài khoản và Sao lưu/Khôi phục. |
| `www/huong-dan/index.html` | Sửa | Cập nhật hướng dẫn từng vai trò khớp với menu `Khác` và tính năng mới ở cuối mỗi đợt. |
| `HUONG-DAN.txt` | Sửa | Cập nhật hướng dẫn đầy đủ (cả phần cài đặt máy trạm bật khay nhắc việc ở Đợt 4). |
| `cong-cu/kiem-thu/chay-kiem-thu.ps1` | Sửa | Thêm các nhóm ca kiểm thử API cho toàn bộ endpoint và quy tắc mới của Đợt 1–4. |
| `cong-cu/kiem-thu/kiem-tra-giao-dien.js` | Sửa | Thêm kiểm thử hàm JS mới (Lịch hạn, Thống kê theo Tổ công tác, Phiếu bàn giao) và kiểm tra đối chiếu menu `Khác`. |
| `cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1` | Sửa | Bổ sung ca kiểm thử `CapNhat.MayTram` trả `true` và dọn `.exe.cu` ở Đợt 4. |

---

# ĐỢT 1: Luồng xử lý & phối hợp hằng ngày

### Task 1: Backend Trình đích danh Lãnh đạo (`docs.trinhCho`)

**Files:**
- Modify: `src/Server.cs` (`InitSchema`, `COT_TAI_KHOAN`, `SaveProfile`, `DeleteUser`, `ThongBao`, `GetDoc`, `TrinhLanhDao`, `SaveDoc`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `CoLanhDao()`, `ChoYKien(Dictionary<string, object>)`, `ThongBao(Dictionary<string, object>)`, `COT_TAI_KHOAN`
- Produces:
  - Cột `docs.trinhCho TEXT` (rỗng = tất cả lãnh đạo; hoặc `username` của tài khoản `role='lanhdao' AND active=1`)
  - Trường tùy chọn `trinhCho` trên `POST /api/docs`, `PUT /api/docs/{id}`, `POST /api/docs/{id}/trinh`
  - Trường trả về `trinhCho` trong `GET /api/docs` và `trinhCho`, `trinhChoTen` trong `GET /api/docs/{id}`

- [ ] **Step 1: Viết bộ kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 1.1: Trình đích danh Lãnh đạo'` (tạo 2 tài khoản `lanhdao`: `tst_ld_1` và `tst_ld_2`):
```powershell
# 1. Vào sổ với trinhCho = 'tst_ld_1': GET /api/docs/{id} trả trinhCho='tst_ld_1' và trinhChoTen đúng họ tên.
# 2. Chuông thông báo: GET /api/thong-bao của tst_ld_1 có loại 'trinh' cho docId; của tst_ld_2 KHÔNG có.
# 3. trinhCho không hợp lệ (cán bộ hoặc tài khoản bị khóa) -> 400.
# 4. tst_ld_2 vẫn cho ý kiến thay được (200), ykBoi='tst_ld_2', trinhCho giữ nguyên để đối chiếu.
# 5. POST /api/docs/{id}/trinh với @{ trinhCho = 'tst_ld_2' } -> 200, chuyển chuông sang tst_ld_2.
# 6. Khóa tài khoản tst_ld_2 (PUT /api/users/{id} active=false) -> văn bản đang ChoYKien của tst_ld_2 tự mở trinhCho='' và xuất hiện trên chuông của tst_ld_1.
# 7. Đổi username của tst_ld_1 -> trinhCho tự cập nhật theo tên đăng nhập mới.
# 8. Khôi phục một bản sao lưu không có cột trinhCho (hoặc PRAGMA kiểm tra cột) -> InitSchema tự thêm cột và API chạy bình thường.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL ở nhóm `Đợt 1.1: Trình đích danh Lãnh đạo` (cột `trinhCho` chưa tồn tại / chuông vẫn báo cả 2 lãnh đạo).

- [ ] **Step 3: Cài đặt `trinhCho` trong `src/Server.cs`**

1. Trong `InitSchema()`: thêm `"trinhCho"` vào mảng nâng cấp cột `docs` (cùng chỗ với `"soTraLoi", "trinhLuc", "ykLuc", "ykBoi"`).
2. Trong `COT_TAI_KHOAN`: thêm `new[] { "docs", "trinhCho" }`.
3. Thêm helper `static string KiemTraTrinhCho(string username)`: rỗng trả `""`; khác rỗng truy vấn `SELECT username FROM users WHERE username=? COLLATE NOCASE AND role='lanhdao' AND active=1` — nếu không thấy ném `new HttpError(400, "Lãnh đạo được chọn không hợp lệ hoặc đã bị khóa")`, ngược lại trả đúng `username` chuẩn trong CSDL.
4. Trong `SaveDoc`: khi `coLD && (id == 0 || (role != "lanhdao" && ChoYKien(old)))`, đọc `trinhCho = KiemTraTrinhCho(S(b, "trinhCho").Trim())` (khi sửa mà không gửi khóa `trinhCho` thì giữ `S(old["trinhCho"])`); lưu vào `docs.trinhCho` (dùng `db.Exec`) và ghi thêm `(trình lãnh đạo: FullName(trinhCho))` vào nhật ký nếu khác rỗng.
5. Trong `TrinhLanhDao(Req r, Dictionary<string, object> u, long id)`: nhận thêm `Req r`, đọc `trinhCho = KiemTraTrinhCho(S(r.Json(), "trinhCho").Trim())`, cập nhật `trinhCho=?` khi `UPDATE docs SET trinhLuc=?, trinhCho=?, ykLuc=NULL, ykBoi=NULL...`.
6. Trong `GetDoc(long id)`: gán `d["trinhChoTen"] = S(d["trinhCho"]).Length > 0 ? FullName(S(d["trinhCho"])) : ""`.
7. Trong `ThongBao(Dictionary<string, object> u)`: sửa điều kiện `choToi` thành `vai == "lanhdao" && coLD && ChoYKien(d) && (S(d["trinhCho"]).Length == 0 || string.Equals(S(d["trinhCho"]), tk, StringComparison.OrdinalIgnoreCase))`.
8. Trong `SaveProfile` (khi `old["role"] == "lanhdao"` chuyển sang không còn là lãnh đạo hoạt động) và `DeleteUser` (trước khi đổi `COT_TAI_KHOAN` sang `(đã xóa tài khoản)`): chạy `db.Exec("UPDATE docs SET trinhCho='' WHERE trinhCho=? COLLATE NOCASE AND IFNULL(trinhLuc,'')<>'' AND IFNULL(ykLuc,'')='' AND IFNULL(trangThai,'') NOT IN ('Đã xử lý','Lưu hồ sơ')", oldUn)` để không kẹt văn bản đang chờ duyệt.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: Biên dịch thành công và `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-1): trinh dich danh lanh dao va tu mo khi khoa tai khoan"
```

---

### Task 2: Backend Liên kết văn bản liên quan (`lien_ket`)

**Files:**
- Modify: `src/Server.cs` (`InitSchema`, `COT_TAI_KHOAN`, `Route`, `GetDoc`, thêm các hàm `DsLienKet`, `ThemLienKet`, `XoaLienKet`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `EnsureDocAccess`, `LayVB`, `DaXoa`, `MaMoi`, `Log`
- Produces:
  - Bảng `lien_ket(id, docId, lienQuanId, loai, taoLuc, taoBoi)` + 2 chỉ mục `ix_lk_doc`, `ix_lk_lq`
  - Hằng `LOAI_LIEN_KET = { "Đôn đốc", "Sửa đổi, bổ sung", "Thay thế", "Liên quan" }`
  - `POST /api/docs/{id}/lien-ket` body `{ lienQuanId: long, loai: string }` → mảng `lienKet`
  - `DELETE /api/lien-ket/{lkId}` → mảng `lienKet` còn lại của `docId`
  - Trường `lienKet` trên `GET /api/docs/{id}` (mỗi phần tử: `{ id, docId, soDen, nam, soKyHieu, ngayVB, trichYeu, loai, chieu, nhan }`)

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 1.2: Liên kết văn bản liên quan'`:
```powershell
# 1. POST /api/docs/{idA}/lien-ket @{ lienQuanId = idB; loai = 'Đôn đốc' } -> 200.
# 2. GET /api/docs/{idA} có lienKet chứa idB với chieu='di', nhan='Đôn đốc'.
# 3. GET /api/docs/{idB} có lienKet chứa idA với chieu='den', nhan='Được đôn đốc bởi'.
# 4. Tự liên kết (idA -> idA) -> 400; loại sai -> 400; trùng cặp chiều thuận hoặc chiều ngược (idB -> idA) -> 409.
# 5. Cô lập canbo (Review Focus #4): idA giao cho canbo, idB KHÔNG giao cho canbo -> GET /api/docs/{idA} của canbo KHÔNG lộ idB trong lienKet; canbo POST liên kết tới idB -> 403.
# 6. Chuyển idB vào Thùng rác -> GET /api/docs/{idA} không còn hiện idB; khôi phục idB -> hiện lại.
# 7. DELETE /api/lien-ket/{lkId} -> 200, xóa thành công và ghi log; canbo không tạo liên kết thử xóa -> 403.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/docs/{id}/lien-ket`.

- [ ] **Step 3: Cài đặt bảng `lien_ket` và 2 endpoint trong `src/Server.cs`**

1. Trong `InitSchema()`: tạo bảng `lien_ket` (`UNIQUE(docId, lienQuanId)`, `ON DELETE CASCADE` cả 2 khóa ngoại) và 2 chỉ mục `ix_lk_doc`, `ix_lk_lq`.
2. Thêm `new[] { "lien_ket", "taoBoi" }` vào `COT_TAI_KHOAN`.
3. Cài `DsLienKet(Dictionary<string, object> u, long docId)`: truy vấn cả 2 chiều `WHERE (l.docId=? OR l.lienQuanId=?)` join `docs` với điều kiện `xoaLuc IS NULL`; lọc bằng `IsAssigned` nếu `(string)u["role"] == "canbo"`; ánh xạ nhãn chiều ngược (`"Đôn đốc"` → `"Được đôn đốc bởi"`, `"Sửa đổi, bổ sung"` → `"Được sửa đổi, bổ sung bởi"`, `"Thay thế"` → `"Bị thay thế bởi"`, `"Liên quan"` → `"Liên quan"`).
4. Truyền `u` vào `GetDoc(long id, Dictionary<string, object> u = null)` để gán `d["lienKet"] = DsLienKet(u, id)` (nếu `u == null` trong đường nội bộ không cần lọc thì trả đủ).
5. Cài `ThemLienKet(Req r, Dictionary<string, object> u, long docId)` và `XoaLienKet(Dictionary<string, object> u, long lkId)` sử dụng `db.ExecPhu` (không làm mất cache `nenSo`), kiểm tra `EnsureDocAccess(u, lienQuanId)` và `DaXoa(lienQuanId)` khi thêm, kiểm tra trùng cả 2 chiều `(docId=? AND lienQuanId=?) OR (docId=? AND lienQuanId=?)`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-1): lien ket van ban lien quan hai chieu"
```

---

### Task 3: Backend Ghim văn bản theo dõi (`ghim`)

**Files:**
- Modify: `src/Server.cs` (`InitSchema`, `SaveProfile`, `DeleteUser`, `Route`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `EnsureDocAccess`, `DaXoa`, `db.ExecPhu`
- Produces:
  - Bảng `ghim(username, docId, luc)` với `PRIMARY KEY(username, docId)`
  - `GET /api/ghim` → `long[]` (danh sách `docId` đã ghim của người dùng hiện tại, lọc bỏ Thùng rác và lọc quyền `canbo`)
  - `POST /api/docs/{id}/ghim` body `{ ghim: bool }` → `{ ok: true, ids: long[] }`

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 1.3: Ghim văn bản theo dõi'`:
```powershell
# 1. Văn thư ghim docId (POST /api/docs/{id}/ghim @{ ghim = $true }) -> 200, GET /api/ghim chứa docId.
# 2. Tài khoản khác (admin) gọi GET /api/ghim KHÔNG thấy docId đó; ETag của GET /api/docs của admin không đổi (không ô nhiễm nenSo - Review Focus #4).
# 3. Bỏ ghim (@{ ghim = $false }) -> GET /api/ghim rỗng.
# 4. canbo ghim văn bản KHÔNG giao cho mình -> 403.
# 5. Đổi username -> ghim giữ nguyên; xóa tài khoản rồi tạo lại cùng username -> không còn ghim của người cũ (Review Focus #2).
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/ghim`.

- [ ] **Step 3: Cài đặt `ghim` trong `src/Server.cs`**

1. Trong `InitSchema()`: tạo `CREATE TABLE IF NOT EXISTS ghim(username TEXT NOT NULL COLLATE NOCASE, docId INTEGER NOT NULL REFERENCES docs(id) ON DELETE CASCADE, luc TEXT NOT NULL, PRIMARY KEY(username, docId))`.
2. Trong `SaveProfile` (khi `un != oldUn`): `db.ExecPhu("UPDATE OR IGNORE ghim SET username=? WHERE username=? COLLATE NOCASE", un, oldUn)`.
3. Trong `DeleteUser`: `db.ExecPhu("DELETE FROM ghim WHERE username=? COLLATE NOCASE", u["username"])`.
4. Thêm route `GET /api/ghim` và `POST /api/docs/{id}/ghim` (tận dụng kiểm tra `EnsureDocAccess` + `DaXoa` sẵn có ở đầu nhánh `if (a == "docs" && id > 0)`), ghi bằng `db.ExecPhu`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-1): API ghim van ban theo doi theo tung tai khoan"
```

---

### Task 4: Frontend & Tài liệu Đợt 1 (Trình đích danh, Liên kết, Ghim, Lịch hạn)

**Files:**
- Create: `www/assets/lich-han.js`
- Modify: `www/index.html`, `www/assets/theme.css`, `www/huong-dan/index.html`, `HUONG-DAN.txt`
- Test: `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: APIs từ Tasks 1–3 (`trinhCho`, `/api/docs/{id}/lien-ket`, `/api/lien-ket/{id}`, `/api/ghim`, `/api/docs/{id}/ghim`)
- Produces:
  - `window.VbdLichHan = { render(container, docs, opts), tinhSuKienNgay(docs) }` trong `www/assets/lich-han.js`
  - Chế độ chuyển `Sổ văn bản` | `Lịch hạn` (Tháng / Tuần), chip lọc `Đã ghim`, nút sao ghim, khối `Văn bản liên quan` trong `#dlgView`, ô `trinhCho` trong `#dlgForm` và hộp Trình lại

- [ ] **Step 1: Viết kiểm thử giao diện thất bại trước trong `cong-cu/kiem-thu/kiem-tra-giao-dien.js`**

Thêm ca kiểm thử cho `VbdLichHan.tinhSuKienNgay(docs)`:
```js
// 1. Gom đúng hạn xử lý (hanXL) và hạn báo cáo định kỳ (baoCao[].han) theo ngày yyyy-mm-dd.
// 2. Văn bản trạng thái 'Đã xử lý' / 'Lưu hồ sơ' đánh dấu daXong=true (không gắn cảnh báo đỏ).
// 3. Mở trang chính trong Edge headless kiểm tra: có nút chuyển chế độ 'Lịch hạn', bấm chuyển hiện lưới lịch không tràn ngang, tất cả ô nhập mới giữ đúng chiều cao --cao-o.
```

- [ ] **Step 2: Chạy kiểm thử giao diện để xác nhận thất bại**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: FAIL do chưa có `www/assets/lich-han.js` và các phần tử mới.

- [ ] **Step 3: Cài đặt `www/assets/lich-han.js`, cập nhật `www/index.html`, `www/assets/theme.css` và tài liệu**

1. Tạo `www/assets/lich-han.js` (không dùng thư viện ngoài, ngày `dd/mm/yyyy`, tuần bắt đầu từ Thứ Hai): xuất `window.VbdLichHan` gồm `tinhSuKienNgay(docs)` và `render(el, docs, { cheDo: 'thang'|'tuan', moc: Date, onChon(docId), onDoi(cheDo, moc) })`.
2. Trong `www/index.html`:
   - Nạp `<script src="/assets/lich-han.js"></script>`.
   - Form Vào sổ/Sửa & hộp Trình lại: thêm ô `<select name="trinhCho">` (chỉ hiện khi danh sách lãnh đạo hoạt động có ≥ 2 người); lọc Lãnh đạo có thêm lựa chọn `"Trình đích danh tôi"`; Chi tiết hiện `"Trình cho"` và cảnh báo mềm nếu lãnh đạo khác đang xem để cho ý kiến thay.
   - Chi tiết `#dlgView`: thêm khối `"Văn bản liên quan"` (hiển thị chiều thuận/ngược, bấm mở chi tiết văn bản kia kèm nút quay lại, form thêm liên kết có tìm nhanh không dấu trên `allDocs`, nút xóa liên kết).
   - Ghim: gọi `GET /api/ghim` khi tải dữ liệu vào `Set` cục bộ `ghimIds`, gắn nút sao ở dòng bảng và trong `#dlgView`, thêm checkbox/chip `"Đã ghim"` trên thanh lọc.
   - Chế độ xem `Sổ văn bản` | `Lịch hạn`: dùng đúng mảng `filtered` đã lọc, gọi `VbdLichHan.render(...)`, bấm thẻ mở `openView(docId)`.
3. Cập nhật `www/assets/theme.css` cho lưới lịch hạn, chip ghim, dòng liên kết (hỗ trợ cả chế độ sáng/tối và 3 kiểu giao diện).
4. Cập nhật `www/huong-dan/index.html` và `HUONG-DAN.txt` mô tả đầy đủ 3 tính năng Đợt 1.

- [ ] **Step 4: Chạy kiểm thử giao diện**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: `TẤT CẢ ĐẠT` (0 lỗi chiều cao `--cao-o`, 0 lỗi đối chiếu menu `Khác`).

- [ ] **Step 5: Commit**

```bash
git add www/assets/lich-han.js www/assets/theme.css www/index.html www/huong-dan/index.html HUONG-DAN.txt cong-cu/kiem-thu/kiem-tra-giao-dien.js
git commit -m "feat(dot-1): giao dien trinh dich danh, lien ket van ban, ghim va lich han"
```

---

# ĐỢT 2: Tăng tốc Văn thư & quản lý theo Tổ công tác

### Task 5: Backend Thao tác hàng loạt (`POST /api/docs/hang-loat`)

**Files:**
- Modify: `src/Server.cs` (`Route`, thêm `HangLoat(Req r, Dictionary<string, object> u)`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `LayVB`, `CoLanhDao`, `ChoYKien`, `KiemTraKhoa`, `CheckAfterNgayVB`, `DongXinGiaHan`, `GhiGiao`, `KiemTraTrinhCho`, `Log`
- Produces:
  - `POST /api/docs/hang-loat` body `{ ids: long[], hanhDong: "giao"|"hoSo"|"luuHoSo"|"trinh", cheDoNguoiXL?: "thay"|"them", nguoiXL?, hanXL?, yKien?, hoSo?, trinhCho?, lyDoGiaHan? }` → `{ ok: true, soCapNhat: int }`

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 2.1: Thao tác hàng loạt'`:
```powershell
# 1. canbo gọi POST /api/docs/hang-loat -> 403; ids rỗng hoặc > 200 -> 400.
# 2. Văn thư giao hàng loạt (hanhDong='giao', cheDoNguoiXL='thay') cho 3 văn bản -> cập nhật đủ 3, ghi giao_viec và log từng văn bản.
# 3. cheDoNguoiXL='them' nối thêm người phối hợp, giữ nguyên chủ trì và không trùng tên; bỏ trống hanXL giữ nguyên hạn cũ (partial patch).
# 4. Đổi hanXL đã có -> tự ghi bảng gia_han và đóng xin_gia_han không phù hợp.
# 5. Lãnh đạo chạy hanhDong='giao' trên các văn bản ChoYKien -> 200, đóng dấu ykLuc/ykBoi (chiDao), ghi log 'Lãnh đạo cho ý kiến (hàng loạt)'.
# 6. Tính nguyên tử (Review Focus #3): văn thư gửi 3 văn bản trong đó văn bản thứ 3 đang ChoYKien (khi có lãnh đạo) hoặc hanXL < ngayVB -> 403/400 và 2 văn bản đầu KHÔNG bị sửa.
# 7. hanhDong='luuHoSo' chuyển thẳng từ 'Chờ xử lý' sang 'Lưu hồ sơ', tự điền ngayXong=hôm nay và gán hoSo nếu có.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/docs/hang-loat`.

- [ ] **Step 3: Cài đặt `HangLoat` trong `src/Server.cs`**

1. Trong `Route` (nhánh `a == "docs"`): thêm `if (seg.Length == 2 && seg[1] == "hang-loat" && m == "POST") { Require(u, "admin", "vanthu", "lanhdao"); return db.Tran(() => HangLoat(r, u)); }`.
2. Cài `HangLoat`:
   - Kiểm tra `ids` (1..200 phần tử duy nhất), `hanhDong` thuộc `giao|hoSo|luuHoSo|trinh` (`trinh` chỉ cho `admin`/`vanthu`).
   - Duyệt **toàn bộ** `ids` trong `db.Tran` (mọi lỗi ném `HttpError` sẽ tự rollback toàn bộ giao dịch!): kiểm tra `LayVB`, `!DaXoa`, `KiemTraKhoa`, `CheckAfterNgayVB`, cập nhật từng trường theo partial-patch + `cheDoNguoiXL`, ghi `gia_han`/`giao_viec`/`phoi_hop`/`DongXinGiaHan`, đóng dấu `ykLuc`/`ykBoi` nếu `role == "lanhdao"` cho ý kiến, và `Log` cho từng `id`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-2): API thao tac hang loat nguyen tu tren so van ban"
```

---

### Task 6: Backend Bàn giao công việc (`GET/POST /api/ban-giao`)

**Files:**
- Modify: `src/Server.cs` (`Route`, thêm `XemBanGiao`, `ThucHienBanGiao`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `IsAssigned`, `DsXuLy`, `CungTen`, `CoLanhDao`, `ChoYKien`, `GhiGiao`, `DongXinGiaHan`, `Log`
- Produces:
  - `GET /api/ban-giao?tu=<fullname>` → `{ ds: [...], boQuaChoYKien: [...] }`
  - `POST /api/ban-giao` body `{ tu: string, sang: string, docIds?: long[], ghiChu?: string }` → `{ ok: true, soVanBan: int, boQuaChoYKien: int }`

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 2.2: Bàn giao công việc'`:
```powershell
# 1. canbo gọi GET/POST /api/ban-giao -> 403; sang là tài khoản khóa hoặc trùng tu -> 400.
# 2. Văn bản A có 'Cán Bộ 1, Cán Bộ 2' (Cán Bộ 1 chủ trì, Cán Bộ 2 phối hợp); bàn giao từ Cán Bộ 1 sang Cán Bộ 2 -> kết quả nguoiXL là 'Cán Bộ 2' (lên chủ trì, không trùng), xóa phoi_hop của Cán Bộ 1, ghi giao_viec cho Cán Bộ 2.
# 3. Văn bản đã 'Đã xử lý' / 'Lưu hồ sơ' KHÔNG bị chuyển.
# 4. Tuân thủ KiemTraKhoa (Review Focus #3): khi có lãnh đạo, văn bản đang ChoYKien được tách vào boQuaChoYKien ở GET; văn thư POST không truyền docIds sẽ tự bỏ qua và trả boQuaChoYKien=1; văn thư POST truyền đích danh docId đang ChoYKien -> 403 (rollback toàn bộ); lãnh đạo POST bàn giao cả văn bản ChoYKien -> 200.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/ban-giao`.

- [ ] **Step 3: Cài đặt `XemBanGiao` và `ThucHienBanGiao` trong `src/Server.cs`**

1. Trong `Route`: thêm nhánh `if (a == "ban-giao") { Require(u, "admin", "vanthu", "lanhdao"); ... }`.
2. Cài `XemBanGiao`: lọc văn bản chưa xong (`xoaLuc IS NULL`, `trangThai NOT IN ('Đã xử lý','Lưu hồ sơ')`) có `IsAssigned(nguoiXL, tu)`; gán `vaiTro = CungTen(ds[0], tu) ? "Chủ trì" : "Phối hợp"`; nếu `CoLanhDao() && (string)u["role"] != "lanhdao"`, tách các dòng `ChoYKien(d)` sang mảng `boQuaChoYKien`.
3. Cài `ThucHienBanGiao` trong `db.Tran`: xác thực `sang` là `fullname` của tài khoản `active=1` và `!CungTen(tu, sang)`; thay thế giữ thứ tự + loại trùng theo `NameKey`; cập nhật `giao_viec`, xóa `phoi_hop` của `tu`, gọi `DongXinGiaHan`, ghi `Log(u, "Bàn giao công việc", id, ...)`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-2): API ban giao cong viec khi doi nguoi hoac nghi viec"
```

---

### Task 7: Backend Mở rộng `GET /api/names` cho Tổ công tác

**Files:**
- Modify: `src/Server.cs` (`Route` nhánh `a == "names"`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: Cột `users.toCongTac` và `users.active` có sẵn
- Produces:
  - `GET /api/names` → danh sách tài khoản `active=1` có thêm trường `toCongTac`
  - `GET /api/names?tatCa=1` → danh sách mọi tài khoản (gồm cả `active=0`) có thêm `toCongTac`, `active` (không bao giờ trả mật khẩu/SĐT/email)

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm ca kiểm thử vào nhóm `Tài khoản`:
```powershell
# 1. GET /api/names trả về thuộc tính toCongTac khớp tài khoản; không có tài khoản active=0.
# 2. Khóa 1 tài khoản có toCongTac='Tổ Nghiệp Vụ': GET /api/names?tatCa=1 có tài khoản đó với active=0 và toCongTac='Tổ Nghiệp Vụ', vẫn không kèm pwhash/salt/soDienThoai/email.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL do `GET /api/names` chưa có `toCongTac` và chưa hỗ trợ `?tatCa=1`.

- [ ] **Step 3: Cập nhật nhánh `a == "names"` trong `src/Server.cs`**

Khi `r.Q("tatCa") == "1"` trả `SELECT fullname, username, role, active, IFNULL(toCongTac,'') AS toCongTac FROM users ORDER BY active DESC, ...`; mặc định trả `SELECT fullname, username, role, IFNULL(toCongTac,'') AS toCongTac FROM users WHERE active=1 ORDER BY ...`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-2): bo sung toCongTac va tuy chon tatCa cho GET /api/names"
```

---

### Task 8: Frontend Đợt 2A — Chọn nhiều, Thao tác hàng loạt & Bàn giao công việc

**Files:**
- Modify: `www/index.html`, `www/assets/theme.js`, `www/assets/theme.css`, `www/khung/index.html`
- Test: `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: `POST /api/docs/hang-loat`, `GET/POST /api/ban-giao`, `VbdTheme.menuKhac`
- Produces:
  - Chế độ `Chọn nhiều` trong ô STT của `#docTable` (không thêm cột `<td>`), thanh hành động nổi `#barHangLoat`, hộp thoại `#dlgHangLoat` và `#dlgBanGiao`
  - Mục `"Bàn giao công việc"` trong nhóm Văn bản của `VbdTheme.menuKhac` (quyền `admin`, `vanthu`, `lanhdao`)

- [ ] **Step 1: Viết kiểm thử giao diện thất bại trước trong `cong-cu/kiem-thu/kiem-tra-giao-dien.js`**

Kiểm tra: `#docTable` vẫn giữ đúng 13 cột `<th>` (không vỡ CSS đo cột), hộp thoại `#dlgHangLoat` và `#dlgBanGiao` có đủ ô nhập đúng chiều cao `--cao-o`.

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: FAIL do chưa có `#dlgHangLoat` / `#dlgBanGiao`.

- [ ] **Step 3: Cài đặt giao diện Thao tác hàng loạt & Bàn giao công việc**

1. `www/assets/theme.js`: thêm mục `['banGiao', 'Bàn giao công việc', 'users', '#0284c7', false, ['admin', 'vanthu', 'lanhdao']]` (theo đúng cấu trúc `menuKhac` hiện có) và cập nhật `www/khung/index.html` mở `#dlgBanGiao`.
2. `www/index.html`:
   - Nút bật/tắt `Chọn nhiều` trên thanh công cụ (chỉ hiện với `admin`, `vanthu`, `lanhdao`); khi bật hiện checkbox chọn tất cả ở ô `th:first-child` và checkbox từng dòng ngay cạnh số STT; thanh nổi `#barHangLoat` với 5 nút: *Giao việc / đặt hạn*, *Gán hồ sơ*, *Lưu hồ sơ*, *Trình lãnh đạo*, *In phiếu bàn giao*, *Bỏ chọn*.
   - Hộp thoại `#dlgHangLoat` (hỗ trợ radio *Thay người xử lý* / *Thêm người phối hợp*, gợi ý chọn nhanh tổ công tác ở Task 9).
   - Hộp thoại `#dlgBanGiao`: chọn `Từ cán bộ` (tải danh sách xem trước từ `GET /api/ban-giao`, hiện cảnh báo vàng nếu có `boQuaChoYKien`), chọn `Sang cán bộ`, ghi chú, tích chọn toàn bộ hoặc từng văn bản rồi bấm *Thực hiện bàn giao*.
   - Trong Chi tiết tài khoản (`#dlgProfile`): khi Quản trị viên tích `"Khóa tài khoản"`, kiểm tra nhanh nếu người đó còn văn bản chưa xong thì hiện dòng gợi ý kèm nút `"Bàn giao công việc ngay"`.
3. Cập nhật `www/assets/theme.css` cho `#barHangLoat` và trạng thái dòng đang chọn.

- [ ] **Step 4: Chạy kiểm thử giao diện**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: `TẤT CẢ ĐẠT` (lưu ý cập nhật tạm `huong-dan/index.html` hoặc thực hiện ngay cùng Task 9 trước khi kiểm tra đối chiếu menu `Khác` — chốt: đồng bộ mục `"Bàn giao công việc"` vào `www/huong-dan/index.html` ngay trong Task 8 để test luôn xanh ở mỗi commit!).

- [ ] **Step 5: Commit**

```bash
git add www/index.html www/assets/theme.js www/assets/theme.css www/khung/index.html www/huong-dan/index.html cong-cu/kiem-thu/kiem-tra-giao-dien.js
git commit -m "feat(dot-2): giao dien thao tac hang loat va ban giao cong viec"
```

---

### Task 9: Frontend & Tài liệu Đợt 2B — Tổ công tác & In Phiếu bàn giao văn bản giấy

**Files:**
- Modify: `www/index.html`, `www/assets/theme.js`, `www/khung/index.html`, `www/huong-dan/index.html`, `HUONG-DAN.txt`
- Test: `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: `GET /api/names`, `GET /api/names?tatCa=1`, chế độ `Chọn nhiều` ở Task 8
- Produces:
  - Hàm cấp ngoài cùng `thongKeTheoTo(docs, namesAll)` trong `www/index.html` (mỗi văn bản đếm tối đa 1 lần cho mỗi tổ tham gia; tài khoản khóa vẫn quy về tổ cũ; không có tổ gom vào `"Chưa phân tổ"`)
  - Ô lọc `Tổ công tác` trên Trang chính, chip chọn nhanh cả tổ trong picker người xử lý
  - Hộp chọn và mẫu in A4 `"PHIẾU BÀN GIAO VĂN BẢN ĐẾN"` đủ 9 cột + chữ ký Bên giao / Bên nhận

- [ ] **Step 1: Viết kiểm thử giao diện thất bại trước trong `cong-cu/kiem-thu/kiem-tra-giao-dien.js`**

Thêm kiểm thử đơn vị cho `thongKeTheoTo(docs, namesAll)`:
```js
// 1. 1 văn bản giao cho 3 người cùng 'Tổ A' -> Tổ A đếm tong = 1 (không phải 3).
// 2. 1 văn bản chủ trì 'Tổ A', phối hợp 'Tổ B' -> Tổ A đếm 1 và Tổ B đếm 1.
// 3. Văn bản giao cho tài khoản đã khóa (active=0) thuộc 'Tổ C' -> vẫn tính vào 'Tổ C'.
// 4. Văn bản giao cho tên không có toCongTac -> tính vào 'Chưa phân tổ'.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: FAIL do chưa có hàm `thongKeTheoTo`.

- [ ] **Step 3: Cài đặt Tổ công tác, Phiếu bàn giao giấy và cập nhật tài liệu Đợt 2**

1. `www/assets/theme.js` & `www/khung/index.html`: thêm mục `"In phiếu bàn giao"` trong nhóm Văn bản của `VbdTheme.menuKhac`.
2. `www/index.html`:
   - Chip `"Chọn theo tổ"` trong picker `Đơn vị/người xử lý` (cả `#dlgForm` và `#dlgHangLoat`).
   - Ô lọc `"Tổ công tác"` trên Trang chính (tự ẩn khi không có tài khoản nào khai báo tổ).
   - Hàm `thongKeTheoTo(docs, namesAll)` và bảng `"Theo tổ công tác"` trong `#dlgTK` (nạp `GET /api/names?tatCa=1`), kèm chú thích *"Văn bản nhiều tổ cùng phối hợp được tính ở mỗi tổ tham gia"*, đưa vào cả nút In và Xuất Excel của Thống kê.
   - Hàm dựng & in mẫu A4 `"PHIẾU BÀN GIAO VĂN BẢN ĐẾN"` (9 cột: STT, Số đến, Số ký hiệu & ngày VB, Cơ quan ban hành, Trích yếu, Độ khẩn/mật, Số tờ/bản, Hạn xử lý, Ký nhận + Bên giao/Bên nhận), kích hoạt từ thanh chọn hàng loạt hoặc menu Khác.
3. Cập nhật `www/huong-dan/index.html` và `HUONG-DAN.txt` đầy đủ cho toàn bộ Đợt 2.

- [ ] **Step 4: Chạy kiểm thử giao diện**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add www/index.html www/assets/theme.js www/khung/index.html www/huong-dan/index.html HUONG-DAN.txt cong-cu/kiem-thu/kiem-tra-giao-dien.js
git commit -m "feat(dot-2): khai thac to cong tac va in phieu ban giao van ban giay"
```

---

# ĐỢT 3: Giảm gõ tay khi vào sổ & nâng cấp tra cứu

### Task 10: Backend Phân tích gợi ý PDF NĐ 30 (`src/PdfPhanTich.cs` + `POST /api/docs/goi-y-pdf`)

**Files:**
- Create: `src/PdfPhanTich.cs`
- Modify: `src/Server.cs` (`DocThan`, `Route`), `src/build.bat`
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `PdfText.Extract(byte[])`, `App.Nfc(string)`
- Produces:
  - `static class PdfPhanTich` với `public static Dictionary<string, object> PhanTich(string text)` trả `{ coChu, goiY: { soKyHieu, ngayVB, loai, coQuan, trichYeu, doKhan, doMat } }`
  - `POST /api/docs/goi-y-pdf` (quyền `admin`, `vanthu`, tối đa 20 MB raw PDF bytes, header `X-VBD: 1`)

- [ ] **Step 1: Viết kiểm thử API và kiểm thử đơn vị thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 3.1: Tự điền gợi ý từ PDF'`:
```powershell
# 1. Gọi trực tiếp PdfPhanTich.PhanTich qua Reflection trên 2 mẫu chuỗi hành chính NĐ 30:
#    - Mẫu Công văn ("ỦY BAN NHÂN DÂN TỈNH ABC ... Số: 123/UBND-TH ... ngày 15 tháng 03 năm 2026 ... V/v triển khai kế hoạch ... KHẨN") -> trích đúng soKyHieu='123/UBND-TH', ngayVB='2026-03-15', loai='Công văn', coQuan chứa 'ỦY BAN NHÂN DÂN TỈNH ABC', trichYeu chứa 'triển khai kế hoạch', doKhan='Khẩn'.
#    - Mẫu Quyết định ("QUYẾT ĐỊNH\nVề việc ban hành quy chế...") -> loai='Quyết định', trichYeu bắt đầu 'Về việc ban hành quy chế'.
# 2. POST /api/docs/goi-y-pdf bằng PDF điện tử nhỏ có lớp chữ -> 200, coChu=$true, điền đúng trường.
# 3. Review Focus #5: gửi tệp không phải %PDF -> 400; gửi PDF không có lớp chữ -> 200 với coChu=$false; gửi thân > 20 MB -> 413; canbo gọi -> 403.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL do chưa có `PdfPhanTich` và `/api/docs/goi-y-pdf`.

- [ ] **Step 3: Tạo `src/PdfPhanTich.cs`, cập nhật `src/Server.cs` và `src/build.bat`**

1. Tạo `src/PdfPhanTich.cs` phân tích ~3.000 ký tự đầu (mọi Regex dùng timeout mặc định 5s): tách `soKyHieu`, `ngayVB` (`yyyy-mm-dd` hợp lệ), `loai` (ánh xạ về danh sách loại văn bản chuẩn), `coQuan` (bỏ quốc hiệu/tiêu ngữ), `trichYeu`, `doKhan`, `doMat`.
2. Trong `src/Server.cs`:
   - `DocThan`: thêm `docs/goi-y-pdf` vào danh sách đường dẫn cho phép thân lớn (kiểm tra đã đăng nhập trước khi cấp bộ nhớ), giới hạn riêng `MAX_PDF_GOI_Y = 20 * 1024 * 1024` (vượt → `413`).
   - `Route` (`a == "docs"`): thêm `POST /api/docs/goi-y-pdf` (`Require(u, "admin", "vanthu")`), kiểm tra header `%PDF` (sai → `400 "Tệp gửi lên không phải định dạng PDF"`), gọi `PdfText.Extract(r.Body)` rồi `PdfPhanTich.PhanTich(chu)`.
3. Cập nhật `src/build.bat`: thêm `src\PdfPhanTich.cs` vào lệnh `csc.exe`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/PdfPhanTich.cs src/Server.cs src/build.bat cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-3): boc tach goi y the thuc ND 30 tu tep PDF dien tu"
```

---

### Task 11: Backend Danh mục gợi ý chuẩn hóa (`GET/PUT /api/danh-muc`)

**Files:**
- Modify: `src/Server.cs` (`Route`, thêm `GetDanhMuc`, `SaveDanhMuc`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: Bảng `settings(key, value)` (khóa `danh_muc`), `DocSo`, `IsAssigned`, `Log`
- Produces:
  - `GET /api/danh-muc` → `{ chuan: { coQuan: string[], nguoiKy: string[], yKienMau: string[] }, lichSu: { coQuan: string[], nguoiKy: string[] } }`
  - `PUT /api/danh-muc` (quyền `admin`, `vanthu`) body `{ coQuan, nguoiKy, yKienMau }` → `{ ok: true, chuan: ... }`

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 3.2: Danh mục gợi ý chuẩn hóa'`:
```powershell
# 1. Văn thư PUT /api/danh-muc lưu coQuan, nguoiKy, yKienMau -> 200; canbo và lanhdao PUT -> 403.
# 2. Mục > 200 ký tự hoặc nhóm > 300 mục -> 400.
# 3. Cô lập canbo (Review Focus #4): tạo 1 văn bản mật từ 'Cơ Quan Bí Mật XYZ' KHÔNG giao cho canbo -> GET /api/danh-muc của văn thư có 'Cơ Quan Bí Mật XYZ' trong lichSu.coQuan, còn của canbo KHÔNG có (nhưng vẫn thấy chuan.coQuan).
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/danh-muc`.

- [ ] **Step 3: Cài đặt `GetDanhMuc` và `SaveDanhMuc` trong `src/Server.cs`**

1. `GetDanhMuc(Dictionary<string, object> u)`: đọc JSON từ `settings` khóa `danh_muc` (nếu chưa có thì cung cấp 3 mẫu `yKienMau` mặc định); tổng hợp `lichSu` từ `DocSo` (lọc bằng `IsAssigned` nếu `role == "canbo"`), nhóm theo tần suất xuất hiện giảm dần, tối đa 200 mục mỗi nhóm.
2. `SaveDanhMuc(Req r, Dictionary<string, object> u)`: làm sạch khoảng trắng, loại trùng theo `NameKey`, kiểm tra ≤ 300 mục và ≤ 200 ký tự/mục, lưu `settings` bằng `db.ExecPhu`, ghi `Log(u, "Cập nhật danh mục gợi ý", null, ...)`.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-3): API danh muc goi y chuan hoa va co lap lich su cho can bo"
```

---

### Task 12: Backend Bộ lọc lưu sẵn (`bo_loc`)

**Files:**
- Modify: `src/Server.cs` (`InitSchema`, `SaveProfile`, `DeleteUser`, `Route`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `MaMoi`, `db.ExecPhu`
- Produces:
  - Bảng `bo_loc(id, username, ten, cauHinh, taoLuc)` + chỉ mục `ix_boloc_user`
  - `GET /api/bo-loc` → danh sách `{ id, ten, cauHinh, taoLuc }` của tài khoản hiện tại
  - `POST /api/bo-loc` body `{ ten: string, cauHinh: object }` → danh sách mới (giới hạn ≤ 8 bộ lọc, `ten` ≤ 50 ký tự, không trùng tên)
  - `DELETE /api/bo-loc/{id}` → danh sách còn lại (chỉ xóa được của chính mình)

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 3.3: Bộ lọc lưu sẵn'`:
```powershell
# 1. Tạo bộ lọc -> 200; trùng tên -> 409; vượt quá 8 bộ lọc -> 400.
# 2. Tài khoản B không thấy và không xóa được (404) bộ lọc của tài khoản A.
# 3. Đổi username giữ nguyên bộ lọc; xóa tài khoản xóa sạch bo_loc (Review Focus #2).
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/bo-loc`.

- [ ] **Step 3: Cài đặt bảng `bo_loc` và 3 route trong `src/Server.cs`**

1. `InitSchema()`: tạo `bo_loc` và `ix_boloc_user`.
2. `SaveProfile` (`UPDATE bo_loc SET username=? WHERE username=? COLLATE NOCASE`) và `DeleteUser` (`DELETE FROM bo_loc WHERE username=? COLLATE NOCASE`).
3. Thêm route `GET/POST /api/bo-loc`, `DELETE /api/bo-loc/{id}` dùng `db.ExecPhu`, kiểm tra giới hạn 8 bộ lọc, `ten` 1..50 ký tự, `cauHinh` JSON ≤ 2.000 ký tự.

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-3): API bo loc luu san theo tung tai khoan"
```

---

### Task 13: Frontend & Tài liệu Đợt 3 (Tự điền PDF, Danh mục gợi ý, Bộ lọc lưu sẵn)

**Files:**
- Modify: `www/index.html`, `www/assets/theme.js`, `www/assets/theme.css`, `www/khung/index.html`, `www/huong-dan/index.html`, `HUONG-DAN.txt`
- Test: `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: `POST /api/docs/goi-y-pdf`, `GET/PUT /api/danh-muc`, `GET/POST/DELETE /api/bo-loc`
- Produces:
  - Tự động đọc gợi ý khi thả/chọn tệp PDF trong form Vào sổ mới (chỉ điền ô đang trống, không ghi đè)
  - Gợi ý `datalist`/combo cho Cơ quan ban hành & Người ký + hàng chip Ý kiến chỉ đạo mẫu + hộp quản lý `#dlgDanhMuc` (menu `Khác → Danh mục gợi ý`)
  - Nút `Lưu bộ lọc` + dải chip bộ lọc lưu sẵn trên Trang chính

- [ ] **Step 1: Viết kiểm thử giao diện thất bại trước trong `cong-cu/kiem-thu/kiem-tra-giao-dien.js`**

Kiểm tra: hàm điền gợi ý từ PDF (`apDungGoiYPdf`) không bao giờ ghi đè trường đã có chữ; các ô nhập trong `#dlgDanhMuc` đúng chiều cao `--cao-o`; mục `"Danh mục gợi ý"` khớp giữa `VbdTheme.menuKhac` và `www/huong-dan/index.html`.

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: FAIL do chưa có `apDungGoiYPdf` và `#dlgDanhMuc`.

- [ ] **Step 3: Cài đặt giao diện và cập nhật tài liệu Đợt 3**

1. `www/assets/theme.js` & `www/khung/index.html`: thêm mục `"Danh mục gợi ý"` vào nhóm Văn bản (hoặc Quản trị — chốt: nhóm **Văn bản**, quyền `admin`, `vanthu`) của `VbdTheme.menuKhac`.
2. `www/index.html` & `www/assets/theme.css`:
   - Trong `#dlgForm`: khi tạo mới và người dùng chọn tệp `.pdf`, tự gọi `POST /api/docs/goi-y-pdf` cho tệp PDF đầu tiên (kèm nút thủ công `"Đọc gợi ý từ PDF"`), gọi `apDungGoiYPdf(goiY)` chỉ điền các ô đang trống và tô viền nhẹ các ô vừa điền.
   - Gắn danh sách gợi ý từ `GET /api/danh-muc` cho Cơ quan ban hành, Người ký và hàng chip chọn nhanh bên dưới ô Ý kiến chỉ đạo; tạo hộp thoại `#dlgDanhMuc` (3 vùng `textarea` mỗi dòng một mục: Cơ quan ban hành, Người ký, Ý kiến chỉ đạo mẫu).
   - Trên Trang chính: nút `"Lưu bộ lọc"` (hiện khi có bộ lọc đang bật) và dải chip bộ lọc đã lưu (bấm áp dụng ngay toàn bộ trạng thái lọc, nút `×` xác nhận xóa).
3. Cập nhật `www/huong-dan/index.html` và `HUONG-DAN.txt` đầy đủ cho Đợt 3.

- [ ] **Step 4: Chạy kiểm thử giao diện**

Run: `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add www/index.html www/assets/theme.js www/assets/theme.css www/khung/index.html www/huong-dan/index.html HUONG-DAN.txt cong-cu/kiem-thu/kiem-tra-giao-dien.js
git commit -m "feat(dot-3): giao dien tu dien PDF, danh muc goi y va bo loc luu san"
```

---

# ĐỢT 4: Nhắc việc Máy trạm & Sức khỏe dữ liệu

### Task 14: Backend & Frontend Sức khỏe dữ liệu (`GET /api/suc-khoe` + `#dlgBackup`)

**Files:**
- Modify: `src/Server.cs` (`Route`, `CanhBaoSaoLuu`, thêm `SucKhoeDuLieu()`), `www/index.html`, `www/assets/theme.css`
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`, `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: `filesDir`, `backupDir`, `CanhBaoSaoLuu()`, `DocSo`
- Produces:
  - `GET /api/suc-khoe` (chỉ `admin`) → `{ oDia: { o, tongBytes, trongBytes, phanTramTrong, canhBao }, csdlBytes, tepTheoNam: [{ nam, soTep, dungLuongBytes }], tongTepBytes, saoLuuBytes, soBanSaoLuu, thungRac, chuaLuuHoSo: { tong, ds }, canhBaoSaoLuu }`
  - Khung `"Sức khỏe dữ liệu"` tích hợp trong hộp `#dlgBackup` kèm nút lọc nhanh nhóm văn bản đã xử lý > 30 ngày chưa lập hồ sơ

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 4.1: Sức khỏe dữ liệu'`:
```powershell
# 1. vanthu / canbo / lanhdao gọi GET /api/suc-khoe -> 403.
# 2. admin gọi GET /api/suc-khoe -> 200, có oDia.tongBytes > 0, csdlBytes > 0, tepTheoNam khớp tệp đã tải lên, thungRac đếm đúng văn bản trong Thùng rác.
# 3. Tạo 1 văn bản 'Đã xử lý' với ngayXong cách đây 45 ngày, trống hoSo -> chuaLuuHoSo.tong >= 1; chuyển sang 'Lưu hồ sơ' -> giảm về 0.
# 4. Review Focus #1: sau khi khôi phục bản sao lưu cũ, GET /api/suc-khoe vẫn trả 200 sạch.
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/suc-khoe`.

- [ ] **Step 3: Cài đặt `SucKhoeDuLieu()` và khung Sức khỏe dữ liệu trong `#dlgBackup`**

1. Trong `src/Server.cs`:
   - Cài `SucKhoeDuLieu()` dùng `DriveInfo(Path.GetPathRoot(Path.GetFullPath(filesDir)))`, tính tổng kích thước `vanban.db` (+ `-wal`/`-shm`), quét `data\files\<yyyy>`, `data\backup`, đếm Thùng rác và truy vấn văn bản `"Đã xử lý"` có `ngayXong <= DateTime.Today.AddDays(-30).ToString("yyyy-MM-dd")` và `IFNULL(hoSo,'')=''` (giới hạn 50 dòng rút gọn trong `ds`).
   - Trong `CanhBaoSaoLuu()`: thêm cảnh báo sớm nếu `trongBytes < 2L * 1024 * 1024 * 1024 || phanTramTrong < 10`.
   - Thêm route `GET /api/suc-khoe` (`Require(u, "admin")`).
2. Trong `www/index.html` & `www/assets/theme.css`: thêm hộp `"Sức khỏe dữ liệu"` trong `#dlgBackup` (tự gọi `GET /api/suc-khoe` khi mở), hiển thị thanh dung lượng ổ đĩa, bảng dung lượng tệp theo năm, và nút *"Xem N văn bản chờ lập hồ sơ"* đóng `#dlgBackup` rồi lọc Trang chính sang nhóm đó.

- [ ] **Step 4: Biên dịch và chạy kiểm thử API + giao diện**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1` và `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
Expected: Cả hai bộ kiểm thử `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs www/index.html www/assets/theme.css cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-4): man hinh suc khoe du lieu va canh bao o dia sap day"
```

---

### Task 15: Backend API Nhắc việc Máy trạm (`tram_token` + `/api/tram-nhac/*`)

**Files:**
- Modify: `src/Server.cs` (`InitSchema`, `ChangeOwnPassword`, `SaveProfile`, `DeleteUser`, `Route`, thêm `TramDangNhap`, `TramTomTat`, `TramThuHoi`)
- Test: `cong-cu/kiem-thu/chay-kiem-thu.ps1`

**Interfaces:**
- Consumes: `VerifyPw`, `DemSai`, `DangKhoaDn`, `Sha`, `ThongBao`, `DocSo`, `IsAssigned`, `Log`
- Produces:
  - Bảng `tram_token(tokenHash, userId, tenMay, taoLuc, dungCuoi)` (`ON DELETE CASCADE`)
  - `POST /api/tram-nhac/dang-nhap` body `{ username, password, tenMay }` → `{ token, fullname, role, phienBan }`
  - `GET /api/tram-nhac/tom-tat` (header `X-VBD-Tram: <token>`, chỉ đọc) → `{ fullname, phienBan, soMoi, quaHan, denHan, choYKien, baoCao, mucMoiNhat }`
  - `DELETE /api/tram-nhac` (bằng session web hoặc header `X-VBD-Tram`) → `{ ok: true }`

- [ ] **Step 1: Viết kiểm thử API thất bại trước trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`**

Thêm nhóm `Nhom 'Đợt 4.2: API nhắc việc Máy trạm'`:
```powershell
# 1. POST /api/tram-nhac/dang-nhap sai mật khẩu -> 401 (tính vào bộ đếm khóa đăng nhập); tài khoản doiMk=1 -> 403; đúng -> 200 trả token.
# 2. GET /api/tram-nhac/tom-tat kèm header X-VBD-Tram trả đúng số liệu: với canbo chỉ đếm văn bản được giao (Review Focus #4), với vanthu/lanhdao/admin đếm toàn sổ; phản hồi KHÔNG chứa trichYeu.
# 3. Dùng token X-VBD-Tram gọi GET /api/docs hoặc POST /api/docs -> 401 (token chỉ đọc duy nhất endpoint tom-tat).
# 4. Đổi mật khẩu hoặc khóa tài khoản hoặc DELETE /api/tram-nhac -> token lập tức bị thu hồi (GET /api/tram-nhac/tom-tat -> 401) (Review Focus #2).
```

- [ ] **Step 2: Chạy kiểm thử để xác nhận thất bại**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: FAIL với 404 tại `/api/tram-nhac/dang-nhap`.

- [ ] **Step 3: Cài đặt `tram_token` và 3 endpoint `/api/tram-nhac/*` trong `src/Server.cs`**

1. `InitSchema()`: tạo bảng `tram_token(tokenHash TEXT PRIMARY KEY, userId INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, tenMay TEXT NOT NULL, taoLuc TEXT NOT NULL, dungCuoi TEXT)`.
2. Thu hồi tự động (`DELETE FROM tram_token WHERE userId=?`): gọi trong `ChangeOwnPassword`, trong `SaveProfile` khi `active == 0 || pw.Length > 0`, và tự xóa khi `DeleteUser` (nhờ `ON DELETE CASCADE` + xóa tường minh).
3. Trong `Route` (trước `if (u == null) throw 401`): xử lý `POST /api/tram-nhac/dang-nhap` (tái sử dụng kiểm tra mật khẩu + chống dò mật khẩu như `Login`, chặn `PhaiDoiMk`), `GET /api/tram-nhac/tom-tat` (xác thực qua `X-VBD-Tram`, kiểm tra hạn 180 ngày từ `taoLuc` và `u.active == 1`, cập nhật `dungCuoi` bằng `db.ExecPhu`, trả số liệu tóm tắt + `phienBan`), và `DELETE /api/tram-nhac` (hỗ trợ cả `X-VBD-Tram` lẫn session web; quản trị viên truyền `?userId=` để thu hồi cho tài khoản khác).

- [ ] **Step 4: Biên dịch và chạy lại kiểm thử**

Run: `cmd /c "src\build.bat < nul"` rồi `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
Expected: `TẤT CẢ ĐẠT`.

- [ ] **Step 5: Commit**

```bash
git add src/Server.cs cong-cu/kiem-thu/chay-kiem-thu.ps1
git commit -m "feat(dot-4): API token chi doc cho khay nhac viec may tram"
```

---

### Task 16: Ứng dụng Khay hệ thống Máy trạm (`src/KhayMayTram.cs`), phối hợp Tự cập nhật & Tài liệu Đợt 4

**Files:**
- Create: `src/KhayMayTram.cs`
- Modify: `src/CapNhat.cs` (`MayTram`), `src/Server.cs` (`Main`, `Launcher.Setup`), `src/build.bat`, `www/index.html` (nút `"Ngắt nhắc việc máy trạm"` trong `#dlgProfile` gọi `DELETE /api/tram-nhac`), `www/huong-dan/index.html`, `www/gioi-thieu/index.html`, `HUONG-DAN.txt`
- Test: `cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1`, `cong-cu/kiem-thu/kiem-tra-cua-so.ps1`, `cong-cu/kiem-thu/chay-kiem-thu.ps1`, `cong-cu/kiem-thu/kiem-tra-giao-dien.js`

**Interfaces:**
- Consumes: `POST /api/tram-nhac/dang-nhap`, `GET /api/tram-nhac/tom-tat`, `DELETE /api/tram-nhac`, `CapNhat.MayTram`, `Tray.AppIcon`, `Tray.TrayIco`, `Launcher.Launch`
- Produces:
  - `static class KhayMayTram` với `public static void Run(string url)` và `public static void SetAutoStart(bool on, string url)`
  - `CapNhat.MayTram(string url)` trả về `bool` (`true` nếu vừa thay tệp exe mới)
  - Chế độ dòng lệnh `Quản lý văn bản đến.exe khay-tram [url]`
  - Lưu trữ token mã hóa DPAPI (`crypt32.dll` `CryptProtectData`/`CryptUnprotectData`) tại `%LOCALAPPDATA%\QuanLyVanBanDen\nhac-viec.dat`

- [ ] **Step 1: Viết ca kiểm thử tự cập nhật Máy trạm thất bại trước trong `cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1` (và kiểm thử DPAPI/Khay)**

1. Trong `cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1`: kiểm tra `CapNhat.MayTram(url)` trả về `true` khi cập nhật xong (và `false` khi đã ở bản mới nhất); kiểm tra `KhayMayTram` đọc/ghi DPAPI thành công (mã hóa rồi giải mã đúng chuỗi, tệp trên đĩa không chứa bản rõ token) qua Reflection (Review Focus #5).

- [ ] **Step 2: Chạy kiểm thử kiểm chứng bước 1**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-cap-nhat.ps1`
Expected: FAIL ở ca mới do `CapNhat.MayTram` đang trả `void` và chưa có `KhayMayTram`.

- [ ] **Step 3: Tạo `src/KhayMayTram.cs`, cập nhật `src/CapNhat.cs`, `src/Server.cs`, `src/build.bat` và tài liệu**

1. Trong `src/CapNhat.cs`: đổi chữ ký `public static bool MayTram(string url)` trả `true` khi `File.Replace` thành công, `false` trong mọi trường hợp còn lại; trích helper `public static void DonExeCu()` xóa an toàn `.exe.cu` nếu không bị khóa.
2. Tạo `src/KhayMayTram.cs`:
   - `Mutex` theo người dùng (`Local\QLVB-KhayTram-<hash>`) để chỉ chạy 1 biểu tượng khay trên mỗi máy trạm.
   - Gọi `CapNhat.DonExeCu()` khi khởi động.
   - Mã hóa/giải mã tệp `%LOCALAPPDATA%\QuanLyVanBanDen\nhac-viec.dat` bằng P/Invoke `crypt32.dll` (`CryptProtectData` / `CryptUnprotectData`, không cần thêm assembly ngoài).
   - Nếu chưa có token (hoặc nhận `401`), hiện hộp thoại WinForms tiếng Việt gọn nhẹ hỏi Tên đăng nhập & Mật khẩu để gọi `POST /api/tram-nhac/dang-nhap` (chỉ lấy token, không bao giờ lưu mật khẩu).
   - `NotifyIcon` dùng lại `Tray.AppIcon` & `Tray.TrayIco` với menu: *Mở phần mềm* (đậm), *Kiểm tra ngay*, *Tự chạy nhắc việc khi bật máy* (`HKCU\...\Run` tên `QLVB_NhacViecTram`), *Đổi tài khoản / Đăng xuất nhắc việc* (gọi `DELETE /api/tram-nhac` + xóa tệp `.dat`), *Tắt nhắc việc*.
   - Chu kỳ hỏi `GET /api/tram-nhac/tom-tat` mỗi **2 phút**:
     - Hiện BalloonTip khi có thông báo mới (`soMoi > 0` và `mucMoiNhat` mới hơn lần đã báo) và nhắc đầu ngày sau 07:00 (`quaHan`/`denHan`/`baoCao`); bấm vào gọi `Launcher.Launch(url)`.
     - **Phối hợp tự cập nhật:** nếu `phienBan` trả về mới hơn `App.PhienBan` (hoặc `FileVersionInfo.GetVersionInfo(ExePath)` trên đĩa mới hơn `App.PhienBan`), gọi `CapNhat.MayTram(url)` (nếu bản trên đĩa chưa mới), sau đó khởi chạy `Process.Start(ExePath, "khay-tram \"" + url + "\"")` và thoát ngay tiến trình hiện tại để nhả khóa `.exe.cu`.
3. Trong `src/Server.cs`:
   - `Main`: thêm nhánh `if (args.Length >= 1 && args[0] == "khay-tram") { KhayMayTram.Run(args.Length >= 2 ? args[1] : null); return; }`.
   - `Launcher.Setup`: sau khi kết nối máy chủ thành công (khi `!quiet`), hỏi *"Bật biểu tượng nhắc việc ở khay hệ thống trên máy này? (C/K)"* — nếu chọn `C`, bật `KhayMayTram.SetAutoStart(true, url)` và khởi chạy `khay-tram <url>`.
4. Cập nhật `src/build.bat`: thêm `src\KhayMayTram.cs`.
5. Trong `www/index.html`: thêm nút `"Ngắt nhắc việc máy trạm"` trong `#dlgProfile` gọi `DELETE /api/tram-nhac` (giúp người dùng thu hồi từ xa mọi máy trạm đã kết nối; quản trị viên khi xem tài khoản khác gọi kèm `?userId=`).
6. Cập nhật `www/huong-dan/index.html`, `HUONG-DAN.txt` và `www/gioi-thieu/index.html` hoàn chỉnh cho cả 4 đợt.

- [ ] **Step 4: Biên dịch và chạy toàn bộ bộ kiểm thử xác nhận cuối Đợt 4**

Run:
1. `cmd /c "src\build.bat < nul"`
2. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\chay-kiem-thu.ps1`
3. `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`
4. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-cap-nhat.ps1`
5. `powershell -NoProfile -ExecutionPolicy Bypass -File cong-cu\kiem-thu\kiem-tra-cua-so.ps1`
Expected: Tất cả bộ kiểm thử báo `ĐẠT` (mã thoát `0`).

- [ ] **Step 5: Commit**

```bash
git add src/KhayMayTram.cs src/CapNhat.cs src/Server.cs src/build.bat www/huong-dan/index.html www/gioi-thieu/index.html HUONG-DAN.txt cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1
git commit -m "feat(dot-4): khay nhac viec may tram ma hoa DPAPI va dong bo tu cap nhat"
```
