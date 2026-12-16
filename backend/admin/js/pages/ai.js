import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'AI usage';

export async function render(el, ctx) {
  const s = await api('/admin/stats');
  const ai = s.ai_today;
  const ph = s.photo_doubts || {};
  const series = s.series.map(d => ({ date: d.date, v: +d.ai || 0 }));
  const total30 = series.reduce((a, d) => a + d.v, 0);
  let days = [1, 7, 30, 90].includes(+ctx.query.days) ? +ctx.query.days : 7;

  el.innerHTML = `${ui.pageHead('AI usage', 'Tutor chats (incl. photo doubts, 2 credits each), AI deck generation and quizzes. Daily limits: Free 10 chat / 5 deck / 5 quiz, Pro 50 / 30 / 30.')}
    <div class="grid g-kpi mb">
      ${ui.kpi({ label: 'Requests today', value: ui.num(ai.chat + ai.deck + ai.quiz), icon: 'spark', tone: 'warn', note: `${ui.num(ai.users)} users` })}
      ${ui.kpi({ label: 'Tutor chats today', value: ui.num(ai.chat), icon: 'chat' })}
      ${ui.kpi({ label: 'Decks generated today', value: ui.num(ai.deck), icon: 'layers' })}
      ${ui.kpi({ label: 'Quizzes today', value: ui.num(ai.quiz), icon: 'target' })}
      ${ui.kpi({ label: 'Last 30 days', value: ui.num(total30), icon: 'trend', tone: 'ok', note: `${(total30 / 30).toFixed(1)} per day on average` })}
    </div>
    ${ui.card('Photo doubts', `<div class="grid g-kpi" style="gap:0">
      ${[['Photos sent to AI today', ph.vision_today, 'Handwriting / diagrams · 2 credits each'],
         ['Photos sent to AI (all time)', ph.vision_total, 'Vision model on Groq'],
         ['Scanned questions today', ph.scan_today, 'On-device OCR · text only, 1 credit'],
         ['Scanned questions (all time)', ph.scan_total, 'ML Kit, English + Hindi'],
         ['Students using photos (30d)', ph.users_30d, 'Either method']]
        .map(([k, v, n]) => `<div style="padding:4px 0"><div class="kpi-label">${k}</div><div class="kpi-value" style="font-size:20px">${ui.num(v)}</div><div class="kpi-note">${n}</div></div>`).join('')}
    </div>`, { sub: 'Questions students photographed in the AI Tutor' })}
    <div style="height:16px"></div>
    ${ui.card('AI requests per day', ui.barChart(series, { label: 'AI requests' }), { sub: 'Chat + deck + quiz, last 30 days' })}
    <div class="grid g-2 mb" style="margin-top:16px">
      <div data-role="top"></div>
      <div data-role="chats"></div>
    </div>`;

  const topEl = el.querySelector('[data-role=top]');
  const loadTop = () => mountList(topEl, { ...ctx, query: {}, setQuery() {} }, {
    type: 'ai_users', noun: ['user', 'users'], fixed: { days }, syncUrl: false, search: false, perPage: 10,
    title: 'Top AI users', sub: `<span data-role="days">${ui.seg([[1, 'Today'], [7, '7 days'], [30, '30 days'], [90, '90 days']], days)}</span>`,
    columns: [
      { label: 'User', render: x => ui.who(x, { sub: `${ui.num(x.days)} active day${+x.days === 1 ? '' : 's'}` }) },
      { label: 'Chat', render: x => ui.num(x.chat), cls: 'num' },
      { label: 'Deck', render: x => ui.num(x.deck), cls: 'num' },
      { label: 'Quiz', render: x => ui.num(x.quiz), cls: 'num' },
      { label: 'Total', render: x => `<b>${ui.num(x.total)}</b>`, cls: 'num' },
    ],
    emptyText: 'No AI usage in this period',
  });
  loadTop();
  topEl.addEventListener('click', e => {
    const b = e.target.closest('[data-role=days] [data-v]'); if (!b) return;
    days = +b.dataset.v; ctx.setQuery({ days: days === 7 ? '' : days }); loadTop();
  });

  mountList(el.querySelector('[data-role=chats]'), { ...ctx, query: {}, setQuery() {} }, {
    type: 'ai_chats', noun: ['chat', 'chats'], syncUrl: false, perPage: 10, title: 'Recent tutor chats', search: 'Search topic or user',
    columns: [
      { label: 'User', render: x => ui.who(x, { sub: '' }) },
      { label: 'Topic', render: x => `${ui.esc(x.topic)}<div class="muted" style="font-size:12px">${ui.esc(x.exam || '')}
          ${+x.photos ? ui.pill(`📷 ${x.photos} photo${+x.photos === 1 ? '' : 's'}`, 'blue') : ''}
          ${+x.scans ? ui.pill(`🔍 ${x.scans} scan${+x.scans === 1 ? '' : 's'}`) : ''}</div>` },
      { label: 'Msgs', render: x => ui.num(x.messages), cls: 'num' },
      { label: 'Updated', render: x => ui.stamp(x.updated_at, true), cls: 'nowrap' },
    ],
    emptyText: 'No tutor chats yet',
  });
}
