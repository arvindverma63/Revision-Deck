import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'AI usage';

const USD_INR = 88; // Rough conversion for the cost estimate.
const tok = n => { n = +n || 0; return n >= 1e6 ? (n / 1e6).toFixed(2) + 'M' : n >= 1e4 ? (n / 1e3).toFixed(1) + 'K' : ui.num(n); };
const money = usd => `₹${(usd * USD_INR).toLocaleString('en-IN', { maximumFractionDigits: usd * USD_INR < 10 ? 2 : 0 })}
  <span class="muted" style="font-size:12px">($${usd.toFixed(usd < 1 ? 4 : 2)})</span>`;
const featureLabel = f => {
  const known = {
    'ai/solve-doubt': 'AI Tutor chat', 'ai/solve-photo': 'Photo doubts', 'ai/transcribe': 'Voice doubts',
    'syllabus/get': 'Syllabus build', 'syllabus/notes': 'Syllabus notes', 'syllabus/ask': 'Syllabus: ask / add / change',
    'syllabus/test': 'Syllabus topic tests', 'admin/limit-check': 'Admin limit check',
  };
  return known[f] || (f ? f.replace(/[/_-]+/g, ' ').replace(/^\w/, c => c.toUpperCase()) : 'Background job');
};

/** A usage bar: used of limit, coloured by how full it is. */
function meter(label, used, limit, note) {
  const p = limit ? Math.min(100, used / limit * 100) : 0;
  const color = p >= 90 ? 'var(--bad)' : p >= 70 ? 'var(--warn)' : 'var(--ok)';
  return `<div class="hbar"><div class="top"><span>${label}</span><b>${ui.num(used)} / ${ui.num(limit)}
      <span class="muted" style="font-weight:500">(${p.toFixed(0)}%)</span></b></div>
    <div class="track" style="height:9px"><div class="fill" style="width:${p.toFixed(1)}%;background:${color}"></div></div>
    ${note ? `<div class="muted" style="font-size:12px;margin-top:4px">${note}</div>` : ''}</div>`;
}

/** A bar for money: label, spent of budget, coloured by how full it is. */
function moneyMeter(label, spent, budget, note) {
  const p = budget ? Math.min(100, spent / budget * 100) : 0;
  const color = p >= 90 ? 'var(--bad)' : p >= 70 ? 'var(--warn)' : 'var(--ok)';
  return `<div class="hbar"><div class="top"><span>${label}</span><b>${p.toFixed(0)}%</b></div>
    <div class="track" style="height:9px"><div class="fill" style="width:${p.toFixed(1)}%;background:${color}"></div></div>
    <div class="muted" style="font-size:12px;margin-top:4px">${note}</div></div>`;
}

