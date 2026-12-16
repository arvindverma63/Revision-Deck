// RevisionDeck website behaviour. Settings (download link, support email) live in _inc/config.php.

// Sticky header shadow
const header = document.querySelector('.header');
const onScroll = () => header && header.classList.toggle('scrolled', scrollY > 8);
addEventListener('scroll', onScroll, { passive: true }); onScroll();

// Mobile menu
const toggle = document.querySelector('.menu-toggle');
const mobileNav = document.querySelector('.mobile-nav');
if (toggle && mobileNav) {
  toggle.addEventListener('click', () => {
    const open = mobileNav.classList.toggle('open');
    toggle.setAttribute('aria-expanded', open);
  });
  mobileNav.addEventListener('click', e => { if (e.target.closest('a')) { mobileNav.classList.remove('open'); toggle.setAttribute('aria-expanded', 'false'); } });
}

// Reveal on scroll
const io = 'IntersectionObserver' in window ? new IntersectionObserver(entries => {
  entries.forEach(en => { if (en.isIntersecting) { en.target.classList.add('in'); io.unobserve(en.target); } });
}, { threshold: 0.12 }) : null;
document.querySelectorAll('.reveal').forEach(el => io ? io.observe(el) : el.classList.add('in'));

// Contact form -> /backend/api/public/contact (read in the admin Inbox)
const form = document.querySelector('[data-contact-form]');
if (form) {
  const status = form.querySelector('.cform-status');
  const btn = form.querySelector('button[type=submit]');
  const done = document.querySelector('[data-contact-done]');
  const counter = form.querySelector('[data-count]');
  const say = (msg, cls = '') => { status.textContent = msg; status.className = 'cform-status ' + cls; };
  const params = new URLSearchParams(location.search);
  const topic = params.get('topic');
  if (topic && form.topic.querySelector(`option[value="${CSS.escape(topic)}"]`)) form.topic.value = topic;
  // Which page sent them here (same site only), for context in the Inbox.
  let from = '/contact';
  try { const r = new URL(document.referrer); if (r.origin === location.origin && r.pathname !== '/contact') from = r.pathname; } catch (_) {}
  const count = () => { if (counter) counter.textContent = `${form.message.value.length} / 4000`; };
  form.message.addEventListener('input', count); count();
  form.querySelectorAll('input, textarea').forEach(f => f.addEventListener('input', () => f.classList.remove('invalid')));

  form.addEventListener('submit', async e => {
    e.preventDefault();
    const bad = [...form.querySelectorAll('input[required], textarea[required], input[type=tel]')].filter(f => !f.checkValidity());
    const phone = form.phone?.value.trim();
    if (phone && !/^[+\d][\d\s\-()]{7,}$/.test(phone)) bad.push(form.phone);
    form.querySelectorAll('.invalid').forEach(f => f.classList.remove('invalid'));
    if (bad.length) {
      bad.forEach(f => f.classList.add('invalid'));
      bad[0].focus();
      say(bad[0] === form.phone ? 'Please check the phone number, or leave it empty.'
        : bad[0] === form.message ? 'Please write at least 10 characters.' : 'Please fill in the highlighted fields.', 'bad');
      return;
    }
    btn.disabled = true; say('Sending…');
    try {
      const body = Object.fromEntries(new FormData(form));
      body.page = from;
      const res = await fetch('/backend/api/public/contact', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      });
      const d = await res.json().catch(() => ({}));
      if (!res.ok || d.success === false) throw new Error(d.error || d.message || 'Could not send. Please try again.');
      form.reset(); count(); say('');
      if (done) {
        if (d.message) done.querySelector('[data-done-text]').textContent = d.message;
        form.hidden = true; done.hidden = false;
        done.scrollIntoView({ behavior: 'smooth', block: 'center' });
      } else say(d.message || 'Thanks! We\'ll get back to you soon.', 'ok');
    } catch (err) {
      say(err.message === 'Failed to fetch' ? 'No connection. Please check your internet and try again.' : err.message, 'bad');
    } finally { btn.disabled = false; }
  });
  document.querySelector('[data-contact-again]')?.addEventListener('click', () => { done.hidden = true; form.hidden = false; form.name.focus(); });
}
// Hero flashcard demo: swipe the top card every few seconds.
const CARDS = [
  { tag: 'GATE · Operating Systems', q: 'Which condition is NOT needed for deadlock?', a: '<b>Preemption.</b> Deadlock needs mutual exclusion, hold & wait, no preemption and circular wait.' },
  { tag: 'JEE · Physics', q: 'Escape velocity from Earth’s surface?', a: '<b>≈ 11.2 km/s</b>, from v = √(2gR).' },
  { tag: 'UPSC · Polity', q: 'Which Article deals with the Finance Commission?', a: '<b>Article 280</b> — constituted every five years by the President.' },
  { tag: 'NEET · Biology', q: 'Powerhouse of the cell?', a: '<b>Mitochondria</b> — site of aerobic respiration and ATP synthesis.' },
];
const stack = document.querySelector('[data-stack]');
if (stack && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  let i = 0, done = 0;
  const bar = document.querySelector('[data-progress]');
  const counter = document.querySelector('[data-counter]');
  const make = (c, cls) => {
    const d = document.createElement('div');
    d.className = 'fcard ' + cls;
    d.innerHTML = `<span class="tag"></span><div class="q"></div><div class="a"></div><span class="stamp">KNOW IT</span>`;
    d.querySelector('.tag').textContent = c.tag;
    d.querySelector('.q').textContent = c.q;
    d.querySelector('.a').innerHTML = c.a;
    return d;
  };
  stack.replaceChildren(make(CARDS[2], 'back2'), make(CARDS[1], 'back1'), make(CARDS[0], 'top'));
  setInterval(() => {
    const top = stack.querySelector('.top');
    top.classList.add('swipe-right');
    stack.querySelector('.back1').className = 'fcard top';
    stack.querySelector('.back2').className = 'fcard back1';
    i++;
    const next = make(CARDS[(i + 2) % CARDS.length], 'back2');
    next.style.opacity = '0';
    stack.prepend(next);
    requestAnimationFrame(() => requestAnimationFrame(() => { next.style.opacity = ''; }));
    setTimeout(() => top.remove(), 600);
    done = (done + 1) % 11;
    if (bar) bar.style.width = (30 + done * 6) + '%';
    if (counter) counter.textContent = `${12 + done} / 30`;
  }, 3200);
}

// Blog article: copy link, and highlight the table-of-contents entry for the section in view.
document.querySelectorAll('[data-copy-link]').forEach(b => b.addEventListener('click', () => {
  navigator.clipboard?.writeText(b.dataset.copyLink).then(() => { b.textContent = 'Copied!'; setTimeout(() => { b.textContent = 'Copy link'; }, 1800); });
}));
const tocLinks = [...document.querySelectorAll('.toc-box a')];
if (tocLinks.length && 'IntersectionObserver' in window) {
  const byId = new Map(tocLinks.map(a => [a.getAttribute('href').slice(1), a]));
  const io = new IntersectionObserver(entries => entries.forEach(e => {
    if (e.isIntersecting) { tocLinks.forEach(a => a.classList.remove('on')); byId.get(e.target.id)?.classList.add('on'); }
  }), { rootMargin: '-90px 0px -70% 0px' });
  byId.forEach((_, id) => { const h = document.getElementById(id); if (h) io.observe(h); });
}
