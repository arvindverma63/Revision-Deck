// Website contact-form messages: status counts, a searchable list, and a detail page per message (#/inbox/<id>).
import { api } from '../api.js';
import { setBadge } from '../app.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Inbox';

export const TOPICS = { general: 'General', account: 'Account', payment: 'Payment', report: 'Report', feedback: 'Feedback' };
export const TOPIC_TONE = { payment: 'gold', report: 'bad', feedback: 'ok', account: 'blue' };
export const STATUS_TONE = { new: 'blue', read: '', resolved: 'ok' };
const cap = s => s ? s[0].toUpperCase() + s.slice(1) : '';

async function count(status) {
  const d = await api('/admin/list', { query: { type: 'contact', status, per_page: 1 } });
  return d.total;
}

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Inbox', 'Messages from the contact form on the website. Click a message to see the sender’s details, reply and add notes.')}
    <div class="grid g-kpi mb" data-role="kpis">${'<div class="skeleton" style="height:84px"></div>'.repeat(4)}</div>
    <div data-role="list"></div>`;

  const paintKpis = async () => {
    try {
      const [n, r, s, all] = await Promise.all([count('new'), count('read'), count('resolved'), count('')]);
      setBadge('inbox', n);
      el.querySelector('[data-role=kpis]').innerHTML = [
        ui.kpi({ label: 'New', value: ui.num(n), note: 'Waiting for a reply', icon: 'inbox' }),
        ui.kpi({ label: 'Read', value: ui.num(r), note: 'Seen, not resolved', icon: 'clock', tone: 'warn' }),
        ui.kpi({ label: 'Resolved', value: ui.num(s), note: 'Done', icon: 'check', tone: 'ok' }),
        ui.kpi({ label: 'All messages', value: ui.num(all), note: 'Since launch', icon: 'chat', tone: 'gold' }),
      ].join('');
    } catch (_) { el.querySelector('[data-role=kpis]').innerHTML = ''; }
  };
  paintKpis();

  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'contact', noun: ['message', 'messages'],
    search: 'Search name, email, phone or message',
    filters: [
      { key: 'status', label: 'Status', default: 'new', options: [['', 'All'], ['new', 'New'], ['read', 'Read'], ['resolved', 'Resolved']] },
      { key: 'topic', label: 'Topic', options: [['', 'All topics'], ...Object.entries(TOPICS)] },
    ],
    href: x => '#/inbox/' + x.id,
    columns: [
      { label: 'From', render: x => `<div class="who">${ui.avatar(x.name)}<div style="min-width:0">
          <div class="name">${ui.esc(x.name)} ${x.user_id ? `<span class="pill blue" title="Has an app account">App user</span>` : ''}</div>
          <div class="sub">${ui.esc(x.email)}${x.phone ? ` · ${ui.esc(x.phone)}` : ''}</div></div></div>` },
      { label: 'Topic', render: x => ui.pill(TOPICS[x.topic] || x.topic, TOPIC_TONE[x.topic] || '') },
      { label: 'Message', render: x => `<div class="msg-preview ${x.status === 'new' ? 'unread' : ''}">${ui.esc(x.message)}</div>
          ${x.admin_note ? `<div class="note-mark">${ui.icon('book')} Note added</div>` : ''}` },
      { label: 'Received', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Status', render: x => ui.pill(cap(x.status), STATUS_TONE[x.status]) },
    ],
    emptyText: 'No messages here',
  });
}
