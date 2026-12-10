import { api, list } from '../api.js';
import { setBadge } from '../app.js';
import * as ui from '../ui.js';

export const title = 'Dashboard';

const METRICS = [['signups', 'Sign-ups'], ['active', 'Active users'], ['practice', 'Practice'], ['ai', 'AI requests'], ['messages', 'Messages'], ['threads', 'Threads']];
let metric = 'signups';

export async function render(el, ctx) {
  const [s, pay] = await Promise.all([api('/admin/stats'), list('payments', { per_page: 6 })]);
  const u = s.users, c = s.content, r = s.revenue, ai = s.ai_today;
  setBadge('users', u.new_today);
  setBadge('inbox', c.contact_new);
  const t = s.threads || {}, ph = s.photo_doubts || {};
  setBadge('posts', (+t.reported_posts || 0) + (+t.reported_comments || 0));

  el.innerHTML = `
    ${ui.pageHead('Dashboard', `Live overview of RevisionDeck · updated ${new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`)}
    <div class="grid g-kpi mb">
      ${ui.kpi({ label: 'Total users', value: ui.num(u.total), icon: 'users', note: `<span class="delta-up">+${ui.num(u.new_today)}</span> today · +${ui.num(u.new_7d)} this week` })}
      ${ui.kpi({ label: 'Active users (7d)', value: ui.num(u.active_7d), icon: 'activity', tone: 'ok', note: `${ui.num(u.active_24h)} in the last 24h` })}
      ${ui.kpi({ label: 'Pro subscribers', value: ui.num(u.pro), icon: 'crown', tone: 'gold', note: `${ui.pct(u.pro, u.total)} of users` })}
      ${ui.kpi({ label: 'Revenue', value: ui.rupees(r.total_paise), icon: 'rupee', tone: 'ok', note: `${ui.rupees(r.paise_30d)} in last 30 days` })}
      ${ui.kpi({ label: 'AI requests today', value: ui.num(ai.chat + ai.deck + ai.quiz), icon: 'spark', tone: 'warn', note: `${ui.num(ai.users)} users · ${ui.num(ai.chat)} chat · ${ui.num(ai.deck)} deck · ${ui.num(ai.quiz)} quiz` })}
      ${ui.kpi({ label: 'Practice sessions', value: ui.num(c.practice_sessions), icon: 'target', note: `${ui.num(c.practice_7d)} this week · ${ui.num(c.cards_practised)} cards` })}
      ${ui.kpi({ label: 'Threads today', value: ui.num((+t.posts_today || 0) + (+t.comments_today || 0)), icon: 'activity',
          tone: (+t.reported_posts || 0) + (+t.reported_comments || 0) ? 'warn' : '',
          note: `${ui.num(t.posts_today)} posts · ${ui.num(t.comments_today)} comments${(+t.reported_posts || 0) + (+t.reported_comments || 0) ? ` · <a href="#/posts">${ui.num(+t.reported_posts + +t.reported_comments)} to review</a>` : ''}` })}
    </div>

    <div class="grid g-2-1 mb">
      <div class="card">
        <div class="card-head"><div><h2>Last 30 days</h2><div class="sub" data-role="total"></div></div>
          <div data-role="metrics">${ui.seg(METRICS, metric)}</div></div>
        <div class="card-body" data-role="chart"></div>
      </div>
      ${ui.card('Recent sign-ups', s.recent_users.length
        ? s.recent_users.map(x => `<div style="padding:7px 0">${ui.who({ ...x, user_id: x.id },
            { sub: `${ui.esc(x.email || x.phone || 'No contact')} · ${ui.ago(x.created_at)}` })}</div>`).join('')
        : ui.empty('No users yet'), { actions: '<a href="#/users">View all</a>' })}
    </div>

    <div class="grid g-3 mb">
      ${ui.card('Users by exam', ui.hbars(s.breakdown.exam))}
      ${ui.card('Users by city', ui.hbars(s.breakdown.city))}
      ${ui.card('Users by level', ui.hbars(s.breakdown.level))}
    </div>

    <div class="grid g-2-1 mb">
      ${ui.card('Recent payments', ui.table([
          { label: 'User', render: x => ui.who(x) },
          { label: 'Amount', render: x => ui.rupees(x.amount_paise), cls: 'num' },
          { label: 'Status', render: x => ui.statusPill(x.status) },
          { label: 'When', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
        ], pay.rows, { emptyText: 'No payments yet' }), { pad: false, actions: '<a href="#/payments">View all</a>' })}
      ${ui.card('App content', `<div class="stat-rows">
        ${[['Decks', c.decks], ['Public decks', c.public_decks], ['Cards', c.cards], ['Subject boxes', c.boxes],
           ['Study groups', c.groups], ['Group messages', c.group_messages], ['Direct messages', c.direct_messages],
           ['Polls & quizzes', c.polls], ['Partner connections', c.matches_accepted], ['Live stories', c.active_stories],
           ['AI tutor chats', c.ai_chats], ['Photo doubts (AI vision)', ph.vision_total], ['Scanned questions (OCR)', ph.scan_total],
           ['Threads posts', t.posts], ['Threads comments', t.comments], ['Active schedules', c.schedules_active]]
          .map(([k, v]) => `<div><span>${k}</span><b>${ui.num(v)}</b></div>`).join('')}</div>`)}
    </div>

    ${ui.card('Accounts', `<div class="grid g-kpi" style="gap:0">
      ${[['Signed in with Google', u.with_google], ['Push notifications ready', u.push_ready], ['Public profiles', u.public],
         ['New in last 30 days', u.new_30d], ['Unfinished checkouts', r.abandoned]]
        .map(([k, v]) => `<div style="padding:4px 0"><div class="kpi-label">${k}</div><div class="kpi-value" style="font-size:20px">${ui.num(v)}</div></div>`).join('')}
    </div>`)}`;

  const drawChart = () => {
    const data = s.series.map(d => ({ date: d.date, v: +d[metric] || 0 }));
    el.querySelector('[data-role=chart]').innerHTML = ui.barChart(data, { label: metric });
    const total = data.reduce((a, d) => a + d.v, 0);
    el.querySelector('[data-role=total]').textContent = `${ui.num(total)} in 30 days${metric === 'active' ? ' (sum of daily actives)' : ''}`;
  };
  el.querySelector('[data-role=metrics]').addEventListener('click', e => {
    const b = e.target.closest('[data-v]'); if (!b) return;
    metric = b.dataset.v;
    el.querySelectorAll('[data-role=metrics] button').forEach(x => x.classList.toggle('on', x === b));
    drawChart();
  });
  drawChart();
}
