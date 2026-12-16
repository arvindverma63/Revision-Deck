// Website contact-form messages.
import { api } from '../api.js';
import { setBadge } from '../app.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Inbox';

const TOPICS = { account: 'Account', payment: 'Payment', report: 'Report', feedback: 'Feedback', general: 'General' };
const STATUS_TONE = { new: 'blue', read: '', resolved: 'ok' };

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Inbox', 'Messages sent from the contact form on the website.')}<div data-role="list"></div>`;

  const list = mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'contact', noun: ['message', 'messages'],
    search: 'Search name, email or message',
    filters: [
      { key: 'status', label: 'Status', default: 'new', options: [['', 'All messages'], ['new', 'New'], ['read', 'Read'], ['resolved', 'Resolved']] },
      { key: 'topic', label: 'Topic', options: [['', 'All topics'], ...Object.entries(TOPICS)] },
    ],
    columns: [
      { label: 'From', render: x => `<div class="name">${ui.esc(x.name)}</div><div class="muted" style="font-size:12px">${ui.esc(x.email)}</div>
          ${x.user_id ? `<a href="#/users/${encodeURIComponent(x.user_id)}" style="font-size:12px">App user →</a>` : ''}` },
      { label: 'Topic', render: x => ui.pill(TOPICS[x.topic] || x.topic, x.topic === 'payment' ? 'gold' : x.topic === 'report' ? 'bad' : '') },
      { label: 'Message', render: x => `<div style="max-width:520px;white-space:pre-wrap">${ui.esc(x.message)}</div>` },
      { label: 'Received', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Status', render: x => `<div style="display:grid;gap:6px;justify-items:start">${ui.pill(x.status, STATUS_TONE[x.status])}
          <select data-status="${x.id}" aria-label="Change status">
            ${['new', 'read', 'resolved'].map(s => `<option value="${s}" ${s === x.status ? 'selected' : ''}>${s[0].toUpperCase() + s.slice(1)}</option>`).join('')}
          </select>
          <a href="mailto:${encodeURIComponent(x.email)}?subject=${encodeURIComponent('Re: your message to RevisionDeck')}" data-reply="${x.id}">Reply by email</a></div>` },
    ],
    emptyText: 'No messages here',
    onData: () => refreshBadge(),
  });

  el.addEventListener('change', async e => {
    const s = e.target.closest('[data-status]'); if (!s) return;
    try {
      await api('/admin/contact-update', { method: 'POST', body: { id: +s.dataset.status, status: s.value } });
      ui.toast('Marked as ' + s.value);
      list.reload();
    } catch (err) { ui.toast(err.message, 'bad'); }
  });
  // Replying marks a new message as read.
  el.addEventListener('click', e => {
    const a = e.target.closest('[data-reply]'); if (!a) return;
    api('/admin/contact-update', { method: 'POST', body: { id: +a.dataset.reply, status: 'read' } }).then(() => list.reload()).catch(() => {});
  });
}

async function refreshBadge() {
  try {
    const d = await api('/admin/list', { query: { type: 'contact', noun: ['message', 'messages'], status: 'new', per_page: 1 } });
    setBadge('inbox', d.total);
  } catch (_) {}
}
