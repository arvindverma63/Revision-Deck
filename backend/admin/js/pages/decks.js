import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Decks';

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Decks', 'Every flashcard deck created in the app, newest first.')}<div data-role="list"></div>`;
  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'decks', noun: ['deck', 'decks'],
    search: 'Search title, subject, exam or owner',
    filters: [{ key: 'is_public', label: 'Visibility', options: [['', 'All decks'], ['1', 'Public'], ['0', 'Private']] }],
    columns: [
      { label: 'Deck', render: x => `<div class="name">${ui.esc(x.title)}</div><div class="muted" style="font-size:12px">${ui.esc(x.subject || '—')}</div>` },
      { label: 'Owner', render: x => ui.who(x, { sub: '' }) },
      { label: 'Exam', render: x => ui.esc(x.exam || '—') },
      { label: 'Cards', render: x => ui.num(x.card_count), cls: 'num' },
      { label: 'Practice sessions', render: x => ui.num(x.sessions), cls: 'num' },
      { label: 'Public', render: x => ui.yesNo(x.is_public) },
      { label: 'Created', render: x => ui.day(x.created_at), cls: 'nowrap' },
    ],
    emptyText: 'No decks yet',
  });
}
