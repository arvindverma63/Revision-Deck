// Monitoring: every group message, direct message and story, newest first, with Remove.
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';
import { groupMessageColumns, directMessageColumns, storyColumns, wireRemove } from '../content.js';

export const title = 'Chats & stories';

const TABS = [['group', 'Group messages'], ['dm', 'Direct messages'], ['stories', 'Stories']];

export async function render(el, ctx) {
  const tab = TABS.some(t => t[0] === ctx.query.tab) ? ctx.query.tab : 'group';
  el.innerHTML = `${ui.pageHead('Chats & stories', 'Everything people send in study groups, direct messages and stories, newest first. Click a name to open the user, where you can block them.')}
    <div class="mb" data-role="tabs">${ui.seg(TABS, tab)}</div>
    <div data-role="list"></div>`;
  el.querySelector('[data-role=tabs]').addEventListener('click', e => {
    const b = e.target.closest('[data-v]'); if (!b) return;
    location.hash = '#/chats' + (b.dataset.v === 'group' ? '' : '?tab=' + b.dataset.v);
  });
  const listCtx = { ...ctx, setQuery: q => ctx.setQuery({ ...q, ...(tab !== 'group' ? { tab } : {}) }) };
  const listEl = el.querySelector('[data-role=list]');
  const cfg = {
    group: { type: 'group_messages', noun: ['message', 'messages'], columns: groupMessageColumns(), search: 'Search text, sender, group or file name',
      filters: [{ key: 'msg_type', label: 'Type', options: [['', 'All types'], ['text', 'Text & photos'], ['video', 'Videos'], ['file', 'Files'], ['poll', 'Polls'], ['quiz', 'Quizzes']] }],
      emptyText: 'No group messages yet' },
    dm: { type: 'direct_messages', noun: ['message', 'messages'], columns: directMessageColumns(), search: 'Search text, sender, receiver or file name', emptyText: 'No direct messages yet' },
    stories: { type: 'stories', noun: ['story', 'stories'], columns: storyColumns(), search: 'Search caption or name', emptyText: 'No stories yet' },
  }[tab];
  const list = mountList(listEl, listCtx, cfg);
  wireRemove(listEl, () => list.reload());
}