/** Provider section: live Groq limits, tokens by model and feature, tokens per day, failures, estimated cost. */
async function mountProviders(box, ctx) {
  let days = [1, 7, 30].includes(+ctx.query.tdays) ? +ctx.query.tdays : 1;
  const draw = async () => {
    let d;
    try { d = await api('/admin/ai-usage', { query: { days } }); }
    catch (err) { box.innerHTML = ui.card('AI providers', ui.empty(err.message, 'alert')); return; }
    if (!ctx.isCurrent()) return;
    const period = { 1: 'today (UTC)', 7: 'last 7 days', 30: 'last 30 days' }[days];
    const calls = d.by_model.reduce((a, r) => a + +r.calls, 0);
    const failed = d.by_model.reduce((a, r) => a + +r.failed, 0);
    const tIn = d.by_model.reduce((a, r) => a + +r.input_tokens, 0);
    const tOut = d.by_model.reduce((a, r) => a + +r.output_tokens, 0);
    const limits = Object.fromEntries(d.limits.map(l => [l.model, l]));

    const groqCards = d.groq_models.map(m => {
      const l = limits[m], today = d.today[m] || { calls: 0, tokens: 0 };
      if (!l || l.limit_requests == null) {
        return `<div class="card"><div class="card-body"><b>${ui.esc(m)}</b>
          <div class="muted" style="margin-top:8px">No limit data yet. It fills in after the next AI request, or click "Check limits now".</div>
          <div class="muted" style="font-size:12px;margin-top:6px">${ui.num(today.calls)} calls · ${tok(today.tokens)} tokens today</div></div></div>`;
      }
      const usedReq = l.limit_requests - l.remaining_requests, usedTok = l.limit_tokens - l.remaining_tokens;
      return `<div class="card"><div class="card-body">
        <div style="display:flex;justify-content:space-between;gap:8px;align-items:center">
          <b>${ui.esc(m)}</b>${ui.pill(l.remaining_requests <= 0 ? 'Limit reached' : `${ui.num(l.remaining_requests)} left today`, l.remaining_requests <= 0 ? 'bad' : l.remaining_requests < l.limit_requests * 0.2 ? 'warn' : 'ok')}
        </div>
        ${meter('Requests per day', usedReq, l.limit_requests, l.reset_requests ? `Frees up again in ${ui.esc(l.reset_requests)}` : '')}
        ${meter('Tokens per minute (at the last request)', usedTok, l.limit_tokens, l.reset_tokens ? `Refills in ${ui.esc(l.reset_tokens)}` : '')}
        <div class="muted" style="font-size:12px;margin-top:8px">Our logs: ${ui.num(today.calls)} calls · ${tok(today.tokens)} tokens today ·
          limits updated ${ui.stamp(l.updated_at, true)}</div>
      </div></div>`;
    }).join('');

    const geminiRows = d.by_model.filter(r => r.provider === 'gemini');
    const featMax = Math.max(1, ...d.by_feature.map(f => +f.tokens));

    const b = d.budget || {};
    const inr = v => '₹' + (+v || 0).toLocaleString('en-IN', { maximumFractionDigits: (+v || 0) < 100 ? 2 : 0 });
    const margin = (+b.pro_income_30d_inr || 0) - (+b.ai_cost_30d_inr || 0);
    const budgetCard = ui.card('Daily AI budget', `
      ${b.free_paused ? `<div class="alert bad">${ui.icon('alert')}<div><b>Free AI is paused for today.</b> The budget is used up;
        Free users see a "try again after midnight UTC or go Pro" message. Pro users are not affected.</div></div>` : ''}
      ${+b.budget_inr > 0
        ? moneyMeter(`Spent today (UTC): ${inr(b.spent_inr)} of ${inr(b.budget_inr)}`, +b.spent_inr, +b.budget_inr,
            `Free AI pauses at ${inr(b.budget_inr)} and comes back at midnight UTC (5:30 AM IST). Pro users always keep AI.`)
        : `<div class="muted">No daily limit: Free users are never paused. Today so far: <b>${inr(b.spent_inr)}</b>.</div>`}
      <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-top:12px">
        <label class="muted" for="budgetIn">Daily budget (₹, 0 = no limit)</label>
        <input id="budgetIn" type="number" min="0" step="5" value="${+b.budget_inr || 0}" style="width:110px" class="input">
        <button class="btn btn-primary" data-role="saveBudget">Save</button>
      </div>
      <div class="grid g-kpi" style="margin-top:14px;gap:0">
        ${[['Pro income (30 days)', inr(b.pro_income_30d_inr), 'Paid orders'],
           ['AI cost (30 days)', inr(b.ai_cost_30d_inr), 'At paid Groq prices'],
           [margin >= 0 ? 'Left after AI' : 'Loss on AI', `<span style="color:var(${margin >= 0 ? '--ok' : '--bad'})">${inr(Math.abs(margin))}</span>`, 'Before payment fees'],
           ['Average AI cost a day', inr(b.avg_daily_cost_inr), `Last 7 days · suggested budget ${inr(Math.max(10, (b.pro_income_30d_inr || 0) / 30 * 0.5))}/day`]]
          .map(([k, v, n]) => `<div style="padding:4px 0"><div class="kpi-label">${k}</div><div class="kpi-value" style="font-size:20px">${v}</div><div class="kpi-note">${n}</div></div>`).join('')}
      </div>`, { sub: 'Keeps AI spending under control: when the day\'s budget is used, only Free users pause' });

    box.innerHTML = `
      ${budgetCard}
      <div style="height:16px"></div>
      ${ui.card('Groq limits (live)', `<div class="grid g-2" style="gap:12px">${groqCards}</div>
        <div class="muted" style="font-size:12px;margin-top:10px">Groq sends these numbers with every reply. The request limit is per day and the
          token limit is per minute, for the whole app. On the paid plan they are much higher.</div>`,
        { sub: 'How much of the AI allowance is left', actions: `<button class="btn" data-role="check">${ui.icon('refresh')} Check limits now</button>` })}
      <div style="height:16px"></div>
      ${ui.card('AI calls and tokens', `
        <div style="margin-bottom:14px">${ui.seg([[1, 'Today'], [7, '7 days'], [30, '30 days']], days)}</div>
        <div class="grid g-kpi mb">
          ${ui.kpi({ label: 'AI calls', value: ui.num(calls), icon: 'spark', note: period })}
          ${ui.kpi({ label: 'Tokens used', value: tok(tIn + tOut), icon: 'activity', note: `${tok(tIn)} in · ${tok(tOut)} out` })}
          ${ui.kpi({ label: 'Failed calls', value: ui.num(failed), icon: 'alert', tone: failed ? 'warn' : 'ok', note: calls ? ui.pct(failed, calls) + ' of calls' : '' })}
          ${ui.kpi({ label: 'Cost at paid Groq prices', value: money(d.cost_usd.period), icon: 'rupee', tone: 'ok', note: `${money(d.cost_usd.last_30d)} over 30 days` })}
        </div>
        ${ui.table([
          { label: 'Model', render: r => `${ui.esc(r.model)}<div>${ui.pill(r.provider, r.provider === 'groq' ? 'blue' : 'warn')}</div>` },
          { label: 'Calls', render: r => ui.num(r.calls), cls: 'num' },
          { label: 'Failed', render: r => +r.failed ? `<span style="color:var(--bad)">${ui.num(r.failed)}</span>` : '0', cls: 'num' },
          { label: 'Input', render: r => tok(r.input_tokens), cls: 'num' },
          { label: 'Output', render: r => tok(r.output_tokens), cls: 'num' },
          { label: 'Total tokens', render: r => `<b>${tok(r.tokens)}</b>`, cls: 'num' },
          { label: 'Avg time', render: r => (r.avg_ms / 1000).toFixed(1) + 's', cls: 'num' },
        ], d.by_model, { emptyText: 'No AI calls logged in this period' })}`,
        { sub: d.logging_since ? `Logged since ${ui.esc(String(d.logging_since).slice(0, 10))}` : 'Logging starts with the next AI request' })}
      <div class="grid g-2" style="margin-top:16px;gap:16px">
        ${ui.card('Tokens by feature', d.by_feature.length ? d.by_feature.map(f => `<div class="hbar"><div class="top">
            <span>${ui.esc(featureLabel(f.feature))} <span class="muted" style="font-size:12px">· ${ui.num(f.calls)} calls${+f.failed ? `, ${ui.num(f.failed)} failed` : ''}</span></span>
            <b>${tok(f.tokens)}</b></div><div class="track"><div class="fill" style="width:${(f.tokens / featMax * 100).toFixed(1)}%"></div></div></div>`).join('')
          : ui.empty('No AI calls in this period'), { sub: period })}
        ${ui.card('Gemini', `${d.gemini_configured ? '' : `<div class="alert">${ui.icon('alert')}<div>No Gemini key on the server.</div></div>`}
          ${geminiRows.length ? geminiRows.map(r => `<div class="hbar"><div class="top"><span>${ui.esc(r.model.replace('+search', ' + Google Search'))}</span>
            <b>${ui.num(r.calls)} calls · ${tok(r.tokens)}</b></div></div>`).join('') : `<div class="muted">No Gemini calls in this period.</div>`}
          <div class="muted" style="font-size:12px;margin-top:10px">Google doesn't send limit numbers with replies. See the rate-limit page in
            <a href="https://aistudio.google.com/" target="_blank" rel="noopener">Google AI Studio</a> for the free-tier allowance.
            Calls marked "Google Search" use the separate daily search allowance.</div>`, { sub: period })}
      </div>
      <div style="height:16px"></div>
      ${ui.card('Tokens per day', ui.barChart(d.daily.map(x => ({ date: x.date, v: x.tokens })), { label: 'Tokens' }), { sub: 'All providers, last 30 days (UTC)' })}
      <div style="height:16px"></div>
      ${ui.card('Recent failed AI calls', ui.table([
        { label: 'When', render: r => ui.stamp(r.created_at, true), cls: 'nowrap' },
        { label: 'Model', render: r => ui.esc(r.model) },
        { label: 'Feature', render: r => ui.esc(featureLabel(r.feature)) },
        { label: 'Error', render: r => `<span style="font-size:12.5px">${ui.esc(r.error || '')}</span>` },
      ], d.failures, { emptyText: 'No failed AI calls' }), { pad: false, sub: 'Rate limits show up here as errors from the provider' })}`;

    box.querySelector('[data-role=saveBudget]').onclick = async e => {
      const btn = e.currentTarget, v = +box.querySelector('#budgetIn').value;
      if (!(v >= 0)) { ui.toast('Enter 0 or more', 'bad'); return; }
      btn.disabled = true;
      try { await api('/admin/ai-usage', { method: 'POST', body: { action: 'budget', daily_inr: v } }); ui.toast(v ? `Daily budget set to ₹${v}` : 'Daily limit turned off', 'ok'); }
      catch (err) { ui.toast(err.message, 'bad'); }
      draw();
    };
    box.querySelector('[data-role=check]').onclick = async e => {
      const b = e.currentTarget; b.disabled = true; b.textContent = 'Checking…';
      try { await api('/admin/ai-usage', { method: 'POST', body: { action: 'check' } }); ui.toast('Limits updated', 'ok'); }
      catch (err) { ui.toast(err.message, 'bad'); }
      draw();
    };
    box.querySelectorAll('.seg [data-v]').forEach(btn => btn.onclick = () => {
      days = +btn.dataset.v; ctx.setQuery({ ...ctx.query, tdays: days === 1 ? '' : days }); draw();
    });
  };
  await draw();
}

export async function render(el, ctx) {
  const s = await api('/admin/stats');
  const ai = s.ai_today;
  const ph = s.photo_doubts || {};
  const series = s.series.map(d => ({ date: d.date, v: +d.ai || 0 }));
  const total30 = series.reduce((a, d) => a + d.v, 0);
  let days = [1, 7, 30, 90].includes(+ctx.query.days) ? +ctx.query.days : 7;

  el.innerHTML = `${ui.pageHead('AI usage', 'Provider limits and tokens, then student usage: tutor chats (incl. photo doubts, 2 credits each), AI decks and quizzes. Student daily limits: Free 10 chat / 5 deck / 5 quiz, Pro 50 / 30 / 30.')}
    <div data-role="providers" class="mb"><div class="skeleton" style="height:220px"></div></div>
    <h2 style="font-size:16px;margin:8px 0 12px">Student usage</h2>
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

  mountProviders(el.querySelector('[data-role=providers]'), ctx);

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
