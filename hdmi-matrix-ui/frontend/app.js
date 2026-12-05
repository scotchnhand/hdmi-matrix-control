'use strict';

const POLL_INTERVAL_MS = 3000;

const el = {
  connStatus: document.getElementById('connStatus'),
  themeToggle: document.getElementById('themeToggle'),
  routingGrid: document.getElementById('routingGrid'),
  inputList: document.getElementById('inputList'),
  advancedToggle: document.getElementById('advancedToggle'),
  advancedPanel: document.getElementById('advancedPanel'),
  holidayMode: document.getElementById('holidayMode'),
  holidayRegion: document.getElementById('holidayRegion'),
  holidayPreview: document.getElementById('holidayPreview'),
  holidayPreviewField: document.getElementById('holidayPreviewField'),
<<<<<<< Updated upstream
=======
  holidayWinterMode: document.getElementById('holidayWinterMode'),
  holidayWinterIncludes: document.getElementById('holidayWinterIncludes'),
>>>>>>> Stashed changes
  holidayStatus: document.getElementById('holidayStatus'),
  infoIp: document.getElementById('infoIp'),
  infoAccount: document.getElementById('infoAccount'),
  infoFirmware: document.getElementById('infoFirmware'),
  renameInputsList: document.getElementById('renameInputsList'),
  renameOutputsList: document.getElementById('renameOutputsList'),
  networkForm: document.getElementById('networkForm'),
  netIp: document.getElementById('netIp'),
  netMask: document.getElementById('netMask'),
  netGw: document.getElementById('netGw'),
  passwordForm: document.getElementById('passwordForm'),
  rebootBtn: document.getElementById('rebootBtn'),
  factoryResetBtn: document.getElementById('factoryResetBtn'),
  renameModal: document.getElementById('renameModal'),
  renameForm: document.getElementById('renameForm'),
  renameInput: document.getElementById('renameInput'),
  toast: document.getElementById('toast'),
  appVersion: document.getElementById('appVersion'),
  updateStatus: document.getElementById('updateStatus'),
  releaseLink: document.getElementById('releaseLink'),
  checkUpdates: document.getElementById('checkUpdates'),
  updateBanner: document.getElementById('updateBanner'),
  updateBannerText: document.getElementById('updateBannerText'),
  updateBannerLink: document.getElementById('updateBannerLink'),
  dismissUpdateBanner: document.getElementById('dismissUpdateBanner'),
};

let state = null;
let busy = false;       // true while a user-initiated request is in flight
let pollTimer = null;
let renameTarget = null; // {kind: 'in'|'out', index: number}
let stateVersion = 0;   // bumped by every user action
let lastRoutingKey = '';
let lastInputsKey = '';
let lastConnMode = 'connecting';

// ---------- theme ----------

function initTheme() {
  const saved = localStorage.getItem('hdmi-matrix-theme');
  if (saved === 'light' || saved === 'dark') {
    document.documentElement.setAttribute('data-theme', saved);
  }
  updateThemeToggle();
}

