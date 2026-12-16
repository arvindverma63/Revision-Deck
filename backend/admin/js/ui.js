// Shared UI kit: formatting, icons, components (all return HTML strings unless noted).

// ---------- formatting ----------
export const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const num = v => Number(v || 0).toLocaleString('en-IN');
export const rupees = paise => '₹' + (Number(paise || 0) / 100).toLocaleString('en-IN', { maximumFractionDigits: 0 });
export const pct = (a, b) => (b ? (a / b * 100).toFixed(1) : '0.0') + '%';
export const day = s => (s ? esc(String(s).slice(0, 10)) : '—');
export const dur = s => { s = Number(s || 0); if (s < 60) return s + 's'; const m = Math.floor(s / 60); return m < 60 ? `${m}m ${s % 60}s` : `${Math.floor(m / 60)}h ${m % 60}m`; };

/** Parses a DB timestamp. `utc` = the column is a UTC DATETIME (newer tables). */
export function parseTime(s, utc = false) {
  if (!s) return null;
  let t = String(s).replace(' ', 'T');
  if (utc && !/Z|[+-]\d\d:?\d\d$/.test(t)) t += 'Z';
  const d = new Date(t);
  return isNaN(d) ? null : d;
}
export function ago(s, utc = false) {
  const d = parseTime(s, utc);
  if (!d) return '—';
  const sec = (Date.now() - d.getTime()) / 1000;
  if (sec < 45) return 'just now';
  if (sec < 3600) return Math.max(1, Math.floor(sec / 60)) + 'm ago';
  if (sec < 86400) return Math.floor(sec / 3600) + 'h ago';
  if (sec < 86400 * 30) return Math.floor(sec / 86400) + 'd ago';
  return d.toISOString().slice(0, 10);
}
export const stamp = (s, utc = false) => {
  const d = parseTime(s, utc);
  return d ? `<span title="${esc(d.toLocaleString())}">${ago(s, utc)}</span>` : '—';
};

export function debounce(fn, ms = 300) {
  let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); };
}

// ---------- icons (inline SVG, stroke style) ----------
const P = {
  grid: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',
  users: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
  user: '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
  card: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20"/>',
  layers: '<path d="m12 2 10 5-10 5L2 7z"/><path d="m2 17 10 5 10-5"/><path d="m2 12 10 5 10-5"/>',
  chat: '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
  target: '<circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="6"/><circle cx="12" cy="12" r="2"/>',
  clock: '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
  spark: '<path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1"/><circle cx="12" cy="12" r="3"/>',
  server: '<rect x="2" y="3" width="20" height="8" rx="2"/><rect x="2" y="13" width="20" height="8" rx="2"/><path d="M6 7h.01M6 17h.01"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/>',
  refresh: '<path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/>',
  menu: '<path d="M3 6h18M3 12h18M3 18h18"/>',
  logout: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="m16 17 5-5-5-5"/><path d="M21 12H9"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
  moon: '<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/>',
  back: '<path d="m15 18-6-6 6-6"/>',
  crown: '<path d="m2 18 2-11 5 5 3-7 3 7 5-5 2 11z"/>',
  rupee: '<path d="M6 3h12M6 8h12M6 13l8.5 8M6 13h3a5 5 0 0 0 0-10"/>',
  activity: '<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>',
  inbox: '<path d="M22 12h-6l-2 3h-4l-2-3H2"/><path d="M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z"/>',
  alert: '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>',
  check: '<path d="M20 6 9 17l-5-5"/>',
  x: '<path d="M18 6 6 18M6 6l12 12"/>',
  trend: '<path d="m22 7-8.5 8.5-5-5L2 17"/><path d="M16 7h6v6"/>',
  book: '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20V2H6.5A2.5 2.5 0 0 0 4 4.5z"/><path d="M4 19.5V22h16"/>',
  ban: '<circle cx="12" cy="12" r="10"/><path d="m4.9 4.9 14.2 14.2"/>',
  trash: '<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/>',
  next: '<path d="m9 18 6-6-6-6"/>',
  first: '<path d="m17 18-6-6 6-6"/><path d="M7 6v12"/>',
  last: '<path d="m7 18 6-6-6-6"/><path d="M17 6v12"/>',
  download: '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m7 10 5 5 5-5"/><path d="M12 15V3"/>',
};
export const icon = (name, cls = '') => `<svg class="i ${cls}" viewBox="0 0 24 24" aria-hidden="true">${P[name] || ''}</svg>`;

