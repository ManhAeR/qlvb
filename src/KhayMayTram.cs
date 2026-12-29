// Ứng dụng Khay nhắc việc Máy trạm: chạy ngầm ở khay hệ thống trên máy trạm, đăng nhập bằng tài khoản riêng
// để lấy tóm tắt số lượng thông báo / hạn xử lý (không tải nội dung mật), mã hóa token bằng Windows DPAPI
// (crypt32.dll, không cần thêm DLL ngoài) và tự cập nhật exe đồng bộ với máy chủ.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

static class KhayMayTram
{
    const string REG_RUN = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string REG_VAL = "QLVB_NhacViecTram";
    const int CRYPTPROTECT_UI_FORBIDDEN = 1;
    const int CHU_KY_MS = 120000;
    const int CHO_DAU_MS = 3000;

    static string ExePath { get { return System.Reflection.Assembly.GetExecutingAssembly().Location; } }
    static string Root { get { return Path.GetDirectoryName(ExePath); } }
    static string LuuDir { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "QuanLyVanBanDen"); } }
    static string LuuPath { get { return Path.Combine(LuuDir, "nhac-viec.dat"); } }

    // ===================== DPAPI (Win32 crypt32.dll + kernel32.dll) =====================
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DATA_BLOB
    {
        public int cbData;
        public IntPtr pbData;
    }

    [DllImport("crypt32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CryptProtectData(
        ref DATA_BLOB pDataIn,
        string szDataDescr,
        IntPtr pOptionalEntropy,
        IntPtr pvReserved,
        IntPtr pPromptStruct,
        int dwFlags,
        out DATA_BLOB pDataOut);

    [DllImport("crypt32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CryptUnprotectData(
        ref DATA_BLOB pDataIn,
        IntPtr ppszDataDescr,
        IntPtr pOptionalEntropy,
        IntPtr pvReserved,
        IntPtr pPromptStruct,
        int dwFlags,
        out DATA_BLOB pDataOut);

    [DllImport("kernel32.dll")]
    static extern IntPtr LocalFree(IntPtr hMem);

    public static byte[] MaHoaDpapi(byte[] data)
    {
        if (data == null) throw new ArgumentNullException("data");
        DATA_BLOB vao = new DATA_BLOB();
        DATA_BLOB ra = new DATA_BLOB();
        try
        {
            vao.cbData = data.Length;
            vao.pbData = Marshal.AllocHGlobal(Math.Max(1, data.Length));
            if (data.Length > 0) Marshal.Copy(data, 0, vao.pbData, data.Length);
            if (!CryptProtectData(ref vao, "QLVB_NhacViecTram", IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, CRYPTPROTECT_UI_FORBIDDEN, out ra))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            byte[] kq = new byte[ra.cbData];
            if (ra.cbData > 0) Marshal.Copy(ra.pbData, kq, 0, ra.cbData);
            return kq;
        }
        finally
        {
            if (vao.pbData != IntPtr.Zero) Marshal.FreeHGlobal(vao.pbData);
            if (ra.pbData != IntPtr.Zero) LocalFree(ra.pbData);
        }
    }

    public static byte[] GiaiMaDpapi(byte[] cipher)
    {
        if (cipher == null) throw new ArgumentNullException("cipher");
        DATA_BLOB vao = new DATA_BLOB();
        DATA_BLOB ra = new DATA_BLOB();
        try
        {
            vao.cbData = cipher.Length;
            vao.pbData = Marshal.AllocHGlobal(Math.Max(1, cipher.Length));
            if (cipher.Length > 0) Marshal.Copy(cipher, 0, vao.pbData, cipher.Length);
            if (!CryptUnprotectData(ref vao, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, CRYPTPROTECT_UI_FORBIDDEN, out ra))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            byte[] kq = new byte[ra.cbData];
            if (ra.cbData > 0) Marshal.Copy(ra.pbData, kq, 0, ra.cbData);
            return kq;
        }
        finally
        {
            if (vao.pbData != IntPtr.Zero) Marshal.FreeHGlobal(vao.pbData);
            if (ra.pbData != IntPtr.Zero) LocalFree(ra.pbData);
        }
    }

    // ===================== Lưu trữ cấu hình mã hóa (không bao giờ lưu mật khẩu) =====================
    static string Str(Dictionary<string, object> d, string k)
    {
        object v;
        return d != null && d.TryGetValue(k, out v) && v != null ? Convert.ToString(v) : "";
    }

    static int IntVal(Dictionary<string, object> d, string k)
    {
        object v;
        if (d == null || !d.TryGetValue(k, out v) || v == null) return 0;
        try { return Convert.ToInt32(v); } catch { return 0; }
    }

    static Dictionary<string, object> DocLuu()
    {
        try
        {
            if (!File.Exists(LuuPath)) return null;
            byte[] ma = File.ReadAllBytes(LuuPath);
            if (ma.Length == 0) return null;
            string json = Encoding.UTF8.GetString(GiaiMaDpapi(ma));
            return App.Json.DeserializeObject(json) as Dictionary<string, object>;
        }
        catch { return null; }
    }

    static void GhiLuu(string url, string token, string fullname)
    {
        Directory.CreateDirectory(LuuDir);
        var obj = new Dictionary<string, object>
        {
            { "url", url },
            { "token", token },
            { "fullname", fullname }
        };
        byte[] ma = MaHoaDpapi(Encoding.UTF8.GetBytes(App.Json.Serialize(obj)));
        string tam = LuuPath + ".tam";
        File.WriteAllBytes(tam, ma);
        if (File.Exists(LuuPath)) File.Replace(tam, LuuPath, null);
        else File.Move(tam, LuuPath);
    }

    static void XoaLuu()
    {
        try { if (File.Exists(LuuPath)) File.Delete(LuuPath); } catch { }
    }

    // ===================== Tự chạy khi bật máy (HKCU\...\Run) =====================
    public static bool AutoStartEnabled()
    {
        try
        {
            using (var k = Registry.CurrentUser.OpenSubKey(REG_RUN, false))
            {
                if (k == null) return false;
                string v = k.GetValue(REG_VAL) as string;
                if (string.IsNullOrEmpty(v)) return false;
                return v.IndexOf(ExePath, StringComparison.OrdinalIgnoreCase) >= 0;
            }
        }
        catch { return false; }
    }

    public static void SetAutoStart(bool on, string url)
    {
        using (var k = Registry.CurrentUser.CreateSubKey(REG_RUN))
        {
            if (k == null) return;
            if (!on)
            {
                k.DeleteValue(REG_VAL, false);
                return;
            }
            string u = ChuanHoaUrlAnToan(url);
            if (u.Length == 0) throw new ArgumentException("Địa chỉ máy chủ không hợp lệ.");
            k.SetValue(REG_VAL, "\"" + ExePath + "\" khay-tram \"" + u + "\"", RegistryValueKind.String);
        }
    }

    // ===================== Tiện ích HTTP, URL & phiên bản =====================
    static bool UrlHopLe(string url)
    {
        if (string.IsNullOrEmpty(url)) return false;
        if (url.IndexOf('"') >= 0 || url.IndexOf('\\') >= 0 || Regex.IsMatch(url, @"[\x00-\x1f\x7f]")) return false;
        if (!Regex.IsMatch(url, @"^https?://[A-Za-z0-9.\-:\[\]]+$")) return false;
        Uri uri;
        if (!Uri.TryCreate(url, UriKind.Absolute, out uri)) return false;
        return (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps) && uri.Host.Length > 0 && string.IsNullOrEmpty(uri.UserInfo);
    }

    public static string ChuanHoaUrlAnToan(string raw)
    {
        string u = Launcher.NormalizeUrl(raw);
        return UrlHopLe(u) ? u.TrimEnd('/') : "";
    }
    static string ChuanPhienBan(string v)
    {
        if (string.IsNullOrEmpty(v)) return null;
        Version parsed;
        if (!Version.TryParse(v.Trim(), out parsed)) return null;
        return parsed.Major + "." + parsed.Minor + "." + Math.Max(0, parsed.Build);
    }

    static bool MoiHonAnToan(string a, string b)
    {
        string ca = ChuanPhienBan(a), cb = ChuanPhienBan(b);
        if (ca == null || cb == null) return false;
        try { return CapNhat.MoiHon(ca, cb); } catch { return false; }
    }

    static string DocDiaChiCanhExe()
    {
        try
        {
            string cfg = Path.Combine(Root, "dia-chi-may-chu.txt");
            if (!File.Exists(cfg)) return "";
            foreach (string line in File.ReadAllLines(cfg))
            {
                string t = (line ?? "").Trim();
                if (t.Length > 0) return t;
            }
        }
        catch { }
        return "";
    }

    static void BatTls12()
    {
        try { ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; } catch { }
    }

    static void DatTooltip(NotifyIcon ni, string text)
    {
        if (text == null) text = "";
        if (text.Length > 63)
        {
            int cut = 60;
            if (char.IsHighSurrogate(text[cut - 1])) cut--;
            text = text.Substring(0, cut) + "...";
        }
        ni.Text = text;
    }

    static string DocBodyLoi(WebResponse resp)
    {
        try
        {
            if (resp == null) return "";
            using (var s = resp.GetResponseStream())
            {
                if (s == null) return "";
                using (var sr = new StreamReader(s, Encoding.UTF8))
                {
                    var sb = new StringBuilder();
                    var buf = new char[4096];
                    int n;
                    while (sb.Length < 16384 && (n = sr.Read(buf, 0, Math.Min(buf.Length, 16384 - sb.Length))) > 0)
                        sb.Append(buf, 0, n);
                    return sb.ToString();
                }
            }
        }
        catch { return ""; }
    }

    static int MaHttp(WebResponse resp)
    {
        var r = resp as HttpWebResponse;
        return r != null ? (int)r.StatusCode : 0;
    }

    static Dictionary<string, object> GoiDangNhap(string url, string username, string password, out string errMsg)
    {
        errMsg = null;
        BatTls12();
        try
        {
            var rq = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + "/api/tram-nhac/dang-nhap");
            rq.Method = "POST";
            rq.Proxy = null;
            rq.Timeout = 8000;
            rq.ReadWriteTimeout = 8000;
            rq.ContentType = "application/json; charset=utf-8";
            rq.Headers["X-VBD"] = "1";
            var payload = new Dictionary<string, object>
            {
                { "username", username },
                { "password", password },
                { "tenMay", Environment.MachineName }
            };
            byte[] b = Encoding.UTF8.GetBytes(App.Json.Serialize(payload));
            rq.ContentLength = b.Length;
            using (var reqStream = rq.GetRequestStream()) reqStream.Write(b, 0, b.Length);
            using (var rs = (HttpWebResponse)rq.GetResponse())
            using (var sr = new StreamReader(rs.GetResponseStream(), Encoding.UTF8))
            {
                var d = App.Json.DeserializeObject(sr.ReadToEnd()) as Dictionary<string, object>;
                if (d == null || Str(d, "token").Length == 0)
                {
                    errMsg = "Máy chủ trả về dữ liệu đăng nhập không hợp lệ.";
                    return null;
                }
                return d;
            }
        }
        catch (WebException ex)
        {
            using (var resp = ex.Response)
            {
                string body = DocBodyLoi(resp);
                try
                {
                    var d = App.Json.DeserializeObject(body) as Dictionary<string, object>;
                    string e = Str(d, "error");
                    if (e.Length > 0) { errMsg = e; return null; }
                }
                catch { }
                int code = MaHttp(resp);
                if (code == 401) errMsg = "Sai tên đăng nhập hoặc mật khẩu.";
                else if (code == 403) errMsg = "Tài khoản cần đổi mật khẩu trên phần mềm web trước khi bật nhắc việc.";
                else if (code == 429) errMsg = "Đăng nhập sai quá nhiều lần. Vui lòng thử lại sau ít phút.";
                else errMsg = "Không kết nối được tới máy chủ. Vui lòng kiểm tra mạng hoặc địa chỉ máy chủ.";
                return null;
            }
        }
        catch (Exception)
        {
            errMsg = "Không kết nối được tới máy chủ. Vui lòng kiểm tra mạng hoặc địa chỉ máy chủ.";
            return null;
        }
    }

    // Trả về mã HTTP (200, 401, 0 = lỗi mạng...)
    static int GoiTomTat(string url, string token, out Dictionary<string, object> data)
    {
        data = null;
        BatTls12();
        try
        {
            var rq = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + "/api/tram-nhac/tom-tat");
            rq.Method = "GET";
            rq.Proxy = null;
            rq.Timeout = 8000;
            rq.ReadWriteTimeout = 8000;
            rq.Headers["X-VBD-Tram"] = token;
            using (var rs = (HttpWebResponse)rq.GetResponse())
            using (var sr = new StreamReader(rs.GetResponseStream(), Encoding.UTF8))
            {
                data = App.Json.DeserializeObject(sr.ReadToEnd()) as Dictionary<string, object>;
                return data != null ? (int)rs.StatusCode : 0;
            }
        }
        catch (WebException ex)
        {
            using (var resp = ex.Response) return MaHttp(resp);
        }
        catch { return 0; }
    }

    static void GoiThuHoi(string url, string token)
    {
        if (string.IsNullOrEmpty(url) || string.IsNullOrEmpty(token)) return;
        BatTls12();
        try
        {
            var rq = (HttpWebRequest)WebRequest.Create(url.TrimEnd('/') + "/api/tram-nhac");
            rq.Method = "DELETE";
            rq.Proxy = null;
            rq.Timeout = 3000;
            rq.ReadWriteTimeout = 3000;
            rq.Headers["X-VBD"] = "1";
            rq.Headers["X-VBD-Tram"] = token;
            using (var rs = rq.GetResponse()) { }
        }
        catch (WebException ex)
        {
            if (ex.Response != null) { try { ex.Response.Close(); } catch { } }
        }
        catch { }
    }

    // ===================== Hộp đăng nhập WinForms =====================
    static Dictionary<string, object> HoiDangNhap(string url)
    {
        Dictionary<string, object> ketQua = null;
        using (var fFont = new Font("Segoe UI", 10f))
        using (var fIcon = Tray.AppIcon(0))
        using (var f = new Form())
        {
            f.Text = "Đăng nhập nhắc việc – Quản lý văn bản";
            f.FormBorderStyle = FormBorderStyle.FixedDialog;
            f.MaximizeBox = false;
            f.MinimizeBox = false;
            f.StartPosition = FormStartPosition.CenterScreen;
            f.ShowInTaskbar = true;
            f.TopMost = true;
            f.Font = fFont;
            f.BackColor = Color.White;
            f.Icon = fIcon;
            f.ClientSize = new Size(410, 232);

            var lbDesc = new Label();
            lbDesc.Text = "Máy chủ: " + url;
            lbDesc.ForeColor = Color.FromArgb(75, 85, 99);
            lbDesc.SetBounds(20, 16, 370, 22);
            f.Controls.Add(lbDesc);

            var lbUser = new Label();
            lbUser.Text = "Tên đăng nhập:";
            lbUser.SetBounds(20, 48, 120, 24);
            f.Controls.Add(lbUser);

            var txtUser = new TextBox();
            txtUser.SetBounds(145, 45, 245, 26);
            f.Controls.Add(txtUser);

            var lbPw = new Label();
            lbPw.Text = "Mật khẩu:";
            lbPw.SetBounds(20, 86, 120, 24);
            f.Controls.Add(lbPw);

            var txtPw = new TextBox();
            txtPw.UseSystemPasswordChar = true;
            txtPw.SetBounds(145, 83, 245, 26);
            f.Controls.Add(txtPw);

            var lbErr = new Label();
            lbErr.ForeColor = Color.FromArgb(185, 28, 28);
            lbErr.SetBounds(20, 118, 370, 44);
            f.Controls.Add(lbErr);

            var btnOk = new Button();
            btnOk.Text = "Đăng nhập";
            btnOk.SetBounds(184, 174, 106, 34);
            Tray.BtnIco(btnOk, "check-circle");
            f.Controls.Add(btnOk);

            var btnCancel = new Button();
            btnCancel.Text = "Hủy";
            btnCancel.DialogResult = DialogResult.Cancel;
            btnCancel.SetBounds(300, 174, 90, 34);
            Tray.BtnIco(btnCancel, "x-circle");
            f.Controls.Add(btnCancel);

            f.AcceptButton = btnOk;
            f.CancelButton = btnCancel;

            bool dangGui = false;
            f.FormClosing += (s, e) => { if (dangGui) e.Cancel = true; };
            btnOk.Click += (s, e) =>
            {
                if (dangGui) return;
                string un = (txtUser.Text ?? "").Trim();
                string pw = txtPw.Text ?? "";
                if (un.Length == 0 || pw.Length == 0)
                {
                    lbErr.Text = "Vui lòng nhập đầy đủ tên đăng nhập và mật khẩu.";
                    if (un.Length == 0) txtUser.Focus(); else txtPw.Focus();
                    return;
                }
                dangGui = true;
                btnOk.Enabled = false;
                btnCancel.Enabled = false;
                txtUser.Enabled = false;
                txtPw.Enabled = false;
                lbErr.Text = "Đang đăng nhập...";
                lbErr.ForeColor = Color.FromArgb(75, 85, 99);
                ThreadPool.QueueUserWorkItem(_ =>
                {
                    string err;
                    var d = GoiDangNhap(url, un, pw, out err);
                    try
                    {
                        if (f.IsDisposed || !f.IsHandleCreated)
                        {
                            if (d != null)
                            {
                                string tok = Str(d, "token");
                                if (tok.Length > 0) GoiThuHoi(url, tok);
                            }
                            return;
                        }
                        f.BeginInvoke((Action)(() =>
                        {
                            dangGui = false;
                            if (d != null)
                            {
                                ketQua = d;
                                f.DialogResult = DialogResult.OK;
                                f.Close();
                                return;
                            }
                            btnOk.Enabled = true;
                            btnCancel.Enabled = true;
                            txtUser.Enabled = true;
                            txtPw.Enabled = true;
                            lbErr.ForeColor = Color.FromArgb(185, 28, 28);
                            lbErr.Text = err ?? "Đăng nhập không thành công.";
                            txtPw.Focus();
                            txtPw.SelectAll();
                        }));
                    }
                    catch { }
                });
            };
            f.Shown += (s, e) => txtUser.Focus();
            return f.ShowDialog() == DialogResult.OK ? ketQua : null;
        }
    }

    // ===================== Vòng đời biểu tượng khay máy trạm =====================
    public static void Run(string urlArg)
    {
        string mutexName = "Local\\QLVB-KhayTram-" + App.Sha(Environment.UserName.ToLowerInvariant() + "|" + ExePath.ToLowerInvariant());
        bool acquired = false;
        Mutex mtx = new Mutex(false, mutexName);
        try
        {
            try { acquired = mtx.WaitOne(0); }
            catch (AbandonedMutexException) { acquired = true; }
            if (!acquired)
            {
                // Chờ tối đa 3 giây phòng tiến trình cũ vừa tự cập nhật xong và đang nhả khóa
                try { acquired = mtx.WaitOne(3000); }
                catch (AbandonedMutexException) { acquired = true; }
            }
            if (!acquired) return;

            CapNhat.DonExeCu();

            var luu = DocLuu();
            string savedUrl = Str(luu, "url").TrimEnd('/');
            string rawUrl = !string.IsNullOrWhiteSpace(urlArg) ? urlArg.Trim() : savedUrl;
            if (rawUrl.Length == 0) rawUrl = DocDiaChiCanhExe();
            if (rawUrl.Length == 0)
            {
                MessageBox.Show(
                    "Chưa có địa chỉ máy chủ. Vui lòng chạy lại \"Quản lý văn bản đến.exe\" và chọn Máy trạm để kết nối trước khi bật nhắc việc.",
                    "Quản lý văn bản – nhắc việc",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning);
                return;
            }
            string url = ChuanHoaUrlAnToan(rawUrl);
            if (url.Length == 0)
            {
                MessageBox.Show(
                    "Địa chỉ máy chủ không hợp lệ. Vui lòng chạy lại \"Quản lý văn bản đến.exe\" và chọn Máy trạm để kết nối lại.",
                    "Quản lý văn bản – nhắc việc",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning);
                return;
            }
            string token = "";
            string fullname = "";
            if (luu != null && string.Equals(savedUrl, url, StringComparison.OrdinalIgnoreCase))
            {
                token = Str(luu, "token");
                fullname = Str(luu, "fullname");
            }
            if (token.Length == 0)
            {
                var dn = HoiDangNhap(url);
                if (dn == null) return;
                token = Str(dn, "token");
                fullname = Str(dn, "fullname");
                GhiLuu(url, token, fullname);
            }

            RunTray(url, token, fullname, ref mtx, ref acquired);
        }
        finally
        {
            if (acquired && mtx != null)
            {
                try { mtx.ReleaseMutex(); } catch { }
            }
            if (mtx != null)
            {
                try { mtx.Dispose(); } catch { }
            }
        }
    }

    static void RunTray(string url, string tokenInit, string fullnameInit, ref Mutex mtx, ref bool acquired)
    {
        Mutex localMtx = mtx;
        bool localAcquired = acquired;
        string token = tokenInit;
        string fullname = fullnameInit;
        var daBaoSet = new HashSet<string>(StringComparer.Ordinal);
        string ngayBaoHan = "";
        bool daBaoHetHan = false;
        bool dangHoiDangNhap = false;
        bool choKhoiDongLai = false;
        int thoat = 0;
        int dangKiem = 0;

        var ui = new Control();
        IntPtr _handle = ui.Handle; // tạo handle trên luồng giao diện để BeginInvoke luôn sẵn sàng

        var niIcon = Tray.AppIcon(SystemInformation.SmallIconSize.Width);
        var ni = new NotifyIcon();
        ni.Icon = niIcon;
        DatTooltip(ni, "Nhắc việc Quản lý văn bản – " + fullname);

        var menu = new ContextMenuStrip();
        int icoSz = Tray.Dpi(16);
        menu.ImageScalingSize = new Size(icoSz, icoSz);
        menu.ShowItemToolTips = true;
        var gdiImages = new List<Image>();
        Func<string, Image> ico = name =>
        {
            var img = Tray.TrayIco(name, icoSz);
            if (img != null) gdiImages.Add(img);
            return img;
        };

        var mOpen = new ToolStripMenuItem("Mở phần mềm", ico("app-window"));
        var openFont = new Font(mOpen.Font, FontStyle.Bold);
        mOpen.Font = openFont;
        mOpen.Click += (s, e) => { try { Launcher.Launch(url); } catch { } };
        menu.Items.Add(mOpen);

        var mCheck = new ToolStripMenuItem("Kiểm tra ngay", ico("refresh"));
        menu.Items.Add(mCheck);

        var icoOn = ico("check-circle");
        var icoOff = ico("x-circle");
        var mAuto = new ToolStripMenuItem("Tự chạy nhắc việc khi bật máy");
        Action autoShow = () =>
        {
            bool on = AutoStartEnabled();
            mAuto.Checked = on && icoOn == null;
            mAuto.Image = on ? icoOn : icoOff;
            mAuto.ToolTipText = on ? "Đang bật – bấm để tắt" : "Đang tắt – bấm để bật";
        };
        autoShow();
        mAuto.Click += (s, e) =>
        {
            try { SetAutoStart(!AutoStartEnabled(), url); autoShow(); }
            catch (Exception ex) { MessageBox.Show("Không đổi được: " + ex.Message, "Quản lý văn bản – nhắc việc"); }
        };
        menu.Items.Add(mAuto);

        menu.Items.Add(new ToolStripSeparator());

        var mLogout = new ToolStripMenuItem("Đổi tài khoản / Đăng xuất nhắc việc", ico("user"));
        menu.Items.Add(mLogout);

        var mExit = new ToolStripMenuItem("Tắt nhắc việc", ico("power"));
        menu.Items.Add(mExit);

        var timer = new System.Windows.Forms.Timer();
        timer.Interval = CHO_DAU_MS;

        Func<bool> daThoat = () => Thread.VolatileRead(ref thoat) != 0;

        Action<Action> trenUi = act =>
        {
            if (daThoat() || ui.IsDisposed || !ui.IsHandleCreated) return;
            try { ui.BeginInvoke(act); } catch { }
        };

        Action moDangNhapLai = null;
        Action<bool> kiemTra = null;

        Action<bool> thoatSach = (bool restart) =>
        {
            if (Interlocked.Exchange(ref thoat, 1) != 0) return;
            try { timer.Stop(); } catch { }
            try { ni.Visible = false; ni.Dispose(); } catch { }
            if (restart)
            {
                if (localAcquired && localMtx != null)
                {
                    try { localMtx.ReleaseMutex(); } catch { }
                    localAcquired = false;
                }
                if (localMtx != null)
                {
                    try { localMtx.Dispose(); } catch { }
                    localMtx = null;
                }
                try
                {
                    if (UrlHopLe(url))
                    {
                        Process.Start(new ProcessStartInfo(ExePath, "khay-tram \"" + url + "\"")
                        {
                            UseShellExecute = true,
                            WorkingDirectory = Root
                        });
                    }
                }
                catch { }
            }
            Application.ExitThread();
        };

        moDangNhapLai = () =>
        {
            if (daThoat() || dangHoiDangNhap) return;
            dangHoiDangNhap = true;
            var dn = HoiDangNhap(url);
            dangHoiDangNhap = false;
            if (dn == null)
            {
                if (choKhoiDongLai) { thoatSach(true); return; }
                if (token.Length == 0) thoatSach(false);
                return;
            }
            token = Str(dn, "token");
            fullname = Str(dn, "fullname");
            daBaoHetHan = false;
            daBaoSet.Clear();
            ngayBaoHan = "";
            GhiLuu(url, token, fullname);
            if (choKhoiDongLai) { thoatSach(true); return; }
            DatTooltip(ni, "Nhắc việc Quản lý văn bản – " + fullname);
            kiemTra(false);
        };

        kiemTra = (bool thuCong) =>
        {
            if (daThoat() || token.Length == 0)
            {
                if (thuCong && token.Length == 0) moDangNhapLai();
                return;
            }
            if (Interlocked.CompareExchange(ref dangKiem, 1, 0) != 0) return;
            string curTok = token;
            ThreadPool.QueueUserWorkItem(_ =>
            {
                try
                {
                    CapNhat.DonExeCu();
                    Dictionary<string, object> data;
                    int code = GoiTomTat(url, curTok, out data);
                    if (daThoat()) return;
                    if (code == 401)
                    {
                        trenUi(() =>
                        {
                            if (daThoat() || curTok != token) return;
                            XoaLuu();
                            token = "";
                            DatTooltip(ni, "Nhắc việc Quản lý văn bản – cần đăng nhập lại");
                            if (!daBaoHetHan)
                            {
                                daBaoHetHan = true;
                                ni.ShowBalloonTip(10000, "Quản lý văn bản – phiên hết hạn",
                                    "Phiên nhắc việc đã hết hạn hoặc bị ngắt. Bấm vào biểu tượng để đăng nhập lại.",
                                    ToolTipIcon.Warning);
                            }
                        });
                        return;
                    }
                    if (code != 200 || data == null)
                    {
                        if (thuCong)
                        {
                            trenUi(() =>
                            {
                                if (daThoat()) return;
                                ni.ShowBalloonTip(6000, "Quản lý văn bản – nhắc việc",
                                    "Không kết nối được tới máy chủ. Vui lòng thử lại sau.",
                                    ToolTipIcon.Warning);
                            });
                        }
                        return;
                    }

                    // Phối hợp tự cập nhật: nếu exe trên đĩa đã mới hơn tiến trình đang chạy hoặc tải bản mới thành công thì khởi động lại
                    string serverPb = Str(data, "phienBan");
                    string diskPb = "";
                    try { diskPb = FileVersionInfo.GetVersionInfo(ExePath).FileVersion; } catch { }
                    bool canKhoiDongLai = MoiHonAnToan(diskPb, App.PhienBan);
                    if (!canKhoiDongLai && MoiHonAnToan(serverPb, App.PhienBan))
                    {
                        if (CapNhat.MayTram(url)) canKhoiDongLai = true;
                    }
                    if (canKhoiDongLai)
                    {
                        trenUi(() =>
                        {
                            if (daThoat()) return;
                            if (dangHoiDangNhap) { choKhoiDongLai = true; return; }
                            thoatSach(true);
                        });
                        return;
                    }

                    string tenMoi = Str(data, "fullname");
                    int soMoi = IntVal(data, "soMoi");
                    int quaHan = IntVal(data, "quaHan");
                    int denHan = IntVal(data, "denHan");
                    int choYKien = IntVal(data, "choYKien");
                    int baoCao = IntVal(data, "baoCao");
                    string mucMoiNhat = Str(data, "mucMoiNhat");

                    trenUi(() =>
                    {
                        if (daThoat() || curTok != token) return;
                        if (tenMoi.Length > 0 && tenMoi != fullname)
                        {
                            fullname = tenMoi;
                            DatTooltip(ni, "Nhắc việc Quản lý văn bản – " + fullname);
                        }
                        bool daHienMoi = false;
                        if (soMoi > 0 && (thuCong || (mucMoiNhat.Length > 0 && !daBaoSet.Contains(mucMoiNhat))))
                        {
                            if (mucMoiNhat.Length > 0)
                            {
                                if (daBaoSet.Count >= 200) daBaoSet.Clear();
                                daBaoSet.Add(mucMoiNhat);
                            }
                            daHienMoi = true;
                            string nd = "Bạn có " + soMoi + " thông báo mới"
                                + (choYKien > 0 ? " (gồm " + choYKien + " văn bản trình chờ ý kiến)" : "")
                                + ".\nBấm vào đây để mở phần mềm.";
                            ni.ShowBalloonTip(10000, "Quản lý văn bản – thông báo mới", nd, ToolTipIcon.Info);
                        }
                        else if (thuCong && soMoi == 0)
                        {
                            var phu = new List<string>();
                            if (quaHan > 0) phu.Add(quaHan + " quá hạn");
                            if (denHan > 0) phu.Add(denHan + " đến hạn");
                            if (baoCao > 0) phu.Add(baoCao + " báo cáo cần nộp");
                            string nd = "Hiện không có thông báo mới"
                                + (phu.Count > 0 ? " (" + string.Join(", ", phu.ToArray()) + ")." : ".");
                            ni.ShowBalloonTip(6000, "Quản lý văn bản – nhắc việc", nd, ToolTipIcon.Info);
                        }

                        string nay = DateTime.Now.ToString("yyyy-MM-dd");
                        if (!daHienMoi && DateTime.Now.Hour >= 7 && ngayBaoHan != nay && (quaHan > 0 || denHan > 0 || baoCao > 0))
                        {
                            ngayBaoHan = nay;
                            var dong = new List<string>();
                            if (quaHan > 0) dong.Add(quaHan + " văn bản quá hạn xử lý");
                            if (denHan > 0) dong.Add(denHan + " văn bản đến hạn hôm nay");
                            if (baoCao > 0) dong.Add(baoCao + " báo cáo định kỳ cần nộp");
                            dong.Add("Bấm vào đây để mở phần mềm.");
                            ni.ShowBalloonTip(15000, "Văn bản cần xử lý", string.Join("\n", dong.ToArray()), ToolTipIcon.Warning);
                        }
                    });
                }
                finally
                {
                    Interlocked.Exchange(ref dangKiem, 0);
                }
            });
        };

        mCheck.Click += (s, e) => kiemTra(true);
        mLogout.Click += (s, e) =>
        {
            string oldTok = token;
            if (oldTok.Length > 0)
            {
                var thThuHoi = new Thread(() => GoiThuHoi(url, oldTok));
                thThuHoi.IsBackground = false;
                thThuHoi.Start();
            }
            XoaLuu();
            token = "";
            daBaoHetHan = false;
            daBaoSet.Clear();
            ngayBaoHan = "";
            DatTooltip(ni, "Nhắc việc Quản lý văn bản – chưa đăng nhập");
            moDangNhapLai();
        };
        mExit.Click += (s, e) => thoatSach(false);

        ni.ContextMenuStrip = menu;
        ni.MouseDoubleClick += (s, e) =>
        {
            if (e.Button != MouseButtons.Left) return;
            if (token.Length == 0) moDangNhapLai();
            else { try { Launcher.Launch(url); } catch { } }
        };
        ni.BalloonTipClicked += (s, e) =>
        {
            if (token.Length == 0) moDangNhapLai();
            else { try { Launcher.Launch(url); } catch { } }
        };

        timer.Tick += (s, e) =>
        {
            timer.Interval = CHU_KY_MS;
            kiemTra(false);
        };

        EventHandler anBieuTuong = (s, e) => { try { ni.Visible = false; } catch { } };
        UnhandledExceptionEventHandler anLoi = (s, e) => { try { ni.Visible = false; } catch { } };
        AppDomain.CurrentDomain.ProcessExit += anBieuTuong;
        AppDomain.CurrentDomain.UnhandledException += anLoi;

        try
        {
            ni.Visible = true;
            timer.Start();
            Application.Run();
        }
        finally
        {
            AppDomain.CurrentDomain.ProcessExit -= anBieuTuong;
            AppDomain.CurrentDomain.UnhandledException -= anLoi;
            try { timer.Stop(); timer.Dispose(); } catch { }
            try { ni.Visible = false; ni.Dispose(); } catch { }
            try { menu.Dispose(); } catch { }
            try { ui.Dispose(); } catch { }
            try { if (niIcon != null) niIcon.Dispose(); } catch { }
            try { if (openFont != null) openFont.Dispose(); } catch { }
            foreach (var img in gdiImages) { try { img.Dispose(); } catch { } }
            mtx = localMtx;
            acquired = localAcquired;
        }
    }
}
