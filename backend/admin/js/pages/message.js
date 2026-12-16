// One contact message: sender details, the message, status, internal note, reply, the app account and earlier messages.
import { api } from '../api.js';
import { setBadge } from '../app.js';
import * as ui from '../ui.js';
import { TOPICS, TOPIC_TONE, STATUS_TONE } from './inbox.js';

export const title = 'Message';
const cap = s => s ? s[0].toUpperCase() + s.slice(1) : '';

/** "Chrome on Android 14" from a user agent, good enough for support. */
function device(ua) {
  if (!ua) return '';
  const os = /Android ([\d.]+)/.exec(ua)?.[0] || (/iPhone|iPad/.test(ua) ? 'iOS' : /Windows/.test(ua) ? 'Windows' : /Mac OS X/.test(ua) ? 'macOS' : /Linux/.test(ua) ? 'Linux' : '');
  const br = /Edg\//.test(ua) ? 'Edge' : /OPR\//.test(ua) ? 'Opera' : /SamsungBrowser/.test(ua) ? 'Samsung Internet' : /Chrome\//.test(ua) ? 'Chrome' : /Firefox\//.test(ua) ? 'Firefox' : /Safari\//.test(ua) ? 'Safari' : '';
  return [br, os].filter(Boolean).join(' on ') || 'Unknown';
}

