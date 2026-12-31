using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

// Phân tích gợi ý thể thức văn bản hành chính Việt Nam (Nghị định 30/2020/NĐ-CP) từ văn bản bóc tách trong PDF điện tử.
static class PdfPhanTich
{
    static readonly TimeSpan HAN_REGEX = TimeSpan.FromSeconds(2);
    static readonly CultureInfo VI = new CultureInfo("vi-VN");

    static readonly string[] DS_LOAI = new string[]
    {
        "Quyết định", "Công văn", "Thông báo", "Báo cáo", "Kế hoạch", "Tờ trình",
        "Chỉ thị", "Hướng dẫn", "Biên bản", "Giấy mời", "Nghị quyết", "Thông tư",
        "Công điện", "Quy chế", "Quy định", "Chương trình", "Đề án", "Dự án",
        "Phương án", "Hợp đồng", "Giấy giới thiệu", "Giấy nghỉ phép", "Giấy ủy quyền",
        "Phiếu báo", "Phiếu chuyển", "Phiếu gửi", "Thông cáo", "Thư công",
        "Bản ghi nhớ", "Bản thỏa thuận"
    }.OrderByDescending(x => x.Length).ToArray();

    static readonly string[] TIEN_TO_CO_QUAN_CAP = new string[]
    {
        "ỦY BAN NHÂN DÂN", "UỶ BAN NHÂN DÂN", "HỘI ĐỒNG NHÂN DÂN", "BAN CHẤP HÀNH"
    };

    static readonly string[] DON_VI_HANH_CHINH = new string[]
    {
        "TỈNH ", "THÀNH PHỐ ", "HUYỆN ", "QUẬN ", "XÃ ", "PHƯỜNG ", "THỊ XÃ "
    };

    static readonly string[] CO_QUAN_CHU_QUAN = new string[]
    {
        "BỘ ", "SỞ ", "CỤC ", "TỔNG CỤC ", "BAN ", "ỦY BAN ", "UỶ BAN ", "UBND "
    };

    static readonly string[] DON_VI_TRUC_THUOC = new string[]
    {
        "PHÒNG ", "CHI CỤC ", "TRUNG TÂM ", "VĂN PHÒNG ", "BAN ", "THANH TRA "
    };

    static readonly string[] TU_QUOC_HIEU = new string[]
    {
        "CỘNG HÒA XÃ HỘI", "CỘNG HOÀ XÃ HỘI", "CHỦ NGHĨA VIỆT NAM", "ĐỘC LẬP", "TỰ DO", "HẠNH PHÚC"
    };

    static readonly string[] DAU_DONG_BO_QUA = new string[]
    {
        "HỎA TỐC", "HOẢ TỐC", "THƯỢNG KHẨN", "KHẨN", "TUYỆT MẬT", "TỐI MẬT", "MẬT"
    };

