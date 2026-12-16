// Reusable searchable, filterable, paginated table card.
//
// mountList(el, ctx, {
//   type: 'decks',                   // /admin/list?type=… (or `fetch: query => Promise<{rows,total,page,per_page}>`)
//   columns: [{ label, render, cls }],
//   filters: [{ key, label, options: [['', 'All'], ['1', 'Public']] }],
//   search: 'Search decks…',          // placeholder, or false to hide
//   href: row => '#/users/…',         // optional clickable rows
//   fixed: { user_id: '…' },          // always-sent query params
//   perPage: 25, title, sub, syncUrl: true, emptyText,
//   noun: ['deck', 'decks'],          // for the "1,234 decks" count (default: results)
//   exportable: true,                 // "Export CSV" of the current page (default true)
// })
import { list } from './api.js';
import { esc, icon, table, pager, debounce, empty, num, skeletonRows } from './ui.js';

const PER_PAGE_KEY = 'rd_admin_per_page';

export function mountList(el, ctx, cfg) {
  const syncUrl = cfg.syncUrl !== false;
  const src = syncUrl ? ctx.query : {};
  const savedPer = +(localStorage.getItem(`${PER_PAGE_KEY}:${cfg.type || cfg.title || 'list'}`) || 0);
  const state = { q: src.q || '', page: +(src.page || 1), per: +(src.per || savedPer || cfg.perPage || 25) };
  for (const f of cfg.filters || []) state[f.key] = src[f.key] ?? (f.default ?? '');
  const [one, many] = cfg.noun || ['result', 'results'];
  const exportable = cfg.exportable !== false;

  const hasToolbar = cfg.search !== false || (cfg.filters || []).length;
  const toolbar = hasToolbar ? `<div class="toolbar">
      ${cfg.search !== false ? `<label class="search">${icon('search')}<input type="search" data-role="q" placeholder="${esc(cfg.search || 'Search…')}" value="${esc(state.q)}">
        <button type="button" class="search-clear ${state.q ? '' : 'hidden'}" data-role="clear" aria-label="Clear search">${icon('x')}</button></label>` : '<div class="grow"></div>'}
      ${(cfg.filters || []).map(f => `<label class="select"><span>${esc(f.label)}</span><select data-filter="${esc(f.key)}" aria-label="${esc(f.label)}">
        ${f.options.map(([v, l]) => `<option value="${esc(v)}" ${String(state[f.key]) === String(v) ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select></label>`).join('')}
    </div>` : '';

  el.innerHTML = `<div class="card list-card">
    <div class="card-head">
      <div class="list-title">${cfg.title ? `<h2>${cfg.title}</h2>` : ''}<span class="count-chip" data-role="count">…</span>
        ${cfg.sub ? `<div class="sub">${cfg.sub}</div>` : ''}</div>
      <div class="list-actions">
        <span class="active-filters" data-role="chips"></span>
        ${exportable ? `<button type="button" class="btn btn-sm btn-ghost" data-role="export" title="Download this page as CSV">${icon('download')} Export</button>` : ''}
      </div>
    </div>
    ${toolbar}
    <div data-role="body" class="list-body">${skeletonRows(cfg.columns.length, Math.min(state.per, 8))}</div>
    <div data-role="pager"></div>
  </div>`;
  const body = el.querySelector('[data-role=body]');
  const pagerEl = el.querySelector('[data-role=pager]');
  const countEl = el.querySelector('[data-role=count]');
  const chipsEl = el.querySelector('[data-role=chips]');
  const qInput = el.querySelector('[data-role=q]');
  const clearBtn = el.querySelector('[data-role=clear]');
  let seq = 0;
  let lastRows = [];

  function paintChips() {
    const active = (cfg.filters || []).filter(f => String(state[f.key] ?? '') !== String(f.default ?? (f.options[0]?.[0] ?? '')));
    chipsEl.innerHTML = active.map(f => {
      const label = f.options.find(([v]) => String(v) === String(state[f.key]))?.[1] ?? state[f.key];
      return `<button type="button" class="chip" data-reset="${esc(f.key)}" title="Clear this filter">${esc(label)} ${icon('x')}</button>`;
    }).join('');
  }

  async function load() {
    const my = ++seq;
    if (syncUrl) ctx.setQuery({ ...state, per: state.per === (cfg.perPage || 25) ? '' : state.per });
    body.classList.add('is-loading');
    paintChips();
    try {
      const query = { ...state, per_page: state.per, ...(cfg.fixed || {}) };
      delete query.per;
      const d = cfg.fetch ? await cfg.fetch(query) : await list(cfg.type, query);
      if (my !== seq) return;
      const pages = Math.max(1, Math.ceil(d.total / d.per_page));
      if (d.page > pages && d.total > 0) { state.page = pages; return load(); }
      lastRows = d.rows;
      body.innerHTML = table(cfg.columns, d.rows, { href: cfg.href, emptyText: state.q ? `No results for “${state.q}”` : (cfg.emptyText || 'Nothing here yet') });
      countEl.textContent = `${num(d.total)} ${d.total === 1 ? one : many}`;
      pagerEl.innerHTML = d.total > 0 ? pager(d.total, d.page, d.per_page) : '';
      cfg.onData?.(d);
    } catch (err) {
      if (my !== seq) return;
      body.innerHTML = empty(err.message, 'alert');
      countEl.textContent = '';
      pagerEl.innerHTML = '';
    }
    body.classList.remove('is-loading');
  }

  const go = page => {
    state.page = page; load();
    if (el.getBoundingClientRect().top < 0) el.scrollIntoView({ block: 'start', behavior: 'smooth' });
  };

  qInput?.addEventListener('input', debounce(e => {
    state.q = e.target.value.trim(); state.page = 1;
    clearBtn.classList.toggle('hidden', !state.q);
    load();
  }));
  clearBtn?.addEventListener('click', () => { qInput.value = ''; state.q = ''; state.page = 1; clearBtn.classList.add('hidden'); qInput.focus(); load(); });
  el.querySelectorAll('[data-filter]').forEach(s => s.addEventListener('change', () => { state[s.dataset.filter] = s.value; state.page = 1; load(); }));
  chipsEl.addEventListener('click', e => {
    const b = e.target.closest('[data-reset]'); if (!b) return;
    const f = cfg.filters.find(x => x.key === b.dataset.reset);
    state[f.key] = f.default ?? (f.options[0]?.[0] ?? '');
    const sel = el.querySelector(`[data-filter="${f.key}"]`); if (sel) sel.value = state[f.key];
    state.page = 1; load();
  });
  pagerEl.addEventListener('click', e => {
    const b = e.target.closest('[data-page]'); if (!b || b.disabled) return;
    go(+b.dataset.page);
  });
  pagerEl.addEventListener('change', e => {
    if (e.target.matches('[data-role=per]')) {
      state.per = +e.target.value; state.page = 1;
      localStorage.setItem(`${PER_PAGE_KEY}:${cfg.type || cfg.title || 'list'}`, state.per);
      load();
    }
  });
  pagerEl.addEventListener('keydown', e => {
    if (e.key === 'Enter' && e.target.matches('[data-role=jump]')) {
      const max = +e.target.max || 1;
      go(Math.min(max, Math.max(1, +e.target.value || 1)));
    }
  });
  el.querySelector('[data-role=export]')?.addEventListener('click', () => exportCsv(el, cfg, lastRows, state.page));

  load();
  return { reload: load, state };
}

/** Downloads the rendered table (current page) as CSV, using each cell's visible text. */
function exportCsv(el, cfg, rows, page) {
  const tbl = el.querySelector('table');
  if (!tbl || !rows.length) return;
  const cell = s => `"${String(s).replace(/\s+/g, ' ').trim().replace(/"/g, '""')}"`;
  const lines = [...tbl.querySelectorAll('tr')].map(tr => [...tr.children].map(td => cell(td.innerText)).join(','));
  const blob = new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = `revisiondeck-${cfg.type || 'list'}-page${page}-${new Date().toISOString().slice(0, 10)}.csv`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}