// ---------- avatars & pills ----------
const GRADS = [['#ff885e', '#ff516a'], ['#ffcd6a', '#ffa85c'], ['#82b1ff', '#665fff'], ['#a0de7e', '#54cb68'],
  ['#53edd6', '#28c9b7'], ['#72d5fd', '#2a9ef1'], ['#e0a2f3', '#d669ed']];
export function avatar(name, url, cls = '') {
  if (url) return `<div class="av ${cls}" style="background-image:url('${esc(url)}')"></div>`;
  const n = String(name || '?').trim() || '?';
  let h = 0; for (const c of n) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  const [a, b] = GRADS[h % GRADS.length];
  const ini = n.split(/\s+/).slice(0, 2).map(w => w[0]).join('').toUpperCase();
  return `<div class="av ${cls}" style="background:linear-gradient(135deg,${a},${b})">${esc(ini)}</div>`;
}
/** User cell linking to the user page. Expects {user_id|id, name, email, avatar_url}. */
export function who(x, { sub, link = true } = {}) {
  const id = x.user_id ?? x.id;
  const name = x.name || (id ? 'No name' : 'Deleted user');
  const inner = `${avatar(name, x.avatar_url)}<div style="min-width:0"><div class="name">${esc(name)}</div>
    ${sub !== undefined ? `<div class="sub">${sub}</div>` : (x.email ? `<div class="sub">${esc(x.email)}</div>` : '')}</div>`;
  return link && id ? `<a class="who" href="#/users/${encodeURIComponent(id)}" style="text-decoration:none">${inner}</a>` : `<div class="who">${inner}</div>`;
}
export const pill = (text, kind = '') => `<span class="pill ${kind}">${esc(text)}</span>`;
export const planPill = pro => pro ? `<span class="pill gold">${icon('crown')} PRO</span>` : pill('Free');
export const statusPill = s => pill(s, s === 'paid' ? 'ok' : s === 'failed' ? 'bad' : 'warn');
export const yesNo = v => (+v ? pill('Yes', 'blue') : pill('No'));

// ---------- layout pieces ----------
export function pageHead(title, subtitle = '', actions = '') {
  return `<div class="page-head"><div><h1>${esc(title)}</h1>${subtitle ? `<p>${subtitle}</p>` : ''}</div>
    ${actions ? `<div class="page-actions">${actions}</div>` : ''}</div>`;
}
export function kpi({ label, value, note = '', icon: ic = 'activity', tone = '' }) {
  return `<div class="card kpi"><div class="kpi-icon ${tone}">${icon(ic)}</div><div style="min-width:0">
    <div class="kpi-label">${label}</div><div class="kpi-value">${value}</div>${note ? `<div class="kpi-note">${note}</div>` : ''}</div></div>`;
}
export const card = (title, body, { sub = '', actions = '', pad = true } = {}) => `<div class="card">
  ${title ? `<div class="card-head"><div><h2>${title}</h2>${sub ? `<div class="sub">${sub}</div>` : ''}</div>${actions}</div>` : ''}
  ${pad ? `<div class="card-body">${body}</div>` : body}</div>`;
export const empty = (text = 'Nothing here yet', ic = 'inbox') => `<div class="empty">${icon(ic)}<div>${esc(text)}</div></div>`;
export const loadingPage = () => `<div class="loading-page"><div class="skeleton" style="height:56px;width:40%"></div>
  <div class="grid g-kpi">${'<div class="skeleton"></div>'.repeat(4)}</div><div class="skeleton" style="height:280px"></div></div>`;