export async function render(el, ctx) {
  const id = +ctx.params[0];
  const d = await api('/admin/contact', { query: { id } });
  if (!ctx.isCurrent()) return;
  const m = d.message, u = d.user;
  ctx.setCrumbs([{ label: 'Inbox', href: '#/inbox' }, { label: m.name }]);

  // Opening a new message marks it read.
  if (m.status === 'new') {
    api('/admin/contact-update', { method: 'POST', body: { id, status: 'read' } })
      .then(() => { m.status = 'read'; paintStatus(); bumpBadge(); }).catch(() => {});
  }

  const subject = `Re: your message to RevisionDeck${TOPICS[m.topic] ? ` (${TOPICS[m.topic]})` : ''}`;
  const quoted = m.message.split('\n').map(l => '> ' + l).join('\n');
  const mailto = `mailto:${encodeURIComponent(m.email)}?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(`Hi ${m.name.split(' ')[0]},\n\n\n\nThanks,\nRevisionDeck Support\n\n---\n${quoted}`)}`;
  const phoneDigits = (m.phone || '').replace(/\D+/g, '');
  const wa = phoneDigits ? `https://wa.me/${phoneDigits.length === 10 ? '91' + phoneDigits : phoneDigits}` : '';
  const copyBtn = (text, label) => `<button class="btn btn-sm btn-ghost" data-copy="${ui.esc(text)}" title="Copy ${label}">${ui.icon('layers')} Copy</button>`;

  el.innerHTML = `
    <div class="page-head"><div>
      <a href="#/inbox" class="muted" style="display:inline-flex;align-items:center;gap:4px">${ui.icon('back')} Back to Inbox</a>
      <h1 style="margin-top:6px">${ui.esc(m.name)}</h1>
      <p>${ui.pill(TOPICS[m.topic] || m.topic, TOPIC_TONE[m.topic] || '')} &nbsp;Received ${ui.stamp(m.created_at, true)} · ${ui.esc(ui.parseTime(m.created_at, true)?.toLocaleString() || '')}</p>
    </div>
    <div class="page-actions">
      <a class="btn btn-primary" href="${mailto}" data-reply>${ui.icon('chat')} Reply by email</a>
      <span data-role="status"></span>
    </div></div>

    <div class="grid g-2-1">
      <div class="grid" style="align-content:start">
        ${ui.card('Message', `<div class="msg-body">${ui.esc(m.message)}</div>`)}
        ${ui.card('Internal note', `<textarea data-role="note" rows="4" style="width:100%" placeholder="Only admins see this. E.g. refunded on 16 Dec, payment ID pay_…">${ui.esc(m.admin_note || '')}</textarea>
          <div style="display:flex;justify-content:space-between;align-items:center;margin-top:10px;gap:10px">
            <span class="muted" style="font-size:12.5px" data-role="noteinfo">${m.updated_at ? 'Last updated ' + ui.ago(m.updated_at, true) : ''}</span>
            <button class="btn btn-sm" data-role="savenote">Save note</button></div>`, { sub: 'Not visible to the sender' })}
        ${d.history.length ? ui.card(`Earlier messages from this sender <span class="count-chip">${d.history.length}</span>`,
          ui.table([
            { label: 'Topic', render: x => ui.pill(TOPICS[x.topic] || x.topic, TOPIC_TONE[x.topic] || '') },
            { label: 'Message', render: x => `<div class="msg-preview">${ui.esc(x.message)}</div>` },
            { label: 'Received', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
            { label: 'Status', render: x => ui.pill(cap(x.status), STATUS_TONE[x.status]) },
          ], d.history, { href: x => '#/inbox/' + x.id }), { pad: false }) : ''}
      </div>

      <div class="grid" style="align-content:start">
        ${ui.card('Contact details', `<div class="contact-rows">
          <div><span>${ui.icon('user')}</span><div><small>Name</small><b>${ui.esc(m.name)}</b></div></div>
          <div><span>${ui.icon('inbox')}</span><div><small>Email</small><a href="${mailto}">${ui.esc(m.email)}</a></div>${copyBtn(m.email, 'email')}</div>
          <div><span>${ui.icon('activity')}</span><div><small>Phone</small>${m.phone
            ? `<a href="tel:${ui.esc(m.phone.replace(/[^\d+]/g, ''))}">${ui.esc(m.phone)}</a> ${wa ? `· <a href="${wa}" target="_blank" rel="noopener">WhatsApp</a>` : ''}`
            : '<span class="muted">Not given</span>'}</div>${m.phone ? copyBtn(m.phone, 'phone') : ''}</div>
          <div><span>${ui.icon('target')}</span><div><small>Topic</small><b>${ui.esc(TOPICS[m.topic] || m.topic)}</b></div></div>
          <div><span>${ui.icon('clock')}</span><div><small>Received</small><b>${ui.esc(ui.parseTime(m.created_at, true)?.toLocaleString() || '—')}</b></div></div>
          ${m.page ? `<div><span>${ui.icon('layers')}</span><div><small>Sent from page</small><b>${ui.esc(m.page)}</b></div></div>` : ''}
          ${m.user_agent ? `<div><span>${ui.icon('server')}</span><div><small>Device</small><b title="${ui.esc(m.user_agent)}">${ui.esc(device(m.user_agent))}</b></div></div>` : ''}
        </div>`)}
        ${ui.card('App account', u
          ? `<a class="who" href="#/users/${encodeURIComponent(u.id)}" style="text-decoration:none">${ui.avatar(u.name, u.avatar_url, 'lg')}
              <div><div class="name">${ui.esc(u.name || 'No name')}</div><div class="sub">${ui.esc([u.exam, u.city].filter(Boolean).join(' · ') || '—')}</div>
              <div style="margin-top:4px">${ui.planPill(u.pro)}</div></div></a>
             ${ui.dl([['Joined', ui.day(u.created_at)], ['Last active', ui.stamp(u.last_active)], ['Phone in app', ui.esc(u.phone || '')]])}
             <a class="btn btn-sm" style="margin-top:12px" href="#/users/${encodeURIComponent(u.id)}">Open user ${ui.icon('next')}</a>`
          : `<div class="muted">No app account uses this email. They may have signed in with a different Google account; ask them in your reply.</div>`)}
      </div>
    </div>`;

  function paintStatus() {
    el.querySelector('[data-role=status]').innerHTML = ui.seg([['new', 'New'], ['read', 'Read'], ['resolved', 'Resolved']], m.status, 'data-status');
  }
  async function bumpBadge() {
    try { const x = await api('/admin/list', { query: { type: 'contact', status: 'new', per_page: 1 } }); setBadge('inbox', x.total); } catch (_) {}
  }
  paintStatus();

  el.addEventListener('click', async e => {
    const s = e.target.closest('[data-status]');
    if (s && s.dataset.status !== m.status) {
      try {
        await api('/admin/contact-update', { method: 'POST', body: { id, status: s.dataset.status } });
        m.status = s.dataset.status; paintStatus(); bumpBadge(); ui.toast('Marked as ' + m.status);
      } catch (err) { ui.toast(err.message, 'bad'); }
    }
    const c = e.target.closest('[data-copy]');
    if (c) { navigator.clipboard?.writeText(c.dataset.copy).then(() => ui.toast('Copied')); }
  });
  el.querySelector('[data-role=savenote]').addEventListener('click', async e => {
    const btn = e.currentTarget; btn.disabled = true;
    try {
      await api('/admin/contact-update', { method: 'POST', body: { id, note: el.querySelector('[data-role=note]').value } });
      el.querySelector('[data-role=noteinfo]').textContent = 'Saved just now';
      ui.toast('Note saved');
    } catch (err) { ui.toast(err.message, 'bad'); }
    btn.disabled = false;
  });
}
