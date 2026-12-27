'use strict';

const { invoke } = window.__TAURI__.core;
const { listen } = window.__TAURI__.event;
const win = window.__TAURI__.window.getCurrentWindow();
const $ = (id) => document.getElementById(id);

// ---------------------------------------------------------------- estado
const DEFAULTS = { theme: 'dark', accent: '#2468ff', winColor: false, density: 'cozy', scale: 100, motion: 'system', start: 'home', last: 'home', point: true, check: true, glass: true };
const prefs = { ...DEFAULTS };
try { Object.assign(prefs, JSON.parse(localStorage.prefs ?? '{}')); } catch { /* preferencias danificadas: usa o padrao */ }
if (prefs.accent === '#7aa5ff') prefs.accent = DEFAULTS.accent; // o azul antigo, mais fraco

const S = {
  lang: localStorage.lang === 'en' ? 1 : 0,
  page: PAGES[prefs.start === 'last' ? prefs.last : 'home'] ? (prefs.start === 'last' ? prefs.last : 'home') : 'home',
  profile: PROFILES[prefs.profile] ? prefs.profile : 'balanced',
  keep: new Set(prefs.keep ?? []), turnedOff: new Set(),
  hw: null, status: null, wanted: new Set(), ran: new Set(), open: new Set(),
  filter: 'profile', q: '',
  appTab: 'install', installed: null, removable: null, install: new Set(), remove: new Set(),
  programs: null, startup: null, names: new Map(), art: new Map(), progQ: '', progSort: 'name', progShared: false, left: [],
  sizes: null, clean: null, files: new Map(), health: null, dns: null, look: null,
  color: '#2468ff', colorBar: false, colorTitle: false, wall: 'Rings',
  reboot: false, winAccent: null,
  version: '', up: { st: 'idle' }, upLater: false, account: null,
};
const data = { tweaks: {}, apps: [], remove: [], clean: [] };

const fill = (text, a) => text.replace(/\{(\d)\}/g, (_, i) => a[i]);
const t = (key, ...a) => fill(TX[key][S.lang], a);
const l = (pair, ...a) => fill(pair?.[S.lang] ?? '', a);
const many = (n, one, more) => (n === 1 ? t(one, n) : t(more, n));
const things = (n) => many(n, 'thing1', 'thingN');
const savePrefs = () => { localStorage.prefs = JSON.stringify(prefs); };

function el(tag, props = {}, ...children) {
  const { data: ds, style, aria, ...rest } = props;
  const n = Object.assign(document.createElement(tag), rest);
  Object.assign(n.dataset, ds);
  for (const [k, v] of Object.entries(style ?? {})) n.style.setProperty(k, v);
  for (const [k, v] of Object.entries(aria ?? {})) n.setAttribute(`aria-${k}`, v);
  n.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
  return n;
}
function icon(paths, cls = 'i') {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  s.setAttribute('viewBox', '0 0 24 24');
  s.setAttribute('class', cls);
  s.setAttribute('aria-hidden', 'true');
  s.innerHTML = paths;
  return s;
}
const btn = (text, onclick, cls = 'btn', more = {}) => el('button', { type: 'button', className: cls, textContent: text, onclick, ...more });
const p = (text, className = '') => el('p', { textContent: text, className });
const title = (page, hint) => [el('h1', { textContent: page }), hint ? p(hint, 'hint') : null];

