let ds = [], xoaLuot = 0, hangDoi = Promise.resolve();   // tệp PDF đã đọc (docPdf); thả nhiều đợt liên tiếp xếp hàng nối tiếp, chỉ hủy khi Xóa hết
const chu = $('.cc-tha b'), CHU = chu.textContent;

function them(tep) {
  const l = xoaLuot;
  hangDoi = hangDoi.then(async () => {
    if (l !== xoaLuot) return;
    const loi = [];
    chu.textContent = 'Đang đọc tệp…';
    for (const f of tep) try {
      const x = await docPdf(f);
      if (l !== xoaLuot) return;
      ds.push(x);
    } catch (e) { console.warn(e); if (l !== xoaLuot) return; loi.push(e.message); }
    if (l !== xoaLuot) return;
    chu.textContent = CHU;
    if (loi.length) baoLoi('Không thêm được:\n' + loi.join('\n'));
    ve();
  });
  return hangDoi;
}
function ve() {
  veDs(ds, (x, i) => dongTep(x.ten, `${x.trang} trang · ${co(x.co)}${x.ky ? ' · có chữ ký số' : ''}`, i, nutXep(i, ds.length) + nutBo), true);
  $('#soTep').textContent = ds.length;
  $('#soTrang').textContent = ds.reduce((t, x) => t + x.trang, 0);
  if (ds.length < 2) $('#lam').disabled = true;
  $('#ten').placeholder = ds.length ? boDuoi(ds[0].ten) + ' - gộp' : 'Tự đặt theo tệp đầu tiên';
  baoKy(ds.some(x => x.ky));
}
danhSach($('#ds'), () => ds, ve);
$('#xoaHet').onclick = () => { xoaLuot++; ds = []; chu.textContent = CHU; $('#ten').value = ''; baoLoi(''); ve(); };
$('#lam').onclick = () => dangLam($('#lam'), 'Đang gộp…', async () => {
  const ra = await PDFLib.PDFDocument.create();
  for (const x of ds) (await ra.copyPages(x.doc, x.doc.getPageIndices())).forEach(p => ra.addPage(p));
  await luuPdf(ra, tenAnToan(($('#ten').value.trim() || $('#ten').placeholder).replace(/\.pdf$/i, '')) + '.pdf');
});
vungTha(/\.pdf$/i, them);
