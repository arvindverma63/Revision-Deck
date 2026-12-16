// Threads moderation: public posts and comments from the app, with reports, replies, photos and hashtags.
import { api } from '../api.js';
import { mountList } from '../list-page.js';
import { setBadge } from '../app.js';
import * as ui from '../ui.js';

export const title = 'Threads';

const CATEGORIES = { general: 'General', exam: 'Exam news', result: 'Results', doubt: 'Doubts', resource: 'Resources', motivation: 'Motivation' };
const STATUS_TONE = { visible: 'ok', hidden: 'gold', deleted: 'bad' };
const TABS = [['posts', 'Posts'], ['comments', 'Comments']];

const statusCell = (x, attr) => `<div style="display:grid;gap:6px;justify-items:start">${ui.pill(x.status, STATUS_TONE[x.status])}
  <select ${attr}="${x.id}" aria-label="Change status">
    ${['visible', 'hidden', 'deleted'].map(s => `<option value="${s}" ${s === x.status ? 'selected' : ''}>${s[0].toUpperCase() + s.slice(1)}</option>`).join('')}
  </select></div>`;

const thumb = url => url
  ? `<a href="${ui.esc(url)}" target="_blank" rel="noopener"><img src="${ui.esc(url)}" alt="" style="width:56px;height:56px;object-fit:cover;border-radius:8px;flex:none"></a>`
  : '';

/** Post text with #hashtags highlighted. */
function richText(text, max = 400) {
  const t = (text || '').slice(0, max) + ((text || '').length > max ? '…' : '');
  return ui.esc(t).replace(/(^|[^\p{L}\p{M}\p{N}_&])#([\p{L}\p{M}\p{N}_]{2,40})/gu,
    (_, pre, tag) => `${pre}<a href="#/posts?q=${encodeURIComponent('#' + tag)}" style="color:var(--accent,#2a9ef1)">#${tag}</a>`);
}

export async function render(el, ctx) {
  const tab = ctx.query.tab === 'comments' ? 'comments' : 'posts';
  const s = await api('/admin/stats');
  const t = s.threads || {};
  setBadge('posts', (+t.reported_posts || 0) + (+t.reported_comments || 0));

  el.innerHTML = `${ui.pageHead('Threads', 'Public posts and comments from the app. Anything reported by 5 people is hidden until you review it.')}
    <div class="grid g-kpi mb">
      ${ui.kpi({ label: 'Posts', value: ui.num(t.posts), icon: 'activity', note: `+${ui.num(t.posts_today)} today · ${ui.num(t.posts_7d)} this week` })}
      ${ui.kpi({ label: 'Comments', value: ui.num(t.comments), icon: 'chat', note: `+${ui.num(t.comments_today)} today · ${ui.num(t.replies)} replies` })}
      ${ui.kpi({ label: 'Likes', value: ui.num((+t.post_likes || 0) + (+t.comment_likes || 0)), icon: 'trend', tone: 'ok', note: `${ui.num(t.post_likes)} on posts · ${ui.num(t.comment_likes)} on comments` })}
      ${ui.kpi({ label: 'Needs review', value: ui.num((+t.reported_posts || 0) + (+t.reported_comments || 0)), icon: 'alert', tone: 'warn', note: `${ui.num(t.reported_posts)} posts · ${ui.num(t.reported_comments)} comments reported · ${ui.num(t.hidden)} hidden` })}
      ${ui.kpi({ label: 'Posters (7d)', value: ui.num(t.posters_7d), icon: 'users', note: `${ui.num(t.photo_comments)} photo comments` })}
    </div>
    <div class="grid g-2-1 mb">
      <div>
        <div class="mb" data-role="tabs">${ui.seg(TABS, tab)}</div>
        <div data-role="list"></div>
      </div>
      ${ui.card('Trending hashtags', (t.tags || []).length
        ? `<div data-role="tags">${ui.hbars(t.tags)}</div><div class="muted" style="font-size:12px;margin-top:8px">Last 30 days · click a tag to see its posts</div>`
        : ui.empty('No hashtags yet'), { sub: 'Visible posts' })}
    </div>`;

  el.querySelector('[data-role=tabs]').addEventListener('click', e => {
    const b = e.target.closest('[data-v]'); if (!b) return;
    location.hash = b.dataset.v === 'comments' ? '#/posts?tab=comments' : '#/posts';
  });
  el.querySelector('[data-role=tags]')?.addEventListener('click', e => {
    const row = e.target.closest('.hbar'); if (!row) return;
    location.hash = '#/posts?q=' + encodeURIComponent(row.querySelector('span').textContent);
  });
  el.querySelectorAll('[data-role=tags] .hbar').forEach(r => { r.style.cursor = 'pointer'; });

  const listEl = el.querySelector('[data-role=list]');
  // Keep tab / post_id in the URL when the list writes its search, filters and page.
  const keep = tab === 'comments' ? { tab, post_id: ctx.query.post_id || '' } : {};
  const listCtx = { ...ctx, setQuery: q => ctx.setQuery({ ...q, ...keep }) };
  const list = tab === 'comments' ? mountComments(listEl, listCtx) : mountPosts(listEl, listCtx);

  el.addEventListener('change', async e => {
    const s = e.target.closest('[data-status], [data-cstatus]'); if (!s) return;
    const isComment = 'cstatus' in s.dataset;
    try {
      await api(isComment ? '/admin/comment-update' : '/admin/post-update',
        { method: 'POST', body: { id: +(s.dataset.status || s.dataset.cstatus), status: s.value } });
      ui.toast(`${isComment ? 'Comment' : 'Post'} ${s.value === 'visible' ? 'restored' : s.value}`);
      list.reload();
    } catch (err) { ui.toast(err.message, 'bad'); }
  });
}

