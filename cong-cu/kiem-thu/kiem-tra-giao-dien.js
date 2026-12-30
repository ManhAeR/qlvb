// Kiểm tra phần xử lý của giao diện (www/index.html): ngày, đọc / ghi Excel, lọc, sắp xếp, người xử lý, nhập từ Excel, ô Loại văn bản;
// và phần lưu giao diện vào tài khoản của www/assets/theme.js.
// Chạy: node cong-cu/kiem-thu/kiem-tra-giao-dien.js   (cần Microsoft Edge, có sẵn trong Windows; không cần máy chủ)
// Cách làm: lấy nguyên các hàm trong index.html đặt vào một trang tạm, mở bằng Edge không cửa sổ rồi đọc kết quả.
const fs = require('fs'), path = require('path'), os = require('os'), { spawnSync } = require('child_process');
const docWww = (...p) => fs.readFileSync(path.join(__dirname, '..', '..', 'www', ...p), 'utf8').replace(/\r\n/g, '\n');
const chuoiJs = x => JSON.stringify(x).replace(/</g, '\\u003c');   // chuỗi đặt được trong <script>
const html = docWww('index.html');
const ma = html.slice(html.lastIndexOf('<script>') + 8, html.lastIndexOf('</script>'));
const lichHanJs = (() => { try { return docWww('assets', 'lich-han.js'); } catch { return ''; } })();

const theme = docWww('assets', 'theme.js');
const maLuu = theme.slice(theme.indexOf('  let hen = 0'), theme.indexOf('  kiemTraMacDinh();\n'));
const maMacDinh = theme.slice(theme.indexOf("  const KEY_MD = "), theme.indexOf('  // Chuyển giá trị Độ rộng cửa sổ')) + theme.match(/^ *window\.addEventListener\('storage', e => \{ if \(\(e\.key.*$/m)[0];

// Trang Hướng dẫn sử dụng (www/huong-dan) và menu Khác (theme.js): hướng dẫn từng vai trò phải khớp menu của vai trò đó
const hd = docWww('huong-dan', 'index.html');
const hdNoiDung = hd.match(/<main>[\s\S]*<\/main>/)[0], hdLoc = hd.match(/^function locVai\([\s\S]*?\n\}/m)[0];
const menuKhac = theme.match(/const MENU_KHAC = (\[[\s\S]*?\n  \]);/)[1], duocThay = theme.match(/const duocThay = (.*);$/m)[1], congCu = theme.match(/const CONG_CU = (\[[\s\S]*?\n  \]);/)[1];

// Trang Liên hệ: hàm tạo liên kết gọi / gửi thư;  theme.js: các ô nhập được hiện đủ chữ khi rê chuột
const maLienHe = docWww('lien-he', 'index.html').match(/^function value\([\s\S]*?\n\}/m)[0];
const oTip = theme.match(/matches\('(input:not[^']*)'\)\) return tipOnhap/)[1];

// Các trang có ô nhập: giữ nguyên phần hiển thị và CSS, bỏ mã chạy, để đo chiều cao ô nhập
const cssChung = docWww('assets', 'theme.css'), maGian = (theme.match(/^  function gianO\([\s\S]*?\n  \}/m) || [''])[0];
const trangO = Object.fromEntries([['Trang chính', 'index.html'], ['Đăng nhập', 'khung/index.html'], ['Liên hệ', 'lien-he/index.html'], ['Mời cà phê', 'moi-ca-phe/index.html']]
  .map(([ten, tep]) => [ten, '<style>' + cssChung + '</style>' + docWww(...tep.split('/')).replace(/<script[\s\S]*?<\/script>|<link[^>]*>/g, '')]));

// Khung ngoài: hàm hỏi trang trong khung trước khi đổi trang / đăng xuất + bộ lọc URL chống lồng /khung/
const khungHtml = docWww('khung', 'index.html');
const maRoiForm = khungHtml.match(/^ *async function roiForm\(.*$/m)[0];
const maLocKhung = khungHtml.match(/let dich = null, hopLe = false;[\s\S]*?fr\.src = dich && hopLe \? dich\.href : '\/';/)[0];
const maKhungDlg = (khungHtml.match(/const TRONG_KHUNG = (.*);/) || ['', ''])[1] + '\n' + (khungHtml.match(/const NOI_HEP = (.*);/) || ['', ''])[1] + '\n' + (khungHtml.match(/const MENU_KHAC_DLG = (.*);/) || ['', ''])[1];

// Lấy một khai báo cấp ngoài cùng (bắt đầu ở đầu dòng): "function ten(…){…}" hoặc "const ten = …;"
function lay(ten) {
  const m = ma.match(new RegExp('^(?:(?:async )?function ' + ten + '\\(|(?:const|let) ' + ten + ' = )', 'm'));
  if (!m) return `/* không có ${ten} */`;
  const con = ma.slice(m.index), dong = con.slice(0, con.indexOf('\n'));
  if (/^(const|let) /.test(dong) ? /;(\s*\/\/.*)?$/.test(dong) : /\}\s*$/.test(dong)) return dong;
  const het = con.match(/\n[}\])][^\n]*|\n {2}[^\n]*;(?=\n[^\s})\]])/);
  return con.slice(0, het.index + het[0].length);
}
const HAM = ['LOAI_MAC_DINH', 'dsLoaiVb', 'boDau', 'today', 'fmt', 'esc', 'done', 'xe', 'khoaTen', 'soChu', 'MUC', 'hanInfo', 'DL_WARN', 'deadlineInfo', 'deadlineState',
  'year', 'nhoChuTim', 'chuTim', 'soSanh', 'filtered', 'xlList', 'chuaGiao', 'refreshLists', 'tenNguoi', 'DatePick',
  'LABELS', 'giaiNenXlsx', 'docTrangTinh', 'NHAP_NGAY', 'tenCot', 'ngayNhap', 'MAU_VB', 'NHAP_COT', 'kiemCotMau', 'phanTichNhap', 'USERNAME_RULE', 'NHAP_TK_MK', 'MAU_TK', 'MAU_TK_VD', 'MAU_TK_VD_CU', 'NHAP_TK_COT', 'phanTichNhapTk', 'gioVN', 'cnThatBai', 'soBan', 'cnLoiBao', 'cnTrangThai', 'nhapMot', 'daVaoSo', 'doiChieu', 'chayNhap', 'dangDo', 'logDmy', 'chuLichSu', 'openForm', 'frmGoc', 'chupForm', 'formDoDang', 'dangHoiBo', 'dangNhapTep', 'hoiBoForm', 'choRoiTrang', 'chuForm', 'api', 'enter', 'ganYKien', 'tkSo', 'tkPct', 'thongKeTheoTo', 'taoHtmlPhieuBanGiao', 'tkKy', 'NHAC', 'laMat', 'bacMat', 'laVanThu', 'coLanhDao', 'choYK', 'truongKhoa', 'tachNhac', 'chuNhac', 'chuCanhBaoMat', 'datNhac', 'oNhac', 'thangNhac', 'gomHoSo', 'DUOI_CAM', 'nhanTep', 'loaiTrich', 'SO_DK', 'SO_TD', 'FILTERS', 'inSo',
  'DL_XF', 'BOOK_TITLE', 'BOOK_COLS', 'bookWidths', 'xlWidth', 'crc32', 'zipStore', 'XML_DAU', 'XL_NS', 'goiXlsx', 'buildXlsx', 'apDungGoiYPdf'];