function currentTheme() {
  return document.documentElement.getAttribute('data-theme')
    || (window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');
}

function updateThemeToggle() {
  const theme = currentTheme();
  const next = theme === 'dark' ? 'light' : 'dark';
  el.themeToggle.setAttribute('aria-label', `Switch to ${next} theme`);
  el.themeToggle.setAttribute('aria-pressed', String(theme === 'dark'));
}

function toggleTheme() {
  const current = currentTheme();
  const next = current === 'dark' ? 'light' : 'dark';
  document.documentElement.setAttribute('data-theme', next);
  try { localStorage.setItem('hdmi-matrix-theme', next); } catch (e) { /* private mode, ignore */ }
  updateThemeToggle();
}

el.themeToggle.addEventListener('click', toggleTheme);
initTheme();

// ---------- holiday themes ----------
//
// Opt-in seasonal palettes (Advanced > Appearance). holidays.json says when
// each holiday is on and which palette tokens it overrides; holidays.js
// turns that into a stylesheet. Nothing here leaves the app's own origin.

const HOLIDAY_KEYS = {
  mode: 'hdmi-matrix-holiday-mode',       // off | auto | always
  region: 'hdmi-matrix-holiday-region',   // auto | US | CA
  preview: 'hdmi-matrix-holiday-preview', // holiday id shown by "always"
<<<<<<< Updated upstream
=======
  winterMode: 'hdmi-matrix-winter-mode',  // blend | individual
  winterHolidays: 'hdmi-matrix-winter-holidays', // JSON array of included holiday ids
>>>>>>> Stashed changes
  css: 'hdmi-matrix-holiday-css',         // last applied stylesheet, to avoid a flash on load
};
const HOLIDAY_RECHECK_MS = 60 * 60 * 1000;

let holidayCatalog = null;
let holidayLoadFailed = false;

function readStored(key, allowed, fallback) {
  try {
    const value = localStorage.getItem(key);
    return value !== null && (!allowed || allowed.includes(value)) ? value : fallback;
  } catch (e) {
    return fallback;
  }
}

function writeStored(key, value) {
  try {
    if (value === null) localStorage.removeItem(key);
    else localStorage.setItem(key, value);
  } catch (e) { /* private mode, ignore */ }
}

function holidaySettings() {
<<<<<<< Updated upstream
=======
  let winterHolidays = null;
  try {
    const saved = localStorage.getItem(HOLIDAY_KEYS.winterHolidays);
    const decoded = saved === null ? null : JSON.parse(saved);
    if (Array.isArray(decoded)) winterHolidays = decoded.filter((id) => typeof id === 'string');
  } catch (e) { /* use the full winter set */ }
>>>>>>> Stashed changes
  return {
    mode: readStored(HOLIDAY_KEYS.mode, ['off', 'auto', 'always'], 'off'),
    region: readStored(HOLIDAY_KEYS.region, ['auto', 'US', 'CA'], 'auto'),
    preview: readStored(HOLIDAY_KEYS.preview, null, ''),
<<<<<<< Updated upstream
  };
}

=======
    winterMode: readStored(HOLIDAY_KEYS.winterMode, ['blend', 'individual'], 'blend'),
    winterHolidays,
  };
}

function selectedWinterHolidays(settings) {
  const allowed = HolidayThemes.winterIDs(holidayCatalog);
  return settings.winterHolidays === null
    ? allowed
    : settings.winterHolidays.filter((id) => allowed.includes(id));
}

>>>>>>> Stashed changes
function holidayRegion(setting) {
  if (setting !== 'auto') return setting;
  const locales = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language];
  for (const locale of locales) {
    const region = HolidayThemes.regionFromLocale(locale);
    if (region) return region;
  }
  return '';
}

function setHolidayStyle(css, holidayId) {
  let style = document.getElementById('holidayThemeStyle');
  if (!css) {
    if (style) style.remove();
    document.documentElement.removeAttribute('data-holiday');
    return;
  }
  if (!style) {
    style = document.createElement('style');
    style.id = 'holidayThemeStyle';
    document.head.appendChild(style);
  }
  if (style.textContent !== css) style.textContent = css;
  if (holidayId) document.documentElement.setAttribute('data-holiday', holidayId);
}