// ---------------------------------------------------------------- aparencia do app
function applyPrefs() {
  const root = document.documentElement;
  const theme = prefs.theme === 'system' ? (matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark') : prefs.theme;
  Object.assign(root.dataset, { theme, density: prefs.density, motion: prefs.motion, glass: prefs.glass ? 'on' : 'off' });
  win.setTheme?.(prefs.theme === 'system' ? null : theme)?.catch?.(() => {}); // o vidro da janela acompanha o tema
  root.style.fontSize = `${(16 * prefs.scale) / 100}px`;
  const wanted = Color.rgb((prefs.winColor && S.winAccent) || prefs.accent);
  const css = getComputedStyle(root);
  const grounds = ['--raised', '--surface', '--bg'].map((v) => Color.rgb(css.getPropertyValue(v).trim()));
  // o preenchimento fica o mais fiel possivel; o contraste alto (4,5:1) e do texto e dos icones na cor
  const main = Color.readable(wanted, grounds, theme === 'light' ? 1.4 : 2.5);
  root.style.setProperty('--accent', Color.hex(main));
  root.style.setProperty('--on-accent', Color.hex(Color.over(main)));
  root.style.setProperty('--accent-text', Color.hex(Color.readable(wanted, grounds, 4.5)));
  S.colorFixed = Color.hex(main) !== Color.hex(wanted);
  fit();
}
function fit() { document.body.classList.toggle('narrow', innerWidth / (prefs.scale / 100) < 820); }
function setPref(key, value) { prefs[key] = value; savePrefs(); applyPrefs(); render(); }

// ---------------------------------------------------------------- ajustes: o que esta ligado e o que falta
const LEVELS = Object.keys(PROFILES);
const profileSet = (id) => LEVELS.slice(0, LEVELS.indexOf(id) + 1).flatMap((x) => PROFILES[x].items);
const blocked = (id) => Boolean(NEEDS[id] && S.hw && !NEEDS[id].ok(S.hw));
const undoTime = (id) => S.status?.undo.find((u) => u[0] === id)?.[1];

// on, off, na, blocked, wait (vale ao reiniciar), offwait (desliga ao reiniciar), drift (voltou sozinho), once (acao que roda uma vez)
function stateOf(id) {
  const s = S.status?.tweaks[id];
  if (!s) return 'off';
  if (s === 'on' && data.tweaks[id]?.reboot && (S.turnedOff.has(id) || undoTime(`off${id}`) > S.status.boot)) return 'offwait';
  if (s === 'on' || s === 'na') return s;
  if (s === 'unknown') return S.ran.has(id) ? 'on' : 'once';
  if (blocked(id)) return 'blocked';
  const when = undoTime(id);
  if (when) return data.tweaks[id]?.reboot && when > S.status.boot ? 'wait' : 'drift';
  return 'off';
}
const isOn = (s) => s === 'on' || s === 'wait';
const usable = (s) => s !== 'na' && s !== 'blocked' && s !== 'offwait';
const canOff = (id) => Boolean(undoTime(id) || S.status?.reset.includes(id));
// perfil mais alto que tem o item, quando o escolhido nao tem
const othersOf = (id) => (profileSet(S.profile).includes(id) ? [] : Object.values(PROFILES).filter((x) => x.items.includes(id)));

/// Marcar a mao um item de outro perfil vale mais que o perfil, ate a pessoa escolher um perfil de novo.
function setWanted(id, on) {
  S.wanted[on ? 'add' : 'delete'](id);
  S.keep[on && othersOf(id).length ? 'add' : 'delete'](id);
  prefs.keep = [...S.keep];
  savePrefs();
}
function pickProfile(id) {
  S.profile = prefs.profile = id;
  S.keep.clear();
  prefs.keep = [];
  savePrefs();
  resetWanted();
  render();
}

function resetWanted() {
  const base = new Set(profileSet(S.profile));
  S.wanted = new Set(Object.keys(data.tweaks).filter((id) => {
    const s = stateOf(id);
    if (!usable(s)) return false;
    if (base.has(id) || S.keep.has(id)) return true;
    // ligado, mas so de outro perfil: desliga
    return (isOn(s) || s === 'drift') && !(othersOf(id).length && (s === 'drift' || canOff(id)));
  }));
}
function changes() {
  const on = [], off = [];
  for (const id of CATEGORIES.flatMap((c) => c.items)) {
    const s = stateOf(id);
    if (S.wanted.has(id) && usable(s) && !isOn(s)) on.push(id);
    if (!S.wanted.has(id) && isOn(s) && canOff(id)) off.push(id);
  }
  return { on, off, all: [...on, ...off] };
}

const nameOf = (id) => {
  if (S.names.has(id)) return S.names.get(id);
  if (/^off[A-Z]/.test(id)) return t('offOf', nameOf(id.slice(3)));
  if (id.startsWith('fix')) return t('fixOf', l(HEALTH[id.slice(3)]?.t, '…', '…'));
  return l(data.tweaks[id]?.title ?? EXTRA_NAMES[id] ?? data.clean.find((c) => c.id === id)?.title ?? data.remove.find((r) => r.id === id)?.name)
    || data.apps.find((a) => a.id === id)?.name || l(HEALTH[id]?.t, '…', '…') || id;
};

// ---------------------------------------------------------------- telas
const pages = {};

pages.home = () => {
  const h = S.hw;
  const size = (name, gb) => (gb > 1 ? `${name}, ${gb} GB` : name);
  const disk = { nvme: 'SSD NVMe', ssd: 'SSD', hdd: 'HD' };
  const rows = h
    ? [['cpu', h.cpu], ['gpu', h.gpu && size(h.gpu, h.vram_gb)], ['ram', h.ram_gb && `${h.ram_gb} GB`], ['disk', disk[h.disk]]]
    : ['cpu', 'gpu', 'ram', 'disk'].map((k) => [k, t('reading')]);
  const cards = Object.entries(PROFILES).map(([id, x], i) => el('label', { className: 'card spot' },
    el('input', { type: 'radio', name: 'profile', id: `p_${id}`, checked: id === S.profile, onchange: () => pickProfile(id) }),
    icon(x.icon, 'i glyph'),
    el('strong', { textContent: l(x.name) }), el('span', { className: 'who', textContent: l(x.who) }), el('span', { className: 'what', textContent: l(x.what) }),
    el('span', { className: 'meter' }, [0, 1, 2].map((n) => el('i', { className: n <= i ? 'on' : '' })), id === 'balanced' ? el('span', { textContent: t('pick') }) : null)));
  const a = S.account;
  return [
    a?.first && !prefs.welcomed ? el('div', { className: 'news', role: 'status' }, el('div', {}, el('b', { textContent: t('wTitle') }), p(t(a.auto ? 'wText' : 'wText2'))),
      btn(t('hide'), () => { prefs.welcomed = true; savePrefs(); render(); }, 'btn', { id: 'w_hide' }), a.auto ? btn(t('pwSet'), setPassword, 'btn main', { id: 'w_pw' }) : null) : null,
    ...alerts(),
    el('div', { className: 'panel hero' }, ring(), heroText(),
      el('dl', { className: 'specs' }, rows.map(([k, v]) => el('div', { title: v || '' }, icon(SPEC_ICONS[k]), el('dt', { textContent: t(k) }), el('dd', { textContent: v || t('unknown') }))))),
    el('fieldset', {}, el('legend', { textContent: t('focus') }), el('div', { className: 'cards' }, cards)),
    el('section', {}, el('h2', { textContent: t('quick') }), el('div', { className: 'tiles' }, quickTiles())),
  ];
};
const ALL_IDS = CATEGORIES.flatMap((c) => c.items);
const SPEC_ICONS = { cpu: GAINS.cpu[2], gpu: '<rect x="3" y="7" width="18" height="10" rx="2"/><circle cx="9" cy="12" r="2.500"/><circle cx="16" cy="12" r="2.500"/><path d="M6 17v3"/>', ram: GAINS.ram[2], disk: GAINS.disk[2] };
const ALERT = '<path d="M12 8v5M12 16.500h.01"/><path d="M12 3 2.500 20h19z"/>';
const driftIds = () => ALL_IDS.filter((id) => stateOf(id) === 'drift');
/// Quanto do nivel escolhido ja vale neste PC, de 0 a 100.
function levelDone() {
  const ids = profileSet(S.profile).filter((id) => ['na', 'blocked', 'once'].includes(stateOf(id)) === false);
  return S.status && ids.length ? Math.round((ids.filter((id) => isOn(stateOf(id))).length * 100) / ids.length) : 0;
}
let ringWas = 0;
function ring() {
  const done = levelDone(), name = l(PROFILES[S.profile].name), size = 2 * Math.PI * 62;
  const s = icon(`<circle class="track" cx="74" cy="74" r="62"/>${done || ringWas ? `<circle class="fill" cx="74" cy="74" r="62" stroke-dasharray="${size}" stroke-dashoffset="${size * (1 - ringWas / 100)}"/>` : ''}`, '');
  s.setAttribute('viewBox', '0 0 148 148');
  // a tela e refeita: comeca de onde estava e anda ate o valor novo
  requestAnimationFrame(() => requestAnimationFrame(() => { s.querySelector('.fill')?.setAttribute('stroke-dashoffset', size * (1 - done / 100)); ringWas = done; }));
  return el('div', { className: 'ring', role: 'img', ariaLabel: t('ringName', done, name) }, s, el('div', {}, el('strong', { textContent: S.status ? `${done}%` : '…' }), el('span', { textContent: t('ringOf', name) })));
}
function heroText() {
  if (!S.status) return el('div', {}, el('h1', { textContent: t('heroRead') }));
  const c = changes(), n = c.all.length, name = l(PROFILES[S.profile].name);
  const last = Math.max(0, ...S.status.undo.map((u) => u[1]));
  const foreign = c.off.filter((id) => othersOf(id).length).length;
  return el('div', {}, el('h1', { textContent: !n ? t('heroAll') : t(c.off.length ? 'heroMix' : 'heroTodo', n) }), p(t(n ? 'heroTodoHint' : 'heroAllHint', name), 'hint'),
    foreign ? p(many(foreign, 'homeOff1', 'homeOff'), 'hint') : null,
    el('div', { className: 'actions' }, btn(t('seeEach'), () => { S.filter = 'profile'; go('tweaks'); }, 'btn', { id: 'h_each' }), last ? btn(t('seeHistory'), () => go('history'), 'btn', { id: 'h_hist', title: t('homeUndo', when(last)) }) : null));
}
function alerts() {
  if (!S.status) return [];
  const box = (id, head, hint, action, run) => el('div', { className: 'alert', role: 'status' }, icon(ALERT), el('div', {}, el('b', { textContent: head }), hint ? p(hint) : null), btn(action, run, 'btn', { id }));
  const drift = driftIds();
  return [
    S.reboot || ALL_IDS.some((id) => stateOf(id) === 'wait') ? box('al_boot', t('homeReboot'), '', t('rebootNow'), askReboot) : null,
    drift.length ? box('al_drift', many(drift.length, 'driftTitle1', 'driftTitle'), t('driftHint', drift.map(nameOf).join(', ')), t('driftGo'), () => runOp('apply', drift, 'runApply')) : null,
  ];
}
function quickTiles() {
  const tile = (id, glyph, name, hint, run) => el('button', { type: 'button', className: 'tile spot', id: `q_${id}`, onclick: run }, icon(glyph), el('b', { textContent: name }), el('span', { textContent: hint }));
  const on = Array.isArray(S.startup) ? S.startup.filter((x) => x.on && !x.gone).length : null;
  return [
    tile('games', GAINS.fps[2], t('qGames'), t('qGamesHint'), () => { S.appTab = 'install'; go('apps'); }),
    tile('start', ICONS.startup, t('qStart'), on === null ? '…' : many(on, 'qStart1', 'qStartN'), () => go('startup')),
    tile('clean', ICONS.clean, t('qClean'), t('qCleanHint'), () => go('clean')),
    tile('dns', GAINS.net[2], t('qDns'), t('qDnsHint'), () => { go('tools'); if (!S.dns) testDns(); }),
  ];
}

pages.tweaks = () => {
  const chips = [['profile', t('chipProfile', l(PROFILES[S.profile].name))], ...CATEGORIES.map((c) => [c.id, l(c.name)]), ['all', t('chipAll')]];
  return [
    ...title(l(PAGES.tweaks), t('tweaksHint')),
    el('div', { className: 'tools' }, el('input', { type: 'search', id: 'q', className: 'search', placeholder: t('search'), ariaLabel: t('search'), value: S.q, oninput: (e) => { S.q = e.target.value; $('tweakList').replaceWith(tweakList()); } })),
    el('div', { className: 'chips' }, chips.map(([id, name]) => btn(name, () => { S.filter = id; S.q = ''; render(); $('main').scrollTop = 0; }, 'chip', { id: `f_${id}`, ariaPressed: String(S.filter === id && !S.q) }))),
    tweakList(),
  ];
};
const plain = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
function tweakList() {
  const q = plain(S.q.trim());
  const base = new Set(profileSet(S.profile));
  const match = (id) => {
    const c = data.tweaks[id];
    if (!c) return false;
    if (q) return plain([...c.title, ...c.desc, id].join(' ')).includes(q);
    return S.filter === 'all' || (S.filter === 'profile' && base.has(id));
  };
  const groups = CATEGORIES.map((c) => [c, c.items.filter((id) => data.tweaks[id] && (match(id) || (!q && S.filter === c.id)))]).filter((g) => g[1].length);
  return el('div', { id: 'tweakList' }, groups.length
    ? groups.map(([c, ids]) => el('section', {}, el('h2', { textContent: l(c.name) }), c.id === 'use' ? p(t('useHint'), 'hint') : null, el('div', { className: 'list' }, ids.map(tweakRow))))
    : p(t('nothing', S.q), 'empty'));
}
/// O que melhora (verde) e o que custa (amarelo), so com simbolo e palavra.
function gains(c) {
  const one = (k, dir) => el('span', { className: dir, title: `${t(dir)}: ${GAINS[k][S.lang]}` }, icon(GAINS[k][2]), GAINS[k][S.lang]);
  return el('span', { className: 'gains' }, (c.up ?? []).map((k) => one(k, 'up')), (c.down ?? []).map((k) => one(k, 'down')));
}
function tweakRow(id) {
  const c = data.tweaks[id], s = stateOf(id), want = S.wanted.has(id), on = isOn(s);
  const locked = !usable(s) || (on && !canOff(id));
  const [text, cls] = s === 'na' ? [t('stNa'), ''] : s === 'blocked' ? [t('stBlocked'), '']
    : s === 'offwait' ? [t('stWait'), 'warn'] : on && !want ? [t('stUndo'), 'will'] : s === 'wait' ? [t('stWait'), 'warn'] : on ? [t('stOn'), 'on']
      : want ? [t('stApply'), 'will'] : s === 'drift' ? [t('stDrift'), 'warn'] : s === 'once' ? [t('stOnce'), ''] : [t('stOff'), ''];
  // nas perguntas o texto fala do servico, nao do ajuste
  const word = c.use && !locked ? (on ? (want ? 'useOff' : 'useBack') : want ? 'useWill' : s === 'off' ? 'useOn' : '') : '';
  const box = el('input', { type: 'checkbox', className: 'cb', id: `t_${id}`, checked: usable(s) && want, disabled: locked, onchange: () => { setWanted(id, box.checked); render(); } });
  const open = S.open.has(id);
  // pergunta: "nao uso" liga o ajuste
  const answer = c.use && el('div', { className: 'seg', role: 'group', ariaLabel: l(c.use) }, [[false, 'yes'], [true, 'no']].map(([v, k]) => btn(t(k), () => { setWanted(id, v); render(); }, '', { id: `t_${id}_${k}`, ariaPressed: String(v === want), disabled: locked })));
  return el('div', { className: usable(s) ? 'row' : 'row off' },
    answer || box,
    el(answer ? 'div' : 'label', answer ? { className: 'text' } : { htmlFor: box.id }, el('b', { textContent: l(c.use ?? c.title) }), gains(c)),
    el('span', { className: `state ${word === 'useOff' ? '' : cls}`, textContent: word ? t(word) : text }),
    el('button', { type: 'button', className: 'exp', id: `x_${id}`, ariaExpanded: String(open), ariaLabel: t('more', l(c.title)), onclick: () => { S.open[open ? 'delete' : 'add'](id); render(); } }, icon('<path d="m6 9 6 6 6-6"/>')),
    open ? el('div', { className: 'detail' }, p(l(c.desc)),
      s === 'blocked' ? p(l(NEEDS[id].why)) : s === 'na' ? p(t('naWhy')) : null,
      p(`${t(`risk${c.risk}`)}. ${l(c.why)}`, `r${c.risk}`),
      c.src ? btn(t('source'), () => guard(invoke('open_source', { id })), 'link', { id: `s_${id}` }) : null,
      c.reboot ? p(`${t('reboot')}.`) : null,
      othersOf(id).length ? p(`${t('ofOther', othersOf(id).map((x) => l(x.name)).join(', '))}.`) : null,
      on ? p(t(undoTime(id) ? 'canUndo' : canOff(id) ? 'canReset' : 'before')) : null) : null);
}

const tabs = (key, list) => el('div', { className: 'chips' }, list.map(([id, name]) => btn(name, () => { S[key] = id; render(); }, 'chip', { id: `tab_${id}`, ariaPressed: String(S[key] === id) })));

pages.apps = () => [
  ...title(l(PAGES.apps), t(S.appTab === 'install' ? 'installHint' : 'removeHint')),
  tabs('appTab', [['install', t('tabInstall')], ['remove', t('tabRemove')]]),
  S.appTab === 'install' ? installList() : removeList(),
];
function pickRow(set, id, name, desc, state, disabled, pic) {
  const box = el('input', { type: 'checkbox', className: 'cb', id: `a_${id}`, checked: set.has(id), disabled, onchange: () => { set[box.checked ? 'add' : 'delete'](id); render(); } });
  return el('div', { className: pic ? 'row app' : 'row' }, box, pic ?? null, el('label', { htmlFor: box.id }, el('b', { textContent: name }), desc ? p(desc) : null), state ?? null);
}
function installList() {
  if (!S.installed) return p(t('reading'), 'empty');
  return [gameKit(), ...Object.entries(APP_CATS).filter(([cat]) => cat !== 'libs').map(([cat, name]) => el('section', {}, el('h2', { textContent: l(name) }), el('div', { className: 'list two' }, data.apps.filter((a) => a.cat === cat).map((a) => {
    const st = S.installed[a.id];
    if (a.url && st !== 'yes') return el('div', { className: 'row plain' }, el('div', { className: 'text' }, el('b', { textContent: a.name }), p(l(a.desc)), btn(t('page'), () => guard(invoke('open_page', { id: a.id })), 'link')));
    const state = st === 'yes' ? el('span', { className: 'state on', textContent: t('installed') }) : st === 'part' ? el('span', { className: 'state warn', textContent: t('part') }) : null;
    return pickRow(S.install, a.id, a.name, l(a.desc), state, st === 'yes');
  }))))];
}
function factoryList() {
  if (!S.removable) return p(t('reading'), 'empty');
  if (S.removable === 'error') return failed(() => load.removable(true));
  const here = data.remove.filter((r) => S.removable.includes(r.id));
  if (S.removable.includes('OneDrive')) here.push({ id: 'OneDrive', grp: 'ms', name: EXTRA_NAMES.OneDrive });
  if (!here.length) return null;
  const rec = here.filter((r) => r.rec);
  return [
    rec.length ? el('div', { className: 'actions' }, btn(t('pickRec', rec.length), () => { rec.forEach((r) => S.remove.add(r.id)); render(); })) : null,
    ...Object.entries(REMOVE_GROUPS).map(([g, name]) => [name, here.filter((r) => r.grp === g)]).filter((x) => x[1].length)
      .map(([name, list]) => el('section', {}, el('h2', { textContent: l(name) }), el('div', { className: 'list two' }, list.map((r) => pickRow(S.remove, r.id, l(r.name), r.id === 'OneDrive' ? t('oneDriveHint') : ''))))),
  ];
}
const failed = (again) => el('div', { className: 'empty' }, p(t('failLoad')), btn(t('retry'), again, 'link'));

const bytes = (n) => {
  const [v, u] = n >= 1024 ** 3 ? [n / 1024 ** 3, 'GB'] : n >= 1024 ** 2 ? [n / 1024 ** 2, 'MB'] : [n / 1024, 'KB'];
  return `${v.toLocaleString(S.lang ? 'en' : 'pt-BR', { maximumFractionDigits: v < 10 && u === 'GB' ? 1 : 0 })} ${u}`;
};
pages.clean = () => [
  el('div', { className: 'head' }, el('div', {}, title(l(PAGES.clean), t('cleanHint'))), S.sizes ? btn(t('again'), () => load.sizes(true)) : null),
  // dos programas, so aparece o que existe neste PC
  ...Object.entries(CLEAN_GROUPS).map(([g, name]) => [name, data.clean.filter((c) => c.grp === g && (g !== 'app' || S.sizes?.[c.id]))]).filter((x) => x[1].length)
    .map(([name, list]) => el('section', {}, el('h2', { textContent: l(name) }), el('div', { className: 'list' }, list.map(cleanRow)))),
];

const SEV = {
  bad: ['<path d="M12 8v5M12 16.500h.01"/><path d="M12 3 2.500 20h19z"/>', 'sevBad'],
  warn: ['<path d="M12 8v5M12 16.500h.01"/><circle cx="12" cy="12" r="9"/>', 'sevWarn'],
  info: ['<path d="M12 11v5M12 7.500h.01"/><circle cx="12" cy="12" r="9"/>', 'sevInfo'],
  ok: ['<path d="m8 12.500 2.700 2.700L16 9.500"/><circle cx="12" cy="12" r="9"/>', 'fine'],
};
pages.health = () => {
  const head = (hint) => el('div', { className: 'head' }, el('div', {}, title(l(PAGES.health), hint)), Array.isArray(S.health) ? btn(t('check'), () => load.health(true)) : null);
  if (!S.health) return [head(t('healthHint')), p(t('reading'), 'empty')];
  if (S.health === 'error') return [head(t('healthHint')), failed(() => load.health(true))];
  const look = S.health.filter((c) => c.sev !== 'ok'), fine = S.health.filter((c) => c.sev === 'ok');
  const row = (c) => {
    const h = HEALTH[c.id];
    if (!h) return null;
    const act = { fix: [t('fix'), () => runOp('fix', [c.id], 'runFix')], tweak: [t('seeTweak'), () => { setWanted(h.to, true); S.q = ''; S.filter = CATEGORIES.find((x) => x.items.includes(h.to)).id; S.open.add(h.to); go('tweaks'); }], open: [t('open'), () => guard(invoke('open_settings', { id: h.to }))], page: [t('open'), () => go(h.to)] }[h.act];
    return el('div', { className: 'row' },
      el('span', { className: `sev ${c.sev}`, title: t(SEV[c.sev][1]) }, icon(SEV[c.sev][0])),
      el('div', { className: 'text' }, el('b', { textContent: l(h.t, ...c.args) }), h.d ? p(l(h.d, ...c.args)) : null),
      act ? btn(act[0], act[1]) : null);
  };
  return [
    head(t('healthHint')),
    el('section', {}, el('h2', { textContent: look.length ? t('healthN', things(look.length)) : t('healthOk') }), look.length ? el('div', { className: 'list' }, look.map(row)) : null),
    fine.length ? el('section', {}, el('h2', { textContent: t('fine') }), el('div', { className: 'list two' }, fine.map(row))) : null,
  ];
};

const seg = (id, value, options, set) => el('div', { className: 'seg' }, options.map(([v, name]) => btn(name, () => set(v), '', { id: `${id}_${v}`, ariaPressed: String(v === value) })));
const toggle = (id, on, set) => el('input', { type: 'checkbox', className: 'sw', id, checked: on, onchange: (e) => set(e.target.checked) });
const opt = (name, hint, control) => el('div', { className: 'opt' }, el('div', {}, control.type === 'checkbox' ? el('label', { htmlFor: control.id, textContent: name }) : el('b', { textContent: name }), hint ? p(hint) : null), control);
function colors(id, value, set, extra) {
  const known = SWATCHES.some((s) => s[0] === value);
  const input = el('input', { type: 'color', id: `${id}_custom`, value, onchange: (e) => set(e.target.value) });
  return el('div', { className: 'colors' },
    SWATCHES.map(([hex, name], i) => el('button', { type: 'button', className: 'dot', id: `${id}_${i}`, title: l(name), ariaLabel: l(name), ariaPressed: String(hex === value), style: { background: hex }, onclick: () => set(hex) })),
    el('label', { className: !known && value ? 'picked' : '' }, input, t('custom')), extra);
}

pages.look = () => {
  const k = S.look;
  if (!k) return [...title(t('lookTitle'), t('lookHint')), p(t('reading'), 'empty')];
  const act = async (cmd, args) => { if (await guard(invoke(cmd, args))) { toast(t(cmd === 'look_undo' ? 'lookUndone' : 'lookDone')); await load.look(true); } };
  const walls = Object.entries(WALLS).map(([id, name]) => {
    const c = el('canvas', { width: 384, height: 216 });
    drawWallpaper(c, id, S.color);
    return el('button', { type: 'button', className: 'wall', id: `w_${id}`, ariaPressed: String(S.wall === id), onclick: () => { S.wall = id; render(); } }, c, l(name));
  });
  return [
    el('div', { className: 'head' }, el('div', {}, title(t('lookTitle'), t('lookHint'))), k.can_undo ? btn(t('lookUndo'), () => act('look_undo')) : null),
    el('section', {}, el('div', { className: 'list' },
      opt(t('mode'), '', seg('mode', k.dark, [[true, t('dark')], [false, t('light')]], (v) => act('look_dark', { on: v }))),
      opt(t('transp'), t('transpHint'), toggle('transp', k.transparency, (v) => act('look_transparency', { on: v }))))),
    el('section', {}, el('h2', { textContent: t('winColor') }), el('div', { className: 'list' },
      el('div', { className: 'opt' }, colors('win', S.color, (v) => { S.color = v; render(); })),
      opt(t('colorBar'), t('colorBarHint'), toggle('cbar', S.colorBar, (v) => { S.colorBar = v; })),
      opt(t('colorTitle'), '', toggle('ctitle', S.colorTitle, (v) => { S.colorTitle = v; }))),
      el('div', { className: 'actions' }, btn(t('useColor'), () => act('look_accent', { color: S.color, bar: S.colorBar, title: S.colorTitle }), 'btn main'))),
    el('section', {}, el('h2', { textContent: t('wall') }), p(t('wallHint'), 'hint'), el('div', { className: 'walls' }, walls),
      el('div', { className: 'actions' }, btn(t('useWall'), useWallpaper, 'btn main', { id: 'useWall' }))),
  ];
};
async function useWallpaper() {
  const b = $('useWall');
  b.disabled = true;
  b.textContent = t('drawing');
  await new Promise((r) => setTimeout(r, 60)); // deixa o texto do botao aparecer antes da conta pesada
  const c = el('canvas', { width: Math.round(screen.width * devicePixelRatio), height: Math.round(screen.height * devicePixelRatio) });
  drawWallpaper(c, S.wall, S.color);
  const png = await new Promise((r) => { c.toBlob(r, 'image/png'); });
  if (await guard(invoke('look_wallpaper', new Uint8Array(await png.arrayBuffer())))) toast(t('ended'));
  await load.look(true);
}

pages.tools = () => {
  const card = (key, run) => { const x = TOOLS[key]; return el('div', { className: 'opt' }, el('div', {}, el('b', { textContent: l(x.t) }), p(l(x.d))), btn(l(x.b), run)); };
  return [
    ...title(l(PAGES.tools)),
    el('section', {}, el('div', { className: 'list' },
      el('div', { className: 'opt' }, el('div', {}, el('b', { textContent: t('dns') }), p(t('dnsHint'))), btn(S.dns === 'busy' ? t('dnsTesting') : t('dnsTest'), testDns, 'btn', { disabled: S.dns === 'busy' })),
      Array.isArray(S.dns) ? dnsRows() : null,
      card('repair', () => runOp('tool', TOOLS.repair.ids, 'runTool')),
      card('point', () => runOp('tool', TOOLS.point.ids, 'runTool')),
      card('explorer', () => guard(invoke('explorer'))),
      card('update', () => guard(invoke('open_settings', { id: 'update' }))),
      opt(t('pwTitle'), t(S.account?.auto ? 'pwAuto' : 'pwHint'), btn(t(S.account?.auto ? 'pwSet' : 'open'), setPassword, 'btn', { id: 'pw' })),
      opt(t('nameTitle'), t('nameHint'), btn(t('open'), () => guard(invoke('open_settings', { id: 'account' })), 'btn', { id: 'acc' })))),
  ];
};
/// A senha e criada na tela do proprio Windows. Aqui so desliga a entrada automatica, que daria erro com senha.
function setPassword() {
  const open = () => guard(invoke('open_settings', { id: 'password' }));
  if (!S.account?.auto) return open();
  ask(t('pwTitle'), t('pwAsk'), [], t('pwSet'), async () => {
    await runOp('tool', ['AutoLogonOff'], 'runPw');
    await load.account(true);
    if (!S.account.auto) { closeDialog(); open(); }
  });
}
async function testDns() {
  S.dns = 'busy'; render();
  S.dns = (await guard(invoke('dns_test'), true)) ?? null;
  render();
}
function dnsRows() {
  const row = (r) => el('div', { className: 'row plain' },
    el('div', { className: 'text' }, el('b', { textContent: r.id === 'DnsNow' ? t('dnsMine', r.name) : r.name })),
    el('span', { className: 'state', textContent: r.ms === null ? t('dnsNone') : `${r.ms.toLocaleString(S.lang ? 'en' : 'pt-BR')} ms` }),
    r.current ? el('span', { className: 'state on', textContent: t('dnsNow') }) : btn(t('dnsUse'), () => useDns(r.id), 'btn', { disabled: r.ms === null, ariaLabel: `${t('dnsUse')} ${r.name}` }));
  const best = S.dns[0];
  return el('div', { className: 'opt' }, el('div', {},
    best?.current ? p(t('dnsKeep')) : best?.ms ? el('div', { className: 'actions' }, btn(t('dnsBest', best.name), () => useDns(best.id), 'btn main', { id: 'dns_best' })) : null, ...S.dns.map(row),
    S.dns.some((r) => r.current && r.id !== 'DnsNow') ? btn(t('dnsAuto'), () => useDns('DnsAuto'), 'link') : null));
}
async function useDns(id) { await runOp('tool', [id], 'runTool'); testDns(); }

const when = (ms) => new Date(ms).toLocaleString(S.lang ? 'en' : 'pt-BR', { dateStyle: 'medium', timeStyle: 'short' });
pages.history = () => {
  const list = [...(S.status?.undo ?? [])].sort((a, b) => b[1] - a[1]);
  const byRun = Map.groupBy(list, (u) => u[1]);
  return [
    el('div', { className: 'head' }, el('div', {}, title(l(PAGES.history), t('historyHint'))), list.length ? btn(t('undoAll'), () => ask(t('undoAsk'), t('undoAskHint', list.length), [], t('undoAll'), () => runOp('undo', [], 'runUndo', false, list.length))) : null),
    list.length ? [...byRun].map(([ms, items]) => el('section', {}, el('h2', { textContent: when(ms) }), el('div', { className: 'list two' }, items.map(([id]) => el('div', { className: 'row plain' },
      el('div', { className: 'text' }, el('b', { textContent: nameOf(id) })), btn(t('undo'), () => runOp('undo', [id], 'runUndo'), 'btn', { ariaLabel: `${t('undo')}: ${nameOf(id)}` }))))))
      : p(t('historyNone'), 'empty'),
    el('section', {}, p(t('historyNot'), 'hint')),
  ];
};

pages.settings = () => [
  ...title(l(PAGES.settings), t('settingsHint')),
  el('section', {}, el('div', { className: 'list' },
    opt(t('sTheme'), '', seg('theme', prefs.theme, [['dark', t('dark')], ['light', t('light')], ['system', t('sSystem')]], (v) => setPref('theme', v))),
    opt(t('sColor'), S.colorFixed ? t('sColorFixed') : '', colors('app', prefs.winColor ? '' : prefs.accent, (v) => { prefs.winColor = false; setPref('accent', v); },
      S.winAccent ? btn(t('sWinColor'), () => setPref('winColor', !prefs.winColor), 'chip', { id: 'app_win', ariaPressed: String(prefs.winColor) }) : null)),
    opt(t('sGlass'), t('sGlassHint'), toggle('s_glass', prefs.glass, (v) => setPref('glass', v))),
    opt(t('sScale'), '', seg('scale', prefs.scale, [100, 115, 130, 150].map((v) => [v, `${v}%`]), (v) => setPref('scale', v))),
    opt(t('sDensity'), '', seg('density', prefs.density, [['cozy', t('sCozy')], ['compact', t('sCompact')]], (v) => setPref('density', v))),
    opt(t('sMotion'), '', seg('motion', prefs.motion, [['system', t('sSystem')], ['reduced', t('sReduced')]], (v) => setPref('motion', v))),
    opt(t('sStart'), '', seg('start', prefs.start, [['home', l(PAGES.home)], ['last', t('sLast')]], (v) => setPref('start', v))),
    opt(t('point'), t('pointHint'), toggle('s_point', prefs.point, (v) => setPref('point', v)))),
  choicesCard(),
  el('div', { className: 'actions' }, btn(t('sReset'), () => { Object.assign(prefs, DEFAULTS, { last: 'settings' }); savePrefs(); applyPrefs(); render(); }))),
];

const link = (id) => guard(invoke('open_link', { id }));
pages.about = () => {
  const u = S.up, r = u.release;
  const name = { idle: t('upIdle'), busy: t('upBusy'), ok: t('upOk'), new: r && t('upNew', r.version), fail: t('upFail') }[u.st];
  const hint = u.st === 'fail' ? u.msg : r ? l(r.notes) : u.at ? t('upAt', new Date(u.at).toLocaleTimeString(S.lang ? 'en' : 'pt-BR', { timeStyle: 'short' })) : '';
  const mark = document.querySelector('.mark').cloneNode(true);
  return [
    el('div', { className: 'who-made' }, mark, el('div', {}, el('h1', { textContent: 'SXTh3us Tweaks' }),
      el('p', { className: 'by' }, `${t('aboutBy')} `, el('b', { textContent: 'SXTh3us' }), S.version ? ` · ${t('aboutVersion', S.version)}` : ''))),
    p(t('aboutWhat'), 'hint'),
    el('div', { className: 'actions' }, btn(t('github'), () => link('repo'), 'btn main', { id: 'gh' }), btn(t('news'), () => link('releases'), 'btn', { id: 'gh_news' }), btn(t('report'), () => link('issues'), 'btn', { id: 'gh_bug' })),
    el('section', {}, el('h2', { textContent: t('upTitle') }), el('div', { className: 'list' },
      opt(name, hint, r ? btn(t('upNow'), updateNow, 'btn main', { id: 'up' }) : btn(t('upCheck'), () => checkUpdate(), 'btn', { id: 'up', disabled: u.st === 'busy' })),
      opt(t('upAuto'), t('upAutoHint'), toggle('s_check', prefs.check, (v) => setPref('check', v))))),
    el('section', {}, el('h2', { textContent: t('infoTitle') }), el('div', { className: 'list' },
      opt(t('license'), t('licenseHint'), btn(t('read'), () => link('license'), 'btn', { id: 'gh_lic', ariaLabel: `${t('read')}: ${t('license')}` })),
      el('div', { className: 'opt' }, el('div', {}, el('b', { textContent: t('privacy') }), p(t('privacyHint')))),
      el('div', { className: 'opt' }, el('div', {}, el('b', { textContent: t('indep') }), p(t('indepHint')))))),
  ];
};

// ---------------------------------------------------------------- atualizacao
/// Ao abrir ela e silenciosa: so aparece se houver versao nova.
async function checkUpdate(quiet = false) {
  if (S.up.st === 'busy') return;
  const draw = () => { if (!busy) render(); };
  if (!quiet) { S.up = { st: 'busy' }; draw(); }
  try {
    const release = await invoke('update_check');
    S.up = release ? { st: 'new', release } : { st: 'ok', at: Date.now() };
  } catch (e) { S.up = quiet ? { st: 'idle' } : { st: 'fail', msg: String(e) }; }
  draw();
}
const newBanner = () => (S.up.release && !S.upLater ? el('div', { className: 'news', role: 'status' }, el('div', {}, el('b', { textContent: t('upNew', S.up.release.version) }), p(l(S.up.release.notes))),
  btn(t('later'), () => { S.upLater = true; render(); }, 'btn', { id: 'up_later' }), btn(t('upNow'), updateNow, 'btn main', { id: 'up_now' })) : null);
async function updateNow() {
  if (busy) return;
  busy = true;
  const bar = el('progress', { max: 100, value: 0, ariaLabel: t('upRun', S.up.release.version) });
  show(el('h2', { textContent: t('upRun', S.up.release.version) }), bar, p(t('upRunHint'), 'hint'));
  const stop = await listen('update', (e) => { bar.value = e.payload; });
  try { await invoke('update_install'); } catch (e) { // se deu certo, o app fecha e abre na versao nova
    show(el('h2', { textContent: t('upBad') }), p(String(e), 'bad'), p(t('upBadHint')),
      el('div', { className: 'foot' }, btn(t('upPage'), () => link('releases')), btn(t('done'), closeDialog, 'btn main', { id: 'yes' })));
  } finally { stop(); busy = false; }
}

// ---------------------------------------------------------------- barra de acao
function drawBar() {
  const bar = $('bar');
  let left = null, action = null;
  if ((S.page === 'home' || S.page === 'tweaks') && S.status) {
    const c = changes(), n = c.all.length;
    if (n) {
      const rb = c.all.filter((id) => data.tweaks[id].reboot).length, risk = c.on.filter((id) => data.tweaks[id].risk > 1).length;
      left = [el('b', { textContent: n }), ` ${t(n === 1 ? 'sumChange1' : 'sumChangeN')}`, rb ? `, ${many(rb, 'sumReboot1', 'sumRebootN')}` : '', risk ? `, ${t('sumRisk', risk)}` : ''];
      action = btn(t('review'), review, 'btn main', { id: 'go' });
    }
  } else if (S.page === 'apps') {
    const set = S.appTab === 'install' ? S.install : S.remove, n = set.size;
    if (n) {
      left = [el('b', { textContent: n }), ` ${t(n === 1 ? 'picked1' : 'pickedN')}`];
      action = S.appTab === 'install' ? btn(many(n, 'bInstall1', 'bInstallN'), async () => { await runOp('install', [...S.install], 'runInstall'); }, 'btn main', { id: 'go' })
        : btn(many(n, 'bRemove1', 'bRemoveN'), askRemove, 'btn main', { id: 'go' });
    }
  } else if (S.page === 'clean' && S.sizes) {
    const ids = [...S.clean].filter((id) => S.sizes[id] !== 0), sum = ids.reduce((a, id) => a + (S.sizes[id] ?? 0), 0);
    if (ids.length) {
      left = [t('cleanSum', bytes(sum))];
      const run = () => runOp('clean', ids, 'runClean');
      const hard = ids.filter((id) => !data.clean.find((c) => c.id === id).rec);
      action = btn(sum ? t('bCleanSize', bytes(sum)) : t('bClean'), () => (hard.length ? ask(t('cleanAsk'), t('cleanAskHint'), hard, t('bClean'), run) : run()), 'btn main', { id: 'go' });
    }
  }
  bar.hidden = !action;
  bar.replaceChildren(...(action ? [el('p', { aria: { live: 'polite' } }, left), action] : []));
}

// ---------------------------------------------------------------- janelas
const dialog = $('dialog');
let busy = false;
dialog.addEventListener('cancel', (e) => { if (busy) e.preventDefault(); });
function show(...children) {
  dialog.replaceChildren(...children.flat().filter(Boolean));
  if (!dialog.open) dialog.showModal();
  const head = dialog.querySelector('h2');
  head.tabIndex = -1;
  (dialog.querySelector('[autofocus]') ?? head).focus();
}
const closeDialog = () => dialog.close();

function ask(head, text, ids, yes, run) {
  show(el('h2', { textContent: head }), p(text),
    ids.length ? el('div', { className: 'scroll' }, ids.map((id) => el('div', { className: 'row plain' }, el('b', { textContent: nameOf(id) })))) : null,
    el('div', { className: 'foot' }, btn(t('cancel'), closeDialog, 'btn', { autofocus: true }), btn(yes, () => { closeDialog(); run(); }, 'btn main', { id: 'yes' })));
}
const askReboot = () => ask(t('rebootNow'), t('rebootAsk'), [], t('rebootNow'), () => guard(invoke('reboot')));

function review() {
  const c = changes();
  if (!c.all.length) { closeDialog(); return; }
  const row = (id) => {
    const x = data.tweaks[id], keep = S.wanted.has(id);
    const box = el('input', { type: 'checkbox', className: 'cb', id: `r_${id}`, checked: true, onchange: () => { setWanted(id, !keep); render(); review(); } });
    return el('div', { className: 'row' }, box, el('label', { htmlFor: box.id }, el('b', { textContent: l(x.title) }),
      keep && x.risk > 1 ? p(`${t(`risk${x.risk}`)}. ${l(x.why)}`, `r${x.risk} warn`) : null,
      !keep && othersOf(id).length ? p(t('ofOther', othersOf(id).map((o) => l(o.name)).join(', '))) : null, x.reboot ? p(t('reboot')) : null));
  };
  const pt = el('input', { type: 'checkbox', className: 'cb', id: 'pt', checked: prefs.point, onchange: () => { prefs.point = pt.checked; savePrefs(); } });
  const top = dialog.querySelector('.scroll')?.scrollTop ?? 0;
  show(el('h2', { textContent: t('reviewTitle') }),
    el('div', { className: 'scroll' },
      c.on.length ? [el('h3', { textContent: t('willOn') }), ...c.on.map(row)] : null,
      c.off.length ? [el('h3', { textContent: t('willUndo') }), ...c.off.map(row)] : null),
    el('div', { className: 'check' }, pt, el('label', { htmlFor: 'pt', textContent: t('point') }), p(t('pointHint'))),
    p(t('admin'), 'hint'),
    el('div', { className: 'foot' }, btn(t('cancel'), closeDialog), btn(many(c.all.length, 'apply1', 'applyN'), () => runOp('apply', [...c.on, ...c.off.map((id) => `-${id}`)], 'runApply', prefs.point), 'btn main', { id: 'yes' })));
  dialog.querySelector('.scroll').scrollTop = top;
}

/// Roda uma operacao mostrando o andamento e o resultado de cada item.
async function runOp(op, ids, head, restore = false, count = ids.length) {
  if (busy) return;
  busy = true;
  const total = count + (restore ? 1 : 0), results = new Map();
  const bar = el('progress', { max: total, value: 0, ariaLabel: t(head) });
  const now = el('span', { textContent: t('waitAdmin') }), num = el('span');
  show(el('h2', { textContent: t(head) }), bar, el('div', { className: 'now', aria: { live: 'polite' } }, now, num), p(t('keepOpen'), 'hint'));
  const stop = await listen('progress', ({ payload: e }) => {
    if (e.now) now.textContent = nameOf(e.now);
    if (!e.id) return;
    // a limpeza manda duas partes do mesmo item: a do Windows e a da conta
    const old = results.get(e.id);
    results.set(e.id, old ? { ...old, ...e, st: old.st === 'error' || old.st === 'partial' ? old.st : e.st, freed: (old.freed ?? 0) + (e.freed ?? 0) } : e);
    bar.value = results.size;
    num.textContent = t('progress', Math.min(results.size, total), total);
  });
  let end;
  try { end = await invoke('run', { op, ids, restore }); } catch (e) { end = { error: String(e) }; }
  await new Promise((r) => setTimeout(r, 80)); // ultimos avisos ainda podem estar chegando
  stop();
  busy = false;
  if (end.reboot) S.reboot = true;
  if (!end.cancelled) await afterRun(op, results);
  render();
  showResult(end, [...results.values()]);
}
async function afterRun(op, results) {
  const ok = [...results.values()].filter((r) => r.st !== 'error').map((r) => r.id);
  if (ok.includes('OptimizeDrive')) S.ran.add('OptimizeDrive');
  for (const r of results.values()) {
    if (/^off[A-Z]/.test(r.id)) S.turnedOff.delete(r.id.slice(3)); // desfez o desligar
    else if (r.st === 'undone' || r.st === 'off') S.turnedOff.add(r.id);
    else if (r.st === 'ok') S.turnedOff.delete(r.id);
  }
  if (op === 'install') { ok.forEach((id) => S.install.delete(id)); await load.installed(true); }
  if (op === 'startup') await load.startup(true);
  if (op === 'remove') { // o que nao esta mais no PC sai da selecao, mesmo que o Windows tenha reclamado
    const [left] = await Promise.all([invoke('leftovers').catch(() => []), load.removable(true), load.programs(true), S.installed && load.installed(true)]);
    const here = [...(Array.isArray(S.removable) ? S.removable : []), ...programList().map((x) => x.id)];
    S.left = left;
    left.forEach((x) => S.names.set(x.id, x.path));
    S.remove = new Set([...S.remove].filter((id) => !ok.includes(id) && here.includes(id)));
  }
  if (op === 'clean') await load.sizes(true);
  if (op === 'fix') await load.health(true);
  if (!['clean', 'install', 'startup', 'sweep'].includes(op)) { await load.status(true); resetWanted(); }
}
function showResult(end, list) {
  const rank = { error: 0, partial: 1 };
  list.sort((a, b) => (rank[a.st] ?? 2) - (rank[b.st] ?? 2));
  const freed = list.reduce((a, r) => a + (r.freed ?? 0), 0);
  const bad = list.some((r) => r.st in rank);
  const text = { ok: 'rOk', already: 'rAlready', na: 'rNa', partial: 'rPartial', undone: 'rUndone', off: 'rOff', error: 'rError', opened: 'rOpened' };
  const why = (r) => (r.open?.length ? t('openBrowser', r.open.join(', ')) : r.st === 'error' ? r.msg : r.st === 'partial' ? t('partialWhy') : '');
  show(el('h2', { textContent: t(end.cancelled ? 'cancelled' : end.error ? 'failed' : bad ? 'endedBad' : 'ended') }),
    end.cancelled ? p(t('cancelledHint')) : end.error ? p(end.error, 'bad') : null,
    freed ? p(t('freed', bytes(freed))) : null,
    list.length ? el('div', { className: 'scroll', tabIndex: 0 }, list.map((r) => el('div', { className: 'row plain' },
      el('div', { className: 'text' }, el('b', { textContent: nameOf(r.id) }), why(r) ? p(why(r)) : null),
      el('span', { className: `state ${r.st === 'error' ? 'bad' : r.st === 'partial' ? 'warn' : ['ok', 'undone', 'off'].includes(r.st) ? 'on' : ''}`, textContent: r.freed ? bytes(r.freed) : t(text[r.st] ?? 'rOk') })))) : null,
    end.reboot ? p(t('rebootAsk'), 'warn') : null,
    S.left.length ? leftBox() : el('div', { className: 'foot' }, end.reboot ? [btn(t('later'), closeDialog), btn(t('rebootNow'), () => guard(invoke('reboot')), 'btn main')] : btn(t('done'), closeDialog, 'btn main', { id: 'yes' })));
}

let toastTimer;
function toast(text) {
  $('toast').textContent = text;
  $('toast').classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('toast').classList.remove('show'), 4500);
}
/// Espera um comando; se falhar, avisa. Devolve o valor (ou true) quando deu certo.
async function guard(promise, value = false) {
  try { const r = await promise; return value ? r : true; } catch (e) { toast(String(e)); return value ? null : false; }
}

