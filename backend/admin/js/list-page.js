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
// })
import { list } from './api.js';
import { esc, icon, table, pager, card, debounce, empty } from './ui.js';

export function mountList(el, ctx, cfg) {
  const syncUrl = cfg.syncUrl !== false;
  const src = syncUrl ? ctx.query : {};
  const state = { q: src.q || '', page: +(src.page || 1) };
  for (const f of cfg.filters || []) state[f.key] = src[f.key] ?? (f.default ?? '');

  const toolbar = (cfg.search !== false || (cfg.filters || []).length) ? `<div class="toolbar">
      ${cfg.search !== false ? `<div class="search">${icon('search')}<input type="search" data-role="q" placeholder="${esc(cfg.search || 'Search…')}" value="${esc(state.q)}"></div>` : '<div class="grow"></div>'}
      ${(cfg.filters || []).map(f => `<select data-filter="${esc(f.key)}" aria-label="${esc(f.label)}">
        ${f.options.map(([v, l]) => `<option value="${esc(v)}" ${String(state[f.key]) === String(v) ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>`).join('')}
    </div>` : '';

  el.innerHTML = card(cfg.title || '', `${toolbar}<div data-role="body"><div class="empty">Loading…</div></div><div data-role="pager"></div>`,
    { pad: false, sub: cfg.sub || '' });
  const body = el.querySelector('[data-role=body]');
  const pagerEl = el.querySelector('[data-role=pager]');
  let seq = 0;

  async function load() {
    const my = ++seq;
    if (syncUrl) ctx.setQuery(state);
    body.style.opacity = '.55';
    try {
      const query = { ...state, per_page: cfg.perPage || 25, ...(cfg.fixed || {}) };
      const d = cfg.fetch ? await cfg.fetch(query) : await list(cfg.type, query);
      if (my !== seq) return;
      body.innerHTML = table(cfg.columns, d.rows, { href: cfg.href, emptyText: state.q ? `No results for “${state.q}”` : (cfg.emptyText || 'Nothing here yet') });
      pagerEl.innerHTML = d.total > d.per_page || d.page > 1 ? pager(d.total, d.page, d.per_page) : '';
      cfg.onData?.(d);
    } catch (err) {
      if (my !== seq) return;
      body.innerHTML = empty(err.message, 'alert');
      pagerEl.innerHTML = '';
    }
    body.style.opacity = '';
  }

  el.querySelector('[data-role=q]')?.addEventListener('input', debounce(e => { state.q = e.target.value.trim(); state.page = 1; load(); }));
  el.querySelectorAll('[data-filter]').forEach(s => s.addEventListener('change', () => { state[s.dataset.filter] = s.value; state.page = 1; load(); }));
  pagerEl.addEventListener('click', e => {
    const b = e.target.closest('[data-page]'); if (!b || b.disabled) return;
    state.page = +b.dataset.page; load();
    el.scrollIntoView({ block: 'start', behavior: 'smooth' });
  });

  load();
  return { reload: load, state };
}