function applyHolidayTheme() {
  const settings = holidaySettings();
  el.holidayMode.value = settings.mode;
  el.holidayRegion.value = settings.region;
  el.holidayPreviewField.hidden = settings.mode !== 'always';
<<<<<<< Updated upstream
=======
  el.holidayWinterMode.value = settings.winterMode;
  const selected = holidayCatalog ? selectedWinterHolidays(settings) : [];
  el.holidayWinterIncludes.querySelectorAll('input').forEach((box) => {
    box.checked = selected.includes(box.value);
  });
>>>>>>> Stashed changes

  if (settings.mode === 'off') {
    setHolidayStyle('');
    writeStored(HOLIDAY_KEYS.css, null);
    el.holidayStatus.textContent = '';
    return;
  }
  if (!holidayCatalog) {
    if (holidayLoadFailed) el.holidayStatus.textContent = 'Holiday themes could not be loaded.';
    return; // keep whatever the cached stylesheet is showing until the catalog arrives
  }

  const today = HolidayThemes.fromLocalDate(new Date());
  const region = holidayRegion(settings.region);
<<<<<<< Updated upstream
  let holiday;
  if (settings.mode === 'always') {
    holiday = holidayCatalog.holidays.find((h) => h.id === settings.preview)
      || HolidayThemes.upcomingHoliday(holidayCatalog, today, region)
      || holidayCatalog.holidays[0];
    if (holiday) el.holidayPreview.value = holiday.id;
  } else {
    holiday = HolidayThemes.activeHoliday(holidayCatalog, today, region);
=======
  const winterHolidays = selectedWinterHolidays(settings);
  const options = { winterMode: settings.winterMode, winterHolidays };
  let holiday;
  if (settings.mode === 'always') {
    holiday = settings.preview === 'winter'
      ? HolidayThemes.blendedWinterTheme(holidayCatalog, today, winterHolidays)
      : holidayCatalog.holidays.find((h) => h.id === settings.preview);
    holiday = holiday
      || HolidayThemes.upcomingHoliday(holidayCatalog, today, region, options)
      || holidayCatalog.holidays[0];
    if (holiday) el.holidayPreview.value = holiday.id;
  } else {
    holiday = HolidayThemes.activeHoliday(holidayCatalog, today, region, options);
>>>>>>> Stashed changes
  }

  const css = holiday ? HolidayThemes.themeCss(holidayCatalog, holiday) : '';
  setHolidayStyle(css, holiday && holiday.id);
  writeStored(HOLIDAY_KEYS.css, css || null);
  if (css) {
    el.holidayStatus.textContent = `Showing the ${holiday.name} theme.`;
  } else {
<<<<<<< Updated upstream
    const next = HolidayThemes.upcomingHoliday(holidayCatalog, today, region);
=======
    const next = HolidayThemes.upcomingHoliday(holidayCatalog, today, region, options);
>>>>>>> Stashed changes
    el.holidayStatus.textContent = next
      ? `No holiday today. Next up: ${next.name}.`
      : 'No holiday today.';
  }
}

function fillHolidayPreviewOptions() {
<<<<<<< Updated upstream
  el.holidayPreview.replaceChildren(...holidayCatalog.holidays.map((holiday) => {
=======
  const options = holidayCatalog.holidays.map((holiday) => {
>>>>>>> Stashed changes
    const option = document.createElement('option');
    option.value = holiday.id;
    const regions = Array.isArray(holiday.regions) ? ` (${holiday.regions.join(', ')})` : '';
    option.textContent = holiday.name + regions;
    return option;
<<<<<<< Updated upstream
  }));
=======
  });
  if (HolidayThemes.winterIDs(holidayCatalog).length) {
    const winter = document.createElement('option');
    winter.value = 'winter';
    winter.textContent = 'Winter holidays (blended)';
    options.push(winter);
  }
  el.holidayPreview.replaceChildren(...options);
>>>>>>> Stashed changes
}

function initHolidayThemes() {
  // Re-apply the last stylesheet straight away so a themed page doesn't
  // flash the default palette while holidays.json loads.
  if (holidaySettings().mode !== 'off') setHolidayStyle(readStored(HOLIDAY_KEYS.css, null, ''));
  applyHolidayTheme();

  el.holidayMode.addEventListener('change', () => {
    writeStored(HOLIDAY_KEYS.mode, el.holidayMode.value);
    applyHolidayTheme();
  });
  el.holidayRegion.addEventListener('change', () => {
    writeStored(HOLIDAY_KEYS.region, el.holidayRegion.value);
    applyHolidayTheme();
  });
  el.holidayPreview.addEventListener('change', () => {
    writeStored(HOLIDAY_KEYS.preview, el.holidayPreview.value);
    applyHolidayTheme();
  });
<<<<<<< Updated upstream
=======
  el.holidayWinterMode.addEventListener('change', () => {
    writeStored(HOLIDAY_KEYS.winterMode, el.holidayWinterMode.value);
    applyHolidayTheme();
  });
  el.holidayWinterIncludes.addEventListener('change', () => {
    const selected = Array.from(el.holidayWinterIncludes.querySelectorAll('input:checked'))
      .map((box) => box.value);
    writeStored(HOLIDAY_KEYS.winterHolidays, JSON.stringify(selected));
    applyHolidayTheme();
  });
>>>>>>> Stashed changes

  // "Auto" follows the calendar: recheck when the tab comes back and hourly.
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) applyHolidayTheme();
  });
  setInterval(applyHolidayTheme, HOLIDAY_RECHECK_MS);

  fetch('holidays.json')
    .then((res) => (res.ok ? res.json() : Promise.reject(new Error(`holidays.json ${res.status}`))))
    .then((catalog) => {
      holidayCatalog = catalog;
      fillHolidayPreviewOptions();
    })
    .catch(() => { holidayLoadFailed = true; })
    .then(applyHolidayTheme);
}

initHolidayThemes();

// ---------- networking ----------