// ---------------------------------------------------------------- leitura em segundo plano
const loading = {};
function loader(key, cmd, after) {
  return async (force = false) => {
    if (loading[key]) { await loading[key]; if (!force) return; }
    if (S[key] && !force) return;
    loading[key] = invoke(cmd).then((r) => { S[key] = r; after?.(); }, () => { S[key] ??= 'error'; }).finally(() => { loading[key] = null; });
    await loading[key];
    if (!busy) render();
  };
}
const load = {
  account: loader('account', 'account'),
  status: loader('status', 'status'),
  installed: loader('installed', 'installed'),
  removable: loader('removable', 'removable'),
  sizes: loader('sizes', 'clean_sizes'),
  health: loader('health', 'health_scan'),
  programs: loader('programs', 'program_list', () => S.programs.forEach((x) => S.names.set(x.id, x.name))),
  startup: loader('startup', 'startup_list', () => S.startup.forEach((x) => S.names.set(x.id, x.name))),
  look: loader('look', 'look', () => { S.winAccent = S.look.accent; S.colorBar = S.look.bar; S.colorTitle = S.look.title; }),
};
const needs = { home: () => load.startup(), startup: () => load.startup(), apps: () => { load.installed(); if (S.appTab === 'remove') { load.removable(); load.programs(); } }, clean: () => load.sizes(), health: () => load.health(), look: () => load.look() };

