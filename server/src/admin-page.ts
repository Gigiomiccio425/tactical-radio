export const ADMIN_HTML = `<!doctype html>
<html lang="it">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Tactical Relay · Centro di comando</title>
<style>
  :root {
    --bg: #050a07;
    --surface: #0b1510;
    --surface-2: #122019;
    --line: #1f3026;
    --line-hot: #3b6249;
    --green: #86ffae;
    --green-dim: #3f9460;
    --amber: #ffb454;
    --red: #ff5a5a;
    --blue: #65c7ff;
    --text: #eaf5ec;
    --muted: #839e8b;
    --dim: #4f6657;
    --mono: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    --sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; min-height: 100%; }
  body {
    background:
      radial-gradient(circle at 12% 0%, rgba(134, 255, 174, 0.07), transparent 32rem),
      radial-gradient(circle at 100% 100%, rgba(255, 180, 84, 0.05), transparent 30rem),
      var(--bg);
    color: var(--text);
    font-family: var(--sans);
    font-size: 15px;
  }
  body::before {
    content: "";
    position: fixed;
    inset: 0;
    pointer-events: none;
    background-image: linear-gradient(rgba(134, 255, 174, 0.022) 1px, transparent 1px),
      linear-gradient(90deg, rgba(134, 255, 174, 0.022) 1px, transparent 1px);
    background-size: 40px 40px;
    mask-image: linear-gradient(to bottom, black, transparent 80%);
  }
  .top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    padding: 18px 24px;
    border-bottom: 1px solid var(--line);
    background: rgba(5, 10, 7, 0.92);
    position: sticky;
    top: 0;
    z-index: 10;
    backdrop-filter: blur(12px);
  }
  .brand { display: flex; align-items: center; gap: 12px; }
  .mark {
    display: grid;
    place-items: center;
    width: 38px;
    height: 38px;
    border: 1px solid var(--green-dim);
    color: var(--green);
    font-family: var(--mono);
    font-weight: 700;
    letter-spacing: 1px;
    background: linear-gradient(145deg, rgba(134, 255, 174, 0.12), transparent);
  }
  .brand strong { display: block; font-family: var(--mono); font-size: 14px; letter-spacing: 2px; }
  .brand small { color: var(--muted); font-size: 11px; letter-spacing: 1px; text-transform: uppercase; }
  .status { display: flex; align-items: center; gap: 12px; color: var(--muted); font-family: var(--mono); font-size: 12px; }
  .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--red); box-shadow: 0 0 12px currentColor; }
  .dot.on { background: var(--green); }
  main { max-width: 1280px; margin: 0 auto; padding: 24px; }
  .card {
    background: linear-gradient(160deg, var(--surface-2), var(--surface));
    border: 1px solid var(--line);
    padding: 20px;
    position: relative;
  }
  .card::after {
    content: "";
    position: absolute;
    inset: 0;
    border: 1px solid transparent;
    pointer-events: none;
    background:
      linear-gradient(135deg, var(--green-dim) 0 8px, transparent 8px) top left / 12px 1px no-repeat,
      linear-gradient(315deg, var(--green-dim) 0 8px, transparent 8px) bottom right / 12px 1px no-repeat;
    opacity: 0.45;
  }
  .hero { display: flex; justify-content: space-between; gap: 24px; align-items: flex-end; margin-bottom: 20px; }
  .eyebrow { display: block; color: var(--green-dim); font-family: var(--mono); font-size: 10px; letter-spacing: 2.5px; text-transform: uppercase; margin-bottom: 8px; }
  h1, h2 { margin: 0; font-weight: 600; letter-spacing: 0.4px; }
  h1 { font-size: 26px; }
  h2 { font-size: 16px; text-transform: uppercase; font-family: var(--mono); letter-spacing: 1.4px; margin-bottom: 14px; }
  .muted { color: var(--muted); font-size: 13px; }
  .metrics { display: flex; gap: 28px; }
  .metrics div { text-align: right; }
  .metrics span { display: block; font-family: var(--mono); font-size: 26px; color: var(--green); }
  .metrics small { color: var(--muted); font-size: 10px; text-transform: uppercase; letter-spacing: 1.5px; }
  .grid { display: grid; grid-template-columns: 1fr 0.82fr; gap: 20px; align-items: start; }
  .grid .wide { grid-column: 1 / -1; }
  .login { max-width: 430px; margin: 12vh auto 0; }
  .login h1 { font-size: 22px; margin-bottom: 10px; }
  .login p { color: var(--muted); font-size: 13px; line-height: 1.6; }
  code { font-family: var(--mono); color: var(--amber); font-size: 12px; }
  label { display: block; color: var(--muted); font-family: var(--mono); font-size: 10px; letter-spacing: 1.4px; text-transform: uppercase; margin: 12px 0 6px; }
  input, select, textarea {
    width: 100%;
    background: #070d09;
    border: 1px solid var(--line);
    color: var(--text);
    padding: 11px 12px;
    font-family: var(--mono);
    font-size: 13px;
    outline: none;
  }
  textarea { min-height: 64px; resize: vertical; }
  input:focus, select:focus, textarea:focus { border-color: var(--green-dim); box-shadow: 0 0 0 1px rgba(134, 255, 174, 0.15); }
  .row { display: flex; gap: 12px; }
  .row > * { flex: 1; }
  button {
    border: 1px solid var(--line-hot);
    background: transparent;
    color: var(--text);
    padding: 10px 14px;
    font-family: var(--mono);
    font-size: 11px;
    letter-spacing: 1.1px;
    text-transform: uppercase;
    cursor: pointer;
    transition: 120ms ease;
  }
  button:hover { border-color: var(--green); color: var(--green); background: rgba(134, 255, 174, 0.06); }
  button.primary { background: var(--green); color: #04140a; border-color: var(--green); font-weight: 700; }
  button.primary:hover { background: #a7ffc2; color: #04140a; }
  button.danger:hover { border-color: var(--red); color: var(--red); background: rgba(255, 90, 90, 0.07); }
  button.ghost { border-color: var(--line); color: var(--muted); }
  button.mini { padding: 6px 9px; font-size: 9px; letter-spacing: 0.8px; }
  form { margin-top: 6px; }
  form button { margin-top: 14px; }
  .error { color: var(--red); font-family: var(--mono); font-size: 12px; min-height: 18px; }
  .pair-result { display: flex; gap: 18px; align-items: center; margin-top: 16px; padding-top: 16px; border-top: 1px solid var(--line); }
  .pair-result img { width: 170px; height: 170px; background: #f4fff7; padding: 8px; image-rendering: pixelated; flex: none; }
  .pair-code { font-family: var(--mono); font-size: 28px; letter-spacing: 5px; color: var(--green); margin: 2px 0 8px; }
  .channels { list-style: none; padding: 0; margin: 0; }
  .channels li { display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid rgba(31, 48, 38, 0.7); font-family: var(--mono); font-size: 12px; }
  .channels li:last-child { border-bottom: none; }
  .channels b { color: var(--text); letter-spacing: 1px; }
  .channels span { color: var(--muted); }
  .ops { display: grid; gap: 12px; }
  .op { border: 1px solid var(--line); background: rgba(7, 13, 9, 0.55); padding: 14px; }
  .op.online { border-color: rgba(134, 255, 174, 0.35); }
  .op-head { display: flex; justify-content: space-between; gap: 12px; align-items: flex-start; flex-wrap: wrap; }
  .op-title { display: flex; align-items: center; gap: 9px; flex-wrap: wrap; }
  .op-title strong { font-family: var(--mono); font-size: 17px; letter-spacing: 1.4px; }
  .op-actions { display: flex; gap: 6px; flex-wrap: wrap; }
  .op-meta { color: var(--muted); font-family: var(--mono); font-size: 11px; margin-top: 7px; line-height: 1.6; }
  .op-notes { color: var(--dim); font-size: 12px; margin-top: 4px; }
  .devices { list-style: none; padding: 0; margin: 12px 0 0; display: grid; gap: 6px; }
  .device { display: flex; align-items: center; gap: 10px; padding: 8px 9px; border: 1px solid rgba(31, 48, 38, 0.8); background: rgba(18, 32, 25, 0.45); font-family: var(--mono); font-size: 11px; }
  .device .dev-name { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .device .dev-meta { color: var(--muted); font-size: 10px; white-space: nowrap; }
  .pill { display: inline-flex; align-items: center; gap: 5px; padding: 3px 8px; border: 1px solid var(--line); font-size: 9px; letter-spacing: 1px; text-transform: uppercase; color: var(--muted); font-family: var(--mono); }
  .pill.online { color: var(--green); border-color: var(--green-dim); }
  .pill.commander { color: var(--amber); border-color: rgba(255, 180, 84, 0.45); }
  .pill.tls { color: var(--blue); border-color: rgba(101, 199, 255, 0.4); }
  .sos-list { display: grid; gap: 10px; }
  .sos-item { border: 1px solid rgba(255, 90, 90, 0.35); background: rgba(255, 90, 90, 0.045); padding: 12px 14px; display: flex; justify-content: space-between; gap: 12px; align-items: center; }
  .sos-item strong { color: var(--red); font-family: var(--mono); letter-spacing: 1px; }
  .sos-item .meta { color: var(--muted); font-family: var(--mono); font-size: 11px; margin-top: 4px; }
  .empty { color: var(--muted); font-size: 13px; padding: 10px 0; }
  .hint { border-left: 2px solid var(--green-dim); padding: 8px 12px; color: var(--muted); font-size: 12px; line-height: 1.6; margin-top: 14px; background: rgba(134, 255, 174, 0.03); }
  .modal { position: fixed; inset: 0; z-index: 60; background: rgba(1, 4, 2, 0.78); display: grid; place-items: center; padding: 18px; backdrop-filter: blur(4px); }
  .modal-card { width: min(620px, 100%); max-height: 92vh; overflow: auto; background: var(--surface); border: 1px solid var(--line-hot); padding: 20px; }
  .modal-head { display: flex; justify-content: space-between; gap: 12px; align-items: flex-start; }
  .modal-head h2 { margin-bottom: 6px; }
  .channels-pick { display: grid; grid-template-columns: repeat(auto-fit, minmax(130px, 1fr)); gap: 6px; margin-top: 4px; }
  .channels-pick label { display: flex; align-items: center; gap: 6px; margin: 0; padding: 7px 8px; border: 1px solid var(--line); color: var(--text); letter-spacing: 0.5px; text-transform: none; font-size: 11px; cursor: pointer; }
  .channels-pick input { width: auto; accent-color: var(--green); }
  [hidden] { display: none !important; }
  @media (max-width: 900px) {
    .grid { grid-template-columns: 1fr; }
    .hero { flex-direction: column; align-items: flex-start; }
    .metrics { gap: 20px; }
    .metrics div { text-align: left; }
    .top { padding: 14px 16px; }
    main { padding: 16px; }
    .pair-result { flex-direction: column; align-items: flex-start; }
    .device { flex-wrap: wrap; }
  }
</style>
</head>
<body>
<header class="top">
  <div class="brand">
    <div class="mark">TR</div>
    <div><strong>TACTICAL RELAY</strong><small>centro di comando</small></div>
  </div>
  <div class="status">
    <span id="statusDot" class="dot"></span>
    <span id="serverName">relay</span>
    <span id="onlineCount">0 online</span>
    <button id="logout" class="ghost" type="button" hidden>Esci</button>
  </div>
</header>

<main>
  <section id="login" class="login card">
    <span class="eyebrow">Rete sicura</span>
    <h1>Accesso console</h1>
    <p>Inserisci il token di amministrazione. Si trova in <code>DATA_DIR/meta.json</code> oppure nella variabile <code>ADMIN_TOKEN</code>.</p>
    <form id="loginForm">
      <label for="tokenInput">Token admin</label>
      <input id="tokenInput" type="password" autocomplete="off" placeholder="••••••••" />
      <button class="primary" type="submit">Entra</button>
    </form>
    <p id="loginError" class="error"></p>
  </section>

  <div id="app" hidden>
    <section class="hero card">
      <div>
        <span class="eyebrow">Nodo attivo</span>
        <h1 id="heroTitle">Tactical Relay</h1>
        <p id="heroUrl" class="muted"></p>
      </div>
      <div class="metrics">
        <div><span id="metricOperators">0</span><small>operatori</small></div>
        <div><span id="metricOnline">0</span><small>online</small></div>
        <div><span id="metricSos">0</span><small>SOS attivi</small></div>
      </div>
    </section>

    <div class="grid">
      <section class="card">
        <h2>Nuovo operatore</h2>
        <p class="muted">Crea il nominativo. Il QR per i suoi dispositivi si genera subito dopo, e ne puoi generare altri in qualsiasi momento.</p>
        <form id="operatorForm">
          <div class="row">
            <div>
              <label for="operatorCallsign">Nominativo</label>
              <input id="operatorCallsign" placeholder="ALFA-1" maxlength="24" required />
            </div>
            <div>
              <label for="operatorRole">Ruolo</label>
              <select id="operatorRole">
                <option value="operator">Operatore</option>
                <option value="commander">Comandante</option>
              </select>
            </div>
          </div>
          <button class="primary" type="submit">Crea operatore</button>
        </form>
        <div class="hint">Ogni operatore può avere più dispositivi: ogni QR aggiunge un dispositivo allo stesso nominativo, con gli stessi canali.</div>
      </section>

      <section class="card">
        <h2>Canali</h2>
        <ul id="channels" class="channels"></ul>
        <form id="channelForm">
          <div class="row">
            <div>
              <label for="channelName">Nome</label>
              <input id="channelName" placeholder="BRAVO" maxlength="24" required />
            </div>
            <div>
              <label for="channelFreq">Frequenza</label>
              <input id="channelFreq" placeholder="446.056" maxlength="24" required />
            </div>
          </div>
          <button type="submit">Aggiungi canale</button>
        </form>
      </section>

      <section class="card wide">
        <h2>Operatori</h2>
        <div id="operators" class="ops"></div>
        <div id="operatorsEmpty" class="empty" hidden>Nessun operatore. Creane uno per generare il primo QR.</div>
      </section>

      <section class="card wide">
        <h2>Registro SOS</h2>
        <div id="sosList" class="sos-list"></div>
        <div id="sosEmpty" class="empty" hidden>Nessun SOS attivo.</div>
      </section>
    </div>
  </div>
</main>

<div id="pairModal" class="modal" hidden>
  <div class="modal-card">
    <div class="modal-head">
      <div>
        <span class="eyebrow">Nuovo dispositivo</span>
        <h2 id="pairTitle">Aggiungi dispositivo</h2>
      </div>
      <button class="ghost mini" type="button" data-close="pairModal">Chiudi</button>
    </div>
    <p class="muted">Il QR è monouso e scade automaticamente. Lo stesso nominativo può avere più dispositivi: ognuno riceve il proprio QR.</p>
    <label for="pairDeviceName">Nome dispositivo</label>
    <input id="pairDeviceName" placeholder="iPhone ALFA" maxlength="80" />
    <button id="pairGenerate" class="primary" type="button">Genera QR</button>
    <p id="pairError" class="error"></p>
    <div id="pairResult" class="pair-result" hidden>
      <img id="pairQr" alt="QR di pairing" />
      <div>
        <span class="eyebrow">Codice monouso</span>
        <div id="pairCode" class="pair-code">--------</div>
        <p id="pairExpiry" class="muted"></p>
        <button id="copyPayload" class="ghost" type="button">Copia payload</button>
      </div>
    </div>
  </div>
</div>

<div id="operatorModal" class="modal" hidden>
  <div class="modal-card">
    <div class="modal-head">
      <div>
        <span class="eyebrow">Gestione operatore</span>
        <h2 id="editTitle">Modifica operatore</h2>
      </div>
      <button class="ghost mini" type="button" data-close="operatorModal">Chiudi</button>
    </div>
    <form id="editForm">
      <div class="row">
        <div>
          <label for="editCallsign">Nominativo</label>
          <input id="editCallsign" maxlength="24" required />
        </div>
        <div>
          <label for="editRole">Ruolo</label>
          <select id="editRole">
            <option value="operator">Operatore</option>
            <option value="commander">Comandante</option>
          </select>
        </div>
      </div>
      <label for="editNotes">Note operative</label>
      <textarea id="editNotes" maxlength="240" placeholder="Squadra, turno, mezzo…"></textarea>
      <label>Canali</label>
      <div id="editChannels" class="channels-pick"></div>
      <button class="primary" type="submit">Salva modifiche</button>
    </form>
    <p id="editError" class="error"></p>
  </div>
</div>

<script>
(function () {
  'use strict';
  var tokenKey = 'tacticalRelayAdminToken';
  var token = localStorage.getItem(tokenKey) || '';
  var refreshTimer = null;
  var lastPairPayload = '';
  var state = { data: null, pairOperator: null, editing: null };

  function $(id) { return document.getElementById(id); }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) { node.className = className; }
    if (text !== undefined && text !== null) { node.textContent = text; }
    return node;
  }

  function closeModal(id) {
    $(id).hidden = true;
  }

  function showLogin(message) {
    $('app').hidden = true;
    $('login').hidden = false;
    $('logout').hidden = true;
    $('statusDot').className = 'dot';
    if (message) { $('loginError').textContent = message; }
    if (refreshTimer) { clearInterval(refreshTimer); refreshTimer = null; }
  }

  function showApp() {
    $('login').hidden = true;
    $('app').hidden = false;
    $('logout').hidden = false;
    $('statusDot').className = 'dot on';
    if (!refreshTimer) {
      refreshTimer = setInterval(function () {
        refresh().catch(function () {});
      }, 10000);
    }
  }

  async function api(path, options) {
    var opts = options || {};
    var headers = { 'x-admin-token': token };
    if (opts.body) { headers['content-type'] = 'application/json'; }
    var response = await fetch('/api/admin' + path, {
      method: opts.method || 'GET',
      headers: headers,
      body: opts.body || undefined
    });
    if (response.status === 401) {
      showLogin('Token non valido o scaduto.');
      throw new Error('unauthorized');
    }
    if (!response.ok) {
      var payload = null;
      try { payload = await response.json(); } catch (e) { payload = null; }
      throw new Error((payload && payload.error) || ('Errore ' + response.status));
    }
    return response.json();
  }

  function fmt(iso) {
    if (!iso) { return '—'; }
    try { return new Date(iso).toLocaleString('it-IT'); } catch (e) { return iso; }
  }

  function operatorById(id) {
    if (!state.data) { return null; }
    for (var i = 0; i < state.data.operators.length; i++) {
      if (state.data.operators[i].id === id) { return state.data.operators[i]; }
    }
    return null;
  }

  function render(data) {
    state.data = data;
    $('serverName').textContent = data.server.name;
    $('heroTitle').textContent = data.server.name;
    var secure = data.server.tls || location.protocol === 'https:';
    $('heroUrl').textContent = location.origin + ' · push ' +
      (data.pushEnabled ? 'attivo' : 'non configurato') + ' · ' +
      (secure ? 'TLS attivo' : 'TLS da configurare');
    $('metricOperators').textContent = String(data.operators.length);
    $('metricOnline').textContent = String(data.onlineCount);
    $('metricSos').textContent = String(data.activeSos.length);

    var channels = $('channels');
    channels.innerHTML = '';
    data.channels.forEach(function (channel) {
      var li = el('li');
      var left = el('div');
      left.appendChild(el('b', null, channel.name));
      left.appendChild(el('span', null, '  ' + channel.frequency));
      li.appendChild(left);
      li.appendChild(el('span', null, channel.memberCount + ' op · ' + channel.deviceCount + ' dev'));
      channels.appendChild(li);
    });

    renderOperators(data.operators);
    renderSos(data.activeSos);
  }

  function renderOperators(operators) {
    var wrap = $('operators');
    wrap.innerHTML = '';
    $('operatorsEmpty').hidden = operators.length > 0;

    operators.forEach(function (operator) {
      var card = el('article', 'op' + (operator.online ? ' online' : ''));

      var head = el('div', 'op-head');
      var title = el('div', 'op-title');
      title.appendChild(el('strong', null, operator.callsign));
      title.appendChild(el('span', 'pill' + (operator.online ? ' online' : ''),
        operator.online ? 'online' : 'offline'));
      if (operator.role === 'commander') {
        title.appendChild(el('span', 'pill commander', 'comandante'));
      }
      title.appendChild(el('span', 'pill', operator.deviceCount + ' dispositivi'));

      var actions = el('div', 'op-actions');
      var pair = el('button', 'mini', 'QR dispositivo');
      pair.type = 'button';
      pair.setAttribute('data-action', 'pair');
      pair.setAttribute('data-op', operator.id);
      actions.appendChild(pair);
      var edit = el('button', 'mini ghost', 'Modifica');
      edit.type = 'button';
      edit.setAttribute('data-action', 'edit');
      edit.setAttribute('data-op', operator.id);
      actions.appendChild(edit);
      var remove = el('button', 'mini danger', 'Elimina');
      remove.type = 'button';
      remove.setAttribute('data-action', 'delete-op');
      remove.setAttribute('data-op', operator.id);
      actions.appendChild(remove);

      head.appendChild(title);
      head.appendChild(actions);
      card.appendChild(head);

      var meta = el('div', 'op-meta',
        operator.onlineCount + '/' + operator.deviceCount + ' online · canali ' +
        (operator.channels.length ? operator.channels.join(' / ') : '—') +
        ' · ultimo contatto ' + fmt(operator.lastSeenAt));
      card.appendChild(meta);
      if (operator.notes) {
        card.appendChild(el('div', 'op-notes', operator.notes));
      }

      var list = el('ul', 'devices');
      if (operator.devices.length === 0) {
        list.appendChild(el('li', 'device', 'Nessun dispositivo: usa QR dispositivo per aggiungerne uno.'));
      }
      operator.devices.forEach(function (device) {
        var li = el('li', 'device');
        var dot = el('span', 'pill' + (device.online ? ' online' : ''),
          device.online ? 'live' : 'off');
        li.appendChild(dot);
        li.appendChild(el('span', 'dev-name', device.name));
        var metaBits = [];
        if (device.platform) { metaBits.push(device.platform.toUpperCase()); }
        if (device.lastLocation) {
          metaBits.push(device.lastLocation.lat.toFixed(4) + ', ' + device.lastLocation.lng.toFixed(4));
        }
        metaBits.push('ultimo ' + fmt(device.lastSeenAt));
        li.appendChild(el('span', 'dev-meta', metaBits.join(' · ')));
        var del = el('button', 'mini danger', 'Rimuovi');
        del.type = 'button';
        del.setAttribute('data-action', 'delete-device');
        del.setAttribute('data-device', device.id);
        del.setAttribute('data-name', device.name);
        li.appendChild(del);
        list.appendChild(li);
      });
      card.appendChild(list);
      wrap.appendChild(card);
    });
  }

  function renderSos(events) {
    var sosList = $('sosList');
    sosList.innerHTML = '';
    events.forEach(function (event) {
      var item = el('div', 'sos-item');
      var info = el('div');
      info.appendChild(el('strong', null, 'SOS · ' + event.callsign));
      var meta = el('div', 'meta',
        fmt(event.createdAt) +
        (event.lat != null ? ' · ' + event.lat.toFixed(5) + ', ' + event.lng.toFixed(5) : ' · posizione non disponibile') +
        ' · ack ' + event.acknowledgedBy.length);
      info.appendChild(meta);
      if (event.message) { info.appendChild(el('div', 'meta', event.message)); }
      var resolve = el('button', 'danger', 'Chiudi SOS');
      resolve.type = 'button';
      resolve.setAttribute('data-sos', event.id);
      item.appendChild(info);
      item.appendChild(resolve);
      sosList.appendChild(item);
    });
    $('sosEmpty').hidden = events.length > 0;
  }

  async function refresh() {
    var data = await api('/overview');
    showApp();
    render(data);
  }

  function openPair(operator) {
    state.pairOperator = operator;
    $('pairTitle').textContent = 'Aggiungi dispositivo · ' + operator.callsign;
    $('pairDeviceName').value = 'Dispositivo ' + (operator.deviceCount + 1);
    $('pairResult').hidden = true;
    $('pairError').textContent = '';
    $('pairModal').hidden = false;
  }

  async function generatePairing() {
    if (!state.pairOperator) { return; }
    var button = $('pairGenerate');
    button.disabled = true;
    button.textContent = 'Generazione…';
    $('pairError').textContent = '';
    try {
      var data = await api('/operators/' + encodeURIComponent(state.pairOperator.id) + '/pairing', {
        method: 'POST',
        body: JSON.stringify({ deviceName: $('pairDeviceName').value.trim() })
      });
      lastPairPayload = data.payload;
      $('pairQr').src = data.qrDataUrl;
      $('pairCode').textContent = data.code;
      $('pairExpiry').textContent = 'Scade: ' + fmt(data.expiresAt) +
        (data.deviceName ? ' · ' + data.deviceName : '');
      $('pairResult').hidden = false;
    } catch (error) {
      $('pairError').textContent = error.message;
    } finally {
      button.disabled = false;
      button.textContent = 'Genera QR';
    }
  }

  function openEdit(operator) {
    state.editing = operator;
    $('editTitle').textContent = 'Modifica · ' + operator.callsign;
    $('editCallsign').value = operator.callsign;
    $('editRole').value = operator.role;
    $('editNotes').value = operator.notes || '';
    var box = $('editChannels');
    box.innerHTML = '';
    (state.data.channels || []).forEach(function (channel) {
      var label = el('label');
      var input = document.createElement('input');
      input.type = 'checkbox';
      input.value = channel.id;
      input.checked = operator.channels.indexOf(channel.id) >= 0;
      label.appendChild(input);
      label.appendChild(document.createTextNode(channel.name + ' · ' + channel.frequency));
      box.appendChild(label);
    });
    $('editError').textContent = '';
    $('operatorModal').hidden = false;
  }

  async function saveOperator(event) {
    event.preventDefault();
    if (!state.editing) { return; }
    var channels = [];
    var inputs = $('editChannels').querySelectorAll('input:checked');
    for (var i = 0; i < inputs.length; i++) { channels.push(inputs[i].value); }
    try {
      await api('/operators/' + encodeURIComponent(state.editing.id), {
        method: 'PATCH',
        body: JSON.stringify({
          callsign: $('editCallsign').value.trim(),
          role: $('editRole').value,
          notes: $('editNotes').value.trim(),
          channels: channels
        })
      });
      closeModal('operatorModal');
      await refresh();
    } catch (error) {
      $('editError').textContent = error.message;
    }
  }

  async function deleteOperator(operator) {
    if (!confirm('Eliminare ' + operator.callsign + ' e i suoi ' + operator.deviceCount + ' dispositivi? L\\'operazione non si può annullare.')) { return; }
    try {
      await api('/operators/' + encodeURIComponent(operator.id), { method: 'DELETE' });
      await refresh();
    } catch (error) { alert(error.message); }
  }

  async function removeDevice(id, name) {
    if (!confirm('Rimuovere il dispositivo "' + name + '"? Verrà disconnesso subito.')) { return; }
    try {
      await api('/devices/' + encodeURIComponent(id), { method: 'DELETE' });
      await refresh();
    } catch (error) { alert(error.message); }
  }

  async function resolveSos(id) {
    try {
      await api('/sos/' + encodeURIComponent(id) + '/resolve', { method: 'POST' });
      await refresh();
    } catch (error) { alert(error.message); }
  }

  $('loginForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var candidate = $('tokenInput').value.trim();
    if (!candidate) { $('loginError').textContent = 'Inserisci il token.'; return; }
    token = candidate;
    try {
      await refresh();
      localStorage.setItem(tokenKey, token);
      $('loginError').textContent = '';
      $('tokenInput').value = '';
    } catch (error) {
      token = '';
      showLogin('Token non valido.');
    }
  });

  $('logout').addEventListener('click', function () {
    token = '';
    localStorage.removeItem(tokenKey);
    showLogin('');
  });

  $('operatorForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var callsign = $('operatorCallsign').value.trim();
    if (!callsign) { return; }
    try {
      var data = await api('/operators', {
        method: 'POST',
        body: JSON.stringify({ callsign: callsign, role: $('operatorRole').value })
      });
      $('operatorCallsign').value = '';
      await refresh();
      var created = operatorById(data.operator.id);
      if (created) { openPair(created); }
    } catch (error) { alert(error.message); }
  });

  $('operators').addEventListener('click', function (event) {
    var button = event.target.closest('button[data-action]');
    if (!button) { return; }
    var action = button.getAttribute('data-action');
    var operator = operatorById(button.getAttribute('data-op'));
    if (action === 'pair' && operator) { openPair(operator); }
    if (action === 'edit' && operator) { openEdit(operator); }
    if (action === 'delete-op' && operator) { deleteOperator(operator); }
    if (action === 'delete-device') {
      removeDevice(button.getAttribute('data-device'), button.getAttribute('data-name'));
    }
  });

  document.addEventListener('click', function (event) {
    var close = event.target.closest('button[data-close]');
    if (close) {
      closeModal(close.getAttribute('data-close'));
      return;
    }
    var sos = event.target.closest('button[data-sos]');
    if (sos) { resolveSos(sos.getAttribute('data-sos')); }
  });

  $('pairGenerate').addEventListener('click', generatePairing);
  $('editForm').addEventListener('submit', saveOperator);

  $('copyPayload').addEventListener('click', async function () {
    if (!lastPairPayload) { return; }
    try {
      await navigator.clipboard.writeText(lastPairPayload);
      $('copyPayload').textContent = 'Copiato';
      setTimeout(function () { $('copyPayload').textContent = 'Copia payload'; }, 1500);
    } catch (error) {
      alert('Copia non disponibile: ' + lastPairPayload);
    }
  });

  $('channelForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var name = $('channelName').value.trim();
    var frequency = $('channelFreq').value.trim();
    if (!name || !frequency) { return; }
    try {
      await api('/channels', {
        method: 'POST',
        body: JSON.stringify({ name: name, frequency: frequency })
      });
      $('channelName').value = '';
      $('channelFreq').value = '';
      await refresh();
    } catch (error) { alert(error.message); }
  });

  if (token) {
    refresh().catch(function () { showLogin(''); });
  } else {
    showLogin('');
  }
})();
</script>
</body>
</html>`;
