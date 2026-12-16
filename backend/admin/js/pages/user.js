// User detail: #/users/<id>
import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';
import { groupMessageColumns, directMessageColumns, storyColumns, wireRemove } from '../content.js';

export const title = 'User';

const TABS = [['overview', 'Overview'], ['messages', 'Group messages'], ['dms', 'Direct messages'], ['posts', 'Threads'], ['stories', 'Stories'],
  ['decks', 'Decks'], ['practice', 'Practice'], ['ai', 'AI'], ['groups', 'Groups'], ['payments', 'Payments']];

export async function render(el, ctx) {
  const id = ctx.params[0];
  const d = await api('/admin/user', { query: { id } });
  const u = d.user, c = d.counts, a = d.aspirant;
  ctx.setCrumbs([{ label: 'Users', href: '#/users' }, { label: u.name || 'No name' }]);
  const tab = TABS.some(t => t[0] === ctx.query.tab) ? ctx.query.tab : 'overview';
  const subj = v => { try { const j = JSON.parse(v); return Array.isArray(j) ? j.join(', ') : v; } catch (_) { return v; } };
  const proNote = u.pro ? (u.pro_expires_at ? `Pro until ${ui.day(u.pro_expires_at)}` : 'Pro, no expiry') : 'Free plan';

  const blocked = !!u.blocked_at;
  el.innerHTML = `
    ${blocked ? `<div class="card mb" style="border-color:var(--bad);background:var(--bad-soft)"><div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap">
      ${ui.icon('ban')} <b>Blocked ${ui.stamp(u.blocked_at, true)}</b>
      <span class="muted">${u.blocked_reason ? 'Reason: ' + ui.esc(u.blocked_reason) : 'No reason given'}</span>
      <span class="muted">· can't use the app and is hidden from search, stories and the feed</span></div></div>` : ''}
    <div class="card mb">
      <div class="profile-head">
        ${ui.avatar(u.name, u.avatar_url, 'lg')}
        <div style="flex:1;min-width:220px">
          <h1>${ui.esc(u.name || 'No name')} ${ui.planPill(u.pro)}${blocked ? ' ' + ui.pill('Blocked', 'bad') : ''}</h1>
          <div class="muted">${ui.esc([u.email, u.phone].filter(Boolean).join(' · ') || 'No contact details')}</div>
          <div class="muted" style="font-size:13px;margin-top:2px">${ui.esc([u.exam, u.target_year, u.city].filter(Boolean).join(' · '))}
            · joined ${ui.day(u.created_at)} · active ${ui.ago(u.last_active)}</div>
        </div>
        <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap">
          <span class="muted" style="font-size:13px">${ui.esc(proNote)}</span>
          <select data-role="days" aria-label="Pro duration">
            <option value="7">7 days</option><option value="30" selected>30 days</option><option value="90">90 days</option><option value="365">1 year</option>
          </select>
          <button class="btn btn-primary" data-act="grant">${ui.icon('crown')} ${u.pro ? 'Extend Pro' : 'Grant Pro'}</button>
          ${u.pro ? `<button class="btn" data-act="revoke">Revoke</button>` : ''}
          ${blocked ? `<button class="btn" data-act="unblock">${ui.icon('check')} Unblock</button>`
                    : `<button class="btn btn-danger" data-act="block">${ui.icon('ban')} Block</button>`}
        </div>
      </div>
      <div class="mini" style="border-top:1px solid var(--line)">
        ${[['Decks', c.decks], ['Cards', c.cards], ['Practice', c.practice_sessions], ['Cards practised', c.cards_practised],
           ['AI chats', c.ai_chats], ['Groups', c.groups], ['Group msgs', c.group_messages], ['DMs sent', c.dms_sent],
           ['Posts', c.posts], ['Comments', c.comments], ['Stories', c.stories], ['Reports on posts', c.reports_against],
           ['Partners', c.partners], ['Boxes', c.boxes], ['Schedules', c.schedules], ['Streak', u.streak]]
          .map(([k, v]) => `<div><b>${ui.num(v)}</b><span>${k}</span></div>`).join('')}
      </div>
    </div>
    <div class="tabs" data-role="tabs">${TABS.map(([k, l]) => `<button data-tab="${k}" class="${k === tab ? 'on' : ''}">${l}</button>`).join('')}</div>
    <div data-role="panel"></div>`;

  const panel = el.querySelector('[data-role=panel]');
  const sub = { ...ctx, query: {}, setQuery() {} };
  const showTab = k => {
    ctx.setQuery({ tab: k === 'overview' ? '' : k });
    el.querySelectorAll('[data-tab]').forEach(b => b.classList.toggle('on', b.dataset.tab === k));
    const fixed = { user_id: id };
    switch (k) {
      case 'overview':
        panel.innerHTML = `<div class="grid g-2">
          ${ui.card('Profile', ui.dl([
            ['User id', `<code>${ui.esc(u.id)}</code>`], ['Email', ui.esc(u.email)], ['Phone', ui.esc(u.phone)],
            ['Exam', ui.esc([u.exam, u.target_year].filter(Boolean).join(' · '))], ['City', ui.esc([u.area, u.city].filter(Boolean).join(', '))],
            ['Level', ui.esc(u.level)], ['Study time / style', ui.esc([u.study_time, u.study_style].filter(Boolean).join(' · '))],
            ['Profile visibility', +u.is_public ? 'Public' : 'Private'], ['Push notifications', u.push_ready ? ui.pill('Ready', 'ok') : ui.pill('No token')],
            ['Joined', ui.esc(u.created_at)], ['Last active', ui.stamp(u.last_active)],
          ]))}
          ${ui.card('Aspirant profile', a ? ui.dl([
            ['Branch', ui.esc(a.branch)], ['Attempt', ui.esc(a.attempt)], ['Daily hours', ui.esc(a.daily_hours)],
            ['Stage', ui.esc(a.prep_stage)], ['Strong subjects', ui.esc(subj(a.strong_subjects))],
            ['Weak subjects', ui.esc(subj(a.weak_subjects))], ['Goal', ui.esc(a.goal)], ['AI language', ui.esc(a.language)],
          ]) : ui.empty('Not filled in yet', 'user'))}
        </div>`;
        break;
      case 'messages': {
        const l = mountList(panel, sub, { type: 'group_messages', noun: ['message', 'messages'], fixed, syncUrl: false, search: 'Search this user’s group messages',
          columns: groupMessageColumns({ showUser: false }), emptyText: 'No group messages' });
        wireRemove(panel, () => l.reload());
        break;
      }
      case 'dms': {
        const l = mountList(panel, sub, { type: 'direct_messages', noun: ['message', 'messages'], fixed, syncUrl: false, search: 'Search this user’s direct messages',
          columns: directMessageColumns({ showUser: false }), emptyText: 'No direct messages sent' });
        wireRemove(panel, () => l.reload());
        break;
      }
      case 'stories': {
        const l = mountList(panel, sub, { type: 'stories', noun: ['story', 'stories'], fixed, syncUrl: false, search: false,
          columns: storyColumns({ showUser: false }), emptyText: 'No stories' });
        wireRemove(panel, () => l.reload());
        break;
      }
      case 'posts':
        panel.innerHTML = '<div data-role="p" class="mb"></div><div data-role="c"></div>';
        mountList(panel.querySelector('[data-role=p]'), sub, { type: 'posts', noun: ['post', 'posts'], fixed, syncUrl: false, title: 'Posts', search: false, perPage: 10, columns: [
          { label: 'Post', render: x => `<div style="white-space:pre-wrap;max-width:520px">${ui.esc((x.body || '').slice(0, 400))}</div>`
            + (x.image_url ? `<a href="${ui.esc(x.image_url)}" target="_blank" rel="noopener">Photo</a>` : '') },
          { label: 'Likes', render: x => ui.num(x.like_count), cls: 'num' },
          { label: 'Reports', render: x => +x.reports ? ui.pill(x.reports, 'bad') : '0', cls: 'num' },
          { label: 'Status', render: x => ui.pill(x.status, { visible: 'ok', hidden: 'gold', deleted: 'bad' }[x.status]) },
          { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
        ], emptyText: 'No posts' });
        mountList(panel.querySelector('[data-role=c]'), sub, { type: 'post_comments', noun: ['comment', 'comments'], fixed, syncUrl: false, title: 'Comments', search: false, perPage: 10, columns: [
          { label: 'Comment', render: x => `<div style="white-space:pre-wrap;max-width:520px">${ui.esc((x.body || '').slice(0, 300))}</div>
            <div class="muted" style="font-size:12px">on: ${ui.esc(x.post_body || '')}</div>` },
          { label: 'Reports', render: x => +x.reports ? ui.pill(x.reports, 'bad') : '0', cls: 'num' },
          { label: 'Status', render: x => ui.pill(x.status, { visible: 'ok', hidden: 'gold', deleted: 'bad' }[x.status]) },
          { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
        ], emptyText: 'No comments' });
        panel.insertAdjacentHTML('beforeend', '<div class="muted" style="font-size:12px;margin-top:8px">Hide or delete posts and comments on the <a href="#/posts">Threads</a> page.</div>');
        break;
      case 'decks':
        mountList(panel, sub, { type: 'decks', noun: ['deck', 'decks'], fixed, syncUrl: false, search: 'Search this user’s decks', columns: [
          { label: 'Deck', render: x => `<div class="name">${ui.esc(x.title)}</div><div class="muted" style="font-size:12px">${ui.esc(x.subject)}</div>` },
          { label: 'Exam', render: x => ui.esc(x.exam || '—') },
          { label: 'Cards', render: x => ui.num(x.card_count), cls: 'num' },
          { label: 'Sessions', render: x => ui.num(x.sessions), cls: 'num' },
          { label: 'Public', render: x => ui.yesNo(x.is_public) },
          { label: 'Created', render: x => ui.day(x.created_at), cls: 'nowrap' },
        ] });
        break;
      case 'practice':
        mountList(panel, sub, { type: 'practice', noun: ['session', 'sessions'], fixed, syncUrl: false, search: false, columns: [
          { label: 'Deck', render: x => ui.esc(x.title || 'Deleted deck') + (+x.review_round ? ' ' + ui.pill('Review', 'blue') : '') },
          { label: 'Score', render: x => `${ui.num(x.known)}/${ui.num(x.total)} <span class="muted">(${ui.pct(+x.known, +x.total)})</span>`, cls: 'num' },
          { label: 'Time', render: x => ui.dur(x.duration_sec), cls: 'num' },
          { label: 'When', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
        ] });
        break;
      case 'ai':
        panel.innerHTML = `<div class="grid g-2">
          ${ui.card('Daily AI usage (last 14 days)', ui.table([
            { label: 'Date', render: x => ui.esc(x.usage_date) },
            { label: 'Chat', render: x => ui.num(x.chat_used), cls: 'num' },
            { label: 'Deck', render: x => ui.num(x.deck_used), cls: 'num' },
            { label: 'Quiz', render: x => ui.num(x.quiz_used), cls: 'num' },
          ], d.ai_usage, { emptyText: 'No AI usage yet' }), { pad: false })}
          <div data-role="chats"></div></div>`;
        mountList(panel.querySelector('[data-role=chats]'), sub, { type: 'ai_chats', noun: ['chat', 'chats'], fixed, syncUrl: false, title: 'AI tutor chats', search: false, perPage: 10, columns: [
          { label: 'Topic', render: x => ui.esc(x.topic) },
          { label: 'Msgs', render: x => ui.num(x.messages), cls: 'num' },
          { label: 'Updated', render: x => ui.stamp(x.updated_at, true), cls: 'nowrap' },
        ] });
        break;
      case 'groups':
        panel.innerHTML = ui.card('', ui.table([
          { label: 'Group', render: x => ui.esc(x.name) },
          { label: 'Exam', render: x => ui.esc(x.exam || '—') },
          { label: 'Joined', render: x => ui.day(x.joined_at), cls: 'nowrap' },
        ], d.groups, { emptyText: 'Not in any group' }), { pad: false });
        break;
      case 'payments':
        mountList(panel, sub, { type: 'payments', noun: ['payment', 'payments'], fixed, syncUrl: false, search: false, columns: [
          { label: 'Order', render: x => `<code>${ui.esc(x.order_id)}</code>` },
          { label: 'Amount', render: x => ui.rupees(x.amount_paise), cls: 'num' },
          { label: 'Plan', render: x => ui.esc(x.plan) },
          { label: 'Status', render: x => ui.statusPill(x.status) },
          { label: 'Created', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
          { label: 'Paid', render: x => x.paid_at ? ui.stamp(x.paid_at, true) : '—', cls: 'nowrap' },
        ], emptyText: 'No payments' });
        break;
    }
  };
  el.querySelector('[data-role=tabs]').addEventListener('click', e => { const b = e.target.closest('[data-tab]'); if (b) showTab(b.dataset.tab); });
  showTab(tab);

  el.querySelector('[data-act=grant]').onclick = async () => {
    const days = +el.querySelector('[data-role=days]').value;
    const ok = await ui.confirmDialog({ title: u.pro ? 'Extend Pro' : 'Grant Pro', confirmLabel: u.pro ? 'Extend' : 'Grant',
      message: `Give ${u.name || 'this user'} ${days} days of Monthly Standard${u.pro ? ' on top of their current plan' : ''}?` });
    if (!ok) return;
    try { await api('/admin/user-update', { method: 'POST', body: { id, action: 'grant_pro', days } }); ui.toast('Pro updated'); ctx.refresh(); }
    catch (err) { ui.toast(err.message, 'bad'); }
  };
  const bl = el.querySelector('[data-act=block]');
  if (bl) bl.onclick = async () => {
    const reason = await ui.confirmDialog({ title: `Block ${u.name || 'this user'}`, confirmLabel: 'Block', danger: true,
      message: 'They are signed out of the app on their next request and can\'t use it again until you unblock them. They disappear from partner search, stories and the Threads feed. Their old messages stay unless you remove them.',
      extra: `<label style="display:block;margin-top:12px">Reason (shown to them)<input data-value type="text" maxlength="255"
        placeholder="e.g. Spam in study groups" style="width:100%;margin-top:6px"></label>` });
    if (reason === false) return;
    try { await api('/admin/user-update', { method: 'POST', body: { id, action: 'block', reason: reason === true ? '' : reason } }); ui.toast('User blocked'); ctx.refresh(); }
    catch (err) { ui.toast(err.message, 'bad'); }
  };
  const ub = el.querySelector('[data-act=unblock]');
  if (ub) ub.onclick = async () => {
    const ok = await ui.confirmDialog({ title: 'Unblock', confirmLabel: 'Unblock',
      message: `${u.name || 'This user'} can use the app again and shows up in search, stories and the feed.` });
    if (!ok) return;
    try { await api('/admin/user-update', { method: 'POST', body: { id, action: 'unblock' } }); ui.toast('User unblocked'); ctx.refresh(); }
    catch (err) { ui.toast(err.message, 'bad'); }
  };
  const rv = el.querySelector('[data-act=revoke]');
  if (rv) rv.onclick = async () => {
    const ok = await ui.confirmDialog({ title: 'Revoke Pro', confirmLabel: 'Revoke', danger: true,
      message: `${u.name || 'This user'} goes back to the Free plan immediately. Payments are not refunded.` });
    if (!ok) return;
    try { await api('/admin/user-update', { method: 'POST', body: { id, action: 'revoke_pro' } }); ui.toast('Pro revoked'); ctx.refresh(); }
    catch (err) { ui.toast(err.message, 'bad'); }
  };
}