function mountPosts(el, ctx) {
  return mountList(el, ctx, {
    type: 'posts', noun: ['post', 'posts'],
    search: 'Search text, #tag, exam or author',
    filters: [
      { key: 'status', label: 'Status', options: [['', 'All posts'], ['visible', 'Visible'], ['hidden', 'Hidden'], ['deleted', 'Deleted']] },
      { key: 'category', label: 'Category', options: [['', 'All categories'], ...Object.entries(CATEGORIES)] },
    ],
    columns: [
      { label: 'Author', render: x => `<a href="#/users/${encodeURIComponent(x.user_id)}" class="name">${ui.esc(x.name || 'Student')}</a>
          <div class="muted" style="font-size:12px">${ui.esc(x.exam || '')}</div>` },
      { label: 'Post', render: x => `<div style="display:flex;gap:10px;align-items:flex-start;max-width:520px">
          ${thumb(x.image_url)}<div style="white-space:pre-wrap">${richText(x.body)}</div></div>` },
      { label: 'Category', render: x => ui.pill(CATEGORIES[x.category] || x.category) },
      { label: 'Activity', render: x => `<div class="nowrap">♥ ${+x.like_count} · <a href="#/posts?tab=comments&post_id=${x.id}" title="View comments">💬 ${+x.comment_count}</a></div>
          ${+x.reports ? ui.pill(`${x.reports} report${+x.reports === 1 ? '' : 's'}`, 'bad') : ''}`, cls: 'nowrap' },
      { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Status', render: x => statusCell(x, 'data-status') },
    ],
    emptyText: 'No posts here',
  });
}

function mountComments(el, ctx) {
  const postId = +ctx.query.post_id || 0;
  return mountList(el, ctx, {
    type: 'post_comments', noun: ['comment', 'comments'],
    search: 'Search comment, post or author',
    sub: postId ? `Comments on post #${postId} · <a href="#/posts?tab=comments">show all</a>` : '',
    fixed: postId ? { post_id: postId } : {},
    filters: [
      { key: 'status', label: 'Status', options: [['', 'All comments'], ['visible', 'Visible'], ['hidden', 'Hidden'], ['deleted', 'Deleted']] },
    ],
    columns: [
      { label: 'Author', render: x => ui.who(x, { sub: x.parent_id ? 'Reply' : 'Comment' }) },
      { label: 'Comment', render: x => `<div style="display:flex;gap:10px;align-items:flex-start;max-width:440px">
          ${thumb(x.image_url)}<div style="white-space:pre-wrap">${x.body ? richText(x.body, 300) : '<span class="muted">Photo</span>'}</div></div>` },
      { label: 'On post', render: x => `<div class="muted" style="font-size:12.5px;max-width:240px">
          <a href="#/posts?q=${encodeURIComponent((x.post_body || '').slice(0, 40))}">#${x.post_id}</a> ${ui.esc((x.post_body || '').slice(0, 90))}${(x.post_body || '').length > 90 ? '…' : ''}
          ${x.post_status && x.post_status !== 'visible' ? ui.pill('post ' + x.post_status, STATUS_TONE[x.post_status]) : ''}</div>` },
      { label: 'Activity', render: x => `<div class="nowrap">♥ ${+x.like_count}</div>
          ${+x.reports ? ui.pill(`${x.reports} report${+x.reports === 1 ? '' : 's'}`, 'bad') : ''}`, cls: 'nowrap' },
      { label: 'Posted', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Status', render: x => statusCell(x, 'data-cstatus') },
    ],
    emptyText: 'No comments here',
  });
}
