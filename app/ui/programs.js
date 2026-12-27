'use strict';
// Telas de programas, inicializacao, lista da limpeza e as escolhas salvas em arquivo.

// ---------------------------------------------------------------- icones dos programas
/// O icone lido fica guardado em S.art, porque a tela e refeita toda hora.
function pic(id, name) {
  const box = el('span', { className: 'pic letter', textContent: (name.match(/[\p{L}\p{N}]/u)?.[0] ?? '?').toUpperCase(), aria: { hidden: 'true' } });
  const put = (img) => {
    if (!img) return;
    const c = el('canvas', { width: 64, height: 64 }), g = c.getContext('2d'), k = 64 / Math.max(img.width, img.height);
    g.imageSmoothingQuality = 'high';
    g.drawImage(img, (64 - img.width * k) / 2, (64 - img.height * k) / 2, img.width * k, img.height * k);
    box.className = 'pic';
    box.replaceChildren(c);
  };
  const known = S.art.get(id);
  if (known !== undefined && !(known instanceof Promise)) { put(known); return box; }
  const wait = known ?? readIcon(id).catch(() => null).then((img) => { S.art.set(id, img); return img; });
  if (!known) S.art.set(id, wait);
  wait.then(put);
  return box;
}
async function readIcon(id) {
  const raw = new Uint8Array(await invoke('icon', { id }));
  if (raw.length < 8) return null;
  const w = raw[0] | (raw[1] << 8), h = raw[2] | (raw[3] << 8), px = new Uint8ClampedArray(raw.subarray(4));
  // corta a borda vazia: icone pequeno vem perdido num quadro grande
  let x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (let i = 3; i < px.length; i += 4) {
    if (px[i] < 16) continue;
    const at = (i - 3) / 4, x = at % w, y = (at - x) / w;
    x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
  }
  return x1 < 0 ? null : createImageBitmap(new ImageData(px, w, h), x0, y0, x1 - x0 + 1, y1 - y0 + 1);
}

