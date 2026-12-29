'use strict';
// Manutencao: ve se vale a pena, roda tudo com um botao e mostra o andamento na propria tela.

const CARE_IDS = Object.keys(CARE_STEPS);
// quanto cada etapa pesa no total, pelo tempo que costuma levar
const CARE_WEIGHT = { CareImage: 65, CareFiles: 25, CareDisk: 7, CareDrive: 2, CareDns: 1 };
Object.assign(S, { care: null, careRun: null });
load.care = loader('care', 'care_check');
needs.care = () => { if (!S.careRun) load.care(); };

const carePct = (r) => (r.over ? 100 : Math.min(99, Math.round(CARE_IDS.reduce((a, id) => a + CARE_WEIGHT[id] * (r.done.has(id) ? 1 : id === r.now ? r.pct / 100 : 0), 0))));
const clock = (ms) => `${Math.floor(ms / 60000)}:${String(Math.floor(ms / 1000) % 60).padStart(2, '0')}`;
const CARE_SIZE = 2 * Math.PI * 86;

function careRing(pct, big, small, cls) {
  const s = icon(`<circle class="track" cx="100" cy="100" r="86"/><circle class="fill" cx="100" cy="100" r="86" stroke-dasharray="${CARE_SIZE}" stroke-dashoffset="${CARE_SIZE * (1 - pct / 100)}"/><circle class="runner" cx="100" cy="100" r="86" stroke-dasharray="46 ${CARE_SIZE}"/>`, '');
  s.setAttribute('viewBox', '0 0 200 200');
  return el('div', { className: `ring care-ring ${cls}`, id: 'careRing' }, s, el('div', {}, typeof big === 'string' ? el('strong', { id: 'carePct', textContent: big }) : big, small ? el('span', { id: 'careClock', textContent: small }) : null));
}
/// Atualiza so os numeros: refazer a tela a cada porcentagem recomecaria a animacao.
function drawCare() {
  const r = S.careRun;
  if (!r || r.over || !$('careRing')) return;
  const pct = carePct(r);
  $('carePct').textContent = `${pct}%`;
  $('careClock').textContent = clock(Date.now() - r.start);
  $('careRing').querySelector('.fill').setAttribute('stroke-dashoffset', CARE_SIZE * (1 - pct / 100));
  $('careBar')?.setAttribute('aria-valuenow', pct);
}

const CARE_OK = icon('<path d="m6 12.500 4 4L18.500 8"/>', 'i care-mark');
const CARE_WARN = icon('<path d="M12 6.500v7M12 17.500h.01"/>', 'i care-mark');
const ago = (ms) => { const d = Math.floor((Date.now() - ms) / 864e5); return d < 1 ? t('careToday') : many(d, 'careDay', 'careDays'); };

/// Titulo, texto e motivos do estado atual.
function careVerdict() {
  const c = S.care;
  if (c.pending) return { cls: 'warn', head: t('carePending'), text: t('carePendingHint') };
  if (c.signs.length) return { cls: 'warn', head: t('careNow'), text: t('careNowHint'), why: c.signs.map(([id, n]) => l(CARE_SIGNS[id][n > 1 ? 1 : 0], n)) };
  if (c.due) return { cls: '', head: t(c.last ? 'careDue' : 'careFirst'), text: t(c.last ? 'careDueHint' : 'careFirstHint') };
  return { cls: 'fine', head: t('careFine'), text: t('careFineHint') };
}
/// Resumo do que a manutencao achou.
function careSummary(r) {
  const all = [...r.done.values()], has = (f) => all.some((x) => x.found === f);
  if (r.error) return { cls: 'warn', head: t('failed'), text: r.error };
  if (all.some((x) => x.st === 'error')) return { cls: 'warn', head: t('endedBad'), text: t('careSomeHint') };
  if (has('left')) return { cls: 'warn', head: t('careLeft'), text: t('careLeftHint') };
  if (has('restart') || r.reboot) return { cls: 'warn', head: t('careRestart'), text: t('careRestartHint') };
  if (has('fixed')) return { cls: 'fine', head: t('careFixed'), text: t('careFixedHint') };
  return { cls: 'fine', head: t('careClean'), text: t('careCleanHint') };
}

function careStep(id) {
  const r = S.careRun, x = CARE_STEPS[id], got = r?.done.get(id), now = r && !r.over && r.now === id;
  const words = { clean: ['cClean', 'on'], fixed: ['cFixed', 'on'], onedrive: ['cClean', 'on'], left: ['cLeft', 'warn'], restart: ['cRestart', 'warn'], done: ['rOk', 'on'], na: ['rNa', ''] };
  const [word, cls] = got ? (got.st === 'error' ? ['rError', 'bad'] : words[got.found] ?? words.done) : now ? ['cNow', 'will'] : r && !r.over ? ['cWait', ''] : ['', ''];
  return el('div', { className: `row plain step${now ? ' doing' : ''}` },
    el('span', { className: `glyph ${got ? cls : ''}` }, icon(got ? (cls === 'on' ? SEV.ok[0] : cls === '' ? '<path d="M7 12h10"/>' : SEV.warn[0]) : x.icon)),
    el('div', { className: 'text' }, el('b', { textContent: l(x.t) }), p(got?.msg ?? (got?.found === 'onedrive' ? t('careOneDrive') : l(x.d)))),
    el('span', { className: `state ${cls}`, textContent: word ? t(word) : x.cmd }));
}