    static readonly Regex RE_KHOANG_TRANG = new Regex(@"[ \t]+", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_DAU_GACH_SO = new Regex(@"\s*/\s*", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_DAU_GACH_NGANG = new Regex(@"\s*[-\u2013\u2014]\s*", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_SO = new Regex(
        @"(?i)(?:^|\s)(?:Số\s*[:\.]?|So\s*[:\.])\s*([0-9]{1,6}(?:\s*-\s*[A-Za-zÀ-ỹ0-9._]+)?(?:\s*/\s*[A-Za-zÀ-ỹ0-9\-\u2013\u2014._]+)+)",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_SO_DONG = new Regex(
        @"(?i)^(?:Số\s*[:\.]?|So\s*[:\.])\s*[0-9]{1,6}(?:\s*-\s*[A-Za-zÀ-ỹ0-9._]+)?\s*/",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_NGAY = new Regex(
        @"(?i)(?:^|[\s,;])(?:ngày|ngay)\s+(\d{1,2})\s+(?:tháng|thang)\s+(\d{1,2})\s+(?:năm|nam)\s+(\d{4})(?:\b|$)",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_VV = new Regex(
        @"(?i)(?:^|\n)\s*(?:V/v|Về\s+việc)\b",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_DUNG_TIEU_DE = new Regex(
        @"(?i)^(?:Kính\s+gửi|Căn\s+cứ|Điều\s+1\b)",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_DUNG_TRICH = new Regex(
        @"(?i)^(?:Kính\s+gửi|Căn\s+cứ|Điều\s+1\b|I\.|1\.|[-_–—=*]{3,})",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_TRANG_TRI = new Regex(@"^[-_–—=*.\s]+$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_TRICH_VV = new Regex(
        @"(?i)(?:^|\n)\s*((?:V/v|Về\s+việc)\s+[^\n]+(?:\n(?!(?:Kính\s+gửi|Căn\s+cứ|Thực\s+hiện|Số\s*:|So\s*:|Nơi\s+nhận|Điều\s+1|QUYẾT\s+ĐỊNH|THÔNG\s+BÁO)\b|[-_–—=*]{3,})[^\n]{1,120}){0,2})",
        RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_NGAY_SO = new Regex(@"^\d{1,2}/\d{1,2}/\d{2,4}$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_PHAN_SO = new Regex(@"^\d+/\d+$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_HOA_TOC = new Regex(@"(?m)^[\[\(\-*]*[ \t]*(?:HỎA|HOẢ)\s+TỐC[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_THUONG_KHAN = new Regex(@"(?m)^[\[\(\-*]*[ \t]*THƯỢNG\s+KHẨN[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_KHAN = new Regex(@"(?m)^[\[\(\-*]*[ \t]*KHẨN[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_TUYET_MAT = new Regex(@"(?m)^[\[\(\-*]*[ \t]*TUYỆT\s+MẬT[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_TOI_MAT = new Regex(@"(?m)^[\[\(\-*]*[ \t]*TỐI\s+MẬT[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);
    static readonly Regex RE_MAT = new Regex(@"(?m)^[\[\(\-*]*[ \t]*MẬT[ \t]*[\]\)\-*!:]*[ \t]*$", RegexOptions.None, HAN_REGEX);

    public static Dictionary<string, object> PhanTich(string text)
    {
        string sach = App.Nfc(text ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Trim();
        if (sach.Length < 10)
            return KetQua(false, "", "", "", "", "", "", "");

        string dau = sach.Length > 3500 ? sach.Substring(0, 3500) : sach;
        string[] lines = dau.Split('\n')
            .Select(x => RE_KHOANG_TRANG.Replace(x.Trim(), " "))
            .Where(x => x.Length > 0)
            .ToArray();
        string dauNorm = string.Join("\n", lines);

        string soKyHieu = TachSoKyHieu(dauNorm);
        string ngayVB = TachNgayVB(dauNorm);

        int chiSoTieuDe;
        string loai = TachLoai(lines, dauNorm, soKyHieu, out chiSoTieuDe);
        string coQuan = TachCoQuan(lines, chiSoTieuDe);
        string trichYeu = TachTrichYeu(lines, dauNorm, chiSoTieuDe, loai);

        string dau800 = dauNorm.Length > 800 ? dauNorm.Substring(0, 800) : dauNorm;
        string doKhan = TachDoKhan(dau800);
        string doMat = TachDoMat(dau800);

        return KetQua(true, soKyHieu, ngayVB, loai, coQuan, trichYeu, doKhan, doMat);
    }

    static Dictionary<string, object> KetQua(
        bool coChu, string soKyHieu, string ngayVB, string loai,
        string coQuan, string trichYeu, string doKhan, string doMat)
    {
        var goiY = new Dictionary<string, object>
        {
            { "soKyHieu", soKyHieu },
            { "ngayVB", ngayVB },
            { "loai", loai },
            { "coQuan", coQuan },
            { "trichYeu", trichYeu },
            { "doKhan", doKhan },
            { "doMat", doMat }
        };
        return new Dictionary<string, object>
        {
            { "coChu", coChu },
            { "goiY", goiY }
        };
    }

    static string Cat(string s, int max)
    {
        s = (s ?? "").Trim();
        return s.Length > max ? s.Substring(0, max).Trim() : s;
    }

    static string TachSoKyHieu(string dau)
    {
        foreach (Match m in RE_SO.Matches(dau))
        {
            string kq = RE_DAU_GACH_NGANG.Replace(RE_DAU_GACH_SO.Replace(m.Groups[1].Value.Trim(), "/"), "-").TrimEnd(',', ';', '.');
            if (RE_NGAY_SO.IsMatch(kq) || RE_PHAN_SO.IsMatch(kq)) continue;
            return Cat(kq, 100);
        }
        return "";
    }

    static string TachNgayVB(string dau)
    {
        foreach (Match m in RE_NGAY.Matches(dau))
        {
            int d, mo, y;
            if (!int.TryParse(m.Groups[1].Value, NumberStyles.None, CultureInfo.InvariantCulture, out d) ||
                !int.TryParse(m.Groups[2].Value, NumberStyles.None, CultureInfo.InvariantCulture, out mo) ||
                !int.TryParse(m.Groups[3].Value, NumberStyles.None, CultureInfo.InvariantCulture, out y))
                continue;
            if (y < 1900 || y > 2099 || mo < 1 || mo > 12 || d < 1 || d > DateTime.DaysInMonth(y, mo))
                continue;
            return string.Format(CultureInfo.InvariantCulture, "{0:0000}-{1:00}-{2:00}", y, mo, d);
        }
        return "";
    }

    static string TachLoai(string[] lines, string dau, string soKyHieu, out int chiSoTieuDe)
    {
        chiSoTieuDe = -1;
        int gioiHan = Math.Min(lines.Length, 25);
        for (int i = 0; i < gioiHan; i++)
        {
            if (RE_DUNG_TIEU_DE.IsMatch(lines[i])) { gioiHan = i; break; }
        }

        // Ưu tiên dòng tiêu đề đứng riêng (in hoa)
        for (int i = 0; i < gioiHan; i++)
        {
            string up = lines[i].ToUpper(VI);
            for (int j = 0; j < DS_LOAI.Length; j++)
            {
                if (up == DS_LOAI[j].ToUpper(VI))
                {
                    chiSoTieuDe = i;
                    return DS_LOAI[j];
                }
            }
        }

        // Dòng bắt đầu bằng tên loại IN HOA (vd: "QUYẾT ĐỊNH Về việc...")
        for (int i = 0; i < gioiHan; i++)
        {
            string ln = lines[i];
            for (int j = 0; j < DS_LOAI.Length; j++)
            {
                string loaiUp = DS_LOAI[j].ToUpper(VI);
                if (ln.StartsWith(loaiUp + " ", StringComparison.Ordinal) ||
                    ln.StartsWith(loaiUp + ":", StringComparison.Ordinal))
                {
                    chiSoTieuDe = i;
                    return DS_LOAI[j];
                }
            }
        }

        if (RE_VV.IsMatch(dau) ||
            soKyHieu.IndexOf("/CV-", StringComparison.OrdinalIgnoreCase) >= 0 ||
            soKyHieu.IndexOf("-CV/", StringComparison.OrdinalIgnoreCase) >= 0)
            return "Công văn";

        return "";
    }

    static string TachCoQuan(string[] lines, int chiSoTieuDe)
    {
        int gioiHan = Math.Min(lines.Length, 10);
        if (chiSoTieuDe >= 0 && chiSoTieuDe < gioiHan) gioiHan = chiSoTieuDe;
        for (int i = 0; i < gioiHan; i++)
        {
            if (RE_SO_DONG.IsMatch(lines[i]) || RE_VV.IsMatch(lines[i]) || RE_DUNG_TIEU_DE.IsMatch(lines[i]))
            {
                gioiHan = i;
                break;
            }
        }

        var ungVien = new List<string>();
        for (int i = 0; i < gioiHan; i++)
        {
            string ln = lines[i];
            if (ln.Length < 3 || ln.Length > 140) continue;
            if (RE_TRANG_TRI.IsMatch(ln) || RE_NGAY.IsMatch(ln)) continue;
            string up = ln.ToUpper(VI);
            if (LaQuocHieu(up) || LaDauDongBoQua(up)) continue;
            if (!LaChuInHoa(ln)) continue;
            ungVien.Add(ln);
        }

        if (ungVien.Count == 0) return "";
        if (ungVien.Count >= 2)
        {
            string truocUp = ungVien[ungVien.Count - 2].ToUpper(VI);
            string cuoiUp = ungVien[ungVien.Count - 1].ToUpper(VI);
            bool ghep = false;
            for (int i = 0; i < TIEN_TO_CO_QUAN_CAP.Length; i++)
            {
                if (truocUp == TIEN_TO_CO_QUAN_CAP[i]) { ghep = true; break; }
            }
            if (ghep)
            {
                for (int i = 0; i < DON_VI_HANH_CHINH.Length; i++)
                {
                    if (cuoiUp.StartsWith(DON_VI_HANH_CHINH[i], StringComparison.Ordinal))
                        return Cat(ungVien[ungVien.Count - 2] + " " + ungVien[ungVien.Count - 1], 200);
                }
            }
            bool laChuQuan = false, laTrucThuoc = false;
            for (int i = 0; i < CO_QUAN_CHU_QUAN.Length; i++)
                if (truocUp.StartsWith(CO_QUAN_CHU_QUAN[i], StringComparison.Ordinal)) { laChuQuan = true; break; }
            for (int i = 0; i < DON_VI_TRUC_THUOC.Length; i++)
                if (cuoiUp.StartsWith(DON_VI_TRUC_THUOC[i], StringComparison.Ordinal)) { laTrucThuoc = true; break; }
            if (laChuQuan && laTrucThuoc)
                return Cat(ungVien[ungVien.Count - 2] + " - " + ungVien[ungVien.Count - 1], 200);
        }
        return Cat(ungVien[ungVien.Count - 1], 200);
    }

    static bool LaQuocHieu(string up)
    {
        for (int i = 0; i < TU_QUOC_HIEU.Length; i++)
        {
            if (up.IndexOf(TU_QUOC_HIEU[i], StringComparison.Ordinal) >= 0) return true;
        }
        return false;
    }

    static bool LaDauDongBoQua(string up)
    {
        string gon = up.Trim('[', ']', '(', ')', '-', '*', '!', ':', ' ');
        for (int i = 0; i < DAU_DONG_BO_QUA.Length; i++)
        {
            if (gon == DAU_DONG_BO_QUA[i]) return true;
        }
        return false;
    }

    static bool LaChuInHoa(string s)
    {
        int chu = 0, hoa = 0;
        for (int i = 0; i < s.Length; i++)
        {
            char c = s[i];
            if (char.IsLetter(c))
            {
                chu++;
                if (char.IsUpper(c)) hoa++;
            }
        }
        return chu >= 2 && hoa * 10 >= chu * 7;
    }

    static string TachTrichYeu(string[] lines, string dau, int chiSoTieuDe, string loai)
    {
        if (chiSoTieuDe >= 0 && chiSoTieuDe < lines.Length)
        {
            var phan = new List<string>();
            if (!string.IsNullOrEmpty(loai))
            {
                string ln0 = lines[chiSoTieuDe];
                string loaiUp = loai.ToUpper(VI);
                if (ln0.Length > loaiUp.Length &&
                    (ln0.StartsWith(loaiUp + " ", StringComparison.Ordinal) || ln0.StartsWith(loaiUp + ":", StringComparison.Ordinal)))
                {
                    string duoi = ln0.Substring(loaiUp.Length).TrimStart(' ', ':', '-', '–');
                    if (duoi.Length > 0 && !RE_DUNG_TRICH.IsMatch(duoi) && !RE_NGAY.IsMatch(duoi))
                        phan.Add(duoi);
                }
            }
            for (int i = chiSoTieuDe + 1; i < lines.Length && phan.Count < 2; i++)
            {
                string ln = lines[i];
                if (RE_DUNG_TRICH.IsMatch(ln) || RE_NGAY.IsMatch(ln)) break;
                phan.Add(ln);
            }
            if (phan.Count > 0)
                return Cat(RE_KHOANG_TRANG.Replace(string.Join(" ", phan.ToArray()), " "), 500);
        }

        var m = RE_TRICH_VV.Match(dau);
        if (m.Success)
        {
            string ty = m.Groups[1].Value.Replace('\n', ' ');
            return Cat(RE_KHOANG_TRANG.Replace(ty, " "), 500);
        }

        return "";
    }

    static string TachDoKhan(string dau800)
    {
        if (RE_HOA_TOC.IsMatch(dau800)) return "Hỏa tốc";
        if (RE_THUONG_KHAN.IsMatch(dau800)) return "Thượng khẩn";
        if (RE_KHAN.IsMatch(dau800)) return "Khẩn";
        return "";
    }

    static string TachDoMat(string dau800)
    {
        if (RE_TUYET_MAT.IsMatch(dau800)) return "Tuyệt mật";
        if (RE_TOI_MAT.IsMatch(dau800)) return "Tối mật";
        if (RE_MAT.IsMatch(dau800)) return "Mật";
        return "";
    }
}
