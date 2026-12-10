// Threads moderation: public posts from the app, with report counts.
import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Threads';

const CATEGORIES = { general: 'General', exam: 'Exam news', result: 'Results', doubt: 'Doubts', resource: 'Resources', motivation: 'Motivation' };
const STATUS_TONE = { visible: 'ok', hidden: 'gold', deleted: 'bad' };

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Threads', 'Public posts from the app. Posts reported by 5 people are hidden until you review them.')}<div data-role="list"></div>`;

  const list = mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'posts',
    search: 'Search text, exam or author',
    filters: [
      { key: 'status', label: 'Status', options: [['', 'All posts'], ['visible', 'Visible'], ['hidden', 'Hidden'], ['deleted', 'Deleted']] },
      { key: 'category', label: 'Category', options: [['', 'All categories'], ...Object.entries(CATEGORIES)] },
    ],
    columns: [
      { label: 'Author', render: x => `<a href="#/users/${encodeURIComponent(x.user_id)}" class="name">${ui.esc(x.name || 'Student')}</a>
          <div class="muted" style="font-size:12px">${ui.esc(x.exam || '')}</div>` },
      { label: 'Post', render: x => `<div style="display:flex;gap:10px;align-items:flex-start;max-width:560px">
          ${x.image_url ? `<a href="${ui.esc(x.image_url)}" target="_blank" rel="noopener"><img src="${ui.esc(x.image_url)}" alt="" style="width:56px;height:56px;object-fit:cover;border-radius:8px"></a>` : ''}
          <div style="white-space:pre-wrap">${ui.esc((x.body || '').slice(0, 400))}${(x.body || '').length > 400 ? '…' : ''}</div></div>` },
      { label: 'Category', render: x => ui.pill(CATEGORIES[x.category] || x.category) },
      { label: 'Activity', render: x => `<div class="nowrap">♥ ${+x.like_count} · 💬 ${+x.comment_count}</div>
          ${+x.reports ? ui.pill(`${x.reports} report${+x.reports === 1 ? '' : 's'}`, 'bad') : ''}`, cls: 'nowrap' },
      { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Status', render: x => `<div style="display:grid;gap:6px;justify-items:start">${ui.pill(x.status, STATUS_TONE[x.status])}
          <select data-status="${x.id}" aria-label="Change status">
            ${['visible', 'hidden', 'deleted'].map(s => `<option value="${s}" ${s === x.status ? 'selected' : ''}>${s[0].toUpperCase() + s.slice(1)}</option>`).join('')}
          </select></div>` },
    ],
    emptyText: 'No posts here',
  });

  el.addEventListener('change', async e => {
    const s = e.target.closest('[data-status]'); if (!s) return;
    try {
      await api('/admin/post-update', { method: 'POST', body: { id: +s.dataset.status, status: s.value } });
      ui.toast('Post ' + (s.value === 'visible' ? 'restored' : s.value));
      list.reload();
    } catch (err) { ui.toast(err.message, 'bad'); }
  });
}
