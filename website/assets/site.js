// RevisionDeck website behaviour.
// ---- Site settings: edit these two values when they're ready. ----
const SITE = {
  // Google Play / APK link. Empty = buttons say "Coming soon".
  downloadUrl: '',
  // Public support email shown on Contact and legal pages. Empty = the email lines are hidden.
  supportEmail: '',
};

// Download buttons
document.querySelectorAll('[data-download]').forEach(a => {
  if (SITE.downloadUrl) {
    a.href = SITE.downloadUrl;
    a.rel = 'noopener';
  } else {
    a.href = '#download';
    if (a.classList.contains('store')) a.querySelector('small').textContent = 'COMING SOON ON';
  }
});
document.querySelectorAll('[data-download-note]').forEach(el => {
  el.textContent = SITE.downloadUrl ? 'Free to download for Android' : 'Android app launching soon on Google Play';
});

// Support email
document.querySelectorAll('[data-email]').forEach(el => {
  if (SITE.supportEmail) {
    const a = document.createElement('a');
    a.href = 'mailto:' + SITE.supportEmail;
    a.textContent = SITE.supportEmail;
    el.replaceChildren(a);
  } else {
    el.closest('[data-email-block]')?.remove();
  }
});

// Contact form -> backend/api/public/contact (served from the same domain).
const form = document.querySelector('[data-contact-form]');
if (form) {
  const status = form.querySelector('.cform-status');
  const btn = form.querySelector('button[type=submit]');
  const say = (msg, cls = '') => { status.textContent = msg; status.className = 'cform-status ' + cls; };
  form.addEventListener('submit', async e => {
    e.preventDefault();
    if (!form.reportValidity()) return;
    btn.disabled = true; say('Sending…');
    try {
      const res = await fetch('backend/api/public/contact', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(new FormData(form))),
      });
      const d = await res.json().catch(() => ({}));
      if (!res.ok || d.success === false) throw new Error(d.error || d.message || 'Could not send. Please try again.');
      form.reset();
      say(d.message || 'Thanks! We\'ll get back to you soon.', 'ok');
    } catch (err) {
      say(err.message, 'bad');
    } finally { btn.disabled = false; }
  });
}

// Footer year
document.querySelectorAll('[data-year]').forEach(el => { el.textContent = new Date().getFullYear(); });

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
    // Existing cards move forward with a CSS transition; a new card fades in at the back.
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