const thu = String.raw`
let data = [], names = [], users = [], me = { username: 'vt', fullname: 'Văn Thư', role: 'vanthu' };
let pwBatBuoc = null, pfBatBuoc = null, hoSo = [];
let sortKey = 'soDen', sortDir = 1, timTep = new Map(), timTepQ = '', timTepHen = null, timSeq = 0, ghimIds = new Set(), ghimSeq = 0;
const ghimDangGui = new Set();
let cheDoXem = 'so', lichCheDo = 'thang', lichMoc = new Date(), reloadSeq = 0;
const $ = s => document.querySelector(s);
const kq = []; const kt = (ten, dung, them) => kq.push([!!dung, ten + (dung ? '' : ' -> ' + JSON.stringify(them))]);
const nem = async f => { try { await f(); return ''; } catch (e) { return e.message; } };
const vb = (soDen, them) => ({ id: soDen, soDen, nam: 2026, ngayDen: '2026-05-01', soKyHieu: 'A' + soDen, coQuan: 'X', trichYeu: 't', trangThai: 'Chờ xử lý', loai: '', doKhan: '', doMat: '', nguoiXL: '', ...them });
const loc = (k, v) => { ['q','fYear','fLoai','fTT','fKhan','fFrom','fTo'].forEach(i => $('#' + i).value = ''); $('#fMine').checked = false; if (k) $(k).value = v; };
const xlsx = async (tep) => docTrangTinh(new Map(Object.entries(tep)));
const SO = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';
const bang = (a, b) => JSON.stringify(a) === JSON.stringify(b);

async function chay(){
  const apiThat = api;
  // --- Thông báo cập nhật ---
  const tt = t => cnTrangThai({ phienBan: '1.0.2', moi: null, loiKiem: null, lucKiem: null, ...t }).join('|');
  kt('Trạng thái cạnh "Bản đang dùng": chưa kiểm tra / mới nhất / có bản mới / không kiểm tra được',
    bang([tt({}), tt({ lucKiem: 'x' }), tt({ lucKiem: 'x', moi: { phienBan: '1.0.3' } }), tt({ lucKiem: 'x', loiKiem: 'mất mạng' }), tt({ lucKiem: 'x', loiKiem: 'mất mạng', moi: { phienBan: '1.0.3' } })],
      ['|', 'Đang dùng bản mới nhất|bk-ok', 'Có phiên bản mới 1.0.3|bk-warn', 'Không kiểm tra được|bk-bad', 'Có phiên bản mới 1.0.3|bk-warn']), tt({ lucKiem: 'x' }));
  const cn = (phienBan, den, moi, them) => cnLoiBao({ phienBan, moi: moi ? { phienBan: moi } : null, ketQua: den ? { ok: false, den, tu: '1.0.1', loi: 'x', luc: '2026-01-05 10:00:00' } : null, ...them }).slice(0, 12);
  kt('Báo cập nhật lỗi: có bản mới hơn bản lỗi, hoặc đã chép tay bản mới thì thôi báo',
    bang([cn('1.0.1', '1.0.2', '1.0.2'), cn('1.0.1', '1.0.2'), cn('1.0.1', '1.0.2', '1.0.3'), cn('1.0.2', '1.0.2'), cn('1.1.0', '1.0.2'), cn('1.0.1'), cn('1.0.1', '', '1.0.2', { loiCai: 'mất mạng' })],
      ['Cập nhật lên', 'Cập nhật lên', '', '', '', '', 'Chưa cập nhậ']), cn('1.0.1', '1.0.2', '1.0.3'));
  // --- Ngày ---
  kt('Ngày từ Excel: số ngày, chữ dd/mm/yyyy, kèm giờ', bang([ngayNhap(46000.75), ngayNhap('5/1/2026'), ngayNhap('05-01-2026 14:30'), ngayNhap('2026-01-05'), ngayNhap(''), ngayNhap('31/02/2026')],
    ['2025-12-09', '2026-01-05', '2026-01-05', '2026-01-05', '', null]), [ngayNhap(46000.75)]);
  kt('Ngày từ Excel: năm ngoài 1900–2099 báo sai ngay ở bảng kiểm tra (như máy chủ)', bang([ngayNhap('01/01/2100'), ngayNhap('01/01/0026'), ngayNhap('1899-12-31')], [null, null, null]),
    [ngayNhap('01/01/2100'), ngayNhap('01/01/0026'), ngayNhap('1899-12-31')]);
  const o = $('#oNgay').closest('.dp').querySelector('.dp-text');
  const go = v => { o.value = v; o.dispatchEvent(new Event('input')); return o.checkValidity(); };
  kt('Ô ngày: nhận 31/12/2099, không nhận 01/01/2100', go('31/12/2099') === true && go('01/01/2100') === false, [go('31/12/2099'), go('01/01/2100')]);

  // --- Lọc, sắp xếp ---
  data = [vb(1, { doKhan: '' }), vb(2, { doKhan: 'Thường' }), vb(3, { doKhan: 'Khẩn' })];
  loc('#fKhan', 'Thường');
  kt('Lọc Độ khẩn "Thường" gồm cả văn bản để trống (bảng hiện là Thường)', bang(filtered().map(r => r.id), [1, 2]), filtered().map(r => r.id));
  data = [vb(12345678, { nam: 2025 }), vb(1), vb(2)]; loc(); sortKey = 'soDen';
  kt('Sắp xếp STT: số đến rất lớn của năm trước vẫn đứng trước năm sau', bang(filtered().map(r => r.nam), [2025, 2026, 2026]), filtered().map(r => r.nam + '/' + r.soDen));
  data = [vb(1, { coQuan: 'Yên Bái' }), vb(2, { coQuan: 'Đà Nẵng' }), vb(3, { coQuan: 'Công an' }), vb(4, { coQuan: 'Ủy ban' })]; sortKey = 'coQuan';
  kt('Sắp xếp Cơ quan theo thứ tự chữ cái tiếng Việt', bang(filtered().map(r => r.id), [3, 2, 4, 1]), filtered().map(r => r.coQuan));
  data = [vb(1, { soKyHieu: '10/CV' }), vb(2, { soKyHieu: '2/CV' })]; sortKey = 'soKyHieu';
  kt('Sắp xếp Số, ký hiệu: 2/CV đứng trước 10/CV', bang(filtered().map(r => r.id), [2, 1]), filtered().map(r => r.soKyHieu));
  data = [vb(1, { doKhan: 'Hỏa tốc' }), vb(2, { doKhan: '' }), vb(3, { doKhan: 'Thượng khẩn' }), vb(4, { doKhan: 'Khẩn' })]; sortKey = 'doKhan';
  kt('Sắp xếp Độ khẩn theo mức', bang(filtered().map(r => r.id), [2, 4, 3, 1]), filtered().map(r => r.doKhan));
  sortKey = 'soDen';
  data = [vb(1, { coQuan: 'UBND  Phường' })]; loc('#q', 'ubnd phuong');
  kt('Tìm kiếm: dữ liệu có khoảng trắng kép vẫn tìm ra', filtered().length === 1);
  data = [vb(1, { loai: 'Công  văn "A"' })]; loc(); refreshLists();
  $('#fLoai').selectedIndex = 1;
  kt('Lọc Loại văn bản có khoảng trắng kép', filtered().length === 1, $('#fLoai').value);
  data = [vb(1, { nam: 2024 })]; loc(); refreshLists(); $('#fYear').value = '2024';
  data = [vb(1)]; refreshLists();
  kt('Năm đang lọc không còn trong sổ: ô Năm về "Theo năm", không để trống', $('#fYear').selectedIndex === 0, $('#fYear').selectedIndex);

  // --- Người xử lý gõ tay ---
  names = [{ fullname: 'Nguyễn Văn An', username: 'mnt_an_1' }, { fullname: 'Trần Bình', username: 'mnt_binh_2' }, { fullname: 'Trần Bính', username: 'mnt_binh_3' }];
  const tn = v => typeof tenNguoi === 'function' ? tenNguoi(v) : null;
  kt('Người xử lý: gõ không dấu / tên đăng nhập ra đúng cán bộ', bang([tn('nguyen van an'), tn('MNT_AN_1')], [['Nguyễn Văn An'], ['Nguyễn Văn An']]), [tn('nguyen van an'), tn('MNT_AN_1')]);
  kt('Người xử lý: gõ không dấu trùng 2 người thì giữ chữ đã gõ, gõ đúng dấu thì ra đúng người', bang([tn('tran binh'), tn('trần bính')], [['tran binh'], ['Trần Bính']]), [tn('tran binh'), tn('trần bính')]);
  kt('Người xử lý: dán "A, B" thành 2 người', bang(tn(' Trần Bình ,  Phòng   Tổ chức,'), ['Trần Bình', 'Phòng Tổ chức']), tn(' Trần Bình ,  Phòng   Tổ chức,'));

  // --- Ô Loại văn bản: chọn bằng phím mũi tên ---
  data = []; document.body.insertAdjacentHTML('beforeend', '<input id="oLoai"><span id="loaiList" hidden></span>');
  const oL = $('#oLoai'); oL.scrollIntoView(); new Function('frm', MA_LOAI + '; return loaiCombo')({ elements: { loai: oL } });
  const phimL = k => { oL.dispatchEvent(new KeyboardEvent('keydown', { key: k, cancelable: true })); return [$('#loaiList').childElementCount, $('#loaiList .on')?.textContent]; };
  const tatCaL = dsLoaiVb(), iL = tatCaL.indexOf('Công văn');
  oL.value = 'Công văn'; oL.dispatchEvent(new Event('focus')); const xuong = phimL('ArrowDown'); phimL('ArrowUp'); const len = phimL('ArrowUp');
  kt('Loại văn bản: đang có sẵn giá trị, bấm ↓ / ↑ sang được loại khác', bang([xuong, len], [[tatCaL.length, tatCaL[iL + 1]], [tatCaL.length, tatCaL[iL - 1]]]), [xuong, len]);
  oL.value = 'quyet'; oL.dispatchEvent(new Event('input')); const soKhop = $('#loaiList').childElementCount;
  kt('Loại văn bản: đang gõ để lọc, bấm ↓ vẫn giữ danh sách đã lọc', soKhop > 0 && soKhop < tatCaL.length && phimL('ArrowDown')[0] === soKhop, soKhop);

  // --- Đăng xuất lúc giao diện vừa chọn đang gửi: phải chờ gửi xong, không thì máy chủ từ chối vì đã hết phiên ---
  let soGui = 0, soXong = 0; const choMs = ms => new Promise(r => setTimeout(r, ms));
  const luuGd = new Function('fetch', 'cur', 'md', 'dn', 'thongBao', MA_LUU + '; return { guiLen, guiNgay }')(async () => { soGui++; await choMs(300); soXong++; return { ok: true }; }, {}, {}, true, () => {});
  luuGd.guiLen({}); await choMs(700); await luuGd.guiNgay();
  kt('Đăng xuất chờ giao diện đang gửi dở', soGui === 1 && soXong === 1, [soGui, soXong]);

  // --- Đọc tệp Excel ---
  const h1 = await xlsx({ 'xl/worksheets/sheet1.xml': '<x:worksheet xmlns:x="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><x:sheetData><x:row r="1"><x:c r="A1" t="s"><x:v>0</x:v></x:c><x:c r="B1"><x:v>5</x:v></x:c></x:row></x:sheetData></x:worksheet>',
    'xl/sharedStrings.xml': '<x:sst xmlns:x="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><x:si><x:t>Chào</x:t></x:si></x:sst>' });
  kt('Đọc Excel do phần mềm khác tạo (thẻ có tiền tố x:)', bang([...h1], [['Chào', 5]]), [...h1]);
  const h2 = await xlsx({ 'xl/worksheets/sheet1.xml': '<worksheet ' + SO + '><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>dòng 1_x000D_\ndòng 2</t></is></c><c r="B1" t="d"><v>2026-05-01T00:00:00</v></c></row></sheetData></worksheet>' });
  kt('Đọc Excel: bỏ mã _x000D_, ô kiểu ngày ISO', bang([...h2], [['dòng 1\ndòng 2', '2026-05-01T00:00:00']]), [...h2]);
  const h3 = await xlsx({ 'xl/workbook.xml': '<workbook ' + SO + '><workbookPr date1904="1"/><sheets/></workbook>',
    'xl/worksheets/sheet1.xml': '<worksheet ' + SO + '><sheetData><row r="1">' + MAU_VB.map(([t], i) => '<c r="' + String.fromCharCode(65 + i) + '1" t="inlineStr"><is><t>' + t + '</t></is></c>').join('')
      + '</row><row r="2"><c r="B2"><v>44538</v></c><c r="C2" t="inlineStr"><is><t>1/cv</t></is></c><c r="E2" t="inlineStr"><is><t>X</t></is></c><c r="G2" t="inlineStr"><is><t>Y</t></is></c></row></sheetData></worksheet>' });
  data = [];
  const p3 = phanTichNhap(h3)[0];
  kt('Đọc Excel lưu trên máy Mac (hệ ngày 1904)', p3 && p3.v.ngayDen === '2025-12-09', p3 && p3.v.ngayDen);

  // --- Xuất rồi đọc lại ---
  const dai = 'x'.repeat(40000);
  data = [vb(1, { trichYeu: 'A\uFFFF & <b>"\u0001\n' + 'Ấ', coQuan: dai, hanXL: '2026-06-01' })]; loc();
  let doc = null; const loiDoc = await nem(async () => { doc = docTrangTinh(await giaiNenXlsx(await buildXlsx(filtered()).arrayBuffer())); });
  kt('Xuất Excel: ký tự hỏng không làm hỏng tệp, đọc lại đúng nội dung', doc && doc[2] && doc[2][7] === 'A & <b>"\nẤ' && doc[2][0] === 1 && doc[2][10] === '01/06/2026', loiDoc || (doc && doc[2] && doc[2][7]));
  kt('Xuất Excel: ô không quá 32.767 ký tự (Excel báo tệp hỏng)', doc && doc[2] && doc[2][5].length === 32767, doc && doc[2] && doc[2][5].length);

  // --- Nhập từ Excel ---
  const dau = MAU_VB.map(([t]) => t), dong = (skh, cq, ty, ngay) => dau.map(t => t === 'Ngày nhận' ? '05/05/2026' : t === 'Số, ký hiệu' ? skh : t === 'Cơ quan ban hành' ? cq : t === 'Trích yếu' ? ty : t === 'Ngày ban hành' ? ngay || '' : '');
  data = [vb(7, { soKyHieu: '12/QĐ-UBND', coQuan: 'UBND Tỉnh', ngayVB: '2026-05-01' })];
  const ds = phanTichNhap([dau, dong('12/qđ-ubnd', 'ubnd  tỉnh', 'a', '01/05/2026'), dong('13/CV', 'Sở Y tế', 'b'), dong('13/cv', 'Sở Y tế', 'c'), dong('12/QĐ-UBND', 'UBND Tỉnh', 'd', '01/05/2025')]);
  kt('Nhập Excel: báo dòng có thể đã vào sổ (vẫn cho nhập)', ds[0].loi.length === 0 && /số đến 7\/2026/.test(ds[0].trung || ''), ds[0]);
  kt('Nhập Excel: báo dòng lặp trong tệp; khác ngày ban hành thì không báo', !ds[1].trung && /dòng 3/.test(ds[2].trung || '') && !ds[3].trung, ds.map(d => d.trung));
  kt('Nhập Excel: tự đánh số tiếp theo trong sổ', bang(ds.map(d => d.v.soDen), [8, 9, 10, 11]), ds.map(d => d.v.soDen));
  const chuSo = dong('99/CV', 'Sở A', 'x'); chuSo[dau.indexOf('STT')] = '15/2026'; chuSo[dau.indexOf('Ngày nhận')] = '';
  const dsChu = phanTichNhap([dau, chuSo, []]);
  kt('Nhập Excel: dòng có nội dung mà STT là chữ, thiếu ngày nhận thì báo lỗi, không lặng lẽ bỏ qua', dsChu.length === 1 && dsChu[0].loi.length === 2, dsChu.map(d => d.loi));
  kt('Nhập Excel: mọi cột của tệp mẫu đều được đọc', dau.every(t => NHAP_COT[tenCot(t)]), dau.filter(t => !NHAP_COT[tenCot(t)]));
  kt('Mức độ mật, độ khẩn, trạng thái khi nhập Excel giống ô chọn của biểu mẫu', Object.keys(MUC).every(f => bang(MUC[f], [...$('#frm select[name=' + f + ']').options].map(o => o.value))), MUC);
  // số 8 đang ở Thùng rác (không có trong data): máy chủ từ chối -> hỏi số tiếp theo rồi gửi lại
  const goi = []; const daCo = new Set([8]);
  window.api = async (m, u, b) => { goi.push(m + ' ' + u);
    if (m === 'GET') return { soDen: Math.max(...daCo) + 1 };
    if (daCo.has(b.soDen)) throw Object.assign(new Error('Số đến 8 năm 2026 đã có'), { status: 409 });
    daCo.add(b.soDen); return { soDen: b.soDen, nam: 2026 }; };
  const nm = async d => typeof nhapMot === 'function' ? nhapMot(d) : api('POST', '/api/docs', d.v);
  let r1 = null; const e1 = await nem(async () => { r1 = await nm(ds[0]); });
  kt('Nhập Excel: số tự đánh vừa bị người khác dùng thì lấy số kế tiếp', r1 && r1.soDen === 9, e1);
  const e2 = await nem(() => nm({ v: { soDen: 8, ngayDen: '2026-05-05' } }));
  kt('Nhập Excel: số do người dùng ghi trong tệp thì không tự đổi', /đã có/.test(e2), e2);

  const dauTk = MAU_TK.map(([t]) => t);
  const dsTk = await (async () => phanTichNhapTk([dauTk, ['abc_phanmemqlvb_123', 'Nguyễn Văn A'], ['mnt_manh_123', 'Nguyễn Mạnh'], ['abc_an_1', 'Trần An']]))().catch(e => [e.message]);
  kt('Nhập tài khoản từ Excel: bỏ qua dòng ví dụ của tệp mẫu mới và mẫu cũ', bang(dsTk.map(d => d.v && d.v.username), ['abc_an_1']), dsTk);

  // --- Chiều cao ô nhập: bằng nút, theo cỡ chữ đang chọn ---
  const NHAP = 'input:not([type=checkbox],[type=radio],[type=color],[type=file],[type=hidden],.picker-input,.flt-dt *),select,textarea,.isel-btn,.picker-box,.flt-chk';
  for (const [ten, ma] of Object.entries(TRANG_O)) {
    const fr = document.createElement('iframe'); fr.style.cssText = 'width:1000px;height:800px'; fr.srcdoc = ma;
    await new Promise(r => { fr.onload = r; document.body.append(fr); });
    const d = fr.contentDocument, le = [];
    d.querySelectorAll('[hidden]').forEach(e => { e.hidden = false; });
    d.querySelectorAll('input[type=date]').forEach(o => { o.outerHTML = '<span class="dp"><input class="dp-text" name="' + (o.name || o.id) + '"></span>'; });   // như DatePick ở trang thật
    const NUT = '<button class="nutMau" style="align-self:center"><svg class="ico"></svg>Lưu</button>'; d.querySelectorAll('.filters').forEach(f => f.insertAdjacentHTML('beforeend', NUT));
    d.body.insertAdjacentHTML('beforeend', NUT + '<span class="isel"><button class="isel-btn">Thường</button></span>');
    for (const co of [13, 15, 19]) {
      d.documentElement.style.setProperty('--fs', co + 'px');
      const hop = [...d.querySelectorAll('dialog')]; if (!hop.length) hop.push(d.body);
      for (const h of [d.body, ...hop]) {
        if (h !== d.body) h.setAttribute('open', '');
        for (const o of h.querySelectorAll(NHAP)) { const r = o.getBoundingClientRect(), nut = (o.closest('.filters')?.querySelector('.nutMau') || d.querySelector('body > .nutMau')).getBoundingClientRect().height; if (r.height && Math.abs(r.height - nut) > 1) le.push((o.id || o.name || o.className) + ' ' + co + 'px: ' + r.height + '/' + nut); }
        if (h !== d.body) h.removeAttribute('open');
      }
    }
    kt('Ô nhập cao bằng nút ở cỡ chữ nhỏ, vừa, lớn: ' + ten, !le.length, [...new Set(le)].slice(0, 30));
    if (ten === 'Trang chính') {
      const o = d.querySelector('[name=trichYeu]'), gian = new Function(MA_GIAN + ';return gianO')(), cao = () => { gian(o); return o.getBoundingClientRect().height; };
      d.documentElement.style.setProperty('--fs', '15px'); d.querySelector('#dlgForm').setAttribute('open', '');
      const c0 = cao(); o.value = 'Báo cáo '.repeat(80); const c1 = cao(), du = o.scrollHeight <= o.clientHeight; o.value = 'ngắn'; const c2 = cao();
      kt('Ô Trích yếu: gõ dài thì giãn đủ chữ, xóa bớt thì co về một dòng', c1 > c0 + 40 && du && c2 === c0 && c0 < 40, [c0, c1, c2, du]);
      // Cột Thao tác (13): nút Ghim + Xem không tràn ở cỡ chữ 13px, 15px, 19px
      d.querySelector('#dlgForm').removeAttribute('open');
      d.querySelector('#vApp').hidden = false;
      d.querySelector('#tbody').innerHTML = '<tr>' + '<td></td>'.repeat(12) + '<td class="acts"><button type="button" class="btn-ghim on"><svg viewBox="0 0 24 24"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg></button><button type="button">Xem</button></td></tr>';
      const tran13 = [];
      for (const co of [13, 15, 19]) {
        d.documentElement.style.setProperty('--fs', co + 'px');
        const td = d.querySelector('#tbody td:nth-child(13)');
        const rTd = td.getBoundingClientRect();
        const rLast = td.lastElementChild.getBoundingClientRect();
        if (td.scrollWidth > td.clientWidth + 1 || rLast.right > rTd.right + 1) tran13.push(co + 'px:' + Math.ceil(td.scrollWidth) + '/' + Math.ceil(td.clientWidth));
      }
      kt('Cột Thao tác (13): nút Ghim + Xem vừa cột ở cỡ chữ 13px, 15px, 19px', !tran13.length, tran13);
    }
    fr.remove();
  }

  // --- Cập nhật phần mềm: tự kiểm tra lúc quản trị viên đăng nhập, mở từ khay ---
  const kiem = async (role, tt) => { let gui = 0; await new Function('me', 'api', 'baoBanMoi', MA_KIEM + ';return kiemBanMoi')({ role }, async m => { if (m === 'POST') gui++; return tt; }, async () => {})(); return gui; };
  const gio = lui => { const d = new Date(Date.now() - lui * 60000 - new Date().getTimezoneOffset() * 60000); return d.toISOString().slice(0, 19).replace('T', ' '); };
  const lanKiem = [await kiem('admin', { tuKiem: true, lucKiem: null }), await kiem('admin', { tuKiem: true, lucKiem: gio(61) }), await kiem('admin', { tuKiem: true, lucKiem: gio(30) }),
    await kiem('admin', { tuKiem: false, lucKiem: null }), await kiem('vanthu', { tuKiem: true, lucKiem: null }), await kiem('lanhdao', { tuKiem: true, lucKiem: null }), await kiem('canbo', { tuKiem: true, lucKiem: null })];
  kt('Đăng nhập: chỉ quản trị viên tự kiểm tra bản mới; vừa kiểm tra trong 1 giờ hoặc đã tắt tự kiểm tra thì thôi', bang(lanKiem, [1, 1, 0, 0, 0, 0, 0]), lanKiem);
  const moKhay = async role => { const ra = []; await new Function('location', 'history', 'VbdTheme', 'me', 'toast', 'chayMenu', '$', 'openView', 'openForm', MA_MO + ';return moTheoDiaChi')(
    { search: '?mo=capnhat', pathname: '/' }, { replaceState(){} }, { menuKhac: MENU_KHAC, duocThay: DUOC_THAY }, { role }, t => ra.push(t), async m => ra.push('mở ' + m), () => ({ open: true, click: () => ra.push('kiểm tra') }))(); return ra.join('|'); };
  const khay = []; for (const v of ['admin', 'lanhdao', 'vanthu', 'canbo']) khay.push(await moKhay(v));
  const cam = 'Chỉ quản trị viên được cập nhật phần mềm.';
  kt('Khay > Cập nhật phần mềm: quản trị viên thì mở và kiểm tra ngay, vai trò khác chỉ được báo', bang(khay, ['mở capnhat|kiểm tra', cam, cam, cam]), khay);

  // --- Biểu mẫu vào sổ ---
  let nguoi = null;
  Object.assign(window, { VbdTheme: { gianO(){} }, frm: $('#frm'), loadNames: async () => {}, loadHoSo: async () => {}, dam: s => s.replace(/\*\*/g, ''), picker: { set: v => { nguoi = v || ''; }, disable(){} }, loaiCombo: { close(){} }, iconHtml: () => '', toast: m => kq.push([false, 'openForm: ' + m]),
    syncBaoCao(){}, syncNgayXong(){}, syncMinNgayVB(){}, renderFileList(){},
    api: async (m, u) => /next/.test(u) ? { soDen: 5 } : vb(4, { nguoiXL: 'Cán Bộ A' }) });
  await openForm(4); $('#dlgForm').close(); const cu = nguoi; $('#frm').elements.nguoiXL.value = nguoi;
  await openForm(); $('#dlgForm').close();
  kt('Vào sổ văn bản mới: ô người xử lý trống, không giữ người của văn bản vừa mở trước', cu === 'Cán Bộ A' && nguoi === '', [cu, nguoi]);

  // --- Rời form đang nhập dở ---
  const F = $('#frm').elements; let hoi = 0, traLoi = false;
  window.hoiXacNhan = async () => { hoi++; return traLoi; };
  await openForm(4); await openForm(); const h0 = hoi;
  kt('Form chưa sửa gì: mở văn bản khác không hỏi', h0 === 0 && $('#dlgForm').open, h0);
  F.doKhan.value = 'Khẩn'; await openForm(4);
  kt('Form đang nhập dở: có hỏi, chọn ở lại thì giữ nguyên nội dung', hoi === 1 && $('#dlgForm').open && F.doKhan.value === 'Khẩn' && editing === null, [hoi, F.doKhan.value]);
  traLoi = true; await openForm(4);
  kt('Form đang nhập dở: đồng ý bỏ thì mở văn bản kia', hoi === 2 && editing && editing.id === 4, [hoi, editing]);
  newFiles = [{ name: 'a.pdf', size: 1 }]; traLoi = false; await openForm();
  kt('Form chỉ mới chọn thêm tệp: cũng hỏi', hoi === 3 && newFiles.length === 1, [hoi, newFiles.length]);
  newFiles = []; $('#dlgForm').close();
  // Hết phiên (401) khi đang nhập dở
  Object.assign(window, { xoaLoc(){}, showView(){}, toast(){}, fetch: async () => ({ ok: false, status: 401, json: async () => ({ error: 'hết phiên' }) }) });
  const vtTruoc = me, hetPhien = async () => { me = vtTruoc; await openForm(); F.doKhan.value = 'Khẩn'; $('#dlgKhac').showModal(); return nem(() => apiThat('GET', '/api/docs')); };
  const eh = await hetPhien();
  kt('Hết phiên khi đang nhập dở: form và nội dung vẫn còn, hộp thoại khác đóng', eh === 'hết phiên' && me === null && $('#dlgForm').open && F.doKhan.value === 'Khẩn' && !$('#dlgKhac').open, [eh, $('#dlgForm').open, $('#dlgKhac').open]);
  await nem(() => enter({ ...vtTruoc }));
  kt('Đăng nhập lại đúng tài khoản đó: nhập tiếp được', $('#dlgForm').open && F.doKhan.value === 'Khẩn');
  if ($('#dlgForm').open) $('#dlgForm').close();
  await hetPhien(); await nem(() => enter({ ...vtTruoc, username: 'nguoi_khac' }));
  kt('Đăng nhập bằng tài khoản khác: không thấy form của người trước', !$('#dlgForm').open);
  pwBatBuoc = pfBatBuoc = () => {}; $('#dlgPw').classList.add('bat-buoc'); await nem(() => enter({ ...vtTruoc }));
  kt('Hết phiên lúc đang bắt đổi mật khẩu: người đăng nhập sau không bị bắt đổi theo', !pwBatBuoc && !pfBatBuoc && !$('#dlgPw').classList.contains('bat-buoc'));
  me = vtTruoc; await openForm(); await nem(() => apiThat('GET', '/api/docs'));
  kt('Hết phiên khi form chưa nhập gì: đóng form', !$('#dlgForm').open);
  me = vtTruoc;

  // --- Ý kiến đang gõ ---
  const gui = [], moVb = id => { $('#oYk').innerHTML = '<div id="ykList"></div><textarea id="ykText"></textarea><button id="ykGui"></button><details id="lsBox"><div id="lsList"></div></details>'; ganYKien(id); };
  window.veYKien = () => {}; window.api = async (m, u, b) => { if (m === 'POST') gui.push([u, b.noiDung]); return []; };
  const goYk = v => { $('#ykText').value = v; $('#ykText').dispatchEvent(new Event('input')); };
  moVb(1); goYk('đang gõ dở'); moVb(2); const o2 = $('#ykText').value; moVb(1);
  kt('Ý kiến đang gõ: mở văn bản khác rồi quay lại vẫn còn, không lẫn sang văn bản khác', o2 === '' && $('#ykText').value === 'đang gõ dở', [o2, $('#ykText').value]);
  const vt = me; me = { ...me, username: 'nguoi_khac' }; moVb(1);
  kt('Ý kiến đang gõ: tài khoản khác không thấy', $('#ykText').value === '', $('#ykText').value);
  me = vt; moVb(1); await $('#ykGui').onclick(); moVb(1);
  kt('Ý kiến đang gõ: gửi xong thì xóa bản nháp', bang(gui, [['/api/docs/1/y-kien', 'đang gõ dở']]) && $('#ykText').value === '', [gui, $('#ykText').value]);

  // --- Thống kê ---
  const X = { trangThai: 'Đã xử lý' }, tk = tkSo([vb(1, { ...X, hanXL: '2026-05-10', ngayXong: '2026-05-10' }), vb(2, { ...X, hanXL: '2026-05-10', ngayXong: '2026-05-11' }), vb(3, { ...X, hanXL: '2026-05-10', ngayXong: '' }), vb(4, { ...X, ngayXong: '' })]);
  kt('Thống kê: đã xử lý, có hạn nhưng thiếu ngày hoàn thành thì không tính đúng hạn cũng không tính trễ', tk.xong === 4 && tk.dung === 2 && tk.tre === 1 && tk.thieuNgay === 1, tk);
  const N = [vb(1, { ngayDen: '2026-01-31' }), vb(2, { ngayDen: '2026-04-01' }), vb(3, { ngayDen: '2026-06-30' }), vb(4, { ngayDen: '2026-07-01' }), vb(5, { ngayDen: '2025-06-01', nam: 2025 })];
  const ky = (...a) => { const k = tkKy(...a); return [k.ten, N.filter(k.loc).map(r => r.id).join()]; };
  const kqKy = [ky('2026', ''), ky('2026', 't6'), ky('2026', 'q2'), ky('2026', 'n1'), ky('2026', 'n2'), ky('', ''), ky('2026', 'khoang', '2025-06-01', '2026-04-01'), ky('', 'khoang', '', '')];
  kt('Thống kê theo tháng, quý, 6 tháng, khoảng ngày: đúng văn bản, đúng tên kỳ', bang(kqKy, [['Năm 2026', '1,2,3,4'], ['Tháng 6 năm 2026', '3'], ['Quý II năm 2026', '2,3'], ['6 tháng đầu năm 2026', '1,2,3'], ['6 tháng cuối năm 2026', '4'],
    ['Tất cả các năm', '1,2,3,4,5'], ['Từ ngày 01/06/2025 đến ngày 01/04/2026', '1,2,5'], ['Tất cả các năm', '1,2,3,4,5']]), kqKy);

  // --- Lãnh đạo ---
  const vaiTruoc = me, NLD = [{ fullname: 'LĐ', username: 'ld', role: 'lanhdao' }];
  const dt = vb(1, { trinhLuc: '2026-05-01 08:00:00', ykLuc: null }), dy = { ...dt, ykLuc: '2026-05-01 09:00:00' }, cuVb = vb(2, { trinhLuc: null });
  const khoa = (role, ld, r) => { me = { ...vaiTruoc, role }; names = ld ? NLD : []; return ['trichYeu', 'nguoiXL', 'hanXL', 'yKien', 'trangThai'].filter(k => truongKhoa(r).includes(k)).join(); };
  const kqKhoa = ['vanthu', 'admin'].flatMap(v => [khoa(v, 0, null), khoa(v, 0, dt), khoa(v, 1, null), khoa(v, 1, dt), khoa(v, 1, dy), khoa(v, 1, cuVb)]).concat(khoa('canbo', 0, dy), khoa('canbo', 1, dy), khoa('canbo', 1, dt), khoa('lanhdao', 1, dt));
  const kVt = ['', '', 'nguoiXL,yKien,trangThai', 'nguoiXL,yKien,trangThai', 'yKien', ''];
  kt('Form: khóa đúng ô theo vai trò; không có lãnh đạo thì như cũ (H1+H7)', bang(kqKhoa, [...kVt, ...kVt, 'trichYeu,nguoiXL,yKien', 'trichYeu,nguoiXL,hanXL,yKien', 'trichYeu,nguoiXL,hanXL,yKien,trangThai', 'trichYeu']), kqKhoa);
  me = { ...vaiTruoc, role: 'canbo' }; names = NLD;
  const kCb = truongKhoa(dt);
  kt('H1+H7: canbo khóa soDen/trichYeu/doMat, khóa trangThai khi choYK, mở ketQua/ghiChu', ['soDen', 'trichYeu', 'doMat', 'trangThai', 'hanXL', 'nguoiXL', 'yKien'].every(k => kCb.includes(k)) && ['ketQua', 'ghiChu'].every(k => !kCb.includes(k)), kCb);
  names = NLD; me = { ...vaiTruoc, role: 'lanhdao' }; data = [dt, dy, cuVb, { ...dt, id: 3, trangThai: 'Đã xử lý' }]; loc('#fTT', '');
  $('#fTT').innerHTML += '<option value="__choYK"></option><option value="__baoCao"></option>'; $('#fTT').value = '__choYK';
  kt('Lọc "Chờ cho ý kiến": đã trình, chưa có ý kiến, chưa xử lý xong', bang(filtered().map(r => r.id), [1]), filtered().map(r => r.id));
  names = []; kt('Không còn lãnh đạo: không văn bản nào tính là chờ ý kiến', filtered().length === 0);
  data = [vb(1, { baoCao: [{ loai: 'bcThang', han: '2026-05-01', tre: true }] }), vb(2)]; $('#fTT').value = '__baoCao';
  kt('Lọc "Cần nộp báo cáo"', bang(filtered().map(r => r.id), [1])); me = vaiTruoc;

  hoSo = [{ id: 1, so: '10/HS', tieuDe: 'A' }, { id: 2, so: '2/HS', tieuDe: 'B' }]; data = [vb(1, { hoSo: '2/hs ' }), vb(2, { hoSo: '2/HS' }), vb(3, { hoSo: '5/HS' }), vb(4)];
  const hs = gomHoSo().map(h => [h.so, h.id || 0, h.vb.length]);
  kt('Danh mục hồ sơ: đếm văn bản không phân biệt hoa thường, thêm số hồ sơ chưa có trong danh mục', bang(hs, [['2/HS', 2, 2], ['5/HS', 0, 1], ['10/HS', 1, 0]]), hs);
  // --- Nhập Excel mất mạng giữa chừng; lịch sử ---
  const dongN = [1, 2, 3, 4, 5].map(n => ({ v: { soDen: n, ngayDen: '2026-05-01', soKyHieu: 'N' + n + '/CV', coQuan: 'X' }, loi: [], kq: '' })), nut = document.createElement('button');
  const daGoi = []; const guiN = async d => { daGoi.push(d.v.soDen); if (d.v.soDen === 1) throw Object.assign(new Error('trùng số'), { status: 409 }); if (d.v.soDen === 3) throw new Error('mất mạng'); return 'xong'; };
  const lan1 = await chayNhap(dongN, nut, 'Đang nhập', guiN);
  kt('Nhập Excel mất mạng: dòng sai bị loại, dừng ở dòng mất mạng, các dòng còn lại vẫn nhập tiếp được', lan1 === 1 && bang(daGoi, [1, 2, 3]) && bang(dongN.map(d => d.loi.length ? 'loi' : d.xong ? 'xong' : 'con'), ['loi', 'xong', 'con', 'con', 'con']), [lan1, daGoi, dongN]);
  data = [vb(3, { soKyHieu: 'n3/cv' }), vb(4, { soKyHieu: 'KHÁC' })];
  doiChieu(dongN, daVaoSo);
  kt('Nhập lại sau mất mạng: dòng thật ra đã vào sổ thì không nhập lần nữa', dongN[2].xong === true && !dongN[3].xong && !dongN[4].xong, dongN);
  const dongP = [1, 2, 3].map(n => ({ v: { soDen: n }, loi: [], kq: '' })), chuaNhap = dangDo(dongP); let soGoi = 0;
  const lanP = await chayNhap(dongP, nut, 'Đang nhập', async d => { soGoi++; if (d.v.soDen > 1) throw Object.assign(new Error('hết phiên'), { status: 401 }); return 'xong'; });
  kt('Nhập Excel hết phiên đăng nhập: dừng ngay, không loại các dòng còn lại, mở lại vẫn còn bảng', lanP === 1 && soGoi === 2 && dongP.every(d => !d.loi.length) && !dongP[1].chuaRo && !chuaNhap && dangDo(dongP) && !dangDo(dongP.slice(0, 1)), [lanP, soGoi, dongP]);
  kt('Lịch sử: dấu ngoặc kép, & trong nội dung không làm ngắt dòng sai', chuLichSu('Trích yếu: "A" năm & B; Hạn xử lý: 2026-01-02') === 'Trích yếu: ' + esc('"A" năm & B') + '<br>Hạn xử lý: 02/01/2026', chuLichSu('Trích yếu: "A" năm & B; Hạn'));
  // --- Nhắc báo cáo, tệp mật ---
  kt('Ngày nhắc báo cáo: đọc, viết thành chữ', bang([tachNhac('15/3'), tachNhac('7'), tachNhac(''), chuNhac('bcThang', '25'), chuNhac('bcQuy', '15/3'), chuNhac('bc6Thang', '10/1'), chuNhac('bcNam', '15/12'), chuNhac('bcNam', '')],
    [['15', '3'], ['7', ''], ['', ''], 'ngày 25 hằng tháng', 'ngày 15 tháng 3, 6, 9, 12', 'ngày 10 tháng 1, 7', 'ngày 15 tháng 12', '']), [tachNhac('15/3'), chuNhac('bcQuy', '15/3')]);
  const cb = (t, may) => chuCanhBaoMat('Mật', ['a.pdf'], t, may), c1 = cb({ mayChu: 'co', tren: false }, 'khong'), c2 = cb({ mayChu: 'khong', tren: true }, 'co'), c3 = cb(null, null);
  kt('Cảnh báo tệp mật: nêu tệp, tình trạng Internet từng máy; không kiểm tra được thì không nói là an toàn', c1.includes('a.pdf') && /Máy chủ.*ĐANG KẾT NỐI INTERNET/.test(c1) && /Máy bạn đang dùng.*Không phát hiện/.test(c1)
    && !/Máy bạn đang dùng/.test(c2) && (c3.match(/Không xác định được/g) || []).length === 2 && [c1, c2, c3].every(c => /Bí mật nhà nước/i.test(c)), [c1, c2, c3]);
  const bmVals = ['', 'Thường', 'Mật', 'Tối mật', 'Tuyệt mật', 'Khác'].map(bacMat);
  const bmEsc = [['Thường', 'Mật'], ['Mật', 'Tối mật'], ['Tối mật', 'Tuyệt mật'], ['Tối mật', 'Mật'], ['Mật', 'Mật'], ['Thường', 'Thường']].map(([cu, moi]) => bacMat(moi) > bacMat(cu));
  kt('bacMat & nâng bậc độ mật: khớp BacMat() máy chủ (0/0/1/2/3/1) và chỉ cảnh báo khi nâng bậc',
    bang(bmVals, [0, 0, 1, 2, 3, 1]) && bang(bmEsc, [true, true, true, false, false, false]),
    { bmVals, bmEsc });
  // --- Chọn tệp đính kèm, in sổ ---
  newFiles = []; toast = m => baoTep.push(m); const baoTep = [];
  nhanTep([{ name: 'rong.pdf', size: 0 }, { name: 'co-chu.txt', size: 5 }, { name: 'x.exe', size: 5 }]);
  kt('Chọn tệp đính kèm: tệp rỗng, tệp chương trình bị bỏ qua có báo, tệp khác vẫn nhận', bang(newFiles.map(f => f.name), ['co-chu.txt']) && baoTep.length === 2 && baoTep[0].includes('rong.pdf'), [newFiles, baoTep]);
  let banIn = ''; inHtml = (t, n) => banIn = n; tenCoQuan = async () => ''; loc();
  data = [vb(900, { nam: 2025 }), vb(5)]; await inSo(); const soDk = banIn; await inSo('Sổ theo dõi', SO_TD); const soTd = banIn;
  data = [vb(4), vb(5)]; await inSo('Sổ theo dõi', SO_TD);
  kt('In sổ nhiều năm: số đến kèm năm; một năm thì chỉ ghi số', [soDk, soTd].every(s => s.includes('Từ số 900/2025 đến số 5/2026')) && soTd.includes('>900/2025</td>') && banIn.includes('Từ số 4 đến số 5 ·') && banIn.includes('>4</td>'),
    [soDk, soTd, banIn].map(s => (s.match(/Từ số[^·]*/) || [''])[0]));
  // --- Ô mật khẩu, số điện thoại liên hệ ---
  const oNhap = kieu => Object.assign(document.createElement('input'), { type: kieu }).matches(O_TIP);
  kt('Rê chuột vào ô mật khẩu không hiện mật khẩu', !oNhap('password') && oNhap('text'), O_TIP);
  const goiSo = v => (LIEN_HE('dienThoai', v).match(/tel:([^"]*)/) || [])[1];
  const soDt = ['024.3826.0000 - 0912.345.678', '0912 345 678/0987 654 321', '+84 912 345 678', '024-3826-0000'].map(goiSo);
  kt('Liên hệ: ô có hai số điện thoại thì gọi số đầu', bang(soDt, ['02438260000', '0912345678', '+84912345678', '02438260000']), soDt);
  // --- Rời trang khi đang nhập Excel ---
  const roiTrang = () => { const e = new Event('beforeunload', { cancelable: true }); window.dispatchEvent(e); return e.defaultPrevented; };
  const roi = [];
  await chayNhap([vb(1)], document.createElement('button'), 'Đang nhập', async () => { roi.push(await ROI_FORM(), roiTrang()); return 'xong'; });
  roi.push(await ROI_FORM(), roiTrang());
  await chayNhap([vb(1)], document.createElement('button'), 'Đang nhập', async () => { throw new Error('mất mạng'); });
  roi.push(await ROI_FORM(), roiTrang());
  kt('Đang nhập Excel: không cho rời trang, đóng cửa sổ thì hỏi; nhập xong hoặc mất mạng thì rời được', bang(roi, [false, true, true, false, true, false]), roi);
  const formLucNhap = [];
  await chayNhap([vb(1)], document.createElement('button'), 'Đang nhập', async () => { $('#dlgForm').show(); frmGoc = chupForm(); newFiles = []; formLucNhap.push(await hoiBoForm(), $('#dlgForm').open); return 'xong'; });
  kt('Đang nhập Excel: vẫn mở, đóng được biểu mẫu văn bản', bang(formLucNhap, [true, false]), formLucNhap);
  let xongDai; const luotDai = chayNhap([vb(1)], document.createElement('button'), 'Đang nhập', () => new Promise(r => { xongDai = r; })), haiLuot = [];
  await chayNhap([vb(2)], document.createElement('button'), 'Đang tạo', async () => 'xong');
  haiLuot.push(await ROI_FORM(), roiTrang()); xongDai('xong'); await luotDai; haiLuot.push(await ROI_FORM(), roiTrang());
  kt('Hai lượt nhập Excel cùng lúc: một lượt xong thì vẫn chặn rời trang tới khi lượt kia xong', bang(haiLuot, [false, true, true, false]), haiLuot);
  // --- Giao diện mặc định vừa đổi ở khung ngoài ---
  let ngheLuu, mauApDung; const khoLuu = { vbd_theme_md: '{"s":{"pri":"cũ"},"t":"1"}' };
  new Function('window', 'localStorage', 'KEY', 'suaMacDinh', 'apply', 'sync', 'let cur; const load = () => md.s.pri;' + MA_MD)(
    { addEventListener: (_, f) => { ngheLuu = f; } }, { getItem: k => khoLuu[k] }, 'vbd_theme', false, m => { mauApDung = m; }, () => {});
  khoLuu.vbd_theme_md = '{"s":{"pri":"mới"},"t":"2"}'; ngheLuu({ key: 'vbd_theme_md', newValue: khoLuu.vbd_theme_md });
  kt('Giao diện mặc định đổi ở trang khác cùng máy: trang này dùng ngay bản mới', mauApDung === 'mới', mauApDung);
  // --- Danh mục hồ sơ ---
  document.body.insertAdjacentHTML('beforeend', '<dialog id="dlgHS"><b id="hsDem"></b><table><tbody id="hsRows"></tbody></table><div id="hsVb"></div></dialog>');
  const taoHs = new Function('$', 'esc', 'fmt', 'soChu', 'khoaTen', 'iconHtml', 'laVanThu', 'loadNames', 'render', 'toast', 'api',
    'let data = [], hoSo = [], hsXem = "hs-a", inTu, me = { username: "u" }, reloadSeq = 0; const inMucLuc = h => { inTu = h.vb.length; };' + MA_HS + ';return { reload, soDong: () => document.querySelectorAll("#hsVb tbody tr").length, soIn: () => { $("#hsMucLuc").click(); return inTu; } }');
  let so2 = 'HS-A';
  const bangHs = taoHs($, esc, fmt, soChu, khoaTen, () => '', () => true, async () => {}, () => {}, () => {}, async () => [vb(1, { hoSo: 'HS-A' }), vb(2, { hoSo: so2 })]);
  $('#dlgHS').showModal(); await bangHs.reload();
  const hsTruoc = [bangHs.soDong(), bangHs.soDong() && bangHs.soIn()]; so2 = 'HS-B'; await bangHs.reload(); $('#dlgHS').close();
  const hsSau = [bangHs.soDong(), bangHs.soDong() && bangHs.soIn()];
  kt('Danh mục hồ sơ đang mở: đổi hồ sơ của văn bản thì danh sách và bản in mục lục đổi theo', bang([hsTruoc, hsSau], [[2, 2], [1, 1]]), [hsTruoc, hsSau]);
  // --- Hướng dẫn sử dụng theo vai trò ---
  const chuHd = vai => { const d = new DOMParser().parseFromString(HD, 'text/html'); locVai(d, vai); d.querySelectorAll('[hidden]').forEach(e => e.remove()); return d.body.textContent.replace(/\s+/g, ' '); };
  for (const vai of ['admin', 'lanhdao', 'vanthu', 'canbo']) {
    const chu = chuHd(vai), muc = MENU_KHAC.filter(m => m[0] !== '#' && m[0] !== 'huongdan');
    const thieu = muc.filter(m => DUOC_THAY(m, vai) && !chu.includes(m[1])).map(m => m[1]), thua = muc.filter(m => !DUOC_THAY(m, vai) && chu.includes(m[1])).map(m => m[1]);
    const ccThieu = CONG_CU.filter(m => m[0] !== '#' && !chu.includes(m[1])).map(m => m[1]); kt('Hướng dẫn sử dụng (' + vai + '): nhắc đủ Công cụ hỗ trợ', !ccThieu.length, ccThieu);
    kt('Hướng dẫn sử dụng (' + vai + '): nhắc đủ mục menu Khác của vai trò này, không nhắc mục không được dùng', MENU_KHAC.some(m => m[0] === 'huongdan') && !thieu.length && !thua.length, { thieu, thua });
  }
  const vaiLa = [...new DOMParser().parseFromString(HD, 'text/html').querySelectorAll('[data-vai]')].flatMap(e => e.dataset.vai.split(' ')).filter(v => !['admin', 'lanhdao', 'vanthu', 'canbo'].includes(v));
  kt('Hướng dẫn sử dụng: chỉ dùng tên vai trò có thật; chưa đăng nhập thì chỉ còn phần đăng nhập', !vaiLa.length && /Đăng nhập/.test(chuHd('')) && !/Quản lý tài khoản|Danh mục hồ sơ/.test(chuHd('')), vaiLa);

  // --- Đợt 1: Lịch hạn (VbdLichHan), Ghim, Trình đích danh, cấu trúc DOM ---
  const LH = window.VbdLichHan;
  kt('VbdLichHan: nạp module và có tinhSuKienNgay, render', !!LH && typeof LH.tinhSuKienNgay === 'function' && typeof LH.render === 'function', typeof LH);
  if (LH && typeof LH.tinhSuKienNgay === 'function') {
    const congNgay = n => { const d = new Date(); d.setDate(d.getDate() + n); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
    const nQua = congNgay(-2), nHomNay = congNgay(0), nHai = congNgay(2), nNam = congNgay(5), nBc = congNgay(3);
    const docsLH = [
      vb(1, { hanXL: nQua, trichYeu: 'Quá hạn' }),
      vb(2, { hanXL: nHomNay, trichYeu: 'Hôm nay' }),
      vb(3, { hanXL: nHai, trichYeu: 'Còn 2 ngày' }),
      vb(4, { hanXL: nNam, trichYeu: 'Còn 5 ngày' }),
      vb(5, { hanXL: nQua, trangThai: 'Đã xử lý', trichYeu: 'Xong 1' }),
      vb(6, { hanXL: nHomNay, trangThai: 'Lưu hồ sơ', trichYeu: 'Xong 2' }),
      vb(7, { hanXL: '', baoCao: [{ loai: 'bcThang', han: nBc, tre: true }, { loai: 'bcQuy', han: nNam, tre: false }] })
    ];
    const mapLH = LH.tinhSuKienNgay(docsLH);
    const layEv = (ngay, id) => (mapLH.get(ngay) || []).find(e => e.docId === id);
    const mucOk = layEv(nQua, 1)?.muc === 'do' && layEv(nHomNay, 2)?.muc === 'do' && layEv(nHai, 3)?.muc === 'vang' && layEv(nNam, 4)?.muc === 'xanh'
      && layEv(nQua, 5)?.daXong === true && layEv(nQua, 5)?.muc === 'xong'
      && layEv(nHomNay, 6)?.daXong === true && layEv(nHomNay, 6)?.muc === 'xong';
    kt('VbdLichHan.tinhSuKienNgay: gán đúng mức do/vang/xanh và daXong cho Đã xử lý/Lưu hồ sơ', mucOk, [layEv(nQua, 1), layEv(nHomNay, 2), layEv(nHai, 3), layEv(nNam, 4), layEv(nQua, 5), layEv(nHomNay, 6)]);
    const evBc1 = layEv(nBc, 7), evBc2 = layEv(nNam, 7);
    kt('VbdLichHan.tinhSuKienNgay: gom baoCao[].han đúng ngày, loai=baoCao, muc theo tre', evBc1?.loai === 'baoCao' && evBc1?.muc === 'do' && evBc1?.tre === true && evBc1?.nhanBc === 'bcThang' && evBc2?.loai === 'baoCao' && evBc2?.muc === 'vang' && evBc2?.tre === false, [evBc1, evBc2]);
    // Kiểm tra render: tuần bắt đầu Thứ Hai, giới hạn 4 thẻ + "+N văn bản nữa", chống XSS, bấm gọi onChon
    const boxLH = document.createElement('div'); document.body.append(boxLH);
    const docsNhieu = [1, 2, 3, 4, 5, 6].map(i => vb(10 + i, { hanXL: '2026-12-28', trichYeu: i === 1 ? '<img src=x onerror=alert(1)>' : 'VB ' + i }));
    let chonId = 0;
    LH.render(boxLH, docsNhieu, { cheDo: 'tuan', moc: new Date(2026, 11, 30), onChon: id => { chonId = id; }, onDoi: () => {} });
    const tieuDeTuan = boxLH.textContent;
    const thuDau = [...boxLH.querySelectorAll('.lh-head > *')].map(e => e.textContent.trim()).join(',');
    const coThem = /\+2 văn bản nữa/.test(tieuDeTuan);
    const xssSach = !boxLH.querySelector('img[onerror]') && tieuDeTuan.includes('<img src=x onerror=alert(1)>');
    boxLH.querySelector('[data-doc="11"]')?.click();
    boxLH.querySelector('.lh-them')?.click();
    const sauBung = boxLH.querySelectorAll('[data-doc]').length;
    kt('VbdLichHan.render: tuần T2-CN, cắt 4 thẻ + bung đủ 6, chống XSS, bấm gọi onChon', thuDau === 'T2,T3,T4,T5,T6,T7,CN' && tieuDeTuan.includes('28/12/2026') && tieuDeTuan.includes('03/01/2027') && coThem && xssSach && chonId === 11 && sauBung === 6, { thuDau, coThem, xssSach, chonId, sauBung });
    boxLH.remove();
  }
  // Kiểm tra lọc #fGhim và #fTrinhToi trong filtered()
  names = [{ fullname: 'LĐ 1', username: 'ld1', role: 'lanhdao' }, { fullname: 'LĐ 2', username: 'ld2', role: 'lanhdao' }];
  me = { username: 'ld1', fullname: 'LĐ 1', role: 'lanhdao' };
  data = [
    vb(1, { trinhLuc: '2026-05-01 08:00:00', trinhCho: 'ld1' }),
    vb(2, { trinhLuc: '2026-05-01 08:00:00', trinhCho: 'ld2' }),
    vb(3, { trinhLuc: '2026-05-01 08:00:00', trinhCho: '' }),
    vb(4, { trinhLuc: '2026-05-01 08:00:00', trinhCho: 'ld1', ykLuc: '2026-05-01 09:00:00' })
  ];
  loc(); ghimIds = new Set([2, 4]);
  $('#fGhim').checked = true; const kqGhim = filtered().map(r => r.id);
  $('#fGhim').checked = false; const kqBoGhim = filtered().map(r => r.id);
  kt('Lọc #fGhim: tích chỉ hiện văn bản đã ghim, bỏ tích hiện tất cả', bang(kqGhim, [2, 4]) && kqBoGhim.length === 4, { kqGhim, kqBoGhim });
  $('#fTrinhToi').checked = true; const kqToi = filtered().map(r => r.id);
  $('#fTrinhToi').checked = false; const kqBoToi = filtered().map(r => r.id);
  kt('Lọc #fTrinhToi: tích chỉ hiện văn bản chờ ý kiến trình đích danh tôi', bang(kqToi, [1]) && kqBoToi.length === 4, { kqToi, kqBoToi });
  ghimIds = new Set(); me = vaiTruoc;
  // Kiểm tra cấu trúc HTML của www/index.html
  const docIdx = new DOMParser().parseFromString(INDEX_HTML, 'text/html');
  const soCot = docIdx.querySelectorAll('#docTable thead th').length;
  const coNutCheDo = !!docIdx.querySelector('#btnCheDoSo') && !!docIdx.querySelector('#btnCheDoLich');
  const coKhungDot1 = !!docIdx.querySelector('#lichHanWrap') && !!docIdx.querySelector('#trinhChoWrap') && !!docIdx.querySelector('#fTrinhCho') && !!docIdx.querySelector('#fGhim') && !!docIdx.querySelector('#fTrinhToi');
  const vtLichJs = INDEX_HTML.indexOf('/assets/lich-han.js'), vtScriptCuoi = INDEX_HTML.lastIndexOf('<script>');
  kt('Trang chính Đợt 1: giữ nguyên 13 cột #docTable, đủ khung mới, lich-han.js nạp trước <script> chính', soCot === 13 && coNutCheDo && coKhungDot1 && vtLichJs > 0 && vtLichJs < vtScriptCuoi, { soCot, coNutCheDo, coKhungDot1, vtLichJs, vtScriptCuoi });
  // Kiểm tra openView: cập nhật viewBackStack sau await (lỗi tải không làm hỏng stack / curViewId)
  const maOpenView = INDEX_HTML.slice(INDEX_HTML.indexOf('async function openView('), INDEX_HTML.indexOf('// Đơn vị/người xử lý:', INDEX_HTML.indexOf('async function openView(')));
  const testView = new Function('api', 'loadNames', 'toast', 'me', 'LABELS', 'WIDE', 'TWO', 'BAO_CAO', 'NHAC', 'deadlineInfo', 'choYK', 'laBaoCao', 'badgeTT', 'badgeHan', 'veGiaHan', 'veXuLy', 'done', 'chuaGiao', 'chuNhac', 'fmt', 'fmtStamp', 'fmtTime', 'size', 'esc', 'iconHtml', 'iconLbl', 'ganYKien', 'capNhatNutGhim', 'choDuyet', 'laVanThu', 'coLanhDao', 'dsLanhDao', 'boDau', 'chuTim', 'data', 'ganXemThem', 'document', '$',
    'let viewBackStack = [], curViewId = 10, viewSeq = 0;' + maOpenView + ';return { openView, st: () => ({ curViewId, stack: [...viewBackStack] }), setSt: (id, arr) => { curViewId = id; viewBackStack = [...arr]; } };');
  const dView = document.createElement('div'); dView.innerHTML = '<dialog id="dlgView"><div id="viewBody"></div><button id="viewPhieu"></button><button id="viewTrinh"></button><button id="viewEdit"></button><button id="viewDel"></button><button id="viewGhim"></button></dialog>';
  document.body.append(dView);
  let failId = 20, failStatus = 404;
  const tv = testView(async (m, u) => { if (u === '/api/docs/' + failId) throw Object.assign(new Error(String(failStatus)), { status: failStatus }); const id = +u.split('/').pop(); return { id, soDen: id, nam: 2026, lienKet: [], files: [] }; },
    async () => [], () => {}, { role: 'vanthu', username: 'vt', fullname: 'Văn Thư' }, {}, [], [], [], {}, () => null, () => false, () => false, () => '', () => '', () => '', () => '', () => false, () => false, () => '', () => '', () => '', () => '', () => '', esc, () => '', () => '', () => {}, () => {}, () => null, () => true, () => false, () => [], boDau, () => '', [], () => {}, dView, s => dView.querySelector(s));
  const okFailLink = await tv.openView(20, { fromLink: true });
  const stSauLoiLink = tv.st();
  tv.setSt(10, [5]);
  const okFailReset = await tv.openView(20);
  const stSauLoiReset = tv.st();
  failId = 0;
  const okLink = await tv.openView(20, { fromLink: true });
  const stSauLink = tv.st();
  failId = 10; failStatus = 500;
  dView.querySelector('#btnViewBack')?.click();
  await new Promise(r => setTimeout(r, 20));
  const stSauBack500 = tv.st();
  failId = 10; failStatus = 404;
  dView.querySelector('#btnViewBack')?.click();
  await new Promise(r => setTimeout(r, 20));
  const stSauBack404 = tv.st();
  const conNutSau404 = !!dView.querySelector('#btnViewBack');
  failId = 0;
  dView.querySelector('#btnViewBack')?.click();
  await new Promise(r => setTimeout(r, 20));
  const stSauBackHet = tv.st();
  const conNutSauHet = !!dView.querySelector('#btnViewBack');
  dView.remove();
  kt('openView: lỗi tải không đẩy/xóa stack; nút Quay lại giữ khi 500, pop mục hỏng khi 404 và ẩn khi hết stack',
    okFailLink === false && stSauLoiLink.curViewId === 10 && bang(stSauLoiLink.stack, [])
    && okFailReset === false && stSauLoiReset.curViewId === 10 && bang(stSauLoiReset.stack, [5])
    && okLink === true && stSauLink.curViewId === 20 && bang(stSauLink.stack, [5, 10])
    && stSauBack500.curViewId === 20 && bang(stSauBack500.stack, [5, 10])
    && stSauBack404.curViewId === 20 && bang(stSauBack404.stack, [5]) && conNutSau404 === true
    && stSauBackHet.curViewId === 5 && bang(stSauBackHet.stack, []) && conNutSauHet === false,
    { okFailLink, stSauLoiLink, okFailReset, stSauLoiReset, okLink, stSauLink, stSauBack500, stSauBack404, conNutSau404, stSauBackHet, conNutSauHet });

  // --- Hồi quy QA Wave B: H2, H4, L5 ---
  const locKhung = p => { const fr = { src: '' }; new Function('dau', 'location', 'fr', MA_LOC_KHUNG)(p, { origin: 'http://localhost:8080' }, fr); return fr.src; };
  kt('H2: /khung/ chặn URL mã hóa /%6bhung/, /khung%2f, /%256bhung/, lỗi giải mã; cho qua đường dẫn thường',
    bang(['/%6bhung/', '/khung%2f', '/%256bhung/', '/%E0%A4%A', '/huong-dan/?a=b'].map(locKhung),
      ['/', '/', '/', '/', 'http://localhost:8080/huong-dan/?a=b']),
    ['/%6bhung/', '/khung%2f', '/%256bhung/', '/%E0%A4%A', '/huong-dan/?a=b'].map(locKhung));

  const errRowMax = await nem(() => xlsx({ 'xl/worksheets/sheet1.xml': '<worksheet ' + SO + '><sheetData><row r="99999999"><c r="A1"><v>1</v></c></row></sheetData></worksheet>' }));
  const errBadRef = await nem(() => xlsx({ 'xl/worksheets/sheet1.xml': '<worksheet ' + SO + '><sheetData><row r="1"><c r="a1"><v>1</v></c></row></sheetData></worksheet>' }));
  const errBadRef2 = await nem(() => xlsx({ 'xl/worksheets/sheet1.xml': '<worksheet ' + SO + '><sheetData><row r="1"><c r="AAAA1"><v>1</v></c></row></sheetData></worksheet>' }));
  const badZip = new Uint8Array(64), bdv = new DataView(badZip.buffer);
  bdv.setUint32(64 - 22, 0x06054b50, true);
  bdv.setUint16(64 - 22 + 10, 1, true);
  bdv.setUint32(64 - 22 + 16, 0, true);
  bdv.setUint32(0, 0x02014b50, true);
  bdv.setUint16(28, 999, true);
  const errZipOob = await nem(() => giaiNenXlsx(badZip.buffer));
  kt('H4: docTrangTinh chặn row=99999999 & ref sai; giaiNenXlsx chặn ZIP lệch biên',
    /50\.000/.test(errRowMax) && /không hợp lệ/.test(errBadRef) && /không hợp lệ/.test(errBadRef2) && /không hợp lệ/.test(errZipOob),
    { errRowMax, errBadRef, errBadRef2, errZipOob });

  const dLoiHan = dong('88/CV', 'Sở X', 'Hạn trước ngày BH', '10/05/2026');
  dLoiHan[dau.indexOf('Hạn xử lý')] = '09/05/2026';
  data = [];
  const pLoiHan = phanTichNhap([dau, dLoiHan])[0];
  const mapL5 = LH ? LH.tinhSuKienNgay([
    vb(10, { hanXL: '2026-02-31' }),
    vb(5, { nam: 2026, hanXL: '2026-06-01' }),
    vb(99, { nam: 2025, hanXL: '2026-06-01' }),
    vb(2, { nam: 2026, hanXL: '2026-06-01' })
  ]) : new Map();
  const sortL5 = (mapL5.get('2026-06-01') || []).map(x => x.nam + '/' + x.soDen);
  const xeSur = xe('a'.repeat(32766) + '\uD83D\uDE00');
  kt('L5: ngayNhap neo $, phanTichNhap chặn hanXL<ngayVB, lich-han bỏ 2026-02-31 & xếp nam->soDen, xe() không cắt đôi surrogate',
    ngayNhap('2026-12-05abc') === null
    && pLoiHan.loi.some(x => /trước Ngày ban hành/.test(x))
    && !mapL5.has('2026-02-31')
    && bang(sortL5, ['2025/99', '2026/2', '2026/5'])
    && xeSur.length === 32766,
    { nn: ngayNhap('2026-12-05abc'), pLoi: pLoiHan.loi, has0231: mapL5.has('2026-02-31'), sortL5, xeLen: xeSur.length });

  // --- Đợt 2A: Chọn nhiều, Thao tác hàng loạt & Bàn giao công việc ---
  const mucBG = MENU_KHAC.find(m => m[0] === 'bangiao');
  const quyenBG = ['admin', 'vanthu', 'lanhdao', 'canbo'].map(v => !!mucBG && DUOC_THAY(mucBG, v));
  kt('Menu Khác Đợt 2A: "Bàn giao công việc" mức 3 hiện với admin/vanthu/lanhdao, ẩn với canbo',
    !!mucBG && mucBG[1] === 'Bàn giao công việc' && mucBG[4] === 3 && bang(quyenBG, [true, true, true, false]),
    { mucBG, quyenBG });
  const bgTrongKhung = /TRONG_KHUNG|#dlgBanGiao/.test(KHUNG_DLG) && (KHUNG_DLG.match(/#dlgBanGiao/g) || []).length >= 2;
  kt('Khung ngoài Đợt 2A: #dlgBanGiao nằm trong TRONG_KHUNG và MENU_KHAC_DLG', bgTrongKhung, KHUNG_DLG);
  const coKhungDot2 = !!docIdx.querySelector('#btnChonNhieu') && !!docIdx.querySelector('#barHangLoat')
    && !!docIdx.querySelector('#dlgHangLoat') && !!docIdx.querySelector('#dlgBanGiao')
    && !!docIdx.querySelector('#bgTu') && !!docIdx.querySelector('#bgSang') && !!docIdx.querySelector('#bgGhiChu')
    && !!docIdx.querySelector('#pfLockHint');
  const coChonNhieuIds = /chonNhieuIds/.test(INDEX_HTML);
  const coBgSeq = /let\s+bgSeq\s*=/.test(INDEX_HTML) && /\+\+bgSeq/.test(INDEX_HTML) && /seq\s*!==\s*bgSeq/.test(INDEX_HTML);
  kt('Trang chính Đợt 2A: giữ 13 cột #docTable, đủ khung #btnChonNhieu/#barHangLoat/#dlgHangLoat/#dlgBanGiao/#pfLockHint, có chonNhieuIds & bgSeq',
    soCot === 13 && coKhungDot2 && coChonNhieuIds && coBgSeq,
    { soCot, coKhungDot2, coChonNhieuIds, coBgSeq });
  const coHanhDongHL = ['giao', 'hoSo', 'luuHoSo', 'trinh'].every(h => docIdx.querySelector('#barHangLoat [data-hl="' + h + '"]'));
  kt('Thanh hành động nổi Đợt 2A: đủ nút giao/hoSo/luuHoSo/trinh và bỏ chọn',
    coHanhDongHL && !!docIdx.querySelector('#hlBoChon'),
    { coHanhDongHL, boChon: !!docIdx.querySelector('#hlBoChon') });
  const coFixV1 = /#docTable\.chon-nhieu tbody tr\.row-chon td/.test(CSS_CHUNG)
    && /dpTxt\.checkValidity\(\)/.test(INDEX_HTML)
    && /bgOpenSeq/.test(INDEX_HTML) && /seq\s*!==\s*bgOpenSeq/.test(INDEX_HTML);
  kt('Đợt 2A Fix Round 1: ưu tiên CSS dòng chọn trên nền cảnh báo hạn, kiểm tra .dp-text, guard bgOpenSeq', coFixV1, { coFixV1 });

  // --- Đợt 2B: Tổ công tác & In Phiếu bàn giao văn bản giấy ---
  const mucInBG = MENU_KHAC.find(m => m[0] === 'inbangiao');
  const quyenInBG = ['admin', 'vanthu', 'lanhdao', 'canbo'].map(v => !!mucInBG && DUOC_THAY(mucInBG, v));
  kt('Menu Khác Đợt 2B: "In phiếu bàn giao" mức 3 hiện với admin/vanthu/lanhdao, ẩn với canbo',
    !!mucInBG && mucInBG[1] === 'In phiếu bàn giao' && mucInBG[4] === 3 && bang(quyenInBG, [true, true, true, false]),
    { mucInBG, quyenInBG });
  const inbgTrongKhung = (KHUNG_DLG.match(/#dlgInBG/g) || []).length >= 2;
  kt('Khung ngoài Đợt 2B: #dlgInBG nằm trong NOI_HEP và MENU_KHAC_DLG', inbgTrongKhung, KHUNG_DLG);

  const dsTenTo = [
    { fullname: 'An 1', toCongTac: 'Tổ A', active: 1 },
    { fullname: 'An 2', toCongTac: 'Tổ A', active: 1 },
    { fullname: 'An 3', toCongTac: 'Tổ A', active: 1 },
    { fullname: 'Bình 1', toCongTac: 'Tổ B', active: 1 },
    { fullname: 'Cường Cũ', toCongTac: 'Tổ C', active: 0 },
    { fullname: 'Dũng', toCongTac: '', active: 1 }
  ];
  const dsDocsTo = [
    vb(1, { nguoiXL: 'An 1, An 2, An 3', trangThai: 'Đã xử lý', hanXL: '2026-05-10', ngayXong: '2026-05-09' }),
    vb(2, { nguoiXL: 'An 1, Bình 1', hanXL: '2020-01-01' }),
    vb(3, { nguoiXL: 'Cường Cũ', trangThai: 'Lưu hồ sơ', hanXL: '2026-05-10', ngayXong: '2026-05-12' }),
    vb(4, { nguoiXL: '' }),
    vb(5, { nguoiXL: 'Đơn vị ngoài' }),
    vb(6, { nguoiXL: 'Dũng', hanXL: '2026-05-10', ngayXong: '2026-05-08', trangThai: 'Đã xử lý' })
  ];
  const kqTo = typeof thongKeTheoTo === 'function' ? thongKeTheoTo(dsDocsTo, dsTenTo) : [];
  const rowTo = t => kqTo.find(x => x.to === t);
  const toOk = kqTo.length === 4
    && rowTo('Tổ A')?.tong === 2 && rowTo('Tổ A')?.xong === 1 && rowTo('Tổ A')?.dang === 1 && rowTo('Tổ A')?.dungHan === 1 && rowTo('Tổ A')?.quaHan === 1 && rowTo('Tổ A')?.tyLe === '100%'
    && rowTo('Tổ B')?.tong === 1 && rowTo('Tổ B')?.quaHan === 1 && rowTo('Tổ B')?.tyLe === '—'
    && rowTo('Tổ C')?.tong === 1 && rowTo('Tổ C')?.xong === 1 && rowTo('Tổ C')?.dungHan === 0 && rowTo('Tổ C')?.tyLe === '0%'
    && kqTo[kqTo.length - 1]?.to === 'Chưa phân tổ' && rowTo('Chưa phân tổ')?.tong === 3 && rowTo('Chưa phân tổ')?.xong === 1;
  kt('thongKeTheoTo: đếm không lặp trong cùng tổ, cộng cả hai tổ phối hợp, giữ user khóa, "Chưa phân tổ" cuối cùng', toOk, kqTo);

  const htmlPbg = typeof taoHtmlPhieuBanGiao === 'function'
    ? taoHtmlPhieuBanGiao([vb(7, { soKyHieu: '12/CV-UBND', ngayVB: '2026-05-01', coQuan: 'Sở Nội vụ', trichYeu: '<script>alert(1)<\/script> V/v kiểm tra', doKhan: 'Khẩn', doMat: 'Mật', soTo: '3 tờ', hanXL: '2026-05-20' })],
        { nguoiNhan: 'Tổ <script>x<\/script>', nguoiGiao: 'Văn Thư', coQuan: 'UBND Xã' })
    : '';
  const cot9 = ['STT', 'Số đến', 'Số, ký hiệu &amp; ngày VB', 'Cơ quan ban hành', 'Trích yếu', 'Độ khẩn / mật', 'Số tờ / bản', 'Hạn xử lý', 'Ký nhận'];
  const pbgOk = htmlPbg.includes('PHIẾU BÀN GIAO VĂN BẢN ĐẾN')
    && cot9.every(c => htmlPbg.includes(c) || htmlPbg.includes(c.replace('&amp;', '&')))
    && !htmlPbg.includes('<script>') && htmlPbg.includes('&lt;script&gt;alert(1)&lt;/script&gt;') && htmlPbg.includes('&lt;script&gt;x&lt;/script&gt;');
  kt('taoHtmlPhieuBanGiao: đủ 9 cột, tiêu đề phiếu, thoát XSS cho trichYeu và nguoiNhan', pbgOk, htmlPbg.slice(0, 300));

  // Kiểm tra lọc #fToCongTac trong filtered() (và an toàn khi phần tử vắng mặt)
  names = dsTenTo.filter(u => u.active);
  data = [vb(1, { nguoiXL: 'An 1' }), vb(2, { nguoiXL: 'Bình 1' }), vb(3, { nguoiXL: 'Dũng' })];
  loc();
  const ftNullSafe = filtered().length === 3;
  const fToEl = document.createElement('select');
  fToEl.id = 'fToCongTac';
  fToEl.innerHTML = '<option value="">Tất cả tổ công tác</option><option value="Tổ A">Tổ A</option><option value="Tổ B">Tổ B</option>';
  document.body.append(fToEl);
  fToEl.value = 'Tổ A';
  const locToA = filtered().map(r => r.id);
  fToEl.value = '';
  const locToAll = filtered().length;
  fToEl.remove();
  kt('Lọc #fToCongTac: lọc đúng văn bản theo tổ và an toàn khi thiếu phần tử', ftNullSafe && bang(locToA, [1]) && locToAll === 3, { ftNullSafe, locToA, locToAll });

  const coKhungDot2B = !!docIdx.querySelector('#fToCongTac') && !!docIdx.querySelector('#xlToChips')
    && !!docIdx.querySelector('#hlXlToChips') && !!docIdx.querySelector('#hlBtnInBG') && !!docIdx.querySelector('#dlgInBG');
  const coTkSeq = /let\s+tkSeq\s*=/.test(INDEX_HTML) && /\+\+tkSeq/.test(INDEX_HTML) && /seq\s*!==\s*tkSeq/.test(INDEX_HTML);
  kt('Trang chính Đợt 2B: giữ 13 cột #docTable, đủ khung #fToCongTac/#xlToChips/#hlXlToChips/#hlBtnInBG/#dlgInBG và tkSeq',
    soCot === 13 && coKhungDot2B && coTkSeq, { soCot, coKhungDot2B, coTkSeq });

  // --- Đợt 3: Tự điền PDF, Danh mục gợi ý & Bộ lọc lưu sẵn ---
  const mucDM = MENU_KHAC.find(m => m[0] === 'danhmuc');
  const quyenDM = ['admin', 'vanthu', 'lanhdao', 'canbo'].map(v => !!mucDM && DUOC_THAY(mucDM, v));
  kt('Menu Khác Đợt 3: "Danh mục gợi ý" mức 2 hiện với admin/vanthu, ẩn với lanhdao/canbo',
    !!mucDM && mucDM[1] === 'Danh mục gợi ý' && mucDM[4] === 2 && bang(quyenDM, [true, true, false, false]),
    { mucDM, quyenDM });
  const dmTrongKhung = (KHUNG_DLG.match(/#dlgDanhMuc/g) || []).length >= 2;
  kt('Khung ngoài Đợt 3: #dlgDanhMuc nằm trong NOI_HEP và MENU_KHAC_DLG', dmTrongKhung, KHUNG_DLG);

  const taoFrmPdf = () => {
    const f = document.createElement('form');
    f.innerHTML = '<input name="soKyHieu"><input name="ngayVB" type="date"><input name="loai"><input name="coQuan"><textarea name="trichYeu"></textarea>'
      + '<select name="doKhan"><option>Thường</option><option>Khẩn</option><option>Thượng khẩn</option><option>Hỏa tốc</option></select>'
      + '<select name="doMat"><option>Thường</option><option>Mật</option><option>Tối mật</option><option>Tuyệt mật</option></select>';
    return f;
  };
  let pdfOk = false, pdfDebug = null;
  if (typeof apDungGoiYPdf === 'function') {
    const fA = taoFrmPdf();
    const suKienA = [];
    ['ngayVB', 'doKhan', 'doMat'].forEach(k => fA.elements[k].addEventListener('change', () => suKienA.push(k)));
    const kqA = apDungGoiYPdf(fA, { soKyHieu: '123/QĐ-UBND', ngayVB: '2026-05-15', loai: 'Quyết định', coQuan: 'UBND tỉnh', trichYeu: 'Về việc phê duyệt', doKhan: 'Khẩn', doMat: 'Mật' });
    const aDung = kqA.length === 7
      && fA.elements.soKyHieu.value === '123/QĐ-UBND'
      && fA.elements.ngayVB.value === '2026-05-15'
      && fA.elements.loai.value === 'Quyết định'
      && fA.elements.coQuan.value === 'UBND tỉnh'
      && fA.elements.trichYeu.value === 'Về việc phê duyệt'
      && fA.elements.doKhan.value === 'Khẩn'
      && fA.elements.doMat.value === 'Mật'
      && ['ngayVB', 'doKhan', 'doMat'].every(k => suKienA.includes(k))
      && ['soKyHieu', 'ngayVB', 'loai', 'coQuan', 'trichYeu', 'doKhan', 'doMat'].every(k => fA.elements[k].classList.contains('pdf-goiy'));

    const fB = taoFrmPdf();
    fB.elements.soKyHieu.value = '99/CV-USER';
    fB.elements.trichYeu.value = 'Nội dung tự gõ';
    fB.elements.doKhan.value = 'Hỏa tốc';
    const kqB = apDungGoiYPdf(fB, { soKyHieu: '123/QĐ-UBND', ngayVB: '2026-05-15', loai: 'Công văn', coQuan: 'Sở Nội vụ', trichYeu: 'Gợi ý ghi đè', doKhan: 'Khẩn', doMat: 'Mật' });
    const bDung = bang(kqB.sort(), ['coQuan', 'doMat', 'loai', 'ngayVB'])
      && fB.elements.soKyHieu.value === '99/CV-USER' && !fB.elements.soKyHieu.classList.contains('pdf-goiy')
      && fB.elements.trichYeu.value === 'Nội dung tự gõ' && !fB.elements.trichYeu.classList.contains('pdf-goiy')
      && fB.elements.doKhan.value === 'Hỏa tốc' && !fB.elements.doKhan.classList.contains('pdf-goiy')
      && fB.elements.ngayVB.value === '2026-05-15' && fB.elements.loai.value === 'Công văn'
      && fB.elements.coQuan.value === 'Sở Nội vụ' && fB.elements.doMat.value === 'Mật';

    const fC = taoFrmPdf();
    const kqC = apDungGoiYPdf(fC, { doKhan: 'KhongCo', doMat: 'Thường' });
    const kqNull = apDungGoiYPdf(null, null);
    const cDung = kqC.length === 0 && fC.elements.doKhan.value === 'Thường' && kqNull.length === 0;
    pdfOk = aDung && bDung && cDung;
    pdfDebug = { aDung, bDung, cDung, kqA, kqB, kqC, suKienA };
  }
  kt('apDungGoiYPdf: điền đủ 7 mục trống, bắn sự kiện change, gắn .pdf-goiy, KHÔNG ghi đè dữ liệu người dùng đã gõ', pdfOk, pdfDebug);

  const coKhungDot3 = !!docIdx.querySelector('#dlgDanhMuc') && !!docIdx.querySelector('#dmCoQuan')
    && !!docIdx.querySelector('#dmNguoiKy') && !!docIdx.querySelector('#dmYKien')
    && !!docIdx.querySelector('#dsNguoiKy') && !!docIdx.querySelector('input[name="nguoiKy"][list="dsNguoiKy"]')
    && !!docIdx.querySelector('#ykMauChips') && !!docIdx.querySelector('#btnLuuBoLoc')
    && !!docIdx.querySelector('#boLocBar') && !!docIdx.querySelector('#dlgLuuBoLoc')
    && !!docIdx.querySelector('#blTen');
  const coGuardsDot3 = /\bpdfGoiYSeq\s*=\s*0/.test(INDEX_HTML) && /\+\+pdfGoiYSeq/.test(INDEX_HTML)
    && /\bdmSeq\s*=\s*0/.test(INDEX_HTML) && /\+\+dmSeq/.test(INDEX_HTML)
    && /\bblSeq\s*=\s*0/.test(INDEX_HTML) && /\+\+blSeq/.test(INDEX_HTML);
  kt('Trang chính Đợt 3: giữ 13 cột #docTable, đủ khung Danh mục gợi ý/Ý kiến mẫu/Bộ lọc lưu sẵn và pdfGoiYSeq/dmSeq/blSeq',
    soCot === 13 && coKhungDot3 && coGuardsDot3, { soCot, coKhungDot3, coGuardsDot3 });

  // --- Đợt 4.1: Sức khỏe dữ liệu & bộ lọc __chuaLuuHS ---
  const dNgay = n => { const d = new Date(); d.setDate(d.getDate() + n); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
  data = [
    vb(1, { trangThai: 'Đã xử lý', ngayXong: dNgay(-45), hoSo: '' }),
    vb(2, { trangThai: 'Đã xử lý', ngayXong: dNgay(-30), hoSo: '   ' }),
    vb(3, { trangThai: 'Đã xử lý', ngayXong: dNgay(-29), hoSo: '' }),
    vb(4, { trangThai: 'Đã xử lý', ngayXong: dNgay(-45), hoSo: 'HS-01' }),
    vb(5, { trangThai: 'Lưu hồ sơ', ngayXong: dNgay(-45), hoSo: '' }),
    vb(6, { trangThai: 'Đã xử lý', ngayXong: '', hoSo: '' }),
    vb(7, { trangThai: 'Đang xử lý', ngayXong: dNgay(-45), hoSo: '' }),
  ];
  loc('#fTT', '__chuaLuuHS');
  const kqChuaLuuHS = filtered().map(r => r.id);
  kt('Lọc #fTT=__chuaLuuHS: chỉ giữ VB Đã xử lý, ngayXong <= hôm nay - 30 ngày và hoSo trống',
    bang(kqChuaLuuHS, [1, 2]), kqChuaLuuHS);

  const coSkBox = !!docIdx.querySelector('#dlgBackup #skBox');
  const coOptionHS = !!docIdx.querySelector('#fTT option[value="__chuaLuuHS"]');
  const coSkSeq = /\bskSeq\s*=\s*0/.test(INDEX_HTML) && /\+\+skSeq/.test(INDEX_HTML) && /seq\s*!==\s*skSeq/.test(INDEX_HTML);
  const coCssSk = /\.sk-bar/.test(CSS_CHUNG) && /\.sk-tbl/.test(CSS_CHUNG);
  kt('Trang chính Đợt 4.1: có #skBox trong #dlgBackup, option __chuaLuuHS, skSeq, CSS .sk-bar/.sk-tbl và giữ 13 cột',
    soCot === 13 && coSkBox && coOptionHS && coSkSeq && coCssSk,
    { soCot, coSkBox, coOptionHS, coSkSeq, coCssSk });

  // --- Đợt 4.2: nút Ngắt nhắc việc máy trạm trong #dlgProfile ---
  const nutNgatTram = docIdx.querySelector('#dlgProfile .pf-acts #pfNgatTram');
  const coCssAnBatBuoc = /#dlgProfile\.bat-buoc\s+#pfNgatTram/.test(INDEX_HTML);
  const coAnHienNgat = /\$\('#pfNgatTram'\)\.hidden\s*=\s*!u\s*\|\|\s*!u\.id\s*\|\|\s*!!pfBatBuoc/.test(INDEX_HTML);
  const coGoiDeleteTram = /DELETE['"],\s*['"]\/api\/tram-nhac/.test(INDEX_HTML);
  kt('Trang chính Đợt 4.2: #pfNgatTram trong #dlgProfile (mặc định hidden, ẩn khi bat-buoc/!u.id), gọi DELETE /api/tram-nhac và giữ 13 cột',
    soCot === 13 && !!nutNgatTram && nutNgatTram.hasAttribute('hidden') && coCssAnBatBuoc && coAnHienNgat && coGoiDeleteTram,
    { soCot, coNut: !!nutNgatTram, macDinhAn: !!nutNgatTram && nutNgatTram.hasAttribute('hidden'), coCssAnBatBuoc, coAnHienNgat, coGoiDeleteTram });

  // --- Hồi quy QA sau 4 đợt (Gói 3) ---
  const cssBoGocOk = /\.chedo-seg \*,\.lh-seg \*,\.bl-chip \*,\.to-chip,\.yk-chip,\.pdf-goiy-btn/.test(CSS_CHUNG)
    && /\.chedo-seg button,\.lh-seg button,\.bl-apply,\.bl-del/.test(CSS_CHUNG)
    && /\.lh-them \.ico\{width:14px/.test(CSS_CHUNG)
    && /\.bl-del:hover\{[^}]*var\(--bad\)/.test(CSS_CHUNG);
  const uxFixesOk = !!docIdx.querySelector('#hlAnNote')
    && /matches\?\.\(':popover-open'\)\)\s*t\.hidePopover\(\)/.test(INDEX_HTML)
    && /#inbgTu', 'Từ ngày nhận'/.test(INDEX_HTML)
    && /overflow-wrap:anywhere/.test(INDEX_HTML)
    && /btn\.disabled = ds\.length >= 8/.test(INDEX_HTML)
    && /options\[el\.selectedIndex\]\?\.hidden/.test(INDEX_HTML)
    && /data-ct="\$\{i\}"/.test(INDEX_HTML);
  kt('Hồi quy QA Gói 3: CSS Bento/Dark chip & segment, #hlAnNote, toast :popover-open, kiểm tra ngày in phiếu BG, overflow-wrap bản in, nút Chủ trì hàng loạt',
    soCot === 13 && cssBoGocOk && uxFixesOk, { soCot, cssBoGocOk, uxFixesOk });

  // --- Hồi quy QA Vòng 2 (Gói B) ---
  const r2CssOk = /:root\[data-bento\] dialog:has\(\.isel-list,\.isel,\.dp,\.dp-pop,\.picker-box,input\[type=date\]\)\{[^}]*backdrop-filter:none/.test(CSS_CHUNG)
    && /width:clamp\(min\(769px,96vw\),96vw,1230px\)/.test(CSS_CHUNG)
    && /\.pdf-goiy-btn,\.pct,/.test(CSS_CHUNG);
  const r2JsOk = /await moTheoDiaChi\(\);/.test(INDEX_HTML)
    && /pdfGoiYSeq\+\+;\s*pdfDangDoc = false;/.test(INDEX_HTML)
    && /add\(tenNguoi\(inp\.value\)\)/.test(INDEX_HTML) && !/splitTen\(inp\.value\)\.map\(tenNguoi\)/.test(INDEX_HTML)
    && /capNhatBarHangLoat\(rows\)/.test(INDEX_HTML)
    && /:root\[data-mode=dark\] \.bk-canh-bao/.test(INDEX_HTML);
  const dsR2 = phanTichNhap([dau, (() => { const r = dong('200/CV', 'Sở R2', 'Khóa cột'); r[dau.indexOf('Đơn vị/người xử lý')] = 'Cán Bộ A'; r[dau.indexOf('Trạng thái')] = 'Đã xử lý'; return r; })(),
    (() => { const r = dong('201/CV', 'Sở R2', ''); r[dau.indexOf('STT')] = '999'; return r; })(),
    dong('202/CV', 'Sở R2', 'Hợp lệ sau dòng lỗi')]);
  const r2ExcelOk = dsR2[0].v.nguoiXL === '' && dsR2[0].v.trangThai === 'Chờ xử lý' && dsR2[2].v.soDen < 999;
  const hEmptyNum = await docTrangTinh(new Map([['xl/worksheets/sheet1.xml', '<worksheet ' + SO + '><sheetData><row r="1"><c r="A1"><v></v></c></row></sheetData></worksheet>']]));
  const r2EmptyNumOk = hEmptyNum[0][0] === '';
  kt('Hồi quy QA Vòng 2 (Gói B): Bento dialog backdrop-filter, pdfDangDoc reset, await moTheoDiaChi, hlPicker tenNguoi, Excel cột khóa/dòng lỗi/ô rỗng',
    soCot === 13 && r2CssOk && r2JsOk && r2ExcelOk && r2EmptyNumOk,
    { soCot, r2CssOk, r2JsOk, r2ExcelOk, r2EmptyNumOk });

  // --- Hồi quy QA Vòng 3 (Gói 3C) ---
  const r3SoBanOk = soBan('2.0.10') > soBan('2.0.9') && soBan('2.10.0') > soBan('2.2.0') && soBan('1.2.0') > soBan('1.0.10');
  const dsR3Dup = phanTichNhap([dau,
    (() => { const r = dong('300/CV', 'Sở R3', ''); r[dau.indexOf('STT')] = '888'; return r; })(),
    (() => { const r = dong('301/CV', 'Sở R3', 'Hợp lệ cùng STT 888'); r[dau.indexOf('STT')] = '888'; return r; })()]);
  const r3ExcelDupOk = dsR3Dup[0].loi.length > 0 && dsR3Dup[1].loi.length === 0;
  const r3TkDup = phanTichNhapTk([['Tên đăng nhập', 'Họ tên', 'Vai trò', 'Tổ công tác'],
    ['sai ten', 'Nguyễn R3 Trùng', 'canbo', ''],
    ['ab_nguyend_1', 'Nguyễn R3 Trùng', 'canbo', '']], []);
  const r3TkDupOk = r3TkDup[0].loi.length > 0 && r3TkDup[1].loi.length === 0;
  const r3UiOk = /const dongIsel = /.test(INDEX_HTML)
    && /scrollIntoView\(\{ block: 'nearest' \}\)/.test(INDEX_HTML)
    && /#dlgTR/.test(KHUNG_DLG);
  kt('Hồi quy QA Vòng 3 (Gói 3C): soBan >= 10, hlPicker không lồng mảng, trongTep bỏ qua dòng lỗi, iconSelect/scrollIntoView/#dlgTR',
    r3SoBanOk && r3ExcelDupOk && r3TkDupOk && r3UiOk,
    { r3SoBanOk, r3ExcelDupOk, r3TkDupOk, r3UiOk });
}
chay().catch(e => kq.push([false, 'LỖI CHẠY: ' + e.stack])).then(() => { const p = document.createElement('pre'); p.id = 'kq'; p.textContent = JSON.stringify(kq); document.body.append(p); });
`;
const trang = `<!doctype html><html><head><meta charset="utf-8"></head><body>
<input id="q"><select id="fYear"></select><select id="fLoai"></select><select id="fTT"><option value=""></option><option value="__chuaLuuHS"></option></select><datalist id="dsCoQuan"></datalist>
<select id="fKhan"><option value=""></option><option>Thường</option><option>Khẩn</option><option>Thượng khẩn</option><option>Hỏa tốc</option></select>
<div id="oYk"></div><input id="fFrom"><input id="fTo"><input type="checkbox" id="fMine"><input type="checkbox" id="fGhim"><input type="checkbox" id="fTrinhToi"><input type="date" id="oNgay">
<form id="frm">${(html.match(/<select name="(?:hinhThuc|doMat|doKhan|trangThai)">.*?<\/select>/g) || []).join('')}<input type="hidden" name="nguoiXL"></form><dialog id="dlgForm"><button id="frmSave"></button><b id="frmTitle"></b><b id="frmNhap"></b><b id="frmNote"></b><b id="matNote"></b></dialog><datalist id="dsHoSo"></datalist><dialog id="dlgKhac"></dialog><dialog id="dlgPw"></dialog><table id="docTable"><thead></thead></table>
<script>${lichHanJs}</script>
<script>const HD = ${chuoiJs(hdNoiDung)}, INDEX_HTML = ${chuoiJs(html)}, CSS_CHUNG = ${chuoiJs(cssChung)}, MENU_KHAC = ${menuKhac}, CONG_CU = ${congCu}, DUOC_THAY = ${duocThay}, KHUNG_DLG = ${chuoiJs(maKhungDlg)};
${hdLoc}
const ROI_FORM = new Function('cuaSoCon', ${chuoiJs(maRoiForm)} + ';return roiForm')(() => window);
const MA_LOC_KHUNG = ${chuoiJs(maLocKhung)};
const O_TIP = ${chuoiJs(oTip)}, LIEN_HE = new Function('esc', ${chuoiJs(maLienHe)} + ';return value')(s => s);
const MA_MD = ${chuoiJs(maMacDinh)}, MA_LUU = ${chuoiJs(maLuu)}, MA_LOAI = ${chuoiJs(lay('loaiCombo'))}, MA_HS = ${chuoiJs(['reload', 'gomHoSo', 'veHoSo'].map(lay).join('\n'))},
  TRANG_O = ${chuoiJs(trangO)}, MA_GIAN = ${chuoiJs(maGian)}, MA_KIEM = ${chuoiJs(lay('kiemBanMoi'))}, MA_MO = ${chuoiJs(lay('moTheoDiaChi'))};${thu.replace('async function chay(){', () => [...new Set(HAM)].map(lay).join('\n') + '\n' + ma.match(/^window\.addEventListener\('beforeunload'.*$/m)[0] + '\nasync function chay(){')}</script></body></html>`;

