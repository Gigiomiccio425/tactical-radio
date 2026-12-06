export const ADMIN_HTML = `<!doctype html>
<html lang="it">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Tactical Relay · Console</title>
<style>
  :root {
    --bg: #070b08;
    --surface: #0d1410;
    --surface-2: #121c16;
    --line: #223128;
    --line-hot: #33503d;
    --green: #7cf2a1;
    --green-dim: #3f8a57;
    --amber: #ffb454;
    --red: #ff5a5a;
    --text: #e8f2ea;
    --muted: #7f9a87;
    --mono: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    --sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; min-height: 100%; }
  body {
    background:
      radial-gradient(circle at 12% 0%, rgba(124, 242, 161, 0.07), transparent 32rem),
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
    background-image: linear-gradient(rgba(124, 242, 161, 0.025) 1px, transparent 1px),
      linear-gradient(90deg, rgba(124, 242, 161, 0.025) 1px, transparent 1px);
    background-size: 48px 48px;
    mask-image: linear-gradient(to bottom, black, transparent 75%);
  }
  .top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    padding: 18px 24px;
    border-bottom: 1px solid var(--line);
    background: rgba(7, 11, 8, 0.9);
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
    background: linear-gradient(145deg, rgba(124, 242, 161, 0.12), transparent);
  }
  .brand strong { display: block; font-family: var(--mono); font-size: 14px; letter-spacing: 2px; }
  .brand small { color: var(--muted); font-size: 11px; letter-spacing: 1px; text-transform: uppercase; }
  .status { display: flex; align-items: center; gap: 12px; color: var(--muted); font-family: var(--mono); font-size: 12px; }
  .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--red); box-shadow: 0 0 12px currentColor; }
  .dot.on { background: var(--green); }
  main { max-width: 1240px; margin: 0 auto; padding: 24px; }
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
  .grid { display: grid; grid-template-columns: 1.1fr 0.9fr; gap: 20px; align-items: start; }
  .grid .wide { grid-column: 1 / -1; }
  .login { max-width: 430px; margin: 12vh auto 0; }
  .login h1 { font-size: 22px; margin-bottom: 10px; }
  .login p { color: var(--muted); font-size: 13px; line-height: 1.6; }
  code { font-family: var(--mono); color: var(--amber); font-size: 12px; }
  label { display: block; color: var(--muted); font-family: var(--mono); font-size: 10px; letter-spacing: 1.4px; text-transform: uppercase; margin: 12px 0 6px; }
  input, select, textarea {
    width: 100%;
    background: #080e0a;
    border: 1px solid var(--line);
    color: var(--text);
    padding: 11px 12px;
    font-family: var(--mono);
    font-size: 13px;
    outline: none;
  }
  input:focus, select:focus { border-color: var(--green-dim); box-shadow: 0 0 0 1px rgba(124, 242, 161, 0.15); }
  .row { display: flex; gap: 12px; }
  .row > * { flex: 1; }
  button {
    border: 1px solid var(--line-hot);
    background: transparent;
    color: var(--text);
    padding: 11px 16px;
    font-family: var(--mono);
    font-size: 11px;
    letter-spacing: 1.2px;
    text-transform: uppercase;
    cursor: pointer;
    transition: 120ms ease;
  }
  button:hover { border-color: var(--green); color: var(--green); background: rgba(124, 242, 161, 0.06); }
  button.primary { background: var(--green); color: #04140a; border-color: var(--green); font-weight: 700; }
  button.primary:hover { background: #9bffb9; color: #04140a; }
  button.danger:hover { border-color: var(--red); color: var(--red); background: rgba(255, 90, 90, 0.07); }
  button.ghost { border-color: var(--line); color: var(--muted); }
  form { margin-top: 6px; }
  form button { margin-top: 14px; }
  .error { color: var(--red); font-family: var(--mono); font-size: 12px; min-height: 18px; }
  .pair-result { display: flex; gap: 18px; align-items: center; margin-top: 18px; padding-top: 18px; border-top: 1px solid var(--line); }
  .pair-result img { width: 164px; height: 164px; background: #f4fff7; padding: 8px; image-rendering: pixelated; }
  .pair-code { font-family: var(--mono); font-size: 28px; letter-spacing: 5px; color: var(--green); margin: 2px 0 8px; }
  table { width: 100%; border-collapse: collapse; font-size: 13px; }
  th { text-align: left; color: var(--muted); font-family: var(--mono); font-size: 10px; letter-spacing: 1.4px; text-transform: uppercase; padding: 8px 10px; border-bottom: 1px solid var(--line); }
  td { padding: 10px; border-bottom: 1px solid rgba(34, 49, 40, 0.6); font-family: var(--mono); font-size: 12px; }
  tr:last-child td { border-bottom: none; }
  .pill { display: inline-flex; align-items: center; gap: 6px; padding: 3px 8px; border: 1px solid var(--line); font-size: 10px; letter-spacing: 1px; text-transform: uppercase; color: var(--muted); }
  .pill.online { color: var(--green); border-color: var(--green-dim); }
  .channels { list-style: none; padding: 0; margin: 0; }
  .channels li { display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid rgba(34, 49, 40, 0.6); font-family: var(--mono); font-size: 12px; }
  .channels li:last-child { border-bottom: none; }
  .channels b { color: var(--text); letter-spacing: 1px; }
  .channels span { color: var(--muted); }
  .sos-list { display: grid; gap: 10px; }
  .sos-item { border: 1px solid rgba(255, 90, 90, 0.35); background: rgba(255, 90, 90, 0.045); padding: 12px 14px; display: flex; justify-content: space-between; gap: 12px; align-items: center; }
  .sos-item strong { color: var(--red); font-family: var(--mono); letter-spacing: 1px; }
  .sos-item .meta { color: var(--muted); font-family: var(--mono); font-size: 11px; margin-top: 4px; }
  .empty { color: var(--muted); font-size: 13px; padding: 10px 0; }
  .hint { border-left: 2px solid var(--green-dim); padding: 8px 12px; color: var(--muted); font-size: 12px; line-height: 1.6; margin-top: 14px; background: rgba(124, 242, 161, 0.03); }
  [hidden] { display: none !important; }
  @media (max-width: 900px) {
    .grid { grid-template-columns: 1fr; }
    .hero { flex-direction: column; align-items: flex-start; }
    .metrics { gap: 20px; }
    .metrics div { text-align: left; }
    .top { padding: 14px 16px; }
    main { padding: 16px; }
    .pair-result { flex-direction: column; align-items: flex-start; }
  }
</style>
</head>
<body>
<header class="top">
  <div class="brand">
    <div class="mark">TR</div>
    <div><strong>TACTICAL RELAY</strong><small>console di comando</small></div>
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
        <div><span id="metricDevices">0</span><small>dispositivi</small></div>
        <div><span id="metricOnline">0</span><small>online</small></div>
        <div><span id="metricSos">0</span><small>SOS attivi</small></div>
      </div>
    </section>

    <div class="grid">
      <section class="card">
        <h2>Pairing dispositivo</h2>
        <p class="muted">Genera un QR monouso. Il telefono deve essere sulla stessa rete Tailscale del server.</p>
        <form id="pairForm">
          <div class="row">
            <div>
              <label for="callsign">Nominativo</label>
              <input id="callsign" placeholder="ALFA-1" maxlength="24" required />
            </div>
            <div>
              <label for="role">Ruolo</label>
              <select id="role">
                <option value="operator">Operatore</option>
                <option value="commander">Comandante</option>
              </select>
            </div>
          </div>
          <button class="primary" type="submit">Genera QR</button>
        </form>
        <div id="pairResult" class="pair-result" hidden>
          <img id="pairQr" alt="QR di pairing" />
          <div>
            <span class="eyebrow">Codice monouso</span>
            <div id="pairCode" class="pair-code">--------</div>
            <p id="pairExpiry" class="muted"></p>
            <button id="copyPayload" class="ghost" type="button">Copia payload</button>
          </div>
        </div>
        <div class="hint">Sul telefono: installa l'app, apri Tailscale, scansiona il QR. Il codice scade automaticamente.</div>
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
        <h2>Dispositivi</h2>
        <table>
          <thead><tr><th>Nominativo</th><th>Ruolo</th><th>Stato</th><th>Canali</th><th>Ultimo contatto</th><th></th></tr></thead>
          <tbody id="devices"></tbody>
        </table>
        <div id="devicesEmpty" class="empty" hidden>Nessun dispositivo accoppiato.</div>
      </section>

      <section class="card wide">
        <h2>Registro SOS</h2>
        <div id="sosList" class="sos-list"></div>
        <div id="sosEmpty" class="empty" hidden>Nessun SOS attivo.</div>
      </section>
    </div>
  </div>
</main>

<script>
(function () {
  'use strict';
  var tokenKey = 'tacticalRelayAdminToken';
  var token = localStorage.getItem(tokenKey) || '';
  var refreshTimer = null;
  var lastPairPayload = '';

  function $(id) { return document.getElementById(id); }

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

  function cell(text) {
    var td = document.createElement('td');
    td.textContent = text;
    return td;
  }

  function renderOverview(data) {
    $('serverName').textContent = data.server.name;
    $('heroTitle').textContent = data.server.name;
    $('heroUrl').textContent = location.origin + ' · push ' + (data.pushEnabled ? 'attivo' : 'non configurato');
    $('metricDevices').textContent = String(data.devices.length);
    $('metricOnline').textContent = String(data.onlineCount);
    $('metricSos').textContent = String(data.activeSos.length);

    var channels = $('channels');
    channels.innerHTML = '';
    data.channels.forEach(function (channel) {
      var li = document.createElement('li');
      var left = document.createElement('div');
      var name = document.createElement('b');
      name.textContent = channel.name;
      var freq = document.createElement('span');
      freq.textContent = '  ' + channel.frequency;
      left.appendChild(name);
      left.appendChild(freq);
      var count = document.createElement('span');
      count.textContent = channel.memberCount + ' op';
      li.appendChild(left);
      li.appendChild(count);
      channels.appendChild(li);
    });

    var devices = $('devices');
    devices.innerHTML = '';
    data.devices.forEach(function (device) {
      var tr = document.createElement('tr');
      tr.appendChild(cell(device.callsign));
      tr.appendChild(cell(device.role === 'commander' ? 'Comandante' : 'Operatore'));
      var statusTd = document.createElement('td');
      var pill = document.createElement('span');
      pill.className = 'pill ' + (device.online ? 'online' : '');
      pill.textContent = device.online ? 'online' : 'offline';
      statusTd.appendChild(pill);
      tr.appendChild(statusTd);
      tr.appendChild(cell(device.channels.join(', ')));
      tr.appendChild(cell(fmt(device.lastSeenAt)));
      var actions = document.createElement('td');
      var button = document.createElement('button');
      button.type = 'button';
      button.className = 'danger';
      button.textContent = 'Revoca';
      button.addEventListener('click', function () { revokeDevice(device.id, device.callsign); });
      actions.appendChild(button);
      tr.appendChild(actions);
      devices.appendChild(tr);
    });
    $('devicesEmpty').hidden = data.devices.length > 0;

    var sosList = $('sosList');
    sosList.innerHTML = '';
    data.activeSos.forEach(function (event) {
      var item = document.createElement('div');
      item.className = 'sos-item';
      var info = document.createElement('div');
      var title = document.createElement('strong');
      title.textContent = 'SOS · ' + event.callsign;
      var meta = document.createElement('div');
      meta.className = 'meta';
      meta.textContent = fmt(event.createdAt) +
        (event.lat != null ? ' · ' + event.lat.toFixed(5) + ', ' + event.lng.toFixed(5) : ' · posizione non disponibile') +
        ' · ack ' + event.acknowledgedBy.length;
      info.appendChild(title);
      info.appendChild(meta);
      if (event.message) {
        var message = document.createElement('div');
        message.className = 'meta';
        message.textContent = event.message;
        info.appendChild(message);
      }
      var resolve = document.createElement('button');
      resolve.type = 'button';
      resolve.className = 'danger';
      resolve.textContent = 'Chiudi SOS';
      resolve.addEventListener('click', function () { resolveSos(event.id); });
      item.appendChild(info);
      item.appendChild(resolve);
      sosList.appendChild(item);
    });
    $('sosEmpty').hidden = data.activeSos.length > 0;
  }

  async function refresh() {
    var data = await api('/overview');
    showApp();
    renderOverview(data);
  }

  async function revokeDevice(id, callsign) {
    if (!confirm('Revocare ' + callsign + '? Il dispositivo verrà disconnesso.')) { return; }
    try {
      await api('/devices/' + encodeURIComponent(id) + '/revoke', { method: 'POST' });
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

  $('pairForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var callsign = $('callsign').value.trim();
    var role = $('role').value;
    if (!callsign) { return; }
    try {
      var data = await api('/pairing', {
        method: 'POST',
        body: JSON.stringify({ callsign: callsign, role: role })
      });
      lastPairPayload = data.payload;
      $('pairQr').src = data.qrDataUrl;
      $('pairCode').textContent = data.code;
      $('pairExpiry').textContent = 'Scade: ' + fmt(data.expiresAt);
      $('pairResult').hidden = false;
      $('callsign').value = '';
    } catch (error) { alert(error.message); }
  });

  $('copyPayload').addEventListener('click', async function () {
    if (!lastPairPayload) { return; }
    try {
      await navigator.clipboard.writeText(lastPairPayload);
      $('copyPayload').textContent = 'Copiato';
      setTimeout(function () { $('copyPayload').textContent = 'Copia payload'; }, 1500);
    } catch (error) { alert('Copia non disponibile: ' + lastPairPayload); }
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
