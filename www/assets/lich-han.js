/* =====================================================================
   LỊCH HẠN XỬ LÝ & BÁO CÁO ĐỊNH KỲ (thuần JS, không thư viện ngoài)
   Cung cấp: window.VbdLichHan = { tinhSuKienNgay(docs), render(container, docs, opts) }
   Tuần bắt đầu từ Thứ Hai (T2 → CN).
   ===================================================================== */
(function () {
  const ISO_RE = /^\d{4}-\d{2}-\d{2}$/;
  const THU = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  const NHAN_BC = { bcThang: 'BC tháng', bcQuy: 'BC quý', bc6Thang: 'BC 6 tháng', bcNam: 'BC năm' };
  const THU_TU_MUC = { do: 0, vang: 1, xanh: 2, xong: 3 };
  const GIOI_HAN = 4;
  let moTheoKhung = new WeakMap();
  const trangThaiKhung = new WeakMap();

  const p2 = n => String(n).padStart(2, '0');
  const iso = d => `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}`;
  function isoHopLe(s) {
    if (!ISO_RE.test(s || '')) return false;
    const [y, m, d] = s.split('-').map(Number);
    const dt = new Date(y, m - 1, d);
    return dt.getFullYear() === y && dt.getMonth() === m - 1 && dt.getDate() === d;
  }
  const fmt = s => isoHopLe(s) ? s.split('-').reverse().join('/') : '';
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const daHoanThanh = r => r.trangThai === 'Đã xử lý' || r.trangThai === 'Lưu hồ sơ';

  function mucHan(han) {
    const [y, m, d] = han.split('-').map(Number);
    const h = (new Date(y, m - 1, d, 23, 59, 59) - Date.now()) / 36e5;
    if (h <= 24) return 'do';
    if (h <= 72) return 'vang';
    return 'xanh';
  }

  function dauTuan(d) {
    const dow = (d.getDay() + 6) % 7;
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() - dow);
  }

  function tinhSuKienNgay(docs) {
    const map = new Map();
    const them = (ngay, ev) => {
      if (!map.has(ngay)) map.set(ngay, []);
      map.get(ngay).push(ev);
    };
    for (const d of docs || []) {
      if (isoHopLe(d.hanXL)) {
        const daXong = daHoanThanh(d);
        them(d.hanXL, {
          loai: 'han',
          docId: d.id,
          soDen: d.soDen,
          nam: d.nam,
          soKyHieu: d.soKyHieu || '',
          trichYeu: d.trichYeu || '',
          daXong,
          muc: daXong ? 'xong' : mucHan(d.hanXL)
        });
      }
      for (const bc of d.baoCao || []) {
        if (!isoHopLe(bc.han)) continue;
        them(bc.han, {
          loai: 'baoCao',
          docId: d.id,
          soDen: d.soDen,
          nam: d.nam,
          soKyHieu: d.soKyHieu || '',
          trichYeu: d.trichYeu || '',
          daXong: false,
          tre: !!bc.tre,
          muc: bc.tre ? 'do' : 'vang',
          nhanBc: bc.loai
        });
      }
    }
    for (const list of map.values()) {
      list.sort((a, b) => (THU_TU_MUC[a.muc] - THU_TU_MUC[b.muc]) || ((+a.nam || 0) - (+b.nam || 0)) || ((+a.soDen || 0) - (+b.soDen || 0)));
    }
    return map;
  }

  function moSetCua(container) {
    if (!moTheoKhung.has(container)) moTheoKhung.set(container, new Set());
    return moTheoKhung.get(container);
  }

  function taoMoTa(ev) {
    const so = `Số đến ${ev.soDen}${ev.nam ? '/' + ev.nam : ''}`;
    const skh = ev.soKyHieu ? ` (${ev.soKyHieu})` : '';
    const loai = ev.loai === 'baoCao' ? `[${NHAN_BC[ev.nhanBc] || 'Báo cáo định kỳ'}] ` : '';
    const tt = ev.daXong ? ' – Đã xử lý xong' : ev.tre ? ' – Quá hạn nộp báo cáo' : '';
    return `${loai}${so}${skh}: ${ev.trichYeu}${tt}`;
  }

  function render(container, docs, opts) {
    if (!container) return;
    const o = opts || {};
    const cheDo = o.cheDo === 'tuan' ? 'tuan' : 'thang';
    const goc = o.moc instanceof Date && !isNaN(o.moc) ? o.moc : new Date();
    const moc = new Date(goc.getFullYear(), goc.getMonth(), goc.getDate());
    const onChon = typeof o.onChon === 'function' ? o.onChon : () => {};
    const onDoi = typeof o.onDoi === 'function' ? o.onDoi : () => {};
    const suKien = tinhSuKienNgay(docs);
    const homNay = iso(new Date());
    const moSet = moSetCua(container);

    trangThaiKhung.set(container, { docs, opts: { cheDo, moc, onChon, onDoi } });

    const ngay = [];
    let tieuDe = '';
    if (cheDo === 'tuan') {
      const s = dauTuan(moc);
      const e = new Date(s.getFullYear(), s.getMonth(), s.getDate() + 6);
      tieuDe = `Tuần ${fmt(iso(s))} – ${fmt(iso(e))}`;
      for (let i = 0; i < 7; i++) ngay.push(new Date(s.getFullYear(), s.getMonth(), s.getDate() + i));
    } else {
      const y = moc.getFullYear(), m = moc.getMonth();
      tieuDe = `Tháng ${m + 1}/${y}`;
      const dauThang = new Date(y, m, 1);
      const cuoiThang = new Date(y, m + 1, 0);
      const batDau = dauTuan(dauThang);
      const soNgay = Math.ceil((Math.round((cuoiThang - batDau) / 864e5) + 1) / 7) * 7;
      for (let i = 0; i < soNgay; i++) ngay.push(new Date(batDau.getFullYear(), batDau.getMonth(), batDau.getDate() + i));
    }

    const oNgayHtml = ngay.map(d => {
      const k = iso(d);
      const ngoai = cheDo === 'thang' && d.getMonth() !== moc.getMonth();
      const laNay = k === homNay;
      const ds = suKien.get(k) || [];
      const dangMo = moSet.has(k);
      const hien = dangMo ? ds : ds.slice(0, GIOI_HAN);
      const con = ds.length - hien.length;
      const nhanNgay = cheDo === 'tuan'
        ? `${p2(d.getDate())}/${p2(d.getMonth() + 1)}`
        : (d.getDate() === 1 ? `1/${d.getMonth() + 1}` : String(d.getDate()));
      const theHtml = hien.map(ev => {
        const nhanBc = ev.loai === 'baoCao' ? '<span class="lh-ev-bc">BC</span>' : '';
        const ty = ev.trichYeu || ev.soKyHieu || '';
        return `<button type="button" class="lh-ev lh-${ev.muc}${ev.daXong ? ' lh-xong' : ''}" data-doc="${esc(ev.docId)}" title="${esc(taoMoTa(ev))}">${nhanBc}<b class="lh-ev-so">${esc(ev.soDen)}</b><span class="lh-ev-ty">${esc(ty)}</span></button>`;
      }).join('');
      const themHtml = con > 0
        ? `<button type="button" class="lh-them" data-ngay="${k}">+${con} văn bản nữa</button>`
        : (dangMo && ds.length > GIOI_HAN ? `<button type="button" class="lh-them" data-ngay="${k}">Thu gọn</button>` : '');
      return `<div class="lh-cell${ngoai ? ' lh-ngoai' : ''}${laNay ? ' lh-hom-nay' : ''}${d.getDay() === 0 || d.getDay() === 6 ? ' lh-cuoi-tuan' : ''}" data-date="${k}">
        <div class="lh-date">${esc(nhanNgay)}</div>
        <div class="lh-evs">${theHtml}${themHtml}</div>
      </div>`;
    }).join('');

    // Lưu nút đang có tiêu điểm để khôi phục sau khi vẽ lại DOM (tránh rơi focus về body khi điều hướng bằng bàn phím)
    let focusSel = '', focusFallback = '';
    const ae = document.activeElement;
    if (ae && container.contains(ae)) {
      if (ae.dataset.lh) focusSel = `[data-lh="${ae.dataset.lh}"]`;
      else if (ae.classList.contains('lh-them') && ae.dataset.ngay) {
        focusSel = `.lh-them[data-ngay="${ae.dataset.ngay}"]`;
        focusFallback = `.lh-cell[data-date="${ae.dataset.ngay}"] .lh-ev`;
      } else if (ae.classList.contains('lh-ev') && ae.dataset.doc) {
        const dt = ae.closest('.lh-cell')?.dataset?.date;
        focusSel = dt ? `.lh-cell[data-date="${dt}"] .lh-ev[data-doc="${ae.dataset.doc}"]` : `.lh-ev[data-doc="${ae.dataset.doc}"]`;
        focusFallback = dt ? `.lh-cell[data-date="${dt}"] .lh-them` : '';
      }
    }

    container.innerHTML = `<div class="lh-bar">
        <div class="lh-nav">
          <button type="button" class="lh-btn" data-lh="prev" aria-label="Kỳ trước" title="Kỳ trước">‹</button>
          <button type="button" class="lh-btn" data-lh="today">Hôm nay</button>
          <button type="button" class="lh-btn" data-lh="next" aria-label="Kỳ sau" title="Kỳ sau">›</button>
        </div>
        <div class="lh-title">${esc(tieuDe)}</div>
        <div class="lh-seg" role="group" aria-label="Chế độ lịch">
          <button type="button" data-lh="thang" class="${cheDo === 'thang' ? 'on' : ''}" aria-pressed="${cheDo === 'thang'}">Tháng</button>
          <button type="button" data-lh="tuan" class="${cheDo === 'tuan' ? 'on' : ''}" aria-pressed="${cheDo === 'tuan'}">Tuần</button>
        </div>
      </div>
      <div class="lh-scroll">
        <div class="lh-head">${THU.map(t => `<div>${t}</div>`).join('')}</div>
        <div class="lh-grid lh-mode-${cheDo}">${oNgayHtml}</div>
      </div>
      <div class="lh-legend">
        <span><i class="dl-dot" style="background:var(--dl-green,#16a34a)"></i>Còn hạn (trên 72 giờ)</span>
        <span><i class="dl-dot" style="background:var(--dl-yellow,#eab308)"></i>Sắp đến hạn (trong 72 giờ)</span>
        <span><i class="dl-dot" style="background:var(--dl-red,#dc2626)"></i>Đến hạn (24 giờ)/Quá hạn</span>
        <span><i class="dl-dot lh-dot-xong"></i>Đã xử lý/Lưu hồ sơ</span>
        <span><span class="lh-ev-bc">BC</span>Báo cáo định kỳ</span>
      </div>`;

    if (focusSel) {
      const fEl = container.querySelector(focusSel)
        || (focusFallback && container.querySelector(focusFallback))
        || container.querySelector('[data-lh="today"]');
      if (fEl) fEl.focus();
    }

    container.onclick = e => {
      const evBtn = e.target.closest('.lh-ev');
      if (evBtn) {
        const raw = evBtn.dataset.doc;
        onChon(/^\d+$/.test(raw) ? +raw : raw);
        return;
      }
      const themBtn = e.target.closest('.lh-them');
      if (themBtn) {
        const k = themBtn.dataset.ngay;
        if (moSet.has(k)) moSet.delete(k); else moSet.add(k);
        const st = trangThaiKhung.get(container);
        if (st) render(container, st.docs, st.opts);
        return;
      }
      const act = e.target.closest('[data-lh]')?.dataset.lh;
      if (!act) return;
      if (act === 'thang' || act === 'tuan') {
        if (act !== cheDo) onDoi(act, moc);
        return;
      }
      if (act === 'today') {
        onDoi(cheDo, new Date());
        return;
      }
      const buoc = act === 'prev' ? -1 : 1;
      const moi = cheDo === 'tuan'
        ? new Date(moc.getFullYear(), moc.getMonth(), moc.getDate() + buoc * 7)
        : new Date(moc.getFullYear(), moc.getMonth() + buoc, 1);
      onDoi(cheDo, moi);
    };
  }

  function reset() {
    moTheoKhung = new WeakMap();
  }

  window.VbdLichHan = { tinhSuKienNgay, render, reset };
})();