const tam = fs.mkdtempSync(path.join(os.tmpdir(), 'vbd-giao-dien-')), tep = path.join(tam, 'thu.html');
let loi = 0;
try {
  fs.writeFileSync(tep, trang);
  const edge = [process.env['ProgramFiles(x86)'], process.env.ProgramFiles].map(p => path.join(p || '', 'Microsoft/Edge/Application/msedge.exe')).find(p => fs.existsSync(p));
  if (!edge) throw new Error('Không tìm thấy Microsoft Edge');
  const r = spawnSync(edge, ['--headless=new', '--disable-gpu', '--no-first-run', '--enable-logging=stderr', '--user-data-dir=' + path.join(tam, 'ho-so'), '--virtual-time-budget=8000', '--dump-dom', 'file:///' + tep.replace(/\\/g, '/')],
    { encoding: 'utf8', timeout: 60000, maxBuffer: 1 << 28 });
  const m = (r.stdout || '').match(/<pre id="kq">([\s\S]*?)<\/pre>/);
  if (!m) throw new Error('Trang thử không chạy được (lỗi cú pháp hoặc thiếu hàm):\n' + (r.stderr || '').split('\n').filter(l => /CONSOLE/.test(l)).join('\n'));
  const kq = JSON.parse(m[1].replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, '\u00a0').replace(/&amp;/g, '&'));
  // Danh sách tệp cấm ở giao diện phải giống máy chủ
  const duoi = (nguon, mau) => (fs.readFileSync(path.join(__dirname, '..', '..', nguon), 'utf8').match(mau) || ['', ''])[1].match(/[a-z0-9]+/g).sort().join(' ');
  const dGd = duoi('www/index.html', /DUOI_CAM = \/\\\.\(([^)]*)\)/), dMc = duoi('src/Server.cs', /DUOI_CAM = \{([^}]*)\}/);
  kq.push([dGd === dMc && dGd.includes('exe'), 'Danh sách tệp cấm ở giao diện giống máy chủ' + (dGd === dMc ? '' : ' -> ' + dGd + ' | ' + dMc)]);
  for (const [dung, ten] of kq) { console.log((dung ? '  ĐẠT  ' : '  SAI  ') + ten.slice(0, 400)); if (!dung) loi++; }
  console.log(loi ? `\nCÓ ${loi} MỤC SAI` : `\nTẤT CẢ ĐẠT (${kq.length} mục)`);
} catch (e) { console.log('  SAI  ' + e.message); loi = 1; }
finally { try { fs.rmSync(tam, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 }); } catch {} }
process.exit(loi ? 1 : 0);
