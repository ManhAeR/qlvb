const o = [$('#a'), $('#b')], luotO = [0, 0];
let hen = 0;

function so() {
  if (!o.every(x => x.value.trim())) return boKetQua();
  try { baoLoi(''); soSanh(...o.map(x => x.value.split('\n'))); } catch (e) { boKetQua(); baoLoi(e.message); }
}
o.forEach((x, idx) => x.oninput = () => { luotO[idx]++; clearTimeout(hen); hen = setTimeout(so, 400); });
async function docTep(f) {
  if (/\.txt$/i.test(f.name)) return giaiMa(await f.arrayBuffer());
  try {
    const zip = await JSZip.loadAsync(f);
    let duong = 'word/document.xml';
    const relsTep = zip.file('_rels/.rels');
    if (relsTep) {
      const rd = xml(await relsTep.async('string'));
      const rel = the(rd, 'Relationship').find(r => /officeDocument/i.test(r.getAttribute('Type') || ''));
      const tgt = rel && (rel.getAttribute('Target') || '').replace(/^\/+/, '');
      if (tgt && zip.file(tgt)) duong = tgt;
    }
    const tepXml = zip.file(duong);
    if (!tepXml) throw new Error('Thiếu nội dung tài liệu');
    const d = xml(await tepXml.async('string'));
    if (d.querySelector('parsererror')) throw new Error('XML hỏng');
    // chữ đã xóa ở chế độ theo dõi sửa đổi nằm trong thẻ delText nên không lấy; bỏ qua nhánh mc:Fallback và thẻ lồng trong w:p con (tránh lặp chữ hộp văn bản)
    const trongFallback = el => { for (let p = el; p && p.nodeType === 1; p = p.parentNode) if (p.localName === 'Fallback') return true; return false; };
    const thuocDoan = (el, p) => { for (let n = el.parentNode; n && n !== p; n = n.parentNode) if (n.localName === 'p' || n.localName === 'Fallback') return false; return true; };
    return the(d, 'p').filter(p => !trongFallback(p)).map(p =>
      the(p, '*').filter(e => thuocDoan(e, p)).map(e => e.localName === 't' ? e.textContent : e.localName === 'tab' && e.parentNode.localName === 'r' ? '\t' : e.localName === 'br' ? '\n' : '').join('')
    ).join('\n');
  } catch (e) { console.warn(e); throw new Error(f.name + ': tệp hỏng hoặc không phải Word .docx'); }
}
vungTha(/\.(docx|txt)$/i, async (tep, i) => {
  const loi = []; let coDoi = false;
  for (const [j, f] of tep.entries()) {
    const idx = (i + j) % 2, l = ++luotO[idx];
    try {
      const nd = await docTep(f);
      if (l === luotO[idx]) { o[idx].value = nd; coDoi = true; }
    } catch (e) { if (l === luotO[idx]) loi.push(e.message); }
  }
  if (coDoi) so();
  if (loi.length) baoLoi(loi.join('\n'));
}, i => o[i].value.trim());
