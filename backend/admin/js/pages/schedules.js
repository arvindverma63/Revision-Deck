import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Scheduled decks';

const DAYS = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Scheduled decks', 'Daily and weekly AI decks users have set up.')}<div data-role="list"></div>`;
  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'schedules', noun: ['schedule', 'schedules'],
    search: 'Search topic, exam or user',
    filters: [{ key: 'active', label: 'State', options: [['', 'All'], ['1', 'Active'], ['0', 'Paused']] }],
    columns: [
      { label: 'User', render: x => ui.who(x, { sub: '' }) },
      { label: 'Topic', render: x => `<div class="name">${ui.esc(x.topic)}</div><div class="muted" style="font-size:12px">${ui.esc(x.exam || '')}</div>` },
      { label: 'Repeats', render: x => x.frequency === 'weekly' ? `Every ${DAYS[+x.weekday] || '?'} · ${ui.esc(x.local_time)}` : `Daily · ${ui.esc(x.local_time)}` },
      { label: 'Cards', render: x => `${ui.num(x.quantity)} ${ui.esc(x.level)}`, cls: 'nowrap' },
      { label: 'State', render: x => +x.active ? ui.pill('Active', 'ok') : ui.pill('Paused') },
      { label: 'Next run', render: x => +x.active ? ui.esc(String(x.next_run_at).slice(0, 16)) + ' UTC' : '—', cls: 'nowrap' },
      { label: 'Last run', render: x => x.last_run_at ? ui.stamp(x.last_run_at, true) : '—', cls: 'nowrap' },
    ],
    emptyText: 'No scheduled decks yet',
  });
}
