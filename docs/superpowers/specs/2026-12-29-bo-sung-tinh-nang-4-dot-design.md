# Thiết kế tổng thể: Nâng cấp phần mềm Quản lý văn bản đến (4 đợt)

- **Ngày lập:** 29/12/2026
- **Phạm vi:** Bổ sung 4 nhóm tính năng mở rộng cho phần mềm **Quản lý văn bản đến** (v1.2.3 → v1.3.x+), triển khai cuốn chiếu theo 4 đợt độc lập.
- **Tài liệu tham chiếu:** `PRODUCT.md`, `DESIGN.md`, `CLAUDE.md`, `src/Server.cs`, `www/index.html`, `www/assets/theme.js`.

---

## 1. Mục tiêu và lý do

Phần mềm hiện đã hoàn thiện tốt lõi sổ đăng ký và xử lý từng văn bản đến đơn lẻ theo Nghị định 30/2020/NĐ-CP. Tuy nhiên, khi vận hành thực tế ở đơn vị có nhiều lãnh đạo, nhiều tổ công tác và khối lượng văn bản lớn hằng ngày, vẫn còn 4 nhóm điểm nghẽn:

1. **Phối hợp & theo dõi hằng ngày:** Văn bản trình báo chuông cho toàn bộ lãnh đạo (không chọn được lãnh đạo phụ trách); chưa liên kết được chuỗi văn bản đôn đốc/sửa đổi/thay thế; chưa có chế độ xem lịch hạn tổng quan và ghim văn bản cần bám sát.
2. **Thao tác lặp của Văn thư & quản lý theo Tổ:** Sau khi nhập Excel hoặc cuối kỳ phải mở sửa từng văn bản; khi cán bộ nghỉ việc/chuyển công tác phải đổi người xử lý thủ công từng dòng; trường `Tổ công tác` có sẵn nhưng chưa dùng được cho giao việc, lọc và thống kê; chưa in được Phiếu bàn giao văn bản giấy ký nhận hằng ngày.
3. **Nhập liệu & tra cứu lặp:** Văn thư vẫn phải gõ tay lại số ký hiệu, ngày ban hành, cơ quan ban hành, trích yếu dù đã có tệp PDF văn bản điện tử; dễ gõ lệch tên cơ quan/người ký làm phân mảnh thống kê; chưa lưu được tổ hợp lọc hay dùng.
4. **Theo dõi thụ động ở Máy trạm & quản trị dung lượng:** Cảnh báo quá hạn ở khay hệ thống hiện chỉ chạy trên máy chủ; quản trị viên chưa có cái nhìn tập trung về dung lượng tệp đính kèm, ổ đĩa trống và văn bản đã xong lâu chưa lập hồ sơ.

---

## 2. Phạm vi, Không làm (Non-goals) và Anti-goals

### Mục tiêu (Goals)
- Giảm thao tác lặp hằng ngày cho **Cán bộ xử lý**, **Lãnh đạo**, **Văn thư** và **Quản trị viên**.
- Mọi đợt đều bàn giao được ngay thành phiên bản chạy ổn định, có đầy đủ kiểm thử tự động và tài liệu hướng dẫn cập nhật đồng bộ.
- Giữ nguyên 100% tương thích ngược với dữ liệu `data\vanban.db` và bản sao lưu cũ.

