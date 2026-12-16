// Shared renderers for user content (group messages, DMs, stories) and the "Remove" action.
// Used by the Chats & stories page and the Messages / DMs / Stories tabs on a user.
import { api } from './api.js';
import * as ui from './ui.js';

const size = b => (+b >= 1048576 ? (b / 1048576).toFixed(1) + ' MB' : Math.max(1, Math.round(b / 1024)) + ' KB');

/** Message text plus its photo, video or file (a link while the file is still on the server). */
export function messageCell(x) {
  const text = x.message ? `<div style="white-space:pre-wrap;word-break:break-word;min-width:220px;max-width:520px">${ui.esc(x.message.length > 600 ? x.message.slice(0, 600) + '…' : x.message)}</div>` : '';
  let att = '';
  if (x.image_url) {
    att = `<a href="${ui.esc(x.image_url)}" target="_blank" rel="noopener"><img src="${ui.esc(x.image_url)}" alt="Photo" style="width:72px;height:72px;object-fit:cover;border-radius:8px;margin-top:4px"></a>`;
  } else if (x.media_kind) {
    const label = `${x.media_kind === 'video' ? '🎬 Video' : '📎 ' + ui.esc(x.media_name || 'File')} · ${size(x.media_size || 0)}`;
    att = `<div style="margin-top:4px">${x.media_url
      ? `<a href="${ui.esc(x.media_url)}" target="_blank" rel="noopener">${label}</a>`
      : `${label} ${ui.pill('expired')}`}</div>`;
  } else if (x.msg_type === 'poll' || x.msg_type === 'quiz') {
    att = ui.pill(x.msg_type === 'quiz' ? 'Quiz' : 'Poll', 'blue');
  }
  return `<div style="min-width:220px">${(text + att) || '<span class="muted">(empty)</span>'}</div>`;
}

const delBtn = (kind, id) => `<button class="btn" data-del-kind="${kind}" data-del-id="${id}" title="Remove for everyone">${ui.icon('trash')} Remove</button>`;
const blockedTag = x => x.blocked_at ? ' ' + ui.pill('Blocked', 'bad') : '';

export const groupMessageColumns = ({ showUser = true } = {}) => [
  ...(showUser ? [{ label: 'From', render: x => ui.who(x, { sub: '' }) + blockedTag(x) }] : []),
  { label: 'Group', render: x => ui.esc(x.group_name || 'Deleted group') },
  { label: 'Message', render: messageCell },
  { label: 'Sent', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
  { label: '', render: x => delBtn('group_message', x.id) },
];

export const directMessageColumns = ({ showUser = true } = {}) => [
  ...(showUser ? [{ label: 'From', render: x => ui.who(x, { sub: '' }) + blockedTag(x) }] : []),
  { label: 'To', render: x => ui.who({ user_id: x.receiver_id, name: x.receiver_name, avatar_url: x.receiver_avatar }, { sub: '' }) },
  { label: 'Message', render: messageCell },
  { label: 'Sent', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
  { label: '', render: x => delBtn('direct_message', x.id) },
];

export const storyColumns = ({ showUser = true } = {}) => [
  ...(showUser ? [{ label: 'By', render: x => ui.who(x, { sub: '' }) }] : []),
  { label: 'Story', render: x => `<div style="display:flex;gap:10px;align-items:center">
      <a href="${ui.esc(x.image_url)}" target="_blank" rel="noopener"><img src="${ui.esc(x.image_url)}" alt="Story" style="width:54px;height:80px;object-fit:cover;border-radius:8px"></a>
      <div>${ui.esc(x.caption || '')}</div></div>` },
  { label: 'Views', render: x => ui.num(x.views), cls: 'num' },
  { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
  { label: 'Status', render: x => ui.parseTime(x.expires_at, true) > new Date() ? ui.pill('Live', 'ok') : ui.pill('Expired') },
  { label: '', render: x => delBtn('story', x.id) },
];

/** Wires the Remove buttons inside `el`; `reload` refreshes the list afterwards. */
export function wireRemove(el, reload) {
  el.addEventListener('click', async e => {
    const b = e.target.closest('[data-del-kind]'); if (!b) return;
    const what = { group_message: 'group message', direct_message: 'direct message', story: 'story' }[b.dataset.delKind];
    const ok = await ui.confirmDialog({ title: `Remove ${what}`, confirmLabel: 'Remove', danger: true,
      message: `This ${what} is deleted for everyone, with its attachment. This can't be undone.` });
    if (!ok) return;
    try {
      await api('/admin/content-delete', { method: 'POST', body: { kind: b.dataset.delKind, id: +b.dataset.delId } });
      ui.toast('Removed');
      reload();
    } catch (err) { ui.toast(err.message, 'bad'); }
  });
}
