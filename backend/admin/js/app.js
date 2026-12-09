// Admin app: auth, sidebar, hash router (#/page/param?query), theme, shortcuts.
import { api, session } from './api.js';
import { NAV, DEFAULT_ROUTE, findNav } from './nav.js';
import { esc, icon, loadingPage, card, empty } from './ui.js';

const $ = s => document.querySelector(s);
const shell = $('#shell'), content = $('#content');
let routeSeq = 0;

// ---------- auth ----------
function showLogin() {
  shell.classList.add('hidden');
  $('#login').classList.remove('hidden');
  setTimeout(() => $('#pw').focus(), 0);
}
function showShell() {
  $('#login').classList.add('hidden');
  shell.classList.remove('hidden');
}
session.onExpired = showLogin;

$('#loginForm').addEventListener('submit', async e => {
  e.preventDefault();
  const btn = $('#loginBtn');
  btn.disabled = true; btn.textContent = 'Signing in…'; $('#loginErr').textContent = '';
  try {
    const d = await api('/admin/login', { method: 'POST', body: { password: $('#pw').value } });
    session.set(d.token);
    $('#pw').value = '';
    showShell(); route();
  } catch (err) {
    $('#loginErr').textContent = err.message;
  }
  btn.disabled = false; btn.textContent = 'Sign in';
});

$('#logoutBtn').innerHTML = `${icon('logout')}<span>Sign out</span>`;
$('#logoutBtn').onclick = () => { session.clear(); showLogin(); };

// ---------- theme ----------
function paintThemeBtn() {
  const dark = document.documentElement.dataset.theme === 'dark';
  $('#themeBtn').innerHTML = `${icon(dark ? 'sun' : 'moon')}<span>${dark ? 'Light mode' : 'Dark mode'}</span>`;
}
$('#themeBtn').onclick = () => {
  const next = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
  document.documentElement.dataset.theme = next;
  localStorage.setItem('rd_admin_theme', next);
  paintThemeBtn();
};
paintThemeBtn();

// ---------- sidebar ----------
$('#nav').innerHTML = NAV.map(s => `<div class="nav-section">${esc(s.section)}</div>` +
  s.items.map(it => `<a class="side-link" href="#/${it.id}" data-nav="${it.id}">${icon(it.icon)}<span>${esc(it.label)}</span>
    <span class="badge hidden" data-badge="${it.id}"></span></a>`).join('')).join('');
$('#menuBtn').innerHTML = icon('menu');
$('#menuBtn').onclick = () => shell.classList.toggle('nav-open');
$('#scrim').onclick = () => shell.classList.remove('nav-open');
$('#refreshBtn').innerHTML = icon('refresh');
$('#refreshBtn').onclick = () => route();

/** Shows a count bubble next to a sidebar item (0 hides it). */
export function setBadge(id, n) {
  const b = document.querySelector(`[data-badge="${id}"]`);
  if (!b) return;
  b.textContent = n > 99 ? '99+' : n;
  b.classList.toggle('hidden', !n);
}

// ---------- router ----------
function parseHash() {
  const h = location.hash.replace(/^#\/?/, '');
  const [path, qs] = h.split('?');
  return {
    parts: path.split('/').filter(Boolean).map(decodeURIComponent),
    query: Object.fromEntries(new URLSearchParams(qs || '')),
  };
}

function setCrumbs(items) {
  $('#crumbs').innerHTML = items.map((c, i) => i < items.length - 1
    ? `<a href="${esc(c.href)}">${esc(c.label)}</a><span>/</span>`
    : `<b>${esc(c.label)}</b>`).join('');
  document.title = `${items[items.length - 1].label} · RevisionDeck Admin`;
}

async function route() {
  if (!session.token) return showLogin();
  showShell();
  shell.classList.remove('nav-open');

  const { parts, query } = parseHash();
  const id = parts[0] || DEFAULT_ROUTE;
  const nav = findNav(id);
  if (!nav) { location.replace('#/' + DEFAULT_ROUTE); return; }
  const moduleName = parts.length > 1 && nav.detail ? nav.detail : id;

  document.querySelectorAll('[data-nav]').forEach(a => a.classList.toggle('active', a.dataset.nav === id));
  const seq = ++routeSeq;
  // Each render gets its own container, so a slow page can't overwrite the next one.
  const el = document.createElement('div');
  content.replaceChildren(el);
  el.innerHTML = loadingPage();
  $('#topActions').innerHTML = '';
  setCrumbs([{ label: nav.label }]);

  const ctx = {
    params: parts.slice(1),
    query,
    nav,
    isCurrent: () => seq === routeSeq,
    setCrumbs: items => { if (seq === routeSeq) setCrumbs(items); },
    setActions: html => { if (seq === routeSeq) $('#topActions').innerHTML = html; },
    /** Updates ?query in the URL without re-rendering. */
    setQuery(q) {
      const clean = Object.entries(q).filter(([k, v]) =>
        v !== '' && v !== undefined && v !== null && !(k === 'page' && +v <= 1));
      const qs = new URLSearchParams(clean).toString();
      history.replaceState(null, '', '#/' + parts.map(encodeURIComponent).join('/') + (qs ? '?' + qs : ''));
    },
    refresh: route,
  };

  try {
    const mod = await import(`./pages/${moduleName}.js`);
    if (seq !== routeSeq) return;
    await mod.render(el, ctx);
  } catch (err) {
    if (seq !== routeSeq) return;
    console.error(err);
    el.innerHTML = card('', `${empty(err.message || 'Something went wrong', 'alert')}
      <div style="text-align:center;margin-top:-16px;padding-bottom:16px"><button class="btn" id="retry">${icon('refresh')} Try again</button></div>`, { pad: false });
    el.querySelector('#retry').onclick = route;
  }
}

// Clickable table rows.
document.addEventListener('click', e => {
  if (e.target.closest('a, button, input, select, textarea')) return;
  const row = e.target.closest('[data-href]');
  if (row) location.hash = row.dataset.href.replace(/^#/, '');
});

// Shortcuts: "/" focuses search, "r" refreshes.
document.addEventListener('keydown', e => {
  if (e.target.closest('input, textarea, select') || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === '/') { const s = content.querySelector('input[type=search]'); if (s) { e.preventDefault(); s.focus(); } }
  if (e.key === 'r' && session.token && !document.querySelector('.modal-bg')) route();
});

window.addEventListener('hashchange', route);
if (!location.hash) history.replaceState(null, '', '#/' + DEFAULT_ROUTE);
route();