### Không làm (Non-goals)
- **Không** làm phân hệ Quản lý văn bản đi.
- **Không** tích hợp OCR cho bản scan dạng ảnh (xem Mục 4 — Đợt 3 dùng Cách A).
- **Không** thêm bước cài đặt, không dùng NuGet, không dùng CDN, không gửi dữ liệu ra Internet.
- **Không** phá vỡ mô hình đóng gói 1 tệp `Quản lý văn bản đến.exe` + thư mục `www\`.

### Anti-goals (Làm hỏng sản phẩm dù chạy đúng kỹ thuật)
- Không làm phình hoặc rối bảng sổ chính (Trang chính phải giữ độ gọn, nhiều dòng văn bản trên một màn hình theo `DESIGN.md`).
- Không nhúng dữ liệu riêng của từng người dùng vào phản hồi nén dùng chung `GET /api/docs` (`nenSo` trong `src/Server.cs`).
- Không cho phép thao tác hàng loạt hoặc bàn giao vượt quyền vai trò hay ghi đè khóa `KiemTraKhoa` / `truongKhoa`.
- Không lưu mật khẩu người dùng trên máy trạm để phục vụ khay nhắc việc.

---

## 3. Ràng buộc kỹ thuật toàn cục (Global Constraints)

Mọi đợt triển khai đều phải tuân thủ nghiêm các ràng buộc sau:

1. **Nền tảng biên dịch:** C# (.NET Framework 4.5+, biên dịch bằng `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe` trong `src/build.bat`), chỉ tham chiếu 5 assembly có sẵn (`System.Web.Extensions`, `System.Windows.Forms`, `System.Drawing`, `System.IO.Compression`, `System.IO.Compression.FileSystem`). Không NuGet, không thư viện ngoài.
2. **CSDL SQLite:** Truy cập qua P/Invoke `winsqlite3.dll`, mọi câu SQL dùng tham số `?`, mọi thay đổi lược đồ phải tự nâng cấp trong `InitSchema()` bằng `CREATE TABLE IF NOT EXISTS` / `PRAGMA table_info` + `ALTER TABLE` (để bản sao lưu cũ khôi phục lên bản mới vẫn chạy).
3. **Cache danh sách văn bản (`KhoaSo` / `nenSo`):**
   - Dữ liệu thay đổi danh sách sổ dùng `db.Exec` (tăng `DoiSo`).
   - Dữ liệu riêng từng tài khoản hoặc phụ trợ không nằm trong bảng sổ dùng `db.ExecPhu` (không phá cache `nenSo`).
   - Không bao giờ gắn dữ liệu riêng từng tài khoản vào JSON của `GET /api/docs`.
4. **Bảo mật & kiểm toán:**
   - Mọi yêu cầu khác `GET` tới `/api/*` bắt buộc có header `X-VBD: 1` (trừ endpoint nội bộ dùng token riêng có xác thực riêng — vẫn khuyến nghị gửi `X-VBD: 1`).
   - Mọi thao tác thay đổi dữ liệu phải ghi nhật ký qua `Log(u, "<hành động>", docId, "<chi tiết>")`.
   - Mọi cột/bảng mới lưu `username` phải được cập nhật đồng bộ trong `SaveProfile` (đổi tên đăng nhập) và `DeleteUser` (xóa tài khoản) giống `COT_TAI_KHOAN`.
   - Xử lý lỗi phía người dùng bằng `throw new HttpError(status, "<thông báo tiếng Việt>")`, không nuốt lỗi im lặng.
5. **Giao diện (`www/`):** HTML/CSS/JS thuần, không CDN, không bước build; hoạt động đúng với cả 3 kiểu (Bento kính, Cổ điển, Hiện đại), sáng/tối, cỡ chữ, mật độ bảng, độ rộng Hẹp/Vừa màn hình; giữ chiều cao ô `--cao-o` vượt qua `node cong-cu/kiem-thu/kiem-tra-giao-dien.js`. Toàn bộ giao diện và thông báo bằng tiếng Việt, ngày dạng `dd/mm/yyyy`.
6. **Kiểm thử & tài liệu:** Mọi endpoint `/api/*` mới phải có ca kiểm thử trong `cong-cu/kiem-thu/chay-kiem-thu.ps1`; cập nhật cả `HUONG-DAN.txt` và `www/huong-dan/index.html` (khớp menu `Khác` để vượt qua `kiem-tra-giao-dien.js`).

---

## 4. Phương án đã cân nhắc và lựa chọn

### Chiến lược tổng thể
- **Đã chọn:** Chia thành **4 đợt cuốn chiếu** (Đợt 1 → Đợt 2 → Đợt 3 → Đợt 4). Mỗi đợt độc lập về tính năng, có đủ kiểm thử và biên dịch sạch trước khi sang đợt kế tiếp.
- **Tổ chức mã nguồn:** Giữ `src/Server.cs` không bị phình quá lớn bằng cách tách các khối mới độc lập thành file `.cs` cùng thư mục `src/` và thêm vào lệnh biên dịch `src/build.bat`:
  - `src/PdfPhanTich.cs` (Đợt 3: bóc tách gợi ý thể thức NĐ 30 từ văn bản PDF).
  - `src/KhayMayTram.cs` (Đợt 4: chế độ khay hệ thống nhắc việc nền cho Máy trạm).
  - Trên frontend, tách các cụm lớn thành tệp JS nhỏ dùng chung trong `www/assets/` (ví dụ `lich-han.js` cho Đợt 1) nạp bằng thẻ `<script>` bình thường để giữ `www/index.html` dễ đọc và không ảnh hưởng các hàm cấp ngoài cùng mà `kiem-tra-giao-dien.js` kiểm tra.

### Lựa chọn kỹ thuật đã chốt
1. **Đợt 3 — Tự điền gợi ý từ PDF:**
   - **Đã chọn (Cách A):** Dùng trực tiếp `PdfText.Extract` có sẵn trong `src/Server.cs` để bóc tách gợi ý từ PDF điện tử có lớp chữ. Nhẹ, 0 phụ thuộc ngoài, chạy đồng nhất trên mọi máy Windows 10/11.
   - *Bỏ qua (Cách B):* OCR offline `Windows.Media.Ocr` cho bản scan ảnh vì phụ thuộc gói ngôn ngữ tiếng Việt cài riêng trên từng máy chủ và phức tạp khi biên dịch bằng `csc.exe` (.NET 4.x).
2. **Đợt 4 — Nhắc việc trên Máy trạm:**
   - **Đã chọn (Cách A):** Biểu tượng khay hệ thống gọn nhẹ trên máy trạm (bật/tắt được), định kỳ hỏi máy chủ qua token chỉ đọc riêng (mã hóa bằng Windows DPAPI `CryptProtectData` qua P/Invoke `crypt32.dll`, không lưu mật khẩu) để hiện thông báo Windows kể cả khi đóng cửa sổ trình duyệt.
   - *Bỏ qua (Cách B):* Web Notification chỉ hoạt động khi trình duyệt còn mở.

---

## 5. Thiết kế chi tiết theo từng đợt

---

### ĐỢT 1: Luồng xử lý & phối hợp hằng ngày

#### 1.1. Trình đích danh Lãnh đạo
- **CSDL:** Thêm cột `trinhCho TEXT` vào bảng `docs` (trong `InitSchema()` qua `PRAGMA table_info(docs)`).
  - Giá trị rỗng / `NULL`: trình cho **tất cả** lãnh đạo đang hoạt động (giữ nguyên hành vi bản cũ).
  - Giá trị là `username` của một tài khoản `role='lanhdao' AND active=1`: trình đích danh lãnh đạo đó.
  - Đăng ký `new[] { "docs", "trinhCho" }` vào `COT_TAI_KHOAN` (khi đổi `username`, `trinhCho` tự đổi theo). Khi tài khoản lãnh đạo bị xóa (`DeleteUser`) hoặc bị khóa/đổi vai trò không còn là `lanhdao` đang hoạt động (`SaveProfile`): các văn bản đang chờ ý kiến (`ChoYKien`) mà `trinhCho` trỏ vào người đó tự chuyển `trinhCho = ''` (mở về cho các lãnh đạo còn lại, tránh kẹt văn bản không ai duyệt).
- **Quy tắc nghiệp vụ & API:**
  - `POST /api/docs` (vào sổ khi `CoLanhDao() == true`) và `PUT /api/docs/{id}` (văn thư/quản trị sửa khi văn bản đang `ChoYKien`) và `POST /api/docs/{id}/trinh` (trình lại): chấp nhận trường tùy chọn `trinhCho` (chuỗi rỗng hoặc `username` của tài khoản `role='lanhdao' AND active=1`; nếu không hợp lệ trả `400 "Lãnh đạo được chọn không hợp lệ hoặc đã bị khóa"`).
  - `GET /api/docs`: trả thêm cột `trinhCho` (nằm trong `docs.*` sẵn có, dùng chung mọi người).
  - `GET /api/docs/{id}`: trả thêm `trinhChoTen` (họ tên từ `FullName(trinhCho)`, rỗng nếu trình tất cả).
  - `ThongBao(u)`: với `vai == "lanhdao"`, chỉ tạo thông báo `loai="trinh"` khi `ChoYKien(d)` **và** `(trinhCho == "" || trinhCho == u.username)`.
  - Cho ý kiến (`PUT /api/docs/{id}` bởi `lanhdao`): nếu `trinhCho != ""` và không trùng `u.username`, **vẫn cho phép lãnh đạo khác cho ý kiến** (trường hợp lãnh đạo được trình đi công tác, lãnh đạo khác xử lý thay) nhưng giao diện hiện dòng cảnh báo rõ *"Văn bản này đang trình cho [Họ tên], bạn vẫn có thể cho ý kiến thay nếu cần"*. Khi đã cho ý kiến (`chiDao == true`), giữ `trinhCho` để đối chiếu lịch sử, `ykBoi` ghi đúng người thực sự cho ý kiến.
  - Nhật ký: ghi thêm `(trình lãnh đạo: <Họ tên>)` khi `trinhCho != ""`.
- **Giao diện (`www/index.html`):**
  - Trong form Vào sổ / Sửa (chỉ hiện khi có từ **2 tài khoản Lãnh đạo** đang hoạt động trở lên; nếu chỉ có 1 lãnh đạo thì ẩn ô chọn và mặc định trình tất cả cho gọn): thêm ô `<select name="trinhCho">` gồm `"Tất cả lãnh đạo"` (rỗng) và danh sách lãnh đạo từ `/api/names`.
  - Trong hộp xác nhận nút **Trình lại**: cho phép chọn lãnh đạo đích danh tương tự.
  - Ở Trang chính: với vai trò Lãnh đạo, nút lọc trạng thái `"Chờ lãnh đạo cho ý kiến"` kèm tùy chọn nhỏ lọc riêng `"Trình đích danh tôi"`. Trong trang Chi tiết: hiện dòng `"Trình cho: <trinhChoTen>"` nếu có.

#### 1.2. Liên kết văn bản liên quan
- **CSDL:** Bảng mới trong `InitSchema()`:
  ```sql
  CREATE TABLE IF NOT EXISTS lien_ket(
    id INTEGER PRIMARY KEY,
    docId INTEGER NOT NULL REFERENCES docs(id) ON DELETE CASCADE,
    lienQuanId INTEGER NOT NULL REFERENCES docs(id) ON DELETE CASCADE,
    loai TEXT NOT NULL,
    taoLuc TEXT NOT NULL,
    taoBoi TEXT NOT NULL,
    UNIQUE(docId, lienQuanId)
  );
  CREATE INDEX IF NOT EXISTS ix_lk_doc ON lien_ket(docId);
  CREATE INDEX IF NOT EXISTS ix_lk_lq ON lien_ket(lienQuanId);
  ```
  - Các loại liên kết cố định (`LOAI_LIEN_KET`): `"Đôn đốc"`, `"Sửa đổi, bổ sung"`, `"Thay thế"`, `"Liên quan"`.
  - Quy tắc chiều quan hệ: `docId` là văn bản hiện tại (ví dụ công văn đôn đốc), `lienQuanId` là văn bản được tham chiếu (văn bản gốc). Khi xem `lienQuanId` sẽ thấy chiều ngược tự động: `"Được đôn đốc bởi"`, `"Được sửa đổi, bổ sung bởi"`, `"Bị thay thế bởi"`, `"Liên quan"`.
  - Không cho tự liên kết với chính mình (`docId == lienQuanId` → `400`), không cho tạo cặp trùng cả 2 chiều (`409 "Hai văn bản này đã được liên kết với nhau"`), không liên kết tới văn bản trong Thùng rác (`404`).
  - Đăng ký `new[] { "lien_ket", "taoBoi" }` vào `COT_TAI_KHOAN`.
- **API:**
  - `GET /api/docs/{id}`: trả thêm mảng `lienKet` gồm các bản ghi liên kết 2 chiều (chỉ trả các văn bản mà `u` có quyền xem — với `canbo`, lọc bằng `IsAssigned`; bỏ qua văn bản đang trong Thùng rác). Mỗi phần tử: `{ id, docId, soDen, nam, soKyHieu, ngayVB, trichYeu, loai, chieu ("di"|"den"), nhan }`.
  - `POST /api/docs/{id}/lien-ket`: quyền `admin`, `vanthu`, `lanhdao` (và `canbo` chỉ khi được giao cả 2 văn bản). Body `{ lienQuanId, loai }`. Trả về danh sách `lienKet` mới của `id`, ghi `Log(u, "Liên kết văn bản", id, ...)`. Dùng `db.Exec` nếu hiển thị số liên kết trên bảng hoặc `db.ExecPhu` nếu chỉ xem trong Chi tiết — **chốt:** dùng `db.ExecPhu` (không làm phá cache `nenSo` khi thêm/xóa liên kết).
  - `DELETE /api/lien-ket/{lkId}`: quyền `admin`, `vanthu`, `lanhdao`, hoặc chính người tạo liên kết (`taoBoi`) nếu vẫn có quyền xem `docId`. Ghi `Log(u, "Xóa liên kết văn bản", docId, ...)`.
- **Giao diện (`www/index.html`):**
  - Trong **Chi tiết văn bản** (`#dlgView`): thêm khối `"Văn bản liên quan"` (gọn, chỉ bung đầy đủ khi có liên kết hoặc bấm `+ Thêm liên kết`).
  - Ô tìm nhanh văn bản để gắn liên kết (gõ số đến, số ký hiệu, trích yếu không dấu từ danh sách đã tải trong trình duyệt → chọn loại quan hệ → bấm Thêm).
  - Bấm vào từng dòng văn bản liên quan sẽ mở trực tiếp Chi tiết văn bản đó (kèm nút "Quay lại văn bản trước" nếu đi theo chuỗi).

#### 1.3. Ghim văn bản theo dõi & Chế độ xem Lịch hạn (Tuần/Tháng)
- **CSDL:** Bảng mới trong `InitSchema()`:
  ```sql
  CREATE TABLE IF NOT EXISTS ghim(
    username TEXT NOT NULL COLLATE NOCASE,
    docId INTEGER NOT NULL REFERENCES docs(id) ON DELETE CASCADE,
    luc TEXT NOT NULL,
    PRIMARY KEY(username, docId)
  );
  ```
  - Dữ liệu riêng từng tài khoản → dùng `db.ExecPhu`, **không** đưa vào `GET /api/docs`.
  - Khi đổi `username` (`SaveProfile`): `UPDATE OR IGNORE ghim SET username=? WHERE username=?`. Khi xóa tài khoản (`DeleteUser`): `DELETE FROM ghim WHERE username=?`.
- **API:**
  - `GET /api/ghim`: trả về mảng `docId` (kiểu `long[]`) đã ghim của tài khoản hiện tại (bỏ qua văn bản trong Thùng rác và lọc theo quyền xem của `canbo`).
  - `POST /api/ghim`: body `{ docId, ghim: true|false }` (hoặc `POST /api/docs/{id}/ghim` + `DELETE /api/docs/{id}/ghim` — **chốt dùng** `POST /api/docs/{id}/ghim` với `{ ghim: bool }` để tự động đi qua kiểm tra `EnsureDocAccess(u, id)` và `DaXoa(id)` có sẵn trong `Route`!). Trả `{ ok: true, ids: [...] }`.
- **Giao diện (`www/index.html` + `www/assets/lich-han.js`):**
  - **Ghim văn bản:**
    - Ở đầu mỗi dòng (hoặc trong Chi tiết văn bản + cạnh nút Xem): nút ngôi sao nhỏ bật/tắt ghim (chỉ hiện rõ khi đã ghim hoặc rê chuột để không rối bảng).
    - Trên thanh lọc Trang chính: thêm chip/checkbox `"Đã ghim (N)"` để lọc nhanh các văn bản đang theo dõi sát.
  - **Chế độ xem Lịch hạn (Tuần / Tháng):**
    - Trên thanh công cụ Trang chính (gần thanh lọc): bộ nút chuyển 2 chế độ `Sổ văn bản` | `Lịch hạn`.
    - Khi bật `Lịch hạn`, khung bảng sổ ẩn đi và hiện lưới lịch (chuyển được **Tháng** / **Tuần**, nút **Hôm nay**, mũi tên tháng/tuần trước–sau), dựng hoàn toàn phía client từ đúng tập văn bản đang lọc (`filtered` — tôn trọng mọi bộ lọc năm, loại, người xử lý, "Việc của tôi", "Đã ghim").
    - Mỗi ngày hiển thị thẻ gọn cho:
      1. Văn bản có `hanXL` rơi vào ngày đó (màu cảnh báo đúng 3 mức xanh/vàng/đỏ theo `PRODUCT.md`; văn bản đã xong hiển thị nhạt có gạch ngang/dấu tích).
      2. Kỳ báo cáo định kỳ trong `d.baoCao` có `han` rơi vào ngày đó (gắn nhãn `BC`).
    - Bấm vào thẻ trên lịch mở thẳng hộp thoại **Chi tiết văn bản** (`#dlgView`).

---

### ĐỢT 2: Tăng tốc Văn thư & quản lý theo Tổ công tác

#### 2.1. Thao tác hàng loạt trên sổ
- **Quyền hạn:** Chỉ `admin`, `vanthu`, `lanhdao` (cán bộ không có cột chọn hàng loạt).
  - Ràng buộc theo vai trò & trạng thái trình lãnh đạo:
    - Nếu `CoLanhDao() == true` và `role != "lanhdao"`: không cho giao `nguoiXL` hoặc đổi `trangThai` hàng loạt cho các văn bản đang `ChoYKien` (trả lỗi `403` liệt kê rõ số đến bị chặn, không áp dụng nửa vời — chạy trong 1 giao dịch `db.Tran`).
    - `lanhdao` chỉ dùng được hành động thuộc phạm vi `LANHDAO_FIELDS` (giao người xử lý/hạn/ý kiến, gán hồ sơ, chuyển Lưu hồ sơ); `vanthu`/`admin` dùng được thêm Trình lãnh đạo.
- **API:** `POST /api/docs/hang-loat`
  - Body:
    ```json
    {
      "ids": [1, 2, 3],
      "hanhDong": "giao" | "hoSo" | "luuHoSo" | "trinh",
      "cheDoNguoiXL": "thay" | "them",
      "nguoiXL": "...",
      "hanXL": "yyyy-mm-dd",
      "yKien": "...",
      "hoSo": "...",
      "trinhCho": "...",
      "lyDoGiaHan": "..."
    }
    ```
  - **Quy tắc ngữ nghĩa đã chốt (Design Call):**
    - `hanhDong == "giao"` theo kiểu **cập nhật từng phần (partial patch)**: trường không truyền hoặc chuỗi rỗng sẽ **giữ nguyên** giá trị đang có của từng văn bản (không tự xóa trắng). Với `nguoiXL`, mặc định `cheDoNguoiXL = "thay"` (thay toàn bộ danh sách người xử lý); khi chọn `"them"`, giữ nguyên người chủ trì và các người xử lý hiện có, chỉ nối thêm người mới vào sau (loại trùng tên theo `NameKey`).
    - Khi `role == "lanhdao"` chạy `hanhDong == "giao"` (bắt buộc có ít nhất 1 trong 3 trường `nguoiXL`, `hanXL`, `yKien`; nếu có văn bản đang `ChoYKien` thì bắt buộc phải có `nguoiXL` hoặc `yKien`): nếu thay đổi `yKien`/`nguoiXL` hoặc văn bản đang `ChoYKien`, tự đóng dấu `ykLuc = Now()`, `ykBoi = u["username"]` và ghi nhật ký `"Lãnh đạo cho ý kiến (hàng loạt)"` (đồng nhất hoàn toàn với `chiDao` trong `SaveDoc`).
    - `hanhDong == "luuHoSo"`: cho phép chuyển thẳng từ mọi trạng thái (`Chờ xử lý`, `Đang xử lý`, `Đã xử lý`) sang `"Lưu hồ sơ"` và tự điền `ngayXong = Today()` nếu đang trống (khớp hành vi sửa đơn lẻ trong `SaveDoc`), nhưng vẫn bị `KiemTraKhoa` chặn (`403`) nếu văn bản đang `ChoYKien` và người gọi không phải `lanhdao`.
  - Giới hạn tối đa **200 văn bản / lần** (`400` nếu rỗng hoặc > 200).
  - Kiểm tra hợp lệ **tất cả** các văn bản trước khi ghi trong 1 `db.Tran`:
    - Không tồn tại hoặc đang ở Thùng rác → `404`.
    - Vi phạm `CheckAfterNgayVB` (hạn xử lý trước ngày ban hành) → `400` nêu rõ số đến.
    - Vi phạm `KiemTraKhoa` → `403` nêu rõ số đến.
    - Đổi `hanXL` đã có → tự ghi vào `gia_han` như `SaveDoc` và đóng các đề nghị `xin_gia_han` không còn phù hợp (`DongXinGiaHan`).
    - Khi giao `nguoiXL` mới → cập nhật `giao_viec` và dọn `phoi_hop` giống `SaveDoc`.
  - Ghi nhật ký từng văn bản (`Log(u, "Sửa hàng loạt" / "Lãnh đạo cho ý kiến (hàng loạt)", id, ...)`) để tab *Lịch sử thay đổi* của từng văn bản luôn đầy đủ.
  - Trả về `{ ok: true, soCapNhat: N }`.
- **Giao diện (`www/index.html`):**
  - **Quyết định thiết kế quan trọng cho bảng `#docTable`:** Đặt checkbox gọn bên cạnh số STT khi bật chế độ `Chọn nhiều` (không thay đổi số lượng cột `<th>/<td>` của `#docTable`, giữ nguyên 100% logic `coCotBang`, CSS `nth-child`, xuất Excel và in sổ NĐ 30!). Khi chọn ≥ 1 dòng, hiện thanh hành động nổi phía trên bảng với 4 nút: *Giao việc / đặt hạn* (có tùy chọn *Thay người xử lý* / *Thêm người phối hợp*), *Gán hồ sơ*, *Lưu hồ sơ*, *Trình lãnh đạo* (khi có lãnh đạo), kèm nút *In phiếu bàn giao* và *Bỏ chọn*.

#### 2.2. Bàn giao công việc khi đổi người / nghỉ việc
- **Quyền hạn:** `admin`, `vanthu`, `lanhdao` *(Design Call: mở thêm cho `lanhdao` để có thể bàn giao cả văn bản đang `ChoYKien` mà không phá vỡ Anti-goal #3 về `KiemTraKhoa`)*.
- **API:**
  - `GET /api/ban-giao?tu=<fullname>`: trả về `{ ds: [...], boQuaChoYKien: [...] }`, trong đó:
    - `ds`: các văn bản chưa xong (`trangThai NOT IN ('Đã xử lý', 'Lưu hồ sơ')`, `xoaLuc IS NULL`) mà `tu` đang có tên trong `nguoiXL` và người gọi có quyền sửa `nguoiXL` (ghi rõ `vaiTro: "Chủ trì" | "Phối hợp"`).
    - `boQuaChoYKien`: (khi `CoLanhDao() == true` và `role != "lanhdao"`) danh sách các văn bản đang `ChoYKien` của `tu` bị khóa bởi `KiemTraKhoa` để giao diện cảnh báo rõ là cần Lãnh đạo cho ý kiến/bàn giao.
  - `POST /api/ban-giao`: body `{ tu, sang, docIds (tùy chọn: mảng ID cần chuyển; trống = tất cả văn bản hợp lệ trong ds), ghiChu }`.
    - Kiểm tra `sang` phải là họ tên của một tài khoản đang hoạt động (`active=1`), khác `tu`.
    - **Tuân thủ `KiemTraKhoa` (Design Call):** Khi `CoLanhDao() == true` và `role != "lanhdao"`, nếu `docIds` chứa văn bản đang `ChoYKien` thì từ chối `403` (liệt kê số đến); nếu `docIds` bỏ trống thì chỉ chuyển các văn bản không ở `ChoYKien` và trả kèm `boQuaChoYKien: N` để giao diện thông báo rõ.
    - Chạy trong 1 `db.Tran`:
      - Với mỗi văn bản: thay `tu` bằng `sang` trong `nguoiXL` (giữ nguyên vị trí chủ trì/phối hợp; nếu `sang` đã có sẵn trong `nguoiXL` thì bỏ trùng và giữ vị trí cao hơn, ví dụ nếu `tu` là chủ trì và `sang` đang phối hợp thì `sang` lên làm chủ trì).
      - Cập nhật `giao_viec` cho `sang` với mốc `Now()` (để chuông báo `"Văn bản mới giao"` cho người nhận).
      - Xóa dòng `phoi_hop` của `tu` trên văn bản đó; gọi `DongXinGiaHan`.
      - Ghi `Log(u, "Bàn giao công việc", docId, "Từ " + tu + " → " + sang + (ghiChu ? "; " + ghiChu : ""))`.
    - Trả về `{ ok: true, soVanBan: N, boQuaChoYKien: M }`.
- **Giao diện (`www/index.html`):**
  - Thêm mục `"Bàn giao công việc"` vào nhóm **Văn bản** trong `VbdTheme.menuKhac` (quyền `admin`, `vanthu`, `lanhdao`), đồng thời trong Chi tiết tài khoản khi Quản trị viên tích `"Khóa tài khoản"` của người vẫn còn văn bản chưa xong thì hiện gợi ý kèm nút bấm mở thẳng hộp thoại Bàn giao với người đó được chọn sẵn.

#### 2.3. Khai thác trường `Tổ công tác` (`toCongTac`)
- **API:**
  - Cập nhật `GET /api/names`: trả thêm cột `toCongTac` (`SELECT fullname, username, role, IFNULL(toCongTac,'') AS toCongTac FROM users WHERE active=1 ...`). Không chứa thông tin nhạy cảm nên vẫn thỏa mãn kiểm thử bảo mật của `GET /api/names`.
  - Hỗ trợ tham số tùy chọn `GET /api/names?tatCa=1`: trả thêm cả tài khoản đã khóa (`active=0`) kèm trường `active` (0/1) để màn hình **Thống kê theo Tổ công tác** quy đổi chính xác các văn bản lịch sử giao cho cán bộ đã nghỉ/chuyển công tác về đúng tổ cũ của họ *(Design Call: mặc định không truyền `tatCa=1` giữ nguyên chỉ trả `active=1` để tương thích 100% bộ chọn người xử lý và test hiện có)*.
- **Giao diện (`www/index.html`):**
  - **Chọn nhanh cả Tổ khi giao việc:** Trong bộ chọn `Đơn vị/người xử lý` (form Vào sổ/Sửa và hộp Thao tác hàng loạt), khi có ít nhất 1 tài khoản khai báo `toCongTac`, hiện nhóm chip `"Chọn theo tổ: [Tổ A] [Tổ B]..."` — bấm 1 tổ sẽ tích nhanh toàn bộ cán bộ thuộc tổ đó (vẫn cho phép bỏ tích lẻ hoặc đổi thứ tự chủ trì).
  - **Lọc theo Tổ công tác trên Trang chính:** Thêm ô lọc `"Tổ công tác"` (tự ẩn nếu chưa có tài khoản nào khai báo tổ) — lọc mọi văn bản có ít nhất một người xử lý thuộc tổ đó.
  - **Thống kê theo Tổ công tác (`#dlgTK`):** Thêm bảng phụ `"Theo tổ công tác"` ngay dưới bảng `"Theo người xử lý"` (tổng số văn bản, đã xong, đang/chờ xử lý, đúng hạn, quá hạn, tỷ lệ đúng hạn %). **Quy tắc đếm (Design Call):** mỗi văn bản được tính tối đa **1 lần cho mỗi Tổ công tác** có ít nhất một người tham gia (5 người cùng Tổ A trên 1 văn bản chỉ tính 1 cho Tổ A; văn bản có chủ trì ở Tổ A và phối hợp ở Tổ B được tính 1 cho Tổ A và 1 cho Tổ B, kèm chú thích rõ dưới bảng *"Văn bản nhiều tổ cùng phối hợp được tính ở mỗi tổ tham gia"*). Người xử lý không có `toCongTac` (hoặc tên gõ tay ngoài danh sách tài khoản) gom vào `"Chưa phân tổ"`. Hỗ trợ in và xuất Excel cùng bảng Thống kê.

#### 2.4. In Phiếu bàn giao văn bản giấy
- **Không cần API mới** (dữ liệu đã có đầy đủ trên client từ `docs` và `contact` / tên đơn vị).
- **Giao diện & Mẫu in (`www/index.html`):**
  - Kích hoạt từ 2 chỗ: (1) nút **"In phiếu bàn giao"** trên thanh chọn hàng loạt, hoặc (2) menu **Khác → In phiếu bàn giao** (mở hộp chọn nhanh: theo khoảng ngày nhận/ngày giao và/hoặc lọc theo người nhận/tổ công tác).
  - Bố cục bản in A4 chuẩn hành chính Việt Nam (giống mẫu in sổ hiện có):
    - Quốc hiệu, tiêu ngữ, tên cơ quan/đơn vị (từ Thông tin liên hệ), tiêu đề **"PHIẾU BÀN GIAO VĂN BẢN ĐẾN"**, ngày lập phiếu, người giao (tài khoản đang đăng nhập), đơn vị/người nhận.
    - Bảng gồm các cột: *STT | Số đến | Số, ký hiệu & ngày VB | Cơ quan ban hành | Trích yếu | Độ khẩn/mật | Số tờ/bản | Hạn xử lý | Ký nhận*.
    - Phần cuối: chữ ký **Bên giao** và **Bên nhận** (có ghi rõ tổng số văn bản bàn giao).

---

### ĐỢT 3: Giảm gõ tay khi vào sổ & nâng cấp tra cứu

#### 3.1. Kéo thả PDF tự điền gợi ý vào sổ (Cách A)
- **Backend (`src/PdfPhanTich.cs` + `src/Server.cs`):**
  - Endpoint mới: `POST /api/docs/goi-y-pdf` (quyền `admin`, `vanthu`; cho phép thân lớn tới `MAX_FILE` trong `DocThan`, kiểm tra đã đăng nhập trước khi cấp bộ nhớ giống `/files`).
  - Nhận nội dung tệp PDF (raw bytes, tối đa 20 MB cho chế độ phân tích nháp để tránh nặng máy chủ), gọi `PdfText.Extract(r.Body)` (đã có giới hạn thời gian 15 giây, chống PDF độc).
  - Lớp tĩnh `PdfPhanTich.PhanTich(string text)` phân tích ~3.000 ký tự đầu (trang 1–2) theo thể thức văn bản hành chính NĐ 30/2020/NĐ-CP:
    - `soKyHieu`: khớp mẫu `Số:\s*([0-9]{1,6}/[A-Za-zÀ-ỹ0-9\-/._]+)` (không phân biệt hoa/thường, chịu được khoảng trắng thừa quanh dấu `/`).
    - `ngayVB`: khớp mẫu `ngày\s+(\d{1,2})\s+tháng\s+(\d{1,2})\s+năm\s+(\d{4})` → chuẩn hóa `yyyy-mm-dd` và kiểm tra ngày hợp lệ.
    - `loai`: khớp từ khóa loại văn bản chuẩn đứng đầu dòng ở phần tên loại (`QUYẾT ĐỊNH`, `CÔNG VĂN`, `THÔNG BÁO`, `BÁO CÁO`, `KẾ HOẠCH`, `TỜ TRÌNH`, `CHỈ THỊ`, `HƯỚNG DẪN`, `BIÊN BẢN`, `GIẤY MỜI`, `NGHỊ QUYẾT`, `THÔNG TƯ`, `CÔNG ĐIỆN`, `QUY CHẾ`, `QUY ĐỊNH`…).
    - `coQuan`: lấy các dòng IN HOA ở phần đầu trang trước dòng `Số:` (loại trừ dòng quốc hiệu `CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM` và `Độc lập - Tự do - Hạnh phúc`).
    - `trichYeu`: khớp `V/v\s+...` hoặc `Về việc\s+...` (với Công văn) hoặc 1–3 dòng ngay dưới dòng tên loại văn bản (với Quyết định, Kế hoạch, Thông báo…).
    - `doKhan` / `doMat`: nhận diện nếu trang đầu có nhãn rõ ràng (`HỎA TỐC`, `THƯỢNG KHẨN`, `KHẨN`; `MẬT`, `TỐI MẬT`, `TUYỆT MẬT`).
    - `coChu`: boolean cho biết PDF có lớp chữ hay không (`false` → bản scan ảnh hoặc PDF mã hóa).
  - Trả về JSON `{ coChu, goiY: { soKyHieu, ngayVB, loai, coQuan, trichYeu, doKhan, doMat } }`. Không lưu tệp lên đĩa ở bước phân tích này.
- **Giao diện (`www/index.html`):**
  - Trong form **Vào sổ văn bản** (khi tạo mới): khi văn thư chọn/kéo thả tệp PDF đầu tiên vào ô đính kèm (hoặc bấm nút nhỏ `"Đọc gợi ý từ PDF"` cạnh tên tệp PDF vừa chọn), gọi `POST /api/docs/goi-y-pdf`.
  - Chỉ **điền vào các ô đang trống** (không bao giờ ghi đè chữ văn thư đã gõ!), viền nhẹ các ô vừa tự điền kèm thông báo toast ngắn `"Đã điền gợi ý từ PDF – vui lòng kiểm tra lại trước khi lưu"`. Nếu `coChu == false`, báo nhẹ `"Tệp PDF là bản quét ảnh hoặc có mật khẩu, chưa đọc được chữ tự động"`.

#### 3.2. Gợi ý & chuẩn hóa danh mục nhập liệu
- **CSDL:** Lưu trong bảng `settings` có sẵn với khóa `danh_muc` (JSON gồm 3 mảng: `{ coQuan: [...], nguoiKy: [...], yKienMau: [...] }`). Không cần bảng mới.
- **API:**
  - `GET /api/danh-muc`: mọi tài khoản đã đăng nhập đều đọc được; trả về `{ chuan: { coQuan, nguoiKy, yKienMau }, lichSu: { coQuan, nguoiKy } }`.
    - **Phạm vi cô lập dữ liệu cho `canbo` (Design Call):** `chuan` là danh mục chuẩn chung của đơn vị (mọi vai trò đọc được); riêng `lichSu` đối với `admin`/`vanthu`/`lanhdao` tổng hợp tối đa 200 giá trị phổ biến nhất từ toàn bộ `docs` chưa xóa, còn đối với `canbo` chỉ tổng hợp từ các văn bản được giao cho chính `canbo` đó (`IsAssigned`), đảm bảo không rò rỉ tên cơ quan/người ký của văn bản mật hoặc văn bản ngoài phạm vi.
  - `PUT /api/danh-muc`: `admin` và `vanthu` được cập nhật danh mục chuẩn hóa; ghi `Log(u, "Cập nhật danh mục gợi ý", null, ...)`. Giới hạn tối đa 300 mục/nhóm, mỗi mục ≤ 200 ký tự.
- **Giao diện (`www/index.html`):**
  - Ô **Cơ quan ban hành** và **Người ký** trong form Vào sổ/Sửa gắn gợi ý tự động (ưu tiên danh mục chuẩn lên đầu, tiếp theo là lịch sử từ sổ, khớp không dấu).
  - Ô **Ý kiến chỉ đạo/phân công** có hàng chip chọn nhanh các câu chỉ đạo mẫu (ví dụ: *"Giao đồng chí nghiên cứu, tham mưu trả lời trước hạn"*, *"Phối hợp thực hiện, báo cáo lãnh đạo"*, *"Để biết, lưu hồ sơ"*) — bấm là chèn/nối vào ô ý kiến; quản trị viên/văn thư tùy chỉnh danh sách này tại **Khác → Danh mục gợi ý**.

#### 3.3. Bộ lọc lưu sẵn (Saved Filters)
- **CSDL:** Bảng mới trong `InitSchema()`:
  ```sql
  CREATE TABLE IF NOT EXISTS bo_loc(
    id INTEGER PRIMARY KEY,
    username TEXT NOT NULL COLLATE NOCASE,
    ten TEXT NOT NULL,
    cauHinh TEXT NOT NULL,
    taoLuc TEXT NOT NULL
  );
  CREATE INDEX IF NOT EXISTS ix_boloc_user ON bo_loc(username);
  ```
  - Lưu riêng theo từng tài khoản, tối đa **8 bộ lọc / tài khoản** (`ten` ≤ 50 ký tự, `cauHinh` JSON ≤ 2.000 ký tự chứa các tham số lọc hiện có: `q`, `nam`, `loai`, `tt`, `khan`, `tu`, `den`, `cuaToi`, `daGhim`, `toCongTac`).
  - Dùng `db.ExecPhu`; đồng bộ đổi `username` / xóa tài khoản trong `SaveProfile` và `DeleteUser`.
- **API:**
  - `GET /api/bo-loc`: trả về danh sách bộ lọc của tài khoản hiện tại.
  - `POST /api/bo-loc`: tạo mới bộ lọc (`400` nếu quá 8 bộ lọc, trống tên hoặc trùng tên).
  - `DELETE /api/bo-loc/{id}`: xóa bộ lọc của chính mình (`404` nếu không thuộc tài khoản hiện tại).
- **Giao diện (`www/index.html`):**
  - Khi đang có ít nhất 1 bộ lọc kích hoạt trên Trang chính, hiện nút nhỏ **`Lưu bộ lọc`**.
  - Các bộ lọc đã lưu hiển thị thành dải chip gọn ngay dưới thanh lọc (bấm để áp dụng toàn bộ điều kiện lọc 1 chạm, nút `×` nhỏ để xóa sau khi xác nhận).

---

### ĐỢT 4: Nhắc việc Máy trạm & Sức khỏe dữ liệu

#### 4.1. Màn hình "Sức khỏe dữ liệu" cho Quản trị viên
- **Backend (`src/Server.cs`):**
  - Endpoint mới: `GET /api/suc-khoe` (chỉ `admin`).
  - Trả về JSON:
    - `oDia`: `{ o, tongBytes, trongBytes, phanTramTrong, canhBao }` (dùng `DriveInfo` của ổ chứa `dataDir`; `canhBao = true` nếu dung lượng trống < 2 GB hoặc < 10%).
    - `csdlBytes`: kích thước `vanban.db` + `-wal` + `-shm`.
    - `tepTheoNam`: mảng `{ nam, soTep, dungLuongBytes }` quét thư mục `data\files\<yyyy>` (kèm tổng `tongTepBytes`).
    - `saoLuuBytes` & `soBanSaoLuu`: tổng dung lượng và số bản trong `data\backup`.
    - `thungRac`: số văn bản đang nằm trong Thùng rác.
    - `chuaLuuHoSo`: số lượng và danh sách rút gọn (tối đa 50 văn bản) ở trạng thái `"Đã xử lý"` quá **30 ngày** (`ngayXong <= Today - 30 ngày`) mà chưa chuyển `"Lưu hồ sơ"` hoặc trống `hoSo`.
    - `canhBaoSaoLuu`: tái sử dụng `CanhBaoSaoLuu()` có sẵn.
  - Tích hợp cảnh báo ổ đĩa sắp đầy vào `CanhBaoSaoLuu()` để banner đỏ trên Trang chính tự báo Quản trị viên ngay khi đăng nhập.
- **Giao diện (`www/index.html`):**
  - Bổ sung khung **"Sức khỏe dữ liệu"** ngay trong hộp thoại **Sao lưu và Khôi phục** (`#dlgBackup`, chỉ Quản trị viên thấy) — tránh làm dài menu Khác:
    - Thanh tiến trình dung lượng ổ đĩa (xanh/vàng/đỏ).
    - Bảng nhỏ dung lượng `data\files` theo từng năm + kích thước CSDL + dung lượng sao lưu.
    - Mục nhắc số văn bản *"Đã xử lý quá 30 ngày chưa lập hồ sơ"* kèm nút bấm nhảy ra Trang chính lọc đúng nhóm văn bản đó để Văn thư/Quản trị dùng tính năng *Lưu hồ sơ hàng loạt* (Đợt 2) xử lý ngay!

#### 4.2. Nhắc việc chủ động ở Khay hệ thống Máy trạm (Cách A)
- **CSDL:** Bảng mới trong `InitSchema()`:
  ```sql
  CREATE TABLE IF NOT EXISTS tram_token(
    tokenHash TEXT PRIMARY KEY,
    userId INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    tenMay TEXT NOT NULL,
    taoLuc TEXT NOT NULL,
    dungCuoi TEXT
  );
  ```
  - Token chỉ đọc dài hạn (hết hạn sau **180 ngày** hoặc bị thu hồi ngay khi người dùng: đổi mật khẩu, bị khóa/xóa tài khoản, hoặc bấm "Ngắt kết nối nhắc việc" trong thông tin cá nhân).
  - Dùng `db.ExecPhu`.
- **API (máy chủ):**
  - `POST /api/tram-nhac/dang-nhap`: nhận `{ username, password, tenMay }` (áp dụng chung cơ chế chống dò mật khẩu `MAX_LOGIN_FAIL` / `MAX_LOGIN_FAIL_MAY` như `Login`!). Kiểm tra hợp lệ, từ chối nếu tài khoản đang `PhaiDoiMk` (`403`), phát hành token ngẫu nhiên 32 byte, lưu `Sha(token)` vào `tram_token`, ghi `Log(u, "Kết nối nhắc việc máy trạm", null, tenMay)`. Trả `{ token, fullname, role, phienBan }`.
  - `GET /api/tram-nhac/tom-tat`: xác thực bằng header `X-VBD-Tram: <token>` (chỉ đọc, không dùng được cho bất kỳ API nào khác!). Trả về đúng các con số tổng hợp:
    ```json
    {
      "fullname": "...",
      "phienBan": "1.3.0",
      "soMoi": 3,
      "quaHan": 1,
      "denHan": 2,
      "choYKien": 0,
      "baoCao": 1,
      "mucMoiNhat": "2026-12-29 09:00:00"
    }
    ```
    - **Phạm vi đếm theo vai trò (Design Call):** `soMoi`, `choYKien`, `baoCao`, `mucMoiNhat` lấy trực tiếp từ `ThongBao(u)` (khớp 100% chuông thông báo trên web); `quaHan` và `denHan` đếm văn bản chưa xong (`trangThai NOT IN ('Đã xử lý','Lưu hồ sơ')`, `xoaLuc IS NULL`) theo đúng phạm vi xem của tài khoản — `canbo` chỉ đếm văn bản được giao cho mình (`IsAssigned`), còn `vanthu`/`lanhdao`/`admin` đếm toàn sổ (khớp bảng nhắc khi đăng nhập và `DemHan()` trên máy chủ).
    - Không trả nội dung trích yếu hay dữ liệu nhạy cảm ra khỏi kênh thông báo tóm tắt. Nếu token bị thu hồi, hết hạn (> 180 ngày), hoặc tài khoản bị khóa → trả `401`.
  - `DELETE /api/tram-nhac`: (đã đăng nhập web, hoặc bằng chính header `X-VBD-Tram`) thu hồi token nhắc việc (trên web thu hồi toàn bộ `tram_token` của chính mình, hoặc quản trị viên thu hồi của một tài khoản qua `?userId=...`).
- **Ứng dụng Máy trạm (`src/KhayMayTram.cs` + `src/CapNhat.cs` + `src/Server.cs`):**
  - Chế độ dòng lệnh mới của `Quản lý văn bản đến.exe`: `khay-tram [url]` (chạy 1 phiên bản duy nhất trên máy trạm bằng `Mutex` theo người dùng `Local\QLVB-KhayTram-<hash>`).
  - **Phối hợp tự cập nhật Máy trạm (`CapNhat.MayTram`, Design Call):** Vì `khay-tram` chạy thường trực từ chính `Quản lý văn bản đến.exe`, nếu không tự khởi động lại sau khi `CapNhat.MayTram` thay tệp thì bản `.exe.cu` sẽ bị khóa làm tắc các lần tự cập nhật kế tiếp. Giải pháp đồng bộ:
    1. Đổi `CapNhat.MayTram(string url)` trả về `bool` (`true` nếu vừa thay xong tệp exe mới); đồng thời khi `khay-tram` khởi động sẽ dọn tệp `.exe.cu` cũ nếu không còn tiến trình nào giữ.
    2. Khi `khay-tram` nhận `phienBan` mới hơn `App.PhienBan` từ `/api/tram-nhac/tom-tat` (hoặc phát hiện `FileVersion` của tệp `Quản lý văn bản đến.exe` trên đĩa đã mới hơn `App.PhienBan` do tiến trình `mo-app` vừa cập nhật hộ): gọi `CapNhat.MayTram(url)` nếu chưa thay, rồi tự khởi chạy bản exe mới với tham số `khay-tram <url>` và thoát ngay tiến trình cũ để nhả khóa tệp `.exe.cu`.
    3. Vì có sửa `src/CapNhat.cs`, Đợt 4 bắt buộc chạy lại toàn bộ bộ thử `cong-cu/kiem-thu/kiem-tra-cap-nhat.ps1` theo `CLAUDE.md`.
  - Lưu địa chỉ máy chủ + token đã mã hóa bằng **Windows DPAPI** (`CryptProtectData` / `CryptUnprotectData` từ `crypt32.dll`, gắn với tài khoản Windows hiện tại) trong `%LOCALAPPDATA%\QuanLyVanBanDen\nhac-viec.dat`.
  - Giao diện khay hệ thống (WinForms `NotifyIcon` dùng lại `Tray.AppIcon` & `TrayIco` có sẵn):
    - Menu chuột phải:
      - **Mở phần mềm** (đậm, nhấp đúp mở app)
      - **Kiểm tra ngay**
      - **Tự chạy nhắc việc khi bật máy** (tích bật/tắt Registry Run `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`)
      - **Đổi tài khoản / Đăng xuất nhắc việc** (xóa tệp DPAPI và gọi thu hồi token nếu còn mạng)
      - **Tắt nhắc việc**
    - Chu kỳ hỏi máy chủ: mỗi **2 phút** (khi không có mạng thì im lặng thử lại ở chu kỳ sau, không bật popup lỗi phiền người dùng).
    - Hiện Windows BalloonTip khi:
      1. Có thông báo mới (`soMoi > 0` và `mucMoiNhat` mới hơn lần đã báo gần nhất): *"Bạn có N thông báo mới trong Quản lý văn bản. Bấm để mở."*
      2. Nhắc đầu ngày (1 lần/ngày sau 07:00 nếu có `quaHan > 0 || denHan > 0 || baoCao > 0`): tóm tắt số văn bản quá hạn / đến hạn hôm nay / báo cáo cần nộp.
    - Bấm vào BalloonTip → gọi `Launcher.Launch(url)` mở ngay cửa sổ phần mềm.
  - Ở bước cài đặt Máy trạm (`Launcher.Setup`), sau khi kết nối thành công máy chủ, hỏi 1 câu gọn: *"Bật biểu tượng nhắc việc ở khay hệ thống trên máy này? (C/K)"* — mặc định không ép buộc, người dùng hoàn toàn chủ động.

---

## 6. Những phần để lại cho người triển khai (What's left to the builder)

- Chi tiết bố cục CSS (spacing, responsive ở chế độ `Hẹp` và `Vừa màn hình`, tương thích 3 kiểu giao diện Bento/Cổ điển/Hiện đại và sáng/tối) miễn đảm bảo `kiem-tra-giao-dien.js` vượt qua kiểm tra chiều cao `--cao-o` và không sinh thanh cuộn ngang trên bảng `#docTable`.
- Biểu tượng SVG mới (nếu cần bổ sung vào `www/assets/icons/` theo phong cách Material Symbols sẵn có hoặc tái sử dụng icon hiện có như `link`, `star`, `calendar-days`, `layers`, `arrow-right-left`, `sparkles`, `activity`).
- Bộ biểu thức chính quy chi tiết bên trong `PdfPhanTich.cs` miễn có timeout (kế thừa `REGEX_DEFAULT_MATCH_TIMEOUT` 5 giây) và vượt qua bộ ca kiểm thử mẫu thể thức NĐ 30 trong kế hoạch.
- Thứ tự sắp xếp chi tiết các trường phụ trong mẫu in *Phiếu bàn giao* miễn đủ 9 cột quy định ở Mục 2.4 và căn trang A4 sạch đẹp khi in.
