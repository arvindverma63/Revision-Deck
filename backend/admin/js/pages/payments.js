import { api } from '../api.js';
import { mountList } from '../list-page.js';
import * as ui from '../ui.js';

export const title = 'Payments';

export async function render(el, ctx) {
  const s = await api('/admin/stats');
  const r = s.revenue;
  el.innerHTML = `${ui.pageHead('Payments', 'Razorpay orders for the Monthly Standard plan.')}
    <div class="grid g-kpi mb">
      ${ui.kpi({ label: 'Total revenue', value: ui.rupees(r.total_paise), icon: 'rupee', tone: 'ok' })}
      ${ui.kpi({ label: 'Last 30 days', value: ui.rupees(r.paise_30d), icon: 'trend' })}
      ${ui.kpi({ label: 'Paid orders', value: ui.num(r.paid_count), icon: 'check', tone: 'ok' })}
      ${ui.kpi({ label: 'Unfinished checkouts', value: ui.num(r.abandoned), icon: 'alert', tone: 'warn',
        note: r.paid_count + r.abandoned ? `${ui.pct(r.paid_count, r.paid_count + r.abandoned)} conversion` : '' })}
      ${ui.kpi({ label: 'Active Pro users', value: ui.num(s.users.pro), icon: 'crown', tone: 'gold' })}
    </div>
    <div data-role="list"></div>`;

  mountList(el.querySelector('[data-role=list]'), ctx, {
    type: 'payments', noun: ['payment', 'payments'],
    search: 'Search order id, payment id, name or email',
    filters: [{ key: 'status', label: 'Status', options: [['', 'All statuses'], ['paid', 'Paid'], ['created', 'Started, not paid'], ['failed', 'Failed']] }],
    columns: [
      { label: 'User', render: x => ui.who(x) },
      { label: 'Amount', render: x => ui.rupees(x.amount_paise), cls: 'num' },
      { label: 'Plan', render: x => ui.esc(x.plan) },
      { label: 'Status', render: x => ui.statusPill(x.status) },
      { label: 'Order / payment', render: x => `<code>${ui.esc(x.order_id)}</code>${x.payment_id ? `<div class="muted" style="font-size:12px">${ui.esc(x.payment_id)}</div>` : ''}` },
      { label: 'Created', render: x => ui.stamp(x.created_at, true), cls: 'nowrap' },
      { label: 'Paid', render: x => x.paid_at ? ui.stamp(x.paid_at, true) : '—', cls: 'nowrap' },
    ],
    emptyText: 'No payments yet',
  });
}