async function api(path, options) {
  const res = await fetch(path, options);
  let body = null;
  try { body = await res.json(); } catch (e) { /* no body */ }
  if (!res.ok) {
    const message = (body && body.error) || `Request failed (${res.status})`;
    const err = new Error(message);
    err.status = res.status;
    throw err;
  }
  return body;
}

// ---------- application updates ----------

const RELEASES_API = 'https://api.github.com/repos/scotchnhand/hdmi-matrix-control/releases/latest';
const RELEASE_PAGE = 'https://github.com/scotchnhand/hdmi-matrix-control/releases/latest';
let runningVersion = '';
let dismissedUpdateVersion = '';

function versionParts(version) {
  const match = String(version).trim().replace(/^v/i, '').match(/^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?/);
  return match ? [Number(match[1]), Number(match[2]), Number(match[3]), match[4] || ''] : null;
}

function isNewerVersion(latest, running) {
  const latestParts = versionParts(latest);
  const runningParts = versionParts(running);
  if (!latestParts || !runningParts) return false;
  for (let i = 0; i < 3; i += 1) {
    if (latestParts[i] !== runningParts[i]) return latestParts[i] > runningParts[i];
  }
  return Boolean(runningParts[3]) && !latestParts[3];
}

async function checkForUpdates() {
  el.checkUpdates.disabled = true;
  el.updateStatus.textContent = 'Checking for updates…';
  el.releaseLink.hidden = true;
  try {
    if (!runningVersion) {
      const versionInfo = await api('/api/version');
      runningVersion = versionInfo.version;
      el.appVersion.textContent = `Running version: ${runningVersion}`;
    }
    const response = await fetch(RELEASES_API, { headers: { Accept: 'application/vnd.github+json' }, cache: 'no-store' });
    if (!response.ok) throw new Error(`GitHub returned ${response.status}`);
    const release = await response.json();
    if (release.draft || release.prerelease || !release.tag_name) throw new Error('No stable release found');
    if (isNewerVersion(release.tag_name, runningVersion)) {
      const availableVersion = release.tag_name.replace(/^v/i, '');
      const releaseUrl = release.html_url || RELEASE_PAGE;
      el.updateStatus.textContent = `Version ${availableVersion} is available.`;
      el.releaseLink.href = releaseUrl;
      el.releaseLink.hidden = false;
      el.updateBannerText.textContent = `Version ${availableVersion} is available.`;
      el.updateBannerLink.href = releaseUrl;
      el.updateBanner.hidden = dismissedUpdateVersion === availableVersion;
      el.updateBanner.dataset.version = availableVersion;
    } else {
      el.updateStatus.textContent = 'No newer stable release found. This check does not track dev images.';
      el.updateBanner.hidden = true;
    }
  } catch (error) {
    el.updateStatus.textContent = 'Update check unavailable.';
  } finally {
    el.checkUpdates.disabled = false;
  }
}

el.checkUpdates.addEventListener('click', checkForUpdates);
el.dismissUpdateBanner.addEventListener('click', () => {
  dismissedUpdateVersion = el.updateBanner.dataset.version || '';
  el.updateBanner.hidden = true;
});
checkForUpdates();

async function fetchState() {
  return api('/api/state');
}

// Optional shared secret, only needed when the server sets API_TOKEN.
const TOKEN_KEY = 'hdmi-matrix-api-token';

function getToken() {
  try { return localStorage.getItem(TOKEN_KEY) || ''; } catch (e) { return ''; }
}

function setToken(value) {
  try { localStorage.setItem(TOKEN_KEY, value); } catch (e) { /* private mode */ }
}

function postJSON(path, payload) {
  const headers = { 'Content-Type': 'application/json' };
  const token = getToken();
  if (token) headers['X-API-Token'] = token;
  return api(path, { method: 'POST', headers, body: JSON.stringify(payload || {}) });
}

async function postWithTokenRetry(path, payload) {
  try {
    return await postJSON(path, payload);
  } catch (err) {
    if (err.status !== 401) throw err;
    const entered = prompt('This server requires an API token. Enter it to continue:');
    if (!entered) throw err;
    setToken(entered.trim());
    return postJSON(path, payload);
  }
}

async function sendAction(path, payload) {
  busy = true;
  stateVersion += 1;
  try {
    const next = await postWithTokenRetry(path, payload);
    if (next && next.inputs) {
      state = next;
      render();
    }
    setConnState('ok');
    return next;
  } catch (err) {
    setConnState('error');
    showToast(err.message, 'error');
    throw err;
  } finally {
    busy = false;
  }
}

