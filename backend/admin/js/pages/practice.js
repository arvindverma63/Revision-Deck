import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Practice';

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Practice', 'Every finished practice round across all users.')}<div data-role="list"></div>`;
  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'practice', noun: ['session', 'sessions'],
    search: 'Search user or deck',
    filters: [{ key: 'review_round', label: 'Round', options: [['', 'All rounds'], ['0', 'Full rounds'], ['1', 'Review missed']] }],
    columns: [
      { label: 'User', render: x => ui.who(x, { sub: '' }) },
      { label: 'Deck', render: x => ui.esc(x.title || 'Deleted deck') + (+x.review_round ? ' ' + ui.pill('Review', 'blue') : '') },
      { label: 'Score', render: x => `${ui.num(x.known)}/${ui.num(x.total)}`, cls: 'num' },
      { label: 'Accuracy', render: x => ui.pct(+x.known, +x.total), cls: 'num' },
      { label: 'Time', render: x => ui.dur(x.duration_sec), cls: 'num' },
      { label: 'When', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
    ],
    emptyText: 'No practice sessions yet',
  });
}
