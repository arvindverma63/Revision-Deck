import { api } from '../api.js';
import * as ui from '../ui.js';

export const title = 'System health';

export async function render(el) {
  const d = await api('/admin/system');
  const missingRequired = d.config.filter(c => c.required && !c.ok);
  const totalKb = d.tables.reduce((a, t) => a + (+t.size_kb || 0), 0);

  el.innerHTML = `${ui.pageHead('System health', 'Server, database and configuration status. Secret values are never shown.')}
    ${missingRequired.map(c => `<div class="alert bad">${ui.icon('alert')}<div><b>${ui.esc(c.label)}</b> is not configured (${ui.esc(c.key)}).</div></div>`).join('')}
    ${d.warnings.map(w => `<div class="alert">${ui.icon('alert')}<div>${ui.esc(w)}</div></div>`).join('')}
    <div class="grid g-kpi mb" style="margin-top:12px">
      ${ui.kpi({ label: 'PHP', value: ui.esc(d.server.php), icon: 'server' })}
      ${ui.kpi({ label: 'MySQL', value: ui.esc(String(d.server.mysql).split('-')[0]), icon: 'server' })}
      ${ui.kpi({ label: 'Database size', value: totalKb > 1024 ? (totalKb / 1024).toFixed(1) + ' MB' : ui.num(totalKb) + ' KB', icon: 'layers', note: `${d.tables.length} tables` })}
      ${ui.kpi({ label: 'Uploaded files', value: ui.num(d.uploads.files), icon: 'inbox', note: `${ui.num(d.uploads.size_kb)} KB on server` })}
      ${ui.kpi({ label: 'Razorpay mode', value: ui.esc(d.razorpay_mode), icon: 'card', tone: d.razorpay_mode === 'live' ? 'ok' : 'warn' })}
    </div>
    <div class="grid g-2 mb">
      ${ui.card('Configuration', ui.table([
        { label: 'Service', render: c => `${ui.esc(c.label)}<div class="muted" style="font-size:12px"><code>${ui.esc(c.key)}</code></div>` },
        { label: 'Status', render: c => c.ok ? ui.pill('Configured', 'ok') : ui.pill(c.required ? 'Missing' : 'Optional, not set', c.required ? 'bad' : '') },
      ], d.config), { pad: false })}
      ${ui.card('Server', ui.dl([
        ['Server time (UTC)', ui.esc(d.server.server_time)], ['Database time', ui.esc(d.server.db_time)],
        ['PHP timezone', ui.esc(d.server.timezone)], ['Web server', ui.esc(d.server.software)],
        ['Migrations shipped', `${d.migrations.length}<div class="muted" style="font-size:12px">${d.migrations.map(ui.esc).join(', ')}</div>`],
      ]))}
    </div>
    ${ui.card('Database tables', ui.table([
      { label: 'Table', render: t => `<code>${ui.esc(t.name)}</code>` },
      { label: 'Rows (approx.)', render: t => ui.num(t.approx_rows), cls: 'num' },
      { label: 'Size', render: t => ui.num(t.size_kb) + ' KB', cls: 'num' },
    ], d.tables), { pad: false, sub: 'Row counts come from MySQL statistics and can lag behind slightly' })}`;
}