function setConnState(mode) {
  if (mode === lastConnMode) return;
  lastConnMode = mode;
  el.connStatus.dataset.state = mode;
  const label = el.connStatus.querySelector('.status__label');
  label.textContent = mode === 'ok' ? 'Connected' : mode === 'error' ? 'Connection lost' : 'Connecting…';
}

// ---------- toast ----------

let toastTimer = null;
function showToast(message, kind) {
  el.toast.textContent = message;
  el.toast.dataset.kind = kind || 'info';
  el.toast.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.toast.hidden = true; }, 3200);
}

// ---------- polling ----------

async function poll() {
  if (busy) return;
  const startedAt = stateVersion;
  try {
    const next = await fetchState();
    if (busy || stateVersion !== startedAt) return;
    state = next;
    setConnState('ok');
    render();
  } catch (err) {
    if (!busy && stateVersion === startedAt) setConnState('error');
  }
}

function startPolling() {
  if (pollTimer) return;
  poll();
  pollTimer = setInterval(poll, POLL_INTERVAL_MS);
}

document.addEventListener('visibilitychange', () => {
  if (document.hidden) {
    clearInterval(pollTimer);
    pollTimer = null;
  } else {
    startPolling();
  }
});

// ---------- rendering ----------

function render() {
  if (!state) return;
  renderRouting();
  renderAudio();
  renderInputs();
  renderRenameList(el.renameInputsList, 'in', 'Input', state.inputs);
  renderRenameList(el.renameOutputsList, 'out', 'Output', state.outputs);
  renderDeviceInfo();
}

function renderRouting() {
  const key = JSON.stringify([state.outputs, state.inputs.map((input) => [input.index, input.name])]);
  if (key === lastRoutingKey) return;
  const focusedId = document.activeElement?.dataset?.focusId;
  lastRoutingKey = key;
  el.routingGrid.innerHTML = '';
  for (const output of state.outputs) {
    const card = document.createElement('div');
    card.className = 'route-card';

    const header = document.createElement('div');
    header.className = 'route-card__header';

    const nameWrap = document.createElement('div');
    nameWrap.className = 'route-card__name';
    const nameBtn = document.createElement('button');
    nameBtn.type = 'button';
    nameBtn.className = 'rename-button';
    nameBtn.textContent = output.name;
    nameBtn.setAttribute('aria-label', `Rename output ${output.name}`);
    const editIcon = document.createElement('span');
    editIcon.className = 'rename-button__icon';
    editIcon.textContent = '✎';
    editIcon.setAttribute('aria-hidden', 'true');
    nameBtn.appendChild(editIcon);
    nameBtn.title = 'Rename this output';
    nameBtn.addEventListener('click', () => openRename('out', output.index, output.name));
    const sub = document.createElement('span');
    sub.className = 'route-card__sub';
    sub.textContent = `Output ${output.index}`;
    nameWrap.append(nameBtn, sub);

    const power = document.createElement('button');
    power.type = 'button';
    power.className = 'power-switch';
    power.setAttribute('aria-pressed', String(output.power));
    power.setAttribute('aria-label', `${output.name} power ${output.power ? 'on' : 'off'}`);
    power.innerHTML = '<span class="power-switch__knob"></span>';
    power.addEventListener('click', () => {
      sendAction('/api/output-power', { output: output.index, on: !output.power }).catch(() => {});
    });

    header.append(nameWrap, power);

    const chooser = document.createElement('div');
    chooser.className = 'input-chooser';
    chooser.setAttribute('role', 'radiogroup');
    chooser.setAttribute('aria-label', `${output.name} source`);
    for (const input of state.inputs) {
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.setAttribute('role', 'radio');
      chip.className = 'input-chip';
      chip.textContent = input.name;
      const active = input.index === output.input_index;
      chip.setAttribute('aria-checked', String(active));
      chip.dataset.focusId = `o${output.index}i${input.index}`;
      chip.disabled = false;
      chip.classList.toggle('input-chip--standby', !output.power);
      chip.title = output.power
        ? `Route ${input.name} to ${output.name}`
        : `Pre-select ${input.name} for ${output.name} (output is off)`;
      chip.addEventListener('click', () => {
        if (active) return;
        sendAction('/api/route', { output: output.index, input: input.index }).catch(() => {});
      });
      chooser.appendChild(chip);
    }

    card.append(header, chooser);
    el.routingGrid.appendChild(card);
  }
  if (focusedId) document.querySelector(`[data-focus-id="${focusedId}"]`)?.focus();
}

