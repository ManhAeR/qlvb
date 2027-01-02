let tep = null, z = null, so = null;
const BO_LK = /^(pivotTable|threadedComment|slicer|timeline|queryTable|customXml)/i;   // phần dựa vào dữ liệu chung của cả sổ

// Công thức / tên vùng có dựa vào thứ không còn trong tệp tách ra: trang tính khác, tệp khác, tên vùng đã bỏ
function dungNgoai(s, ten, tenBo) {
  const x = String(s || '').replace(/"(?:[^"]|"")*"/g, '');
  if (/\[[^\]]+\](?:[^!(),+\-*/&=<>^{};:"]|'')*!/.test(x)) return true;
  for (const m of x.matchAll(/'((?:[^']|'')+)'!|([^\s'!(),+\-*/&=<>^{};:"]+)!/g)) if ((m[1] ? m[1].replace(/''/g, "'") : m[2]).toLowerCase() !== ten.toLowerCase()) return true;
  return tenBo.size > 0 && (x.match(/[\p{L}_\\][\p{L}\p{N}_.\\]*/gu) || []).some(t => tenBo.has(t.toLowerCase()));
}
// Tệp .xlsx chỉ có trang tính thứ k: chép đúng các phần mà trang đó dùng tới
async function tach(k) {
  const t = so.trang[k], ra = new JSZip(), da = new Set();
  const fCt = z.file('[Content_Types].xml'), fWb = z.file(so.duong), fTr = z.file(t.duong);
  if (!fCt || !fWb || !fTr) throw new Error(tep.name + ': tệp Excel thiếu phần cấu trúc bắt buộc');
  const ct = xmlAnToan(await fCt.async('string'), tep.name);
  const wb = xmlAnToan(await fWb.async('string'), tep.name), tenBo = new Set(), thuTu = the(so.d, 'sheet').indexOf(t.the);
  [...wb.documentElement.children].forEach(e => { if (!['workbookPr', 'sheets', 'definedNames'].includes(e.localName)) e.remove(); });
  the(wb, 'sheet').forEach((s, i) => { if (i === thuTu) s.removeAttribute('state'); else s.remove(); });
  let doi = true;
  while (doi) {
    doi = false;
    the(wb, 'definedName').forEach(n => {
      const o = n.getAttribute('localSheetId');
      if (o !== null && +o !== thuTu) { n.remove(); doi = true; return; }
      if (dungNgoai(n.textContent, t.ten, tenBo)) { tenBo.add(n.getAttribute('name').toLowerCase()); n.remove(); doi = true; return; }
    });
  }
  the(wb, 'definedName').forEach(n => { if (n.getAttribute('localSheetId') !== null) n.setAttribute('localSheetId', '0'); });
  the(wb, 'definedNames').forEach(d => { if (!d.children.length) d.remove(); });

  const tr = xmlAnToan(await fTr.async('string'), tep.name), ngoai = s => dungNgoai(s, t.ten, tenBo), chung = new Set();
  the(tr, 'f').forEach(f => { if (f.getAttribute('t') === 'shared' && ngoai(f.textContent)) chung.add(f.getAttribute('si')); });
  the(tr, 'f').forEach(f => { if (ngoai(f.textContent) || (f.getAttribute('t') === 'shared' && chung.has(f.getAttribute('si')))) f.remove(); });
  [['dataValidations', 'dataValidation'], ['', 'conditionalFormatting']].forEach(([cha, con]) => {
    the(tr, con).forEach(e => { if ([...the(e, 'formula'), ...the(e, 'formula1'), ...the(e, 'formula2')].some(f => ngoai(f.textContent))) e.remove(); });
    if (cha) the(tr, cha).forEach(e => { if (e.children.length) e.setAttribute('count', e.children.length); else e.remove(); });
  });
  const lkTrang = await lienKet(z, t.duong);
  [...tr.documentElement.children].filter(e => e.localName === 'extLst').forEach(e => { if (lkTrang.some(l => /^(slicer|timeline)/i.test(l.loai)) || the(e, 'f').some(f => ngoai(f.textContent))) e.remove(); });

  // Bảng chữ dùng chung chứa chữ của cả sổ: xóa trắng chữ trang này không dùng, giữ nguyên thứ tự
  const dung = new Set(the(tr, 'c').filter(c => c.getAttribute('t') === 's').map(c => +the(c, 'v')[0]?.textContent)), sua = { [so.duong]: vietXml(wb), [t.duong]: vietXml(tr) };
  const lkSo = so.lk.filter(l => l.dich === t.duong || ['styles', 'theme', 'sharedStrings'].includes(l.loai)), ss = lkSo.find(l => l.loai === 'sharedStrings');
  if (ss && z.file(ss.dich)) { const d = (so.chu = so.chu || xmlAnToan(await z.file(ss.dich).async('string'), tep.name)).cloneNode(true); the(d, 'si').forEach((s, i) => { if (!dung.has(i)) s.replaceChildren(d.createElementNS(XL_NS, 't')); }); sua[ss.dich] = vietXml(d); }

  async function chep(p, lk) {
    if (da.has(p) || !z.file(p)) return;
    da.add(p); let nd = sua[p] ?? await z.file(p).async('uint8array');
    if (/\/tables\/[^/]+\.xml$/.test(p)) nd = (await z.file(p).async('string')).replace(/ (tableType|queryTableFieldId)="[^"]*"/g, '');
    ra.file(p, nd);
    if (lk.length && z.file(tepLk(p))) {
      const d = xmlAnToan(await z.file(tepLk(p)).async('string'), tep.name); the(d, 'Relationship').forEach(r => { if (!lk.some(l => l.id === r.getAttribute('Id'))) r.remove(); }); ra.file(tepLk(p), vietXml(d));
    }
    for (const l of lk) if (!l.ngoai) await chep(l.dich, (await lienKet(z, l.dich)).filter(l => !BO_LK.test(l.loai)));
  }
  // (trang tính chép trước: phần nào trang không dùng thì không vào tệp mới)
  await chep(t.duong, lkTrang.filter(l => !BO_LK.test(l.loai))); await chep(so.duong, lkSo);
  ra.file('_rels/.rels', `${XML_DAU}<Relationships xmlns="${LK_NS}"><Relationship Id="rId1" Type="${LOAI_LK}/officeDocument" Target="${so.duong}"/></Relationships>`);
  the(ct, 'Override').forEach(o => { const p = giaiMaDuong(o.getAttribute('PartName').slice(1)); if (p === so.duong) o.setAttribute('ContentType', XL_CT + 'sheet.main+xml'); else if (!da.has(p)) o.remove(); });
  ra.file('[Content_Types].xml', vietXml(ct));
  return [`${tenAnToan(boDuoi(tep.name))} - ${tenAnToan(t.ten)}.xlsx`, await luuXlsx(ra)];
}
function ve() {
  const ds = so ? so.trang : [];
  veDs(ds, (t, i) => dongTep(t.ten, t.an ? 'đang ẩn trong tệp gốc' : '', i, nutDong(i, 'download', 'Tải trang tính này')));
}
$('#ds').onclick = e => { const b = e.target.closest('button'); if (b) dangLam(b, '…', async () => taiVe(...(await tach(+b.dataset.v)).reverse())); };
$('#lam').onclick = () => dangLam($('#lam'), 'Đang tách…', async chu => {
  const ra = [];
  for (let k = 0; k < so.trang.length; k++) { chu(`Đang tách trang tính ${k + 1}/${so.trang.length}…`); ra.push(await tach(k)); }
  await taiNhieu(ra, tenAnToan(boDuoi(tep.name)) + ' - tách sheet.zip');
});
motTep(t => { ({ tep, z, so } = t || { tep: null, z: null, so: null }); ve(); }, async f => ({ tep: f, ...await moXlsx(f) }), /\.(xlsx|xlsm|xls)$/i);