pages.care = () => {
  const r = S.careRun, running = r && !r.over;
  const steps = el('section', {}, el('h2', { textContent: t('careWhat') }), el('div', { className: 'list' }, CARE_IDS.map(careStep)));
  const hero = (ring, body) => el('div', { className: 'panel care' }, ring, body);
  const head = title(l(PAGES.care), t('careHint'));
  if (running) {
    const name = r.now ? l(CARE_STEPS[r.now].t) : t('waitAdmin');
    return [...head, hero(careRing(carePct(r), `${carePct(r)}%`, clock(Date.now() - r.start), r.now ? 'live' : 'live wait'),
      el('div', { id: 'careBar', role: 'progressbar', aria: { valuemin: 0, valuemax: 100, valuenow: carePct(r), label: t('careRunning') } },
        el('h2', { className: 'big', textContent: t(r.now ? 'careRunning' : 'careAsk') }), el('p', { className: 'hint', textContent: name, aria: { live: 'polite' } }), p(t('careKeep'), 'hint'))), steps];
  }
  if (!r && !S.care) return [...head, hero(careRing(0, '…', '', 'live'), el('div', {}, el('h2', { className: 'big', textContent: t('careLook') }), p(t('careLookHint'), 'hint'))), steps];
  if (!r && S.care === 'error') return [...head, hero(careRing(0, CARE_WARN, '', 'warn'), el('div', {}, el('h2', { className: 'big', textContent: t('careUnknown') }), p(t('careUnknownHint'), 'hint'), careButtons('main'))), steps];
  const v = r ? careSummary(r) : careVerdict();
  const small = r ? t('careTook', clock(r.over - r.start)) : S.care.last ? ago(S.care.last) : '';
  return [...head, hero(careRing(v.cls ? 100 : 0, v.cls === 'fine' ? CARE_OK : v.cls === 'warn' ? CARE_WARN : icon(ICONS.care, 'i care-mark'), small, v.cls),
    el('div', {}, el('h2', { className: 'big', tabIndex: -1, id: 'careHead', textContent: v.head }), p(v.text, 'hint'),
      v.why ? el('ul', { className: 'why' }, v.why.map((x) => el('li', { textContent: x }))) : null,
      careButtons(!r && v.cls === 'fine' ? '' : 'main', r))), steps];
};
function careButtons(main, r) {
  const reboot = r ? r.reboot : S.care?.pending;
  const again = r && !r.error && !r.reboot;
  return [el('div', { className: 'actions' },
    reboot ? btn(t('rebootNow'), askReboot, 'btn main', { id: 'care_boot' }) : null,
    again ? btn(t('done'), () => { S.careRun = null; load.care(true); render(); }, 'btn main', { id: 'care_done' })
      : btn(t(r?.error ? 'retry' : !r && main === '' ? 'careAnyway' : 'careGo'), runCare, `btn ${reboot ? '' : main}`, { id: 'care_go' })),
  r ? null : p(`${t('careTime')} ${t(S.hw?.laptop ? 'careLaptop' : 'admin')}`, 'hint tiny')];
}

async function runCare() {
  if (busy) return;
  busy = true;
  const r = S.careRun = { start: Date.now(), now: null, pct: 0, done: new Map(), over: 0, error: '', reboot: false };
  $('nav').inert = true; // trocar de tela no meio deixaria botoes que nao respondem
  render();
  $('main').scrollTop = 0;
  const stop = await listen('progress', ({ payload: e }) => {
    if (e.now) { if (!r.now) r.start = Date.now(); r.now = e.now; r.pct = 0; render(); }
    if (e.pct !== undefined) r.pct = e.pct;
    if (e.id) { r.done.set(e.id, e); render(); }
    drawCare();
  });
  const timer = setInterval(drawCare, 1000);
  let end;
  try { end = await invoke('run', { op: 'care', ids: CARE_IDS, restore: false }); } catch (e) { end = { error: String(e) }; }
  await new Promise((ok) => setTimeout(ok, 80)); // ultimos avisos ainda podem estar chegando
  stop();
  clearInterval(timer);
  busy = false;
  $('nav').inert = false;
  if (end.cancelled) { S.careRun = null; toast(t('cancelledHint')); } else {
    Object.assign(r, { over: Date.now(), error: end.error ?? '', reboot: Boolean(end.reboot) });
    if (r.reboot) S.reboot = true;
    await load.care(true);
  }
  render();
  $('main').scrollTop = 0; // o resultado fica no alto
  $('careHead')?.focus({ preventScroll: true });
}