function renderAudio() {
  for (const group of document.querySelectorAll('.segmented')) {
    const mode = group.dataset.mode;
    const current = state.audio[mode].value;
    for (const btn of group.querySelectorAll('button')) {
      const value = Number(btn.dataset.value);
      // Out-A / Out-B are Output 1 / Output 2, so label each with whatever
      // input is currently routed there -- that's the audio you'd actually get.
      const output = state.outputs.find((o) => o.index === value);
      if (output) {
        const input = state.inputs.find((i) => i.index === output.input_index);
        const wire = value === 1 ? 'Out-A' : 'Out-B';
        const main = document.createElement('span');
        main.className = 'segmented__main';
        main.textContent = input ? input.name : wire;
        const sub = document.createElement('span');
        sub.className = 'segmented__sub';
        sub.textContent = output.power ? `${output.name} · ${wire}` : `${output.name} off · ${wire}`;
        btn.replaceChildren(main, sub);
      }
      btn.setAttribute('role', 'radio');
      btn.setAttribute('aria-checked', String(value === current));
      btn.onclick = () => {
        if (value === current) return;
        sendAction('/api/audio', { mode, value }).catch(() => {});
      };
    }
  }
}

function renderInputs() {
  if (el.inputList.contains(document.activeElement) && document.activeElement.tagName === 'SELECT') return;
  const key = JSON.stringify([state.inputs, state.edid_presets]);
  if (key === lastInputsKey) return;
  const focusedId = document.activeElement?.dataset?.focusId;
  lastInputsKey = key;
  el.inputList.innerHTML = '';
  for (const input of state.inputs) {
    const row = document.createElement('div');
    row.className = 'input-row';

    const nameWrap = document.createElement('div');
    nameWrap.className = 'input-row__name';
    const nameBtn = document.createElement('button');
    nameBtn.type = 'button';
    nameBtn.className = 'rename-button';
    nameBtn.textContent = input.name;
    nameBtn.setAttribute('aria-label', `Rename input ${input.name}`);
    const editIcon = document.createElement('span');
    editIcon.className = 'rename-button__icon';
    editIcon.textContent = '✎';
    editIcon.setAttribute('aria-hidden', 'true');
    nameBtn.appendChild(editIcon);
    nameBtn.title = 'Rename this input';
    nameBtn.addEventListener('click', () => openRename('in', input.index, input.name));
    const idx = document.createElement('span');
    idx.className = 'input-row__index';
    idx.textContent = `Input ${input.index}`;
    nameWrap.append(nameBtn, idx);

    const select = document.createElement('select');
    select.dataset.focusId = `edid${input.index}`;
    select.setAttribute('aria-label', `EDID preset for ${input.name}`);
    for (const preset of state.edid_presets) {
      const opt = document.createElement('option');
      opt.value = String(preset.index);
      opt.textContent = `${String(preset.index).padStart(2, '0')}: ${preset.name}`;
      if (preset.index === input.edid_preset) opt.selected = true;
      select.appendChild(opt);
    }
    select.addEventListener('change', () => {
      sendAction('/api/edid', { input: input.index, preset: Number(select.value) }).catch(() => {
        select.value = String(input.edid_preset); // revert on failure
      });
    });

    row.append(nameWrap, select);
    el.inputList.appendChild(row);
  }
  if (focusedId) document.querySelector(`[data-focus-id="${focusedId}"]`)?.focus();
}

function renderDeviceInfo() {
  el.infoIp.textContent = state.device.ip || '–';
  el.infoAccount.textContent = state.device.account || '–';
  el.infoFirmware.textContent = state.device.firmware || '–';
  if (document.activeElement !== el.netIp && !el.netIp.value) el.netIp.value = state.device.ip || '';
}

