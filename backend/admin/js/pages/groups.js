import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Study groups';

export async function render(el, ctx) {
  el.innerHTML = `${ui.pageHead('Study groups', 'Groups, their size and how active their chat is.')}<div data-role="list"></div>`;
  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'groups', noun: ['group', 'groups'],
    search: 'Search group name, exam or creator',
    columns: [
      { label: 'Group', render: x => `<div class="who">${ui.avatar(x.group_name, x.group_avatar, 'sq')}<div class="name">${ui.esc(x.group_name)}</div></div>` },
      { label: 'Creator', render: x => ui.who(x, { sub: '' }) },
      { label: 'Exam', render: x => ui.esc(x.exam || '—') },
      { label: 'Members', render: x => ui.num(x.members), cls: 'num' },
      { label: 'Messages', render: x => ui.num(x.messages), cls: 'num' },
      { label: 'Last message', render: x => x.last_message_at ? ui.stamp(x.last_message_at, true) : '—', cls: 'nowrap' },
      { label: 'Created', render: x => ui.day(x.created_at), cls: 'nowrap' },
    ],
    emptyText: 'No groups yet',
  });
}