export const seg = (options, current, attr = 'data-v') =>
  `<div class="seg">${options.map(([v, l]) => `<button type="button" ${attr}="${esc(v)}" class="${String(v) === String(current) ? 'on' : ''}">${esc(l)}</button>`).join('')}</div>`;

/**
 * Table. columns: [{ label, render: row => html, cls }]. opts.href(row) makes rows clickable.
 */
export function table(columns, rows, { href, emptyText = 'No results' } = {}) {
  if (!rows.length) return empty(emptyText);
  return `<div class="table-wrap"><table><thead><tr>${columns.map(c => `<th class="${c.cls || ''}">${c.label}</th>`).join('')}</tr></thead>
    <tbody>${rows.map(r => `<tr${href ? ` data-href="${esc(href(r))}"` : ''}>${columns.map(c => `<td class="${c.cls || ''}">${c.render(r)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
}
export function dl(rows) {
  const r = rows.filter(([, v]) => v !== null && v !== undefined && v !== '');
  return r.length ? `<dl class="kv">${r.map(([k, v]) => `<dt>${k}</dt><dd>${v}</dd>`).join('')}</dl>` : '<div class="muted">No details</div>';
}
export function hbars(rows) {
  if (!rows.length) return empty('No data');
  const max = Math.max(1, ...rows.map(x => +x.c));
  return rows.map(x => `<div class="hbar"><div class="top"><span>${esc(x.label)}</span><b>${num(x.c)}</b></div>
    <div class="track"><div class="fill" style="width:${(x.c / max * 100).toFixed(1)}%"></div></div></div>`).join('');
}

/** Bar chart from [{date, v}] with whole-number ticks. */
export function barChart(data, { height = 230, label = 'value' } = {}) {
  const W = 760, H = height, L = 36, B = 24, T = 10;
  const max = Math.max(1, ...data.map(d => d.v));
  const raw = max / 4, mag = Math.pow(10, Math.floor(Math.log10(Math.max(raw, 1))));
  const tick = Math.max(1, [1, 2, 5, 10].map(m => m * mag).find(s => s >= raw));
  const ticks = Math.ceil(max / tick), top = ticks * tick;
  const y = v => T + (H - T - B) * (1 - v / top);
  const bw = (W - L) / Math.max(1, data.length);
  let svg = `<svg viewBox="0 0 ${W} ${H}" width="100%" role="img" aria-label="${esc(label)} per day">`;
  for (let i = 0; i <= ticks; i++) {
    const v = tick * i, yy = y(v);
    svg += `<line x1="${L}" x2="${W}" y1="${yy}" y2="${yy}" stroke="var(--line)"/><text x="${L - 8}" y="${yy + 4}" text-anchor="end">${num(v)}</text>`;
  }
  const every = Math.ceil(data.length / 7);
  data.forEach((d, i) => {
    const x = L + i * bw + bw * 0.18, h = (H - T - B) * d.v / top;
    svg += `<rect x="${x}" y="${H - B - h}" width="${bw * 0.64}" height="${Math.max(h, d.v ? 2 : 0)}" rx="2" fill="var(--primary)"><title>${esc(d.date)}: ${num(d.v)}</title></rect>`;
    if (i % every === 0 || i === data.length - 1) svg += `<text x="${x + bw * 0.32}" y="${H - 6}" text-anchor="middle">${esc(String(d.date).slice(5))}</text>`;
  });
  return `<div class="chart">${svg}</svg></div>`;
}

/** Page numbers to show: 1 … 4 5 [6] 7 8 … 20 */
function pageList(page, pages) {
  const want = new Set([1, pages, page - 1, page, page + 1]);
  if (page <= 3) [2, 3, 4].forEach(p => want.add(p));
  if (page >= pages - 2) [pages - 1, pages - 2, pages - 3].forEach(p => want.add(p));
  const list = [...want].filter(p => p >= 1 && p <= pages).sort((a, b) => a - b);
  const out = [];
  list.forEach((p, i) => { if (i && p - list[i - 1] > 1) out.push('…'); out.push(p); });
  return out;
}

export function pager(total, page, perPage, { sizes = [10, 25, 50, 100] } = {}) {
  const pages = Math.max(1, Math.ceil(total / perPage));
  const from = total ? (page - 1) * perPage + 1 : 0, to = Math.min(total, page * perPage);
  const sizeOpts = [...new Set([...sizes, perPage])].sort((a, b) => a - b);
  const btn = (p, label, { disabled = false, cls = '', title = '' } = {}) =>
    `<button type="button" class="pg ${cls}" data-page="${p}" ${disabled ? 'disabled' : ''} ${title ? `title="${title}" aria-label="${title}"` : ''}>${label}</button>`;
  return `<div class="pager">
    <div class="pager-info">Showing <b>${num(from)}–${num(to)}</b> of <b>${num(total)}</b></div>
    <nav class="pager-pages" aria-label="Pagination">
      ${btn(1, icon('first'), { disabled: page <= 1, title: 'First page' })}
      ${btn(page - 1, icon('back'), { disabled: page <= 1, title: 'Previous page' })}
      ${pageList(page, pages).map(p => p === '…' ? '<span class="pg-gap">…</span>'
        : btn(p, num(p), { cls: p === page ? 'on' : '', title: `Page ${p}` })).join('')}
      ${btn(page + 1, icon('next'), { disabled: page >= pages, title: 'Next page' })}
      ${btn(pages, icon('last'), { disabled: page >= pages, title: 'Last page' })}
    </nav>
    <div class="pager-tools">
      <label>Rows <select data-role="per" aria-label="Rows per page">${sizeOpts.map(s => `<option value="${s}" ${s === perPage ? 'selected' : ''}>${s}</option>`).join('')}</select></label>
      ${pages > 5 ? `<label>Go to <input type="number" data-role="jump" min="1" max="${pages}" placeholder="${page}" aria-label="Go to page"></label>` : ''}
    </div>
  </div>`;
}

/** Placeholder rows shown while a table loads. */
export function skeletonRows(cols, rows = 6) {
  const c = Math.max(2, Math.min(cols, 7));
  return `<div class="table-wrap"><table class="sk-table"><tbody>${Array.from({ length: rows }, () =>
    `<tr>${Array.from({ length: c }, (_, i) => `<td><div class="skeleton" style="height:${i ? 12 : 30}px;width:${i ? 40 + ((i * 37) % 50) : 100}%"></div></td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
}
// ---------- overlays (DOM) ----------
export function toast(msg, kind = '') {
  const t = document.createElement('div');
  t.className = 'toast ' + kind; t.textContent = msg;
  document.body.appendChild(t); setTimeout(() => t.remove(), 2800);
}
/** Promise<boolean> confirm dialog. */
export function confirmDialog({ title, message, confirmLabel = 'Confirm', danger = false, extra = '' }) {
  return new Promise(resolve => {
    const wrap = document.createElement('div');
    wrap.className = 'modal-bg';
    wrap.innerHTML = `<div class="modal" role="dialog" aria-modal="true"><h3>${esc(title)}</h3>
      <div class="body">${esc(message)}${extra}</div>
      <div class="foot"><button class="btn" data-a="no">Cancel</button>
      <button class="btn ${danger ? 'btn-danger' : 'btn-primary'}" data-a="yes">${esc(confirmLabel)}</button></div></div>`;
    const done = v => { wrap.remove(); document.removeEventListener('keydown', onKey); resolve(v); };
    const onKey = e => { if (e.key === 'Escape') done(false); };
    wrap.addEventListener('click', e => {
      if (e.target === wrap) return done(false);
      const a = e.target.closest('[data-a]'); if (a) done(a.dataset.a === 'yes' ? (wrap.querySelector('[data-value]')?.value ?? true) : false);
    });
    document.addEventListener('keydown', onKey);
    document.getElementById('overlay').appendChild(wrap);
    wrap.querySelector('[data-a="yes"]').focus();
  });
}
