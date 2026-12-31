const o = [$('#a'), $('#b')];
let hen = 0;

function so() {
  if (!o.every(x => x.value.trim())) return boKetQua();
  try { baoLoi(''); soSanh(...o.map(x => x.value.split('\n'))); } catch (e) { boKetQua(); baoLoi(e.message); }
}
o.forEach(x => x.oninput = () => { clearTimeout(hen); hen = setTimeout(so, 400); });
async function docTep(f) {
  if (/\.txt$/i.test(f.name)) return giaiMa(await f.arrayBuffer());
  try {
    const d = xml(await (await JSZip.loadAsync(f)).file('word/document.xml').async('string'));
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
  const loi = [];
  for (const [j, f] of tep.entries()) try { o[(i + j) % 2].value = await docTep(f); } catch (e) { loi.push(e.message); }
  so();
  if (loi.length) baoLoi(loi.join('\n'));
}, i => o[i].value.trim());
