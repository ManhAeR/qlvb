let tep = null, goc = null, vung = [], luot = 0;
const c = $('#c');

function ve() {
  c.width = goc.width; c.height = goc.height;
  const g = c.getContext('2d'); if (!g) return baoLoi('Trình duyệt không đủ bộ nhớ để hiển thị ảnh này.');
  g.drawImage(goc, 0, 0); g.fillStyle = '#000';
  // nới ra trọn điểm ảnh: không để lộ mép chữ
  for (const [x, y, w, h] of vung) { const a = Math.floor(x * c.width), b = Math.floor(y * c.height); g.fillRect(a, b, Math.ceil((x + w) * c.width) - a, Math.ceil((y + h) * c.height) - b); }
  $('#hoanTac').disabled = $('#xoaHet').disabled = !vung.length;
}
khoanhVung(c, v => { vung.push(v); ve(); });
$('#hoanTac').onclick = () => { vung.pop(); ve(); };
$('#xoaHet').onclick = () => { vung = []; ve(); };
$('#lam').onclick = () => dangLam($('#lam'), 'Đang tạo ảnh…', async () => {
  const png = /\.(png|gif|bmp|webp|avif)$/i.test(tep.name);
  taiVe(await thanhBlob(c, png ? 'image/png' : 'image/jpeg', .93), tenAnToan(boDuoi(tep.name)) + ' - đã che.' + (png ? 'png' : 'jpg'));
});
vungTha(DUOI_ANH, async ([f]) => {
  const l = ++luot;
  let b; try { b = await docAnh(f); } catch (e) { if (l === luot) baoLoi(e.message); return; }
  if (l !== luot) { b.close(); return; }
  if (b.width * b.height > 60e6 || b.width > 32767 || b.height > 32767) { b.close(); return baoLoi('Ảnh quá lớn (trên 60 triệu điểm ảnh hoặc cạnh vượt 32.767 px).'); }
  if (goc) goc.close();
  tep = f; goc = b; vung = []; ve();
  document.body.classList.add('cc-co-tep'); $('#khungAnh').hidden = false; $('#lam').disabled = false;
});