// ---------------------------------------------------------------- pecas para jogos
const kitApps = () => data.apps.filter((a) => a.cat === 'libs');
function gameKit() {
  const list = kitApps(), miss = list.filter((a) => S.installed[a.id] !== 'yes').map((a) => a.id);
  return el('div', { className: 'panel kit' },
    el('div', {}, el('h2', { textContent: t('kitTitle') }), p(miss.length ? t('kitHint') : t('kitOk'), 'hint')),
    miss.length ? btn(many(miss.length, 'kitGo1', 'kitGo'), () => runOp('install', miss, 'runInstall'), 'btn main', { id: 'kit' }) : null,
    el('div', { className: 'parts' }, list.map((a) => {
      const st = S.installed[a.id];
      return el('div', { className: `part ${st === 'yes' ? 'ok' : 'miss'}`, title: l(a.desc) }, icon(st === 'yes' ? SEV.ok[0] : SEV.warn[0]), el('b', { textContent: a.name.replace(/ (20\d\d-|\().*/, '') }), t(st === 'yes' ? 'kitHave' : st === 'part' ? 'kitPart' : 'kitMiss'));
    })));
}

// ---------------------------------------------------------------- desinstalar
const programList = () => (Array.isArray(S.programs) ? S.programs : []);
function progSub(x) {
  const day = x.date && new Date(+x.date.slice(0, 4), x.date.slice(4, 6) - 1, +x.date.slice(6)).toLocaleDateString(S.lang ? 'en' : 'pt-BR');
  return [x.store ? t('fromStore') : x.publisher, day].filter(Boolean).join(' · ');
}
function progRows() {
  const q = plain(S.progQ.trim());
  const by = { name: () => 0, size: (a, b) => b.size - a.size, date: (a, b) => b.date.localeCompare(a.date) }[S.progSort];
  const list = programList().filter((x) => !q || plain(`${x.name} ${x.publisher}`).includes(q)).sort(by);
  const row = (x) => pickRow(S.remove, x.id, x.name, progSub(x), el('span', { className: 'state', textContent: x.size ? bytes(x.size) : '' }), false, pic(x.id, x.name));
  const mine = list.filter((x) => !x.shared), shared = list.filter((x) => x.shared), open = S.progShared || q;
  return el('div', { id: 'progList' },
    mine.length ? el('div', { className: 'list two' }, mine.map(row)) : null,
    !list.length && q ? p(t('progNone', S.progQ), 'empty') : null,
    shared.length ? el('section', {}, el('div', { className: 'head' }, el('h2', { textContent: t('progShared') }), q ? null : btn(open ? t('progHide') : t('progShow', shared.length), () => { S.progShared = !S.progShared; render(); }, 'link', { id: 'sharedToggle' })),
      open ? el('div', { className: 'list two', style: { 'margin-top': '10px' } }, shared.map(row)) : null) : null);
}
function removeList() {
  const tools = el('div', { className: 'tools' },
    el('input', { type: 'search', id: 'pq', className: 'search', placeholder: t('progSearch'), ariaLabel: t('progSearch'), value: S.progQ, oninput: (e) => { S.progQ = e.target.value; $('progList').replaceWith(progRows()); } }),
    seg('sort', S.progSort, [['name', t('sortName')], ['size', t('sortSize')], ['date', t('sortDate')]], (v) => { S.progSort = v; render(); }));
  return [
    el('section', {}, el('h2', { textContent: t('progTitle') }), S.programs === 'error' ? failed(() => load.programs(true)) : !S.programs ? p(t('reading'), 'empty') : [tools, el('div', { style: { 'margin-top': '12px' } }, progRows())]),
    factoryList(),
  ];
}
function askRemove() {
  const ids = [...S.remove], picked = programList().filter((x) => S.remove.has(x.id));
  const shared = picked.filter((x) => x.shared);
  show(el('h2', { textContent: t('removeAsk') }), p(t('removeAskHint')),
    picked.some((x) => x.ask) ? p(t('askSome'), 'hint') : null,
    shared.length ? p(t('askShared', shared.map((x) => x.name).join(', ')), 'bad') : null,
    el('div', { className: 'scroll' }, ids.map((id) => el('div', { className: 'row start' }, S.programs?.some?.((x) => x.id === id) ? pic(id, nameOf(id)) : el('span'), el('b', { textContent: nameOf(id) })))),
    el('div', { className: 'foot' }, btn(t('cancel'), closeDialog, 'btn', { autofocus: true }), btn(many(ids.length, 'bRemove1', 'bRemoveN'), () => runOp('remove', ids, 'runRemove'), 'btn main', { id: 'yes' })));
}
/// Fica no fim da janela de resultado, so quando sobrou alguma pasta.
function leftBox() {
  // o que fica na conta pode ter jogo salvo: a pessoa e que marca
  const list = S.left, pick = new Set(list.filter((x) => x.admin).map((x) => x.id));
  const go = btn('', () => { S.left = []; runOp('sweep', [...pick], 'runSweep'); }, 'btn main', { id: 'yes' });
  const draw = () => { go.textContent = many(pick.size, 'leftGo1', 'leftGo'); go.disabled = !pick.size; };
  draw();
  return [
    el('h3', { textContent: t('leftTitle') }), p(t('leftHint'), 'hint'),
    el('div', { className: 'scroll' }, list.map((x) => {
      const box = el('input', { type: 'checkbox', className: 'cb', id: `l_${x.id}`, checked: pick.has(x.id), onchange: () => { pick[box.checked ? 'add' : 'delete'](x.id); draw(); } });
      return el('div', { className: 'row' }, box, el('label', { htmlFor: box.id }, p(x.path)), el('span', { className: 'state', textContent: bytes(x.size) }));
    })),
    el('div', { className: 'foot' }, btn(t('leftKeep'), () => { S.left = []; closeDialog(); }), go),
  ];
}
dialog.addEventListener('close', () => { if (!busy) S.left = []; });

// ---------------------------------------------------------------- inicializacao
const SHIELD = GAINS.secup[2];
pages.startup = () => {
  const head = (extra) => el('div', { className: 'head' }, el('div', {}, title(l(PAGES.startup), t('startHint'))), extra);
  if (S.startup === 'error') return [head(), failed(() => load.startup(true))];
  if (!S.startup) return [head(), p(t('reading'), 'empty')];
  if (!S.startup.length) return [head(), p(t('startNone'), 'empty')];
  const on = S.startup.filter((x) => x.on && !x.gone).length;
  const from = { run: 'fromRun', folder: 'fromFolder', store: 'fromStore', task: 'fromTask' };
  const row = (x) => {
    const sw = toggle(`st_${x.id}`, x.on, (v) => switchStartup(x, v, sw));
    sw.ariaLabel = x.name;
    return el('div', { className: `row start${x.on ? '' : ' dim'}` }, pic(x.id, x.name),
      el('label', { htmlFor: sw.id }, el('b', { textContent: x.name }), p(x.gone ? t('startGone') : `${t(from[x.from])}${x.admin && x.from !== 'task' ? `, ${t('fromAll')}` : ''}`, x.gone ? 'warn' : '')),
      x.admin ? el('span', { title: t('startAdmin') }, icon(SHIELD, 'i shield')) : el('span'), sw);
  };
  return [head(btn(t('check'), () => load.startup(true))),
    el('section', {}, el('h2', { textContent: !on ? t('start0') : many(on, 'start1', 'startN') }), el('div', { className: 'list two' }, S.startup.map(row)))];
};
async function switchStartup(x, on, sw) {
  if (x.admin) {
    await runOp('startup', [`${on ? '' : '-'}${x.id}`], 'runStart', false, 1);
    // cancelou o administrador: o botao volta para como estava
    render();
    return;
  }
  sw.disabled = true;
  if (await guard(invoke('startup_set', { id: x.id, on }))) x.on = on;
  render();
}

// ---------------------------------------------------------------- limpeza: ver antes de apagar
function cleanRow(c) {
  const n = S.sizes?.[c.id], key = `clean:${c.id}`, open = S.open.has(key);
  const text = !S.sizes ? t('reading') : n === null ? t('sizeLater') : n === 0 ? t('sizeZero') : bytes(n);
  const r = pickRow(S.clean, c.id, l(c.title), l(c.desc), el('span', { className: 'state', textContent: text }), n === 0);
  if (n === 0 || !S.sizes) return r;
  r.append(el('button', { type: 'button', className: 'exp', id: `x_${c.id}`, ariaExpanded: String(open), ariaLabel: t('seeFiles', l(c.title)), title: t('seeFiles', l(c.title)), onclick: () => { S.open[open ? 'delete' : 'add'](key); render(); if (!open) readFiles(c.id); } }, icon('<path d="m6 9 6 6 6-6"/>')));
  if (open) r.append(el('div', { className: 'detail' }, c.id === 'Recycle' ? btn(t('openBin'), () => guard(invoke('open_settings', { id: 'bin' })), 'link', { id: 'bin' }) : fileList(S.files.get(c.id))));
  return r;
}
async function readFiles(id) {
  if (id === 'Recycle') return;
  S.files.delete(id);
  S.files.set(id, (await guard(invoke('clean_list', { id }), true)) ?? { items: [], more: 0, hidden: false });
  if (!busy) render();
}
function fileList(f) {
  if (!f) return p(t('reading'));
  return [
    f.items.length ? el('div', { className: 'files', tabIndex: 0 }, f.items.map((x) => el('div', {}, el('span', { title: x.path }, el('bdi', { textContent: x.path })), el('span', { textContent: bytes(x.size) })))) : f.hidden ? null : p(t('filesNone')),
    f.more ? p(t('filesMore', f.more)) : null,
    f.hidden ? p(t('filesHidden')) : null,
  ];
}

// ---------------------------------------------------------------- escolhas em arquivo
const LOOKS = { theme: ['dark', 'light', 'system'], density: ['cozy', 'compact'], motion: ['system', 'reduced'], start: ['home', 'last'], scale: [100, 115, 130, 150], winColor: [true, false], glass: [true, false], point: [true, false], check: [true, false] };
function choicesCard() {
  return el('section', {}, el('h2', { textContent: t('chTitle') }), el('div', { className: 'list' },
    opt(t('chSave'), t('chSaveHint'), btn(t('chSaveGo'), saveChoices, 'btn', { id: 'ch_save', disabled: !S.status })),
    opt(t('chOpen'), t('chOpenHint'), btn(t('open'), openChoices, 'btn', { id: 'ch_open', disabled: !S.status }))));
}
async function saveChoices() {
  await load.installed();
  const look = Object.fromEntries(Object.keys(LOOKS).map((k) => [k, prefs[k]]));
  const file = {
    app: 'SXTh3us Tweaks', version: S.version, lang: S.lang ? 'en' : 'pt', profile: S.profile, look: { ...look, accent: prefs.accent },
    tweaks: ALL_IDS.filter((id) => isOn(stateOf(id))),
    apps: Object.keys(S.installed ?? {}).filter((id) => S.installed[id] === 'yes'),
  };
  if (await guard(invoke('choices_save', { text: JSON.stringify(file, null, 2) }), true)) toast(t('chSaved'));
}
/// So aproveita o que o app conhece; o resto do arquivo e ignorado.
function readChoices(text) {
  const f = JSON.parse(text), list = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string') : []);
  const tweaks = list(f.tweaks).filter((id) => ALL_IDS.includes(id)), apps = list(f.apps).filter((id) => data.apps.some((a) => a.id === id && a.pkgs.length));
  const look = Object.fromEntries(Object.entries(LOOKS).filter(([k, ok]) => ok.includes(f.look?.[k])).map(([k]) => [k, f.look[k]]));
  if (/^#[0-9a-f]{6}$/i.test(f.look?.accent ?? '')) look.accent = f.look.accent;
  return { tweaks, apps, look, profile: Object.hasOwn(PROFILES, f.profile) ? f.profile : S.profile, lang: f.lang === 'en' ? 1 : f.lang === 'pt' ? 0 : S.lang, lost: list(f.tweaks).length - tweaks.length };
}
async function openChoices() {
  const text = await guard(invoke('choices_open'), true);
  if (!text) return;
  await load.installed();
  let f;
  try { f = readChoices(text); } catch { return toast(t('chBad')); }
  const want = new Set(f.tweaks.filter((id) => usable(stateOf(id))));
  const on = [...want].filter((id) => !isOn(stateOf(id))), off = ALL_IDS.filter((id) => !want.has(id) && isOn(stateOf(id)) && canOff(id));
  const apps = f.apps.filter((id) => S.installed?.[id] !== 'yes');
  const group = (key, ids) => (ids.length ? [el('h3', { textContent: t(key, ids.length) }), ...ids.map((id) => el('div', { className: 'row plain' }, el('b', { textContent: nameOf(id) })))] : null);
  show(el('h2', { textContent: t('chAsk') }), p(t('chLevel', l(PROFILES[f.profile].name)), 'hint'),
    el('div', { className: 'scroll', tabIndex: 0 }, on.length || off.length ? null : p(t('chSame')), group('chOn', on), group('chOff', off), group('chApps', apps)),
    f.lost > 0 ? p(many(f.lost, 'chNone1', 'chNone'), 'hint') : null, p(t('chNext'), 'hint'),
    el('div', { className: 'foot' }, btn(t('cancel'), closeDialog, 'btn', { autofocus: true }), btn(t('chUse'), () => {
      Object.assign(prefs, f.look, { profile: f.profile });
      S.profile = f.profile;
      S.lang = f.lang;
      localStorage.lang = f.lang ? 'en' : 'pt';
      S.wanted = want;
      S.keep = new Set([...want].filter((id) => othersOf(id).length));
      prefs.keep = [...S.keep];
      S.install = new Set(apps);
      savePrefs();
      applyPrefs();
      closeDialog();
      S.filter = 'all';
      go('tweaks');
    }, 'btn main', { id: 'yes' })));
}