// Rows are built once and then only their values are refreshed, so the 3s
// poll never clobbers a name the user is in the middle of typing.
function renderRenameList(container, kind, label, ports) {
  if (container.children.length !== ports.length) {
    container.innerHTML = '';
    for (const port of ports) {
      const form = document.createElement('form');
      form.className = 'rename-row';
      const field = document.createElement('input');
      field.type = 'text';
      field.minLength = 3;
      field.maxLength = 15;
      field.pattern = '[a-zA-Z0-9_]{3,15}';
      field.required = true;
      field.autocomplete = 'off';
      field.dataset.index = String(port.index);
      field.addEventListener('input', () => { field.dataset.dirty = '1'; });
      const lbl = document.createElement('label');
      lbl.textContent = `${label} ${port.index}`;
      lbl.append(field);
      const save = document.createElement('button');
      save.type = 'submit';
      save.className = 'btn';
      save.textContent = 'Save';
      form.append(lbl, save);
      form.addEventListener('submit', (e) => {
        e.preventDefault();
        const name = field.value.trim();
        save.disabled = true;
        sendAction('/api/rename', { kind, index: port.index, name })
          .then(() => { delete field.dataset.dirty; showToast(`${label} ${port.index} renamed to ${name}`, 'success'); })
          .catch(() => {})
          .finally(() => { save.disabled = false; });
      });
      container.appendChild(form);
    }
  }
  for (const port of ports) {
    const field = container.querySelector(`input[data-index="${port.index}"]`);
    if (field && document.activeElement !== field && !field.dataset.dirty) field.value = port.name;
  }
}

// ---------- rename modal ----------

function openRename(kind, index, currentName) {
  renameTarget = { kind, index };
  el.renameInput.value = currentName;
  el.renameModal.hidden = false;
  setTimeout(() => el.renameInput.focus(), 0);
}

function closeRename() {
  el.renameModal.hidden = true;
  renameTarget = null;
}

el.renameModal.addEventListener('click', (e) => {
  if (e.target.dataset.close !== undefined) closeRename();
});

el.renameForm.addEventListener('submit', (e) => {
  e.preventDefault();
  if (!renameTarget) return;
  const name = el.renameInput.value.trim();
  sendAction('/api/rename', { kind: renameTarget.kind, index: renameTarget.index, name })
    .then(() => { showToast('Renamed', 'success'); closeRename(); })
    .catch(() => {});
});

// ---------- advanced panel ----------

el.advancedToggle.addEventListener('click', () => {
  const expanded = el.advancedToggle.getAttribute('aria-expanded') === 'true';
  el.advancedToggle.setAttribute('aria-expanded', String(!expanded));
  el.advancedPanel.hidden = expanded;
});

el.networkForm.addEventListener('submit', (e) => {
  e.preventDefault();
  const ip = el.netIp.value.trim();
  const mask = el.netMask.value.trim();
  const gw = el.netGw.value.trim();
  if (!confirm(`Apply new network settings?\n\nIP: ${ip}\nMask: ${mask}\nGateway: ${gw}\n\nIf these are wrong the matrix may become unreachable.`)) return;
  sendAction('/api/network', { ip, mask, gw })
    .then(() => showToast('Network settings applied', 'success'))
    .catch(() => {});
});

el.passwordForm.addEventListener('submit', (e) => {
  e.preventDefault();
  const user = document.getElementById('pwUser').value.trim();
  const pass1 = document.getElementById('pwPass1').value;
  const pass2 = document.getElementById('pwPass2').value;
  if (pass1 !== pass2) { showToast('Passwords do not match', 'error'); return; }
  sendAction('/api/system/password', { user, password: pass1 })
    .then(() => { showToast('Password changed', 'success'); el.passwordForm.reset(); })
    .catch(() => {});
});

el.rebootBtn.addEventListener('click', () => {
  if (!confirm('Reboot the matrix now? Video will drop for about 15 seconds.')) return;
  sendAction('/api/system/reboot').then(() => showToast('Rebooting…', 'success')).catch(() => {});
});

el.factoryResetBtn.addEventListener('click', () => {
  const typed = prompt(
    'Factory reset erases all routing, port names, EDID, network settings and the login password.\n' +
    'The matrix may come back on a different IP address. This cannot be undone.\n\n' +
    'Type RESET to confirm:'
  );
  if (typed === null) return;
  if (typed.trim().toUpperCase() !== 'RESET') {
    showToast('Factory reset cancelled -- confirmation text did not match', 'info');
    return;
  }
  sendAction('/api/system/factory-reset')
    .then(() => showToast('Factory reset sent. If the matrix does not reconnect, check its IP.', 'success'))
    .catch(() => {});
});

// ---------- boot ----------

startPolling();

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('sw.js').catch(() => { /* non-fatal */ });
  });
}