// ---------------------------------------------------------------- desenho geral
function render() {
  const main = $('main'), top = main.scrollTop, focus = document.activeElement?.id;
  document.documentElement.lang = S.lang ? 'en' : 'pt-BR';
  $('build').textContent = S.version && t(S.version.includes('-') ? 'buildDev' : 'build', S.version.split('-')[0]);
  document.querySelectorAll('[data-label]').forEach((n) => { n.ariaLabel = n.title = t(n.dataset.label); });
  document.querySelectorAll('[data-lang]').forEach((n) => { n.ariaPressed = String((n.dataset.lang === 'en') === Boolean(S.lang)); });
  $('nav').replaceChildren(...Object.entries(PAGES).map(([id, name]) => {
    const b = el('button', { type: 'button', id: `n_${id}`, title: document.body.classList.contains('narrow') ? l(name) : '', className: id === 'settings' ? 'last' : '', onclick: () => go(id) }, icon(ICONS[id]), el('span', { textContent: l(name) }), id === 'about' && S.up.release ? el('i', { className: 'dot-new', title: t('upNew', S.up.release.version) }) : null,
      id === 'home' && S.status && driftIds().length ? el('i', { className: 'count', textContent: driftIds().length, title: many(driftIds().length, 'driftTitle1', 'driftTitle') }) : null);
    if (id === S.page) b.setAttribute('aria-current', 'page');
    return b;
  }));
  main.replaceChildren(...[S.page === 'about' ? null : newBanner(), ...pages[S.page]()].flat(3).filter(Boolean));
  drawBar();
  main.scrollTop = top;
  needs[S.page]?.();
  // a tela foi refeita: devolve o foco ao mesmo controle
  if (focus && !dialog.open) document.getElementById(focus)?.focus({ preventScroll: true });
}
function go(page) {
  S.page = page;
  prefs.last = page;
  savePrefs();
  const main = $('main');
  main.classList.remove('enter');
  render();
  main.scrollTop = 0;
  void main.offsetWidth; // recomeca a entrada da tela
  main.classList.add('enter');
  clearTimeout(enterTimer);
  enterTimer = setTimeout(() => main.classList.remove('enter'), 450);
  if (page === 'apps' && !busy) freshApps();
}
let enterTimer;
/// A luz dos cartoes segue o mouse. So trabalha enquanto ele se mexe em cima de um.
$('main').addEventListener('pointermove', (e) => {
  const card = e.target.closest?.('.spot');
  if (!card) return;
  const r = card.getBoundingClientRect();
  card.style.setProperty('--mx', `${e.clientX - r.left}px`);
  card.style.setProperty('--my', `${e.clientY - r.top}px`);
}, { passive: true });
/// Le de novo o que ja estava na tela: algo pode ter sido instalado ou removido por fora.
function freshApps() {
  if (S.installed) load.installed(true);
  if (S.removable) load.removable(true);
  if (S.programs) load.programs(true);
}
addEventListener('focus', () => { if (S.page === 'apps' && !busy && !dialog.open) freshApps(); });

