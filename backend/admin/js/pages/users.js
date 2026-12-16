import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Users';

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Users', 'Everyone who has signed in to the app. Click a user to see their details and content, manage their plan or block them.')}
    <div data-role="list"></div>`;

  mountList(el.querySelector('[data-role=list]'), ctx, {
    fetch: async q => {
      const d = await api('/admin/users', { query: { q: q.q, filter: q.filter, sort: q.sort, page: q.page, per_page: q.per_page } });
      return { rows: d.users, total: d.total, page: d.page, per_page: d.per_page };
    },
    search: 'Search name, email, phone, city, exam or user id   ( / )',
    filters: [
      { key: 'filter', label: 'Filter', default: 'all', options: [['all', 'All users'], ['new', 'New (7 days)'], ['active', 'Active (7 days)'],
        ['inactive', 'Inactive (30+ days)'], ['pro', 'Pro'], ['free', 'Free'], ['blocked', 'Blocked']] },
      { key: 'sort', label: 'Sort', default: 'new', options: [['new', 'Newest first'], ['active', 'Recently active'], ['decks', 'Most decks'], ['name', 'Name A–Z']] },
    ],
    href: x => '#/users/' + encodeURIComponent(x.id),
    columns: [
      { label: 'User', render: x => ui.who({ ...x, user_id: x.id }, { sub: ui.esc(x.email || x.phone || x.id), link: false }) },
      { label: 'Exam', render: x => `${ui.esc(x.exam || '—')}${x.target_year ? ` <span class="muted">${ui.esc(x.target_year)}</span>` : ''}` },
      { label: 'City', render: x => ui.esc(x.city || '—') },
      { label: 'Plan', render: x => ui.planPill(x.pro) + (x.blocked_at ? ' ' + ui.pill('Blocked', 'bad') : '') },
      { label: 'Decks', render: x => ui.num(x.deck_count), cls: 'num' },
      { label: 'Practice', render: x => ui.num(x.practice_count), cls: 'num' },
      { label: 'AI uses', render: x => ui.num(x.ai_total), cls: 'num' },
      { label: 'Streak', render: x => ui.num(x.streak), cls: 'num' },
      { label: 'Last active', render: x => ui.stamp(x.last_active), cls: 'nowrap' },
      { label: 'Joined', render: x => ui.day(x.created_at), cls: 'nowrap' },
    ],
    emptyText: 'No users match these filters',
    noun: ['user', 'users'],
  });
}