// ---------------------------------------------------------------- inicio
document.querySelectorAll('[data-lang]').forEach((n) => n.addEventListener('click', () => { localStorage.lang = n.dataset.lang; S.lang = n.dataset.lang === 'en' ? 1 : 0; render(); }));
$('min').addEventListener('click', () => win.minimize());
$('max').addEventListener('click', () => win.toggleMaximize());
$('close').addEventListener('click', () => { if (!busy) win.close(); });
addEventListener('resize', fit);
matchMedia('(prefers-color-scheme: light)').addEventListener('change', () => { if (prefs.theme === 'system') { applyPrefs(); render(); } });

(async () => {
  const json = async (f) => (await fetch(f)).json();
  try {
    const [tw, apps, remove, clean] = await Promise.all(['catalog.json', 'apps.json', 'remove.json', 'clean.json'].map(json));
    data.tweaks = Object.fromEntries(tw.map((c) => [c.id, c]));
    Object.assign(data, { apps, remove, clean });
    S.clean = new Set(clean.filter((c) => c.rec).map((c) => c.id));
    applyPrefs();
    render();
  } finally {
    await win.show();
  }
  invoke('version').then((v) => { S.version = v; if (!busy) render(); });
  load.account();
  if (prefs.check) checkUpdate(true);
  const [hw] = await Promise.allSettled([invoke('hardware'), load.status(), load.look()]);
  S.hw = hw.status === 'fulfilled' ? hw.value : { disk: 'unknown', ram_gb: 0 };
  resetWanted();
  applyPrefs();
  render();
})();
