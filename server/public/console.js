(function () {
  'use strict';

  var TOKEN_KEY = 'tacticalRelayAdminToken';
  var PRIORITY_RANK = { P1: 0, P2: 1, P3: 2 };
  var STATUS_LABEL = {
    '10-8': '10-8',
    '10-6': '10-6',
    '10-7': '10-7',
    'code-3': 'CODE-3',
    'code-4': 'CODE-4'
  };
  var INCIDENT_STATUS = {
    new: 'NUOVA',
    assigned: 'ASSEGNATA',
    enroute: 'IN ROUTE',
    onscene: 'SUL POSTO',
    closed: 'CHIUSA'
  };
  var CATEGORY_LABEL = {
    medical: 'MEDICO',
    fire: 'INCENDIO',
    security: 'SICUREZZA',
    traffic: 'TRAFFICO',
    other: 'ALTRO'
  };
  var ROLE_LABEL = {
    operator: 'OPERATORE',
    commander: 'COMANDANTE',
    dispatcher: 'DISPATCHER'
  };
  var STATUS_COLOR = {
    '10-8': '#86ffae',
    '10-6': '#ffb454',
    '10-7': '#4f6657',
    'code-3': '#ff5a5a',
    'code-4': '#65c7ff'
  };

  var state = {
    token: localStorage.getItem(TOKEN_KEY) || '',
    overview: null,
    ws: null,
    wsReady: false,
    reconnectTimer: null,
    reconnectDelay: 2000,
    pingTimer: null,
    clockTimer: null,
    refreshTimer: null,
    manualLogout: false,
    deviceId: null,
    consoleDeviceId: null,
    server: null,
    members: new Map(),
    incidents: new Map(),
    sos: new Map(),
    section: 'ops',
    selectedIncident: null,
    selectedUnit: null,
    contact: null,
    chats: new Map(),
    unread: new Map(),
    broadcasts: [],
    broadcastUnread: 0,
    showClosed: false,
    noteDraft: '',
    pairOperator: null,
    editing: null,
    mapHits: [],
    mapZoom: 1,
    pendingCreate: false,
    incomingPtt: null,
    outgoingPtt: false,
    audio: {
      ctx: null,
      stream: null,
      source: null,
      processor: null,
      ptt: false,
      want: false,
      starting: false,
      peer: null,
      seq: 0,
      buffer: new Int16Array(0),
      playAt: 0,
      stopTimer: null,
      sources: new Set(),
      hinted: false
    }
  };

  // ---------------------------------------------------------------------------
  // Utility
  // ---------------------------------------------------------------------------

  function $(id) {
    return document.getElementById(id);
  }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) {
      node.className = className;
    }
    if (text !== undefined && text !== null) {
      node.textContent = text;
    }
    return node;
  }

  function clear(node) {
    while (node.firstChild) {
      node.removeChild(node.firstChild);
    }
  }

  function fmtTime(iso) {
    if (!iso) {
      return '—';
    }
    var date = new Date(iso);
    if (Number.isNaN(date.getTime())) {
      return '—';
    }
    return date.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' });
  }

  function fmtDateTime(iso) {
    if (!iso) {
      return '—';
    }
    var date = new Date(iso);
    if (Number.isNaN(date.getTime())) {
      return '—';
    }
    return date.toLocaleString('it-IT', {
      day: '2-digit',
      month: '2-digit',
      hour: '2-digit',
      minute: '2-digit'
    });
  }

  function ago(iso) {
    if (!iso) {
      return 'mai';
    }
    var time = new Date(iso).getTime();
    if (!Number.isFinite(time)) {
      return 'mai';
    }
    var delta = Math.max(0, Date.now() - time);
    if (delta < 60000) {
      return 'ora';
    }
    if (delta < 3600000) {
      return Math.floor(delta / 60000) + ' min';
    }
    if (delta < 86400000) {
      return Math.floor(delta / 3600000) + ' h';
    }
    return Math.floor(delta / 86400000) + ' g';
  }

  function humanError(code) {
    var map = {
      unauthorized: 'Token non valido o sessione scaduta.',
      bad_request: 'Dati non validi.',
      not_found: 'Elemento non trovato.',
      callsign_taken: 'Nominativo già in uso.',
      console_station: 'La postazione CENTRALE è di sistema e non si può modificare.',
      channel_name_taken: 'Canale già esistente.',
      too_many_attempts: 'Troppi tentativi. Riprova tra poco.',
      offline: 'Operatore non in linea.',
      busy: 'Operatore già in trasmissione.',
      forbidden: 'Operazione non consentita dal ruolo.',
      qr_failed: 'Generazione del QR non riuscita.',
      rate_limited: 'Troppi messaggi. Attendi un momento.',
      internal: 'Errore interno del relay.'
    };
    if (!code || code === 'Failed to fetch' || code === 'NetworkError' || code === 'Load failed') {
      return 'Relay non raggiungibile.';
    }
    return map[code] || code;
  }

  var toastTimer = null;
  function toast(message, kind) {
    var node = $('toast');
    node.textContent = message;
    node.className = 'toast' + (kind ? ' ' + kind : '');
    node.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      node.hidden = true;
    }, 4200);
  }

  function roleLabel(role) {
    return ROLE_LABEL[role] || 'OPERATORE';
  }

  function deviceCountLabel(count) {
    return Number(count) === 1 ? '1 DISPOSITIVO' : count + ' DISPOSITIVI';
  }

  function channelLabel(id) {
    var channels = (state.overview && state.overview.channels) || [];
    for (var i = 0; i < channels.length; i += 1) {
      if (channels[i].id === id) {
        return channels[i].name;
      }
    }
    return id;
  }

  function priorityColor(priority) {
    return priority === 'P1' ? '#ff5a5a' : priority === 'P2' ? '#ffb454' : '#3f9460';
  }

  function categoryLabel(category) {
    return CATEGORY_LABEL[category] || 'ALTRO';
  }

  function isConsole(id) {
    return id === state.deviceId || id === state.consoleDeviceId;
  }

  function units() {
    var list = [];
    state.members.forEach(function (member) {
      if (!isConsole(member.deviceId)) {
        list.push(member);
      }
    });
    list.sort(function (a, b) {
      if (a.online !== b.online) {
        return a.online ? -1 : 1;
      }
      return String(a.callsign).localeCompare(String(b.callsign));
    });
    return list;
  }

  function openIncidents() {
    var list = [];
    state.incidents.forEach(function (incident) {
      if (incident.status !== 'closed') {
        list.push(incident);
      }
    });
    list.sort(function (a, b) {
      var pa = PRIORITY_RANK[a.priority] == null ? 9 : PRIORITY_RANK[a.priority];
      var pb = PRIORITY_RANK[b.priority] == null ? 9 : PRIORITY_RANK[b.priority];
      if (pa !== pb) {
        return pa - pb;
      }
      return String(b.updatedAt).localeCompare(String(a.updatedAt));
    });
    return list;
  }

  function memberOf(deviceId) {
    return state.members.get(deviceId) || null;
  }

  function incidentFor(deviceId) {
    var found = null;
    state.incidents.forEach(function (incident) {
      if (incident.status !== 'closed' && incident.assignedDeviceIds && incident.assignedDeviceIds.indexOf(deviceId) >= 0) {
        if (!found || (PRIORITY_RANK[incident.priority] || 9) < (PRIORITY_RANK[found.priority] || 9)) {
          found = incident;
        }
      }
    });
    return found;
  }

  function assignedCallsigns(incident) {
    return (incident.assignedDeviceIds || []).map(function (id) {
      var member = memberOf(id);
      return member ? member.callsign : id.slice(0, 8);
    });
  }

  function callSign(id) {
    var member = memberOf(id);
    return member ? member.callsign : 'CENTRALE';
  }

  function pushUnique(list, id) {
    if (list.indexOf(id) < 0) {
      list.push(id);
    }
  }

  function upsertMember(member) {
    if (!member || !member.deviceId) {
      return;
    }
    var current = state.members.get(member.deviceId) || {};
    var merged = {};
    var key;
    for (key in current) {
      if (Object.prototype.hasOwnProperty.call(current, key)) {
        merged[key] = current[key];
      }
    }
    for (key in member) {
      if (Object.prototype.hasOwnProperty.call(member, key)) {
        merged[key] = member[key];
      }
    }
    state.members.set(member.deviceId, merged);
  }

  function upsertIncident(incident) {
    if (!incident || !incident.id) {
      return;
    }
    state.incidents.set(incident.id, incident);
  }

  function removeMember(deviceId) {
    if (!deviceId || deviceId === state.deviceId || deviceId === state.consoleDeviceId) {
      return;
    }
    state.members.delete(deviceId);
    state.chats.delete(deviceId);
    state.unread.delete(deviceId);
    if (state.selectedUnit === deviceId) {
      state.selectedUnit = null;
    }
    if (state.contact === deviceId) {
      state.contact = null;
    }
    if (state.incomingPtt && state.incomingPtt.peer === deviceId) {
      clearIncomingPtt();
    }
    renderHeader();
    renderUnits();
    renderContacts();
    renderDetail();
    drawMap();
    if (state.section === 'config') {
      refreshOverview(true).catch(function () {});
    }
  }

  function isConsoleOperator(operator) {
    return (operator.devices || []).some(function (device) {
      return device.id === state.consoleDeviceId || device.id === state.deviceId;
    });
  }

  // ---------------------------------------------------------------------------
  // API + login
  // ---------------------------------------------------------------------------

  async function api(path, options) {
    var opts = options || {};
    var headers = { 'x-admin-token': state.token };
    if (opts.body) {
      headers['content-type'] = 'application/json';
    }
    var response = await fetch('/api/admin' + path, {
      method: opts.method || 'GET',
      headers: headers,
      body: opts.body || undefined
    });
    if (response.status === 401) {
      logout('Token non valido o sessione scaduta.');
      throw new Error('unauthorized');
    }
    if (!response.ok) {
      var payload = null;
      try {
        payload = await response.json();
      } catch (error) {
        payload = null;
      }
      throw new Error(payload && payload.error ? payload.error : 'Errore ' + response.status);
    }
    return response.json();
  }

  function showLogin(message) {
    $('login').hidden = false;
    $('console').hidden = true;
    $('logout').hidden = true;
    $('loginError').textContent = message || '';
    $('incomingCall').hidden = true;
    $('statusDot').className = 'dot';
    $('connLabel').textContent = 'OFFLINE';
  }

  function showConsole() {
    $('login').hidden = true;
    $('console').hidden = false;
    $('logout').hidden = false;
    if (!state.clockTimer) {
      state.clockTimer = setInterval(function () {
        var now = new Date();
        $('clock').textContent = now.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
      }, 1000);
      $('clock').textContent = new Date().toLocaleTimeString('it-IT', {
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit'
      });
    }
    if (!state.refreshTimer) {
      state.refreshTimer = setInterval(function () {
        refreshOverview(true).catch(function () {});
      }, 20000);
    }
  }

  function logout(message) {
    state.manualLogout = true;
    state.audio.want = false;
    if (state.audio.ptt || state.outgoingPtt) {
      endPtt();
    } else {
      abortPtt();
    }
    stopAudio();
    state.token = '';
    localStorage.removeItem(TOKEN_KEY);
    if (state.ws) {
      try {
        state.ws.close();
      } catch (error) {
        /* ignore */
      }
      state.ws = null;
    }
    state.wsReady = false;
    clearTimeout(state.reconnectTimer);
    clearInterval(state.refreshTimer);
    clearInterval(state.pingTimer);
    clearInterval(state.clockTimer);
    state.refreshTimer = null;
    state.pingTimer = null;
    state.clockTimer = null;
    state.overview = null;
    state.server = null;
    state.deviceId = null;
    state.consoleDeviceId = null;
    state.members.clear();
    state.incidents.clear();
    state.sos.clear();
    state.chats.clear();
    state.unread.clear();
    state.broadcasts = [];
    state.broadcastUnread = 0;
    state.section = 'ops';
    state.selectedIncident = null;
    state.selectedUnit = null;
    state.contact = null;
    state.showClosed = false;
    state.noteDraft = '';
    state.pairOperator = null;
    state.editing = null;
    state.incomingPtt = null;
    state.outgoingPtt = false;
    state.pendingCreate = false;
    state.mapZoom = 1;
    state.audio.hinted = false;
    $('incomingCall').hidden = true;
    $('toast').hidden = true;
    clearTimeout(toastTimer);
    $('operatorForm').reset();
    $('channelForm').reset();
    $('incidentForm').reset();
    $('editForm').reset();
    $('messageInput').value = '';
    $('pairDeviceName').value = '';
    $('pairResult').hidden = true;
    $('pairResult').removeAttribute('data-payload');
    $('pairQr').removeAttribute('src');
    $('pairCode').textContent = '--------';
    $('pairError').textContent = '';
    $('incidentError').textContent = '';
    $('editError').textContent = '';
    $('broadcastContact').classList.remove('selected');
    $('toggleClosed').classList.remove('selected');
    document.querySelectorAll('.modal').forEach(function (modal) {
      modal.hidden = true;
    });
    document.querySelectorAll('.tab').forEach(function (tab) {
      tab.classList.toggle('active', tab.getAttribute('data-tab') === 'ops');
    });
    document.querySelectorAll('.tab-panel').forEach(function (panel) {
      panel.hidden = panel.id !== 'tab-ops';
    });
    showLogin(message || '');
    var input = $('tokenInput');
    if (input) {
      input.value = '';
    }
  }

  async function login() {
    var candidate = $('tokenInput').value.trim();
    if (!candidate) {
      $('loginError').textContent = 'Inserisci il token.';
      return;
    }
    state.token = candidate;
    state.manualLogout = false;
    $('loginError').textContent = '';
    try {
      var data = await api('/overview');
      state.overview = data;
      state.server = data.server;
      applyOverview(data);
      localStorage.setItem(TOKEN_KEY, candidate);
      $('tokenInput').value = '';
      showConsole();
      renderAll();
      connectWs();
    } catch (error) {
      state.token = '';
      showLogin(humanError(error.message));
    }
  }

  function applyOverview(data) {
    if (!data) {
      return;
    }
    state.server = data.server || state.server;
    state.consoleDeviceId = data.consoleDeviceId || state.consoleDeviceId;
    if (!state.wsReady) {
      if (Array.isArray(data.members)) {
        state.members.clear();
        data.members.forEach(upsertMember);
      }
      if (Array.isArray(data.incidents)) {
        state.incidents.clear();
        data.incidents.forEach(upsertIncident);
      }
      if (Array.isArray(data.activeSos)) {
        state.sos.clear();
        data.activeSos.forEach(function (event) {
          state.sos.set(event.id, event);
        });
      }
    }
  }

  async function refreshOverview(silent) {
    if (!state.token) {
      return;
    }
    try {
      var data = await api('/overview');
      state.overview = data;
      applyOverview(data);
      if (state.section === 'config') {
        renderConfig();
      }
      if (!state.wsReady) {
        renderAll();
      } else {
        renderHeader();
      }
      if (!silent) {
        toast('Configurazione aggiornata.');
      }
    } catch (error) {
      if (error.message !== 'unauthorized' && !silent) {
        toast(humanError(error.message), 'error');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // WebSocket
  // ---------------------------------------------------------------------------

  function connectWs() {
    if (!state.token || state.manualLogout) {
      return;
    }
    clearTimeout(state.reconnectTimer);
    setConnection('wait', 'CONNESSIONE');
    if (state.ws) {
      try {
        state.ws.close();
      } catch (error) {
        /* ignore */
      }
      state.ws = null;
    }
    api('/console-ticket', { method: 'POST' })
      .then(function (data) {
        if (state.manualLogout || !state.token) {
          return;
        }
        if (!data || !data.ticket) {
          throw new Error('Ticket console assente.');
        }
        if (data.deviceId) {
          state.deviceId = data.deviceId;
        }
        var scheme = location.protocol === 'https:' ? 'wss:' : 'ws:';
        var socket = new WebSocket(scheme + '//' + location.host + '/ws');
        state.ws = socket;
        socket.onopen = function () {
          socket.send(JSON.stringify({ type: 'console_auth', ticket: data.ticket }));
        };
        socket.onmessage = function (event) {
          if (state.ws !== socket) {
            return;
          }
          var message = null;
          try {
            message = JSON.parse(event.data);
          } catch (error) {
            return;
          }
          if (message && typeof message.type === 'string') {
            handleEvent(message);
          }
        };
        socket.onerror = function () {
          /* onclose follows */
        };
        socket.onclose = function () {
          if (state.ws !== socket) {
            return;
          }
          state.ws = null;
          state.wsReady = false;
          clearInterval(state.pingTimer);
          state.pingTimer = null;
          state.audio.want = false;
          state.audio.starting = false;
          if (state.audio.ptt || state.outgoingPtt) {
            abortPtt();
          }
          if (state.incomingPtt) {
            clearIncomingPtt();
          }
          stopAudio();
          state.pendingCreate = false;
          setConnection('off', 'OFFLINE');
          renderAll();
          scheduleReconnect();
        };
        if (state.pingTimer) {
          clearInterval(state.pingTimer);
        }
        state.pingTimer = setInterval(function () {
          if (state.ws && state.ws.readyState === WebSocket.OPEN) {
            state.ws.send(JSON.stringify({ type: 'ping', at: Date.now() }));
          }
        }, 25000);
      })
      .catch(function (error) {
        if (error.message === 'unauthorized' || state.manualLogout) {
          return;
        }
        setConnection('off', 'OFFLINE');
        scheduleReconnect();
      });
  }

  function scheduleReconnect() {
    if (state.manualLogout || !state.token) {
      return;
    }
    clearTimeout(state.reconnectTimer);
    var delay = state.reconnectDelay;
    state.reconnectDelay = Math.min(12000, Math.round(state.reconnectDelay * 1.5));
    state.reconnectTimer = setTimeout(connectWs, delay);
  }

  function setConnection(mode, label) {
    var dot = $('statusDot');
    dot.className = 'dot' + (mode === 'on' ? ' on' : mode === 'wait' ? ' wait' : '');
    $('connLabel').textContent = label;
  }

  function wsSend(payload) {
    if (!state.ws || state.ws.readyState !== WebSocket.OPEN || !state.wsReady) {
      toast('Relay non connesso. Riprova tra poco.', 'error');
      return false;
    }
    try {
      state.ws.send(JSON.stringify(payload));
      return true;
    } catch (error) {
      toast('Invio non riuscito.', 'error');
      return false;
    }
  }

  function handleEvent(message) {
    if (state.manualLogout) {
      return;
    }
    switch (message.type) {
      case 'auth_ok':
        handleAuthOk(message);
        break;
      case 'presence':
        upsertMember(message.member);
        renderHeader();
        renderUnits();
        renderContacts();
        if (state.selectedUnit) {
          renderDetail();
        }
        break;
      case 'presence_removed':
        removeMember(message.deviceId);
        break;
      case 'location':
        var located = memberOf(message.deviceId);
        if (located) {
          located.location = { lat: message.lat, lng: message.lng, accuracy: message.accuracy, at: message.at };
          located.battery = message.battery != null ? message.battery : located.battery;
          located.lastSeenAt = message.at || located.lastSeenAt;
        }
        drawMap();
        renderUnits();
        if (state.selectedUnit) {
          renderDetail();
        }
        break;
      case 'status':
        var statusMember = memberOf(message.deviceId);
        if (statusMember) {
          statusMember.status = message.status;
          statusMember.lastSeenAt = message.at || statusMember.lastSeenAt;
        }
        renderUnits();
        renderContacts();
        drawMap();
        if (state.selectedUnit) {
          renderDetail();
        }
        break;
      case 'incident_created':
        upsertIncident(message.incident);
        if (state.pendingCreate) {
          state.pendingCreate = false;
          state.selectedIncident = message.incident.id;
          state.selectedUnit = null;
          state.noteDraft = '';
        } else if (message.incident.status !== 'closed') {
          toast('Nuova chiamata ' + message.incident.id + ' · ' + message.incident.title, 'warn');
        }
        renderHeader();
        renderQueue();
        renderUnits();
        renderDetail();
        drawMap();
        break;
      case 'incident_updated':
        upsertIncident(message.incident);
        renderHeader();
        renderQueue();
        renderUnits();
        if (state.selectedIncident === message.incident.id || state.selectedUnit) {
          renderDetail();
        }
        drawMap();
        break;
      case 'dispatch_broadcast':
        addBroadcast(message);
        break;
      case 'direct_message':
        receiveDirect(message);
        break;
      case 'direct_history':
        receiveHistory(message);
        break;
      case 'direct_ptt_start':
        handlePttStart(message);
        break;
      case 'direct_ptt_end':
        handlePttEnd(message);
        break;
      case 'direct_audio':
        if (message.from && message.from !== state.deviceId && state.incomingPtt && state.incomingPtt.peer === message.from) {
          playPcm(message.envelope && message.envelope.ciphertext);
        }
        break;
      case 'sos':
        if (message.event) {
          state.sos.set(message.event.id, message.event);
          toast('SOS · ' + message.event.callsign, 'error');
          beep('sos');
          renderSos();
          renderHeader();
          drawMap();
        }
        break;
      case 'sos_ack':
        handleSosAck(message);
        break;
      case 'sos_resolved':
        if (message.sosId) {
          state.sos.delete(message.sosId);
          renderSos();
          renderHeader();
        }
        break;
      case 'error':
        if (state.audio.ptt || state.audio.starting || state.outgoingPtt) {
          abortPtt();
        }
        state.pendingCreate = false;
        toast(message.message || humanError(message.code), 'error');
        break;
      default:
        break;
    }
  }

  function handleAuthOk(message) {
    state.wsReady = true;
    state.reconnectDelay = 2000;
    setConnection('on', 'ONLINE');
    if (message.device) {
      state.deviceId = message.device.id;
    }
    state.server = Object.assign({}, state.server || {}, message.server || {});
    state.members.clear();
    (message.members || []).forEach(upsertMember);
    state.incidents.clear();
    (message.incidents || []).forEach(upsertIncident);
    state.sos.clear();
    (message.activeSos || []).forEach(function (event) {
      state.sos.set(event.id, event);
    });
    renderAll();
    if (state.contact && state.contact !== 'broadcast') {
      requestHistory(state.contact);
    }
    refreshOverview(true).catch(function () {});
  }

  function addBroadcast(message) {
    var text = (message.text || '').trim();
    if (!text) {
      return;
    }
    var item = {
      id: 'b-' + Date.now() + '-' + Math.random().toString(36).slice(2, 6),
      text: text,
      fromCallsign: message.fromCallsign || 'CENTRALE',
      at: message.at || new Date().toISOString(),
      mine: message.fromDeviceId === state.deviceId
    };
    state.broadcasts.push(item);
    if (state.broadcasts.length > 300) {
      state.broadcasts.splice(0, state.broadcasts.length - 300);
    }
    if (!item.mine && state.contact !== 'broadcast') {
      state.broadcastUnread += 1;
      toast('BROADCAST · ' + item.fromCallsign + ': ' + text);
    }
    if (state.contact === 'broadcast') {
      state.broadcastUnread = 0;
    }
    renderThreadHead();
    renderThreadMessages();
    renderContacts();
    renderHeader();
  }

  // ---------------------------------------------------------------------------
  // Diretti: chat e PTT
  // ---------------------------------------------------------------------------

  function decodeEnvelope(envelope) {
    if (!envelope || envelope.nonce !== 'plain') {
      return { text: 'Messaggio cifrato: la console non ha la chiave.', encrypted: true };
    }
    try {
      var raw = atob(envelope.ciphertext);
      var bytes = new Uint8Array(raw.length);
      for (var i = 0; i < raw.length; i += 1) {
        bytes[i] = raw.charCodeAt(i);
      }
      var text = new TextDecoder().decode(bytes);
      try {
        var decoded = JSON.parse(text);
        if (decoded && typeof decoded.text === 'string') {
          text = decoded.text;
        }
      } catch (error) {
        /* payload legacy in chiaro */
      }
      return { text: text, encrypted: false };
    } catch (error) {
      return { text: 'Messaggio non leggibile.', encrypted: true };
    }
  }

  function receiveDirect(message) {
    var stored = message.message;
    if (!stored) {
      return;
    }
    var mine = stored.fromDeviceId === state.deviceId;
    var peer = mine ? stored.toDeviceId : stored.fromDeviceId;
    if (!peer) {
      return;
    }
    var decoded = decodeEnvelope(stored.envelope);
    var entry = {
      id: stored.id,
      peer: peer,
      text: decoded.text,
      encrypted: decoded.encrypted,
      fromCallsign: stored.fromCallsign || callSign(stored.fromDeviceId),
      at: stored.sentAt || new Date().toISOString(),
      mine: mine
    };
    var list = state.chats.get(peer) || [];
    if (list.some(function (item) { return item.id === entry.id; })) {
      return;
    }
    list.push(entry);
    list.sort(function (a, b) { return String(a.at).localeCompare(String(b.at)); });
    if (list.length > 300) {
      list.splice(0, list.length - 300);
    }
    state.chats.set(peer, list);
    if (!mine && state.contact !== peer) {
      state.unread.set(peer, (state.unread.get(peer) || 0) + 1);
      toast(callSign(peer) + ' · ' + entry.text);
      beep('message');
    }
    if (state.contact === peer) {
      state.unread.delete(peer);
    }
    renderContacts();
    renderHeader();
    if (state.contact === peer) {
      renderThreadMessages();
    }
  }

  function receiveHistory(message) {
    var peer = message.peerId || message.toDeviceId;
    if (!peer) {
      return;
    }
    var incoming = (message.messages || []).map(function (stored) {
      var decoded = decodeEnvelope(stored.envelope);
      return {
        id: stored.id,
        peer: peer,
        text: decoded.text,
        encrypted: decoded.encrypted,
        fromCallsign: stored.fromCallsign || callSign(stored.fromDeviceId),
        at: stored.sentAt || new Date().toISOString(),
        mine: stored.fromDeviceId === state.deviceId
      };
    });
    var list = state.chats.get(peer) || [];
    var known = new Set(list.map(function (item) { return item.id; }));
    incoming.forEach(function (item) {
      if (!known.has(item.id)) {
        list.push(item);
        known.add(item.id);
      }
    });
    list.sort(function (a, b) { return String(a.at).localeCompare(String(b.at)); });
    state.chats.set(peer, list);
    if (state.contact === peer) {
      renderThreadMessages();
    }
  }

  function requestHistory(peer) {
    if (!peer || peer === 'broadcast' || !state.wsReady) {
      return;
    }
    wsSend({ type: 'direct_history', toDeviceId: peer, limit: 100 });
  }

  function sendDirect(peer, text) {
    var clean = String(text || '').trim();
    if (!clean) {
      return false;
    }
    if (clean.length > 500) {
      toast('Massimo 500 caratteri.', 'warn');
      return false;
    }
    var payload = JSON.stringify({ text: clean, at: new Date().toISOString() });
    var bytes = new TextEncoder().encode(payload);
    var binary = '';
    for (var i = 0; i < bytes.length; i += 1) {
      binary += String.fromCharCode(bytes[i]);
    }
    return wsSend({
      type: 'direct_message',
      toDeviceId: peer,
      envelope: { nonce: 'plain', ciphertext: btoa(binary) }
    });
  }

  function sendBroadcast(text) {
    var clean = String(text || '').trim();
    if (clean.length < 2) {
      toast('Scrivi almeno due caratteri.', 'warn');
      return false;
    }
    if (clean.length > 240) {
      toast('Massimo 240 caratteri per il broadcast.', 'warn');
      return false;
    }
    return wsSend({ type: 'dispatch_broadcast', text: clean });
  }

  function clearIncomingPtt() {
    state.incomingPtt = null;
    $('incomingCall').hidden = true;
    updatePttUi();
  }

  function handlePttStart(message) {
    if (!message.fromDeviceId) {
      return;
    }
    if (message.fromDeviceId === state.deviceId) {
      state.outgoingPtt = true;
      updatePttUi();
      return;
    }
    if (message.toDeviceId !== state.deviceId) {
      return;
    }
    state.incomingPtt = {
      peer: message.fromDeviceId,
      callsign: message.callsign || callSign(message.fromDeviceId)
    };
    var banner = $('incomingCall');
    banner.textContent = 'IN RICEZIONE · ' + state.incomingPtt.callsign;
    banner.hidden = false;
    var ctx = ensureAudioContext();
    if (ctx && ctx.state === 'suspended' && !state.audio.hinted) {
      state.audio.hinted = true;
      toast('Tocca la console per attivare l\'audio in ingresso.', 'warn');
    }
    beep('rx');
    updatePttUi();
    if (state.contact === message.fromDeviceId) {
      renderThreadHead();
    }
  }

  function handlePttEnd(message) {
    if (!message.fromDeviceId) {
      return;
    }
    if (message.fromDeviceId === state.deviceId) {
      abortPtt();
      return;
    }
    if (state.incomingPtt && state.incomingPtt.peer === message.fromDeviceId) {
      clearIncomingPtt();
      if (state.contact === message.fromDeviceId) {
        renderThreadHead();
      }
    }
  }

  function ensureAudioContext() {
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) {
      return null;
    }
    if (!state.audio.ctx) {
      state.audio.ctx = new Ctx();
    }
    if (state.audio.ctx.state === 'suspended') {
      state.audio.ctx.resume().catch(function () {});
    }
    return state.audio.ctx;
  }

  async function ensureAudio() {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error('Microfono non disponibile. Apri la console in HTTPS.');
    }
    if (!ensureAudioContext()) {
      throw new Error('Audio non supportato dal browser.');
    }
    if (state.audio.ctx.state === 'suspended') {
      await state.audio.ctx.resume();
    }
    if (!state.audio.stream) {
      var stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1 }
      });
      if (state.manualLogout || !state.token || !state.wsReady) {
        stream.getTracks().forEach(function (track) { track.stop(); });
        throw new Error('Relay non connesso.');
      }
      state.audio.stream = stream;
      state.audio.source = state.audio.ctx.createMediaStreamSource(stream);
      var processor = state.audio.ctx.createScriptProcessor(1024, 1, 1);
      processor.onaudioprocess = onMicFrame;
      state.audio.source.connect(processor);
      processor.connect(state.audio.ctx.destination);
      state.audio.processor = processor;
    }
  }

  function onMicFrame(event) {
    var audio = state.audio;
    if (!audio.ptt || !audio.ctx) {
      return;
    }
    var input = event.inputBuffer.getChannelData(0);
    var ratio = audio.ctx.sampleRate / 16000;
    var length = Math.max(1, Math.floor(input.length / ratio));
    var pcm = new Int16Array(length);
    for (var i = 0; i < length; i += 1) {
      var position = i * ratio;
      var index = Math.floor(position);
      var fraction = position - index;
      var first = input[index] || 0;
      var second = input[index + 1] == null ? first : input[index + 1];
      var sample = first + (second - first) * fraction;
      sample = Math.max(-1, Math.min(1, sample));
      pcm[i] = sample < 0 ? sample * 32768 : sample * 32767;
    }
    appendPcm(pcm);
  }

  function appendPcm(pcm) {
    var audio = state.audio;
    var combined = new Int16Array(audio.buffer.length + pcm.length);
    combined.set(audio.buffer, 0);
    combined.set(pcm, audio.buffer.length);
    var offset = 0;
    var frameSamples = 640; // 40 ms a 16 kHz
    while (combined.length - offset >= frameSamples) {
      var frame = combined.subarray(offset, offset + frameSamples);
      offset += frameSamples;
      if (!sendAudioFrame(frame)) {
        break;
      }
    }
    audio.buffer = combined.slice(offset);
  }

  function sendAudioFrame(frame) {
    var audio = state.audio;
    if (!audio.peer || !state.wsReady) {
      return false;
    }
    var bytes = new Uint8Array(frame.buffer, frame.byteOffset, frame.byteLength);
    var binary = '';
    var chunk = 0x8000;
    for (var i = 0; i < bytes.length; i += chunk) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
    }
    var sent = wsSend({
      type: 'direct_audio',
      toDeviceId: audio.peer,
      seq: audio.seq,
      envelope: { nonce: 'plain', ciphertext: btoa(binary) }
    });
    if (sent) {
      audio.seq = (audio.seq + 1) % 1000000000;
    }
    return sent;
  }

  async function beginPtt() {
    if (state.audio.ptt || state.audio.starting || state.outgoingPtt) {
      return;
    }
    if (state.section !== 'contacts' || !state.contact || state.contact === 'broadcast') {
      toast('Seleziona un\'unità per parlare.', 'warn');
      return;
    }
    var peer = state.contact;
    var member = memberOf(peer);
    if (!member || !member.online) {
      toast('Unità non in linea.', 'warn');
      return;
    }
    if (state.incomingPtt) {
      toast('Canale occupato: ' + state.incomingPtt.callsign + ' sta parlando.', 'warn');
      return;
    }
    state.audio.want = true;
    state.audio.starting = true;
    try {
      await ensureAudio();
    } catch (error) {
      state.audio.starting = false;
      state.audio.want = false;
      if (!state.manualLogout) {
        toast(error.message || 'Microfono non disponibile.', 'error');
      }
      return;
    }
    state.audio.starting = false;
    if (state.manualLogout || !state.audio.want || state.contact !== peer || state.incomingPtt) {
      state.audio.want = false;
      return;
    }
    if (!wsSend({ type: 'direct_ptt_start', toDeviceId: peer })) {
      state.audio.want = false;
      return;
    }
    var audio = state.audio;
    audio.ptt = true;
    audio.peer = peer;
    audio.seq = 0;
    audio.buffer = new Int16Array(0);
    state.outgoingPtt = true;
    updatePttUi();
    clearTimeout(audio.stopTimer);
    audio.stopTimer = setTimeout(function () {
      endPtt();
    }, 60000);
    beep('tx');
  }

  function endPtt() {
    var audio = state.audio;
    audio.want = false;
    if (!audio.ptt && !state.outgoingPtt) {
      return;
    }
    var peer = audio.peer;
    audio.ptt = false;
    audio.peer = null;
    audio.buffer = new Int16Array(0);
    clearTimeout(audio.stopTimer);
    state.outgoingPtt = false;
    if (peer) {
      wsSend({ type: 'direct_ptt_end', toDeviceId: peer });
    }
    updatePttUi();
  }

  function abortPtt() {
    var audio = state.audio;
    audio.ptt = false;
    audio.want = false;
    audio.starting = false;
    audio.peer = null;
    audio.buffer = new Int16Array(0);
    clearTimeout(audio.stopTimer);
    state.outgoingPtt = false;
    updatePttUi();
  }

  function stopPlayback() {
    var audio = state.audio;
    audio.sources.forEach(function (source) {
      try {
        source.stop();
      } catch (error) {
        /* già fermo */
      }
    });
    audio.sources.clear();
    audio.playAt = 0;
  }

  function stopAudio() {
    stopPlayback();
    var audio = state.audio;
    if (audio.processor) {
      audio.processor.onaudioprocess = null;
      try {
        audio.processor.disconnect();
      } catch (error) {
        /* ignore */
      }
      audio.processor = null;
    }
    if (audio.source) {
      try {
        audio.source.disconnect();
      } catch (error) {
        /* ignore */
      }
      audio.source = null;
    }
    if (audio.stream) {
      audio.stream.getTracks().forEach(function (track) { track.stop(); });
      audio.stream = null;
    }
  }

  function updatePttUi() {
    var button = $('pttButton');
    var hint = $('pttHint');
    var member = state.contact && state.contact !== 'broadcast' ? memberOf(state.contact) : null;
    var canTalk = Boolean(member && member.online && state.wsReady && state.contact !== 'broadcast');
    button.classList.toggle('live', state.audio.ptt || state.outgoingPtt);
    button.disabled = !canTalk || Boolean(state.incomingPtt);
    if (state.audio.ptt || state.outgoingPtt) {
      button.textContent = 'TRASMISSIONE… RILASCIA PER CHIUDERE';
      hint.textContent = 'Microfono aperto · audio in chiaro';
    } else if (state.incomingPtt) {
      button.textContent = 'IN RICEZIONE…';
      hint.textContent = state.incomingPtt.callsign + ' sta parlando';
    } else {
      button.textContent = 'TIENI PREMUTO PER PARLARE';
      hint.textContent = canTalk ? 'PTT diretto · audio in chiaro' : 'Unità offline';
    }
  }

  function playPcm(base64) {
    if (!base64) {
      return;
    }
    if (!ensureAudioContext()) {
      return;
    }
    try {
      var raw = atob(base64);
      var bytes = new Uint8Array(raw.length);
      for (var i = 0; i < raw.length; i += 1) {
        bytes[i] = raw.charCodeAt(i);
      }
      if (bytes.length < 2) {
        return;
      }
      var samples = new Int16Array(bytes.buffer, bytes.byteOffset, Math.floor(bytes.length / 2));
      if (!samples.length) {
        return;
      }
      var floats = new Float32Array(samples.length);
      for (var j = 0; j < samples.length; j += 1) {
        floats[j] = samples[j] / 32768;
      }
      var ctx = state.audio.ctx;
      var buffer = ctx.createBuffer(1, floats.length, 16000);
      buffer.copyToChannel(floats, 0);
      var source = ctx.createBufferSource();
      source.buffer = buffer;
      source.connect(ctx.destination);
      state.audio.sources.add(source);
      source.onended = function () {
        state.audio.sources.delete(source);
      };
      var startAt = Math.max(ctx.currentTime + 0.03, state.audio.playAt || 0);
      source.start(startAt);
      state.audio.playAt = startAt + buffer.duration;
    } catch (error) {
      /* frame non valido */
    }
  }

  function beep(kind) {
    try {
      var ctx = ensureAudioContext();
      if (!ctx) {
        return;
      }
      var tones = kind === 'sos' ? [880, 660, 880] : kind === 'rx' ? [620] : kind === 'tx' ? [520] : [740];
      tones.forEach(function (freq, index) {
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.value = freq;
        var start = ctx.currentTime + index * 0.12;
        gain.gain.setValueAtTime(0.0001, start);
        gain.gain.exponentialRampToValueAtTime(0.12, start + 0.015);
        gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.09);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(start);
        osc.stop(start + 0.11);
      });
    } catch (error) {
      /* audio non disponibile */
    }
  }

  // ---------------------------------------------------------------------------
  // Rendering: header e schede
  // ---------------------------------------------------------------------------

  function renderAll() {
    renderHeader();
    if (state.section === 'ops') {
      renderSos();
      renderQueue();
      renderUnits();
      renderDetail();
      requestAnimationFrame(drawMap);
    } else if (state.section === 'contacts') {
      renderContacts();
    } else if (state.section === 'config') {
      renderConfig();
    }
  }

  function renderHeader() {
    var server = Object.assign({}, (state.overview && state.overview.server) || {}, state.server || {});
    var name = server.name || 'Tactical Relay';
    $('serverTitle').textContent = name;
    var base = (state.overview && state.overview.server && state.overview.server.publicBaseUrl) || location.origin;
    var tls = server.tls || location.protocol === 'https:';
    $('serverMeta').textContent = base + ' · v' + (server.version || '—') + ' · ' + (tls ? 'TLS attivo' : 'TLS da configurare') +
      ' · push ' + ((state.overview && state.overview.pushEnabled) ? 'attivo' : 'non configurato');
    var open = openIncidents();
    var online = units().filter(function (member) { return member.online; }).length;
    var field = units().filter(function (member) { return incidentFor(member.deviceId); }).length;
    $('kpiOpen').textContent = String(open.length);
    $('kpiUnits').textContent = String(online);
    $('kpiField').textContent = String(field);
    $('kpiSos').textContent = String(state.sos.size);
    var totalUnread = state.broadcastUnread;
    state.unread.forEach(function (count) {
      totalUnread += count;
    });
    var badge = $('contactBadge');
    badge.hidden = totalUnread === 0;
    badge.textContent = String(totalUnread);
    var bbadge = $('broadcastBadge');
    bbadge.hidden = state.broadcastUnread === 0;
    bbadge.textContent = String(state.broadcastUnread);
  }

  function renderSos() {
    var strip = $('sosStrip');
    clear(strip);
    strip.hidden = state.sos.size === 0;
    state.sos.forEach(function (event) {
      var card = el('div', 'sos-card');
      card.appendChild(el('div', 'sos-icon', 'SOS'));
      var body = el('div', 'sos-body');
      body.appendChild(el('strong', null, event.callsign + ' · ' + fmtTime(event.createdAt)));
      var bits = [];
      if (event.message) {
        bits.push(event.message);
      }
      if (event.lat != null && event.lng != null) {
        bits.push(event.lat.toFixed(5) + ', ' + event.lng.toFixed(5));
      } else {
        bits.push('posizione non disponibile');
      }
      bits.push('ACK ' + (event.acknowledgedBy ? event.acknowledgedBy.length : 0));
      body.appendChild(el('div', 'sos-meta', bits.join(' · ')));
      card.appendChild(body);
      var actions = el('div', 'sos-actions');
      if (event.acknowledgedBy && event.acknowledgedBy.indexOf(state.deviceId) < 0) {
        var ack = el('button', 'mini', 'PRENDI IN CARICO');
        ack.type = 'button';
        ack.setAttribute('data-sos-ack', event.id);
        actions.appendChild(ack);
      }
      if (event.lat != null && event.lng != null) {
        var open = el('a', 'mini', 'GOOGLE MAPS');
        open.href = 'https://maps.google.com/?q=' + event.lat + ',' + event.lng;
        open.target = '_blank';
        open.rel = 'noopener';
        open.title = 'Apre Google Maps in una nuova scheda';
        actions.appendChild(open);
      }
      var close = el('button', 'mini danger', 'CHIUDI SOS');
      close.type = 'button';
      close.setAttribute('data-sos-resolve', event.id);
      actions.appendChild(close);
      card.appendChild(actions);
      strip.appendChild(card);
    });
  }

  function renderQueue() {
    var wrap = $('queue');
    clear(wrap);
    var list = openIncidents();
    if (state.showClosed) {
      var closed = [];
      state.incidents.forEach(function (incident) {
        if (incident.status === 'closed') {
          closed.push(incident);
        }
      });
      closed.sort(function (a, b) {
        return String(b.updatedAt).localeCompare(String(a.updatedAt));
      });
      list = list.concat(closed.slice(0, 20));
    }
    $('queueEmpty').hidden = list.length > 0;
    list.forEach(function (incident) {
      var card = el('button', 'call-card' + (state.selectedIncident === incident.id ? ' selected' : '') +
        (incident.status === 'closed' ? ' closed' : ''));
      card.type = 'button';
      card.setAttribute('data-incident', incident.id);
      card.appendChild(el('span', 'prio ' + incident.priority, incident.priority));
      var main = el('span', 'call-main');
      var top = el('span', 'call-top');
      top.appendChild(el('span', 'call-id', incident.id));
      top.appendChild(el('span', 'pill ' + incident.status, INCIDENT_STATUS[incident.status] || incident.status));
      top.appendChild(el('span', 'pill', categoryLabel(incident.category)));
      main.appendChild(top);
      main.appendChild(el('span', 'call-title', incident.title));
      var assigned = assignedCallsigns(incident);
      var meta = incident.locationLabel || (incident.lat != null ? incident.lat.toFixed(4) + ', ' + incident.lng.toFixed(4) : 'luogo non indicato');
      main.appendChild(el('span', 'call-meta', meta + ' · ' + (assigned.length ? assigned.join(' / ') : 'nessuna unità')));
      card.appendChild(main);
      var side = el('span', 'call-side');
      side.appendChild(el('b', null, assigned.length + ' unità'));
      side.appendChild(document.createTextNode(fmtTime(incident.updatedAt)));
      card.appendChild(side);
      wrap.appendChild(card);
    });
  }

  function renderUnits() {
    var wrap = $('unitList');
    clear(wrap);
    var list = units();
    $('unitsCount').textContent = list.filter(function (member) { return member.online; }).length + '/' + list.length;
    $('unitEmpty').hidden = list.length > 0;
    list.forEach(function (member) {
      var row = el('button', 'unit-row' + (state.selectedUnit === member.deviceId ? ' selected' : ''));
      row.type = 'button';
      row.setAttribute('data-unit', member.deviceId);
      var dot = el('span', 'unit-dot' + (member.online ? ' on' : ''));
      row.appendChild(dot);
      var body = el('span', 'unit-body');
      body.appendChild(el('b', null, member.callsign));
      var bits = [member.online ? 'online' : 'offline'];
      if (member.location) {
        bits.push(member.location.lat.toFixed(3) + ', ' + member.location.lng.toFixed(3));
      }
      if (member.battery != null) {
        bits.push(member.battery + '%');
      }
      var inc = incidentFor(member.deviceId);
      if (inc) {
        bits.push(inc.id);
      }
      body.appendChild(el('small', null, bits.join(' · ')));
      row.appendChild(body);
      row.appendChild(el('span', 'unit-status s' + (member.status || '10-7'), STATUS_LABEL[member.status] || '10-7'));
      wrap.appendChild(row);
    });
  }

  function renderDetail() {
    var box = $('detailPanel');
    clear(box);
    var incident = state.selectedIncident ? state.incidents.get(state.selectedIncident) : null;
    if (incident) {
      box.appendChild(buildIncidentDetail(incident));
      return;
    }
    var unit = state.selectedUnit ? memberOf(state.selectedUnit) : null;
    if (unit) {
      box.appendChild(buildUnitDetail(unit));
      return;
    }
    var placeholder = el('div', 'detail-placeholder');
    placeholder.appendChild(el('span', 'eyebrow', 'Nessuna selezione'));
    placeholder.appendChild(el('p', null, 'Apri una chiamata dalla coda o tocca un\'unità sulla mappa. Da qui gestisci assegnazioni, stati e note.'));
    box.appendChild(placeholder);
  }

  function buildIncidentDetail(incident) {
    var wrap = el('div');
    var head = el('div', 'detail-head');
    var headLeft = el('div');
    headLeft.appendChild(el('span', 'detail-id', incident.id + ' · ' + categoryLabel(incident.category)));
    headLeft.appendChild(el('h2', null, incident.title));
    var close = el('button', 'detail-close', '✕');
    close.type = 'button';
    close.title = 'Chiudi dettaglio';
    close.addEventListener('click', function () {
      state.selectedIncident = null;
      state.noteDraft = '';
      renderDetail();
      renderQueue();
      drawMap();
    });
    head.appendChild(headLeft);
    head.appendChild(close);
    wrap.appendChild(head);

    var pills = el('div', 'chips');
    var prio = el('span', 'pill ' + String(incident.priority).toLowerCase(), incident.priority);
    pills.appendChild(prio);
    pills.appendChild(el('span', 'pill ' + incident.status, INCIDENT_STATUS[incident.status] || incident.status));
    pills.appendChild(el('span', 'pill', 'APERTA ' + fmtTime(incident.createdAt)));
    wrap.appendChild(pills);

    var grid = el('div', 'detail-grid');
    var prioLabel = el('label', null, 'Priorità');
    var prioSelect = document.createElement('select');
    ['P1', 'P2', 'P3'].forEach(function (value) {
      var option = document.createElement('option');
      option.value = value;
      option.textContent = value;
      option.selected = value === incident.priority;
      prioSelect.appendChild(option);
    });
    prioSelect.addEventListener('change', function () {
      sendIncidentUpdate(incident.id, { priority: prioSelect.value });
    });
    var statusLabel = el('label', null, 'Stato');
    var statusSelect = document.createElement('select');
    Object.keys(INCIDENT_STATUS).forEach(function (value) {
      var option = document.createElement('option');
      option.value = value;
      option.textContent = INCIDENT_STATUS[value];
      option.selected = value === incident.status;
      statusSelect.appendChild(option);
    });
    statusSelect.addEventListener('change', function () {
      sendIncidentUpdate(incident.id, { status: statusSelect.value });
    });
    var pWrap = el('div');
    pWrap.appendChild(prioLabel);
    pWrap.appendChild(prioSelect);
    var sWrap = el('div');
    sWrap.appendChild(statusLabel);
    sWrap.appendChild(statusSelect);
    grid.appendChild(pWrap);
    grid.appendChild(sWrap);
    wrap.appendChild(grid);

    var loc = el('div', 'detail-loc');
    loc.appendChild(el('b', null, incident.locationLabel || 'Luogo non indicato'));
    if (incident.lat != null && incident.lng != null) {
      loc.appendChild(document.createTextNode(' · ' + incident.lat.toFixed(5) + ', ' + incident.lng.toFixed(5) + ' '));
      var mapLink = document.createElement('a');
      mapLink.href = 'https://maps.google.com/?q=' + incident.lat + ',' + incident.lng;
      mapLink.target = '_blank';
      mapLink.rel = 'noopener';
      mapLink.className = 'map-link';
      mapLink.textContent = 'GOOGLE MAPS';
      mapLink.title = 'Apre Google Maps in una nuova scheda';
      loc.appendChild(mapLink);
    }
    wrap.appendChild(loc);
    if (incident.summary) {
      wrap.appendChild(el('div', 'detail-summary', incident.summary));
    }

    var assignedSection = el('div', 'detail-section');
    assignedSection.appendChild(el('h3', null, 'Unità assegnate'));
    var chips = el('div', 'chips');
    var assigned = incident.assignedDeviceIds || [];
    if (!assigned.length) {
      chips.appendChild(el('span', 'muted', 'Nessuna unità assegnata.'));
    }
    assigned.forEach(function (id) {
      var chip = el('span', 'chip', callSign(id));
      var remove = el('button', null, '✕');
      remove.type = 'button';
      remove.title = 'Rimuovi unità';
      remove.addEventListener('click', function () {
        var next = assigned.filter(function (candidate) { return candidate !== id; });
        wsSend({ type: 'incident_assign', incidentId: incident.id, deviceIds: next });
      });
      chip.appendChild(remove);
      chips.appendChild(chip);
    });
    assignedSection.appendChild(chips);

    var assignList = el('div', 'assign-list');
    var candidates = units();
    if (!candidates.length) {
      assignList.appendChild(el('div', 'empty', 'Nessuna unità disponibile.'));
    }
    candidates.forEach(function (member) {
      var check = el('label', 'assign-row');
      var input = document.createElement('input');
      input.type = 'checkbox';
      input.value = member.deviceId;
      input.checked = assigned.indexOf(member.deviceId) >= 0;
      check.appendChild(input);
      check.appendChild(el('span', null, member.callsign + ' · ' + (member.online ? 'online' : 'offline')));
      check.appendChild(el('small', null, STATUS_LABEL[member.status] || '10-7'));
      assignList.appendChild(check);
    });
    assignedSection.appendChild(assignList);
    var assignButton = el('button', 'mini', 'CONFERMA ASSEGNAZIONE');
    assignButton.type = 'button';
    assignButton.addEventListener('click', function () {
      var chosen = [];
      assignList.querySelectorAll('input:checked').forEach(function (input) {
        chosen.push(input.value);
      });
      wsSend({ type: 'incident_assign', incidentId: incident.id, deviceIds: chosen });
    });
    assignedSection.appendChild(assignButton);
    wrap.appendChild(assignedSection);

    var notesSection = el('div', 'detail-section');
    notesSection.appendChild(el('h3', null, 'Cronologia'));
    var notes = el('div', 'notes');
    var incidentNotes = incident.notes || [];
    if (!incidentNotes.length) {
      notes.appendChild(el('div', 'muted', 'Nessuna nota.'));
    }
    incidentNotes.slice(-20).forEach(function (note) {
      var item = el('div', 'note');
      item.appendChild(el('div', 'note-meta', fmtDateTime(note.at) + ' · ' + note.authorCallsign));
      item.appendChild(el('div', 'note-text', note.text));
      notes.appendChild(item);
    });
    notesSection.appendChild(notes);
    var noteRow = el('div', 'composer-row note-row');
    var noteInput = document.createElement('input');
    noteInput.type = 'text';
    noteInput.maxLength = 500;
    noteInput.placeholder = 'Aggiungi una nota operativa…';
    noteInput.value = state.noteDraft;
    noteInput.addEventListener('input', function () {
      state.noteDraft = noteInput.value;
    });
    var noteButton = el('button', 'mini', 'NOTA');
    noteButton.type = 'button';
    noteButton.addEventListener('click', function () {
      var text = noteInput.value.trim();
      if (!text) {
        return;
      }
      if (wsSend({ type: 'incident_note', incidentId: incident.id, text: text })) {
        state.noteDraft = '';
        noteInput.value = '';
      }
    });
    noteInput.addEventListener('keydown', function (event) {
      if (event.key === 'Enter') {
        event.preventDefault();
        noteButton.click();
      }
    });
    noteRow.appendChild(noteInput);
    noteRow.appendChild(noteButton);
    notesSection.appendChild(noteRow);
    wrap.appendChild(notesSection);

    var actions = el('div', 'detail-actions');
    var coords = el('button', 'mini', 'INVIA COORDINATE');
    coords.type = 'button';
    coords.disabled = incident.lat == null || assigned.length === 0;
    coords.addEventListener('click', function () {
      sendCoordinates(incident);
    });
    actions.appendChild(coords);
    var chat = el('button', 'mini ghost', 'APRI CONTATTI');
    chat.type = 'button';
    chat.addEventListener('click', function () {
      var target = assigned.find(function (id) { return Boolean(memberOf(id)); }) || null;
      if (target) {
        openContact(target);
      } else {
        switchTab('contacts');
      }
    });
    actions.appendChild(chat);
    if (incident.status !== 'closed') {
      var closeCall = el('button', 'mini danger', 'CHIUDI CHIAMATA');
      closeCall.type = 'button';
      closeCall.addEventListener('click', function () {
        if (window.confirm('Chiudere la chiamata ' + incident.id + '?')) {
          sendIncidentUpdate(incident.id, { status: 'closed' });
        }
      });
      actions.appendChild(closeCall);
    }
    wrap.appendChild(actions);
    return wrap;
  }

  function buildUnitDetail(member) {
    var wrap = el('div');
    var head = el('div', 'detail-head');
    var left = el('div');
    left.appendChild(el('span', 'detail-id', 'UNITÀ · ' + roleLabel(member.role)));
    left.appendChild(el('h2', null, member.callsign));
    var close = el('button', 'detail-close', '✕');
    close.type = 'button';
    close.addEventListener('click', function () {
      state.selectedUnit = null;
      renderDetail();
      renderUnits();
      drawMap();
    });
    head.appendChild(left);
    head.appendChild(close);
    wrap.appendChild(head);

    var pills = el('div', 'chips');
    var onlinePill = el('span', 'pill ' + (member.online ? 'online' : 'offline'), member.online ? 'ONLINE' : 'OFFLINE');
    pills.appendChild(onlinePill);
    pills.appendChild(el('span', 'pill', STATUS_LABEL[member.status] || '10-7'));
    if (member.battery != null) {
      pills.appendChild(el('span', 'pill', 'BATTERIA ' + member.battery + '%'));
    }
    wrap.appendChild(pills);

    var meta = el('div', 'detail-loc');
    meta.appendChild(el('b', null, member.deviceName || 'Dispositivo'));
    meta.appendChild(document.createTextNode(' · ultimo contatto ' + ago(member.lastSeenAt)));
    wrap.appendChild(meta);

    var loc = el('div', 'detail-loc');
    if (member.location) {
      loc.appendChild(el('b', null, 'Posizione'));
      loc.appendChild(document.createTextNode(' ' + member.location.lat.toFixed(5) + ', ' + member.location.lng.toFixed(5) + ' · ' + ago(member.location.at) + ' '));
      var link = document.createElement('a');
      link.href = 'https://maps.google.com/?q=' + member.location.lat + ',' + member.location.lng;
      link.target = '_blank';
      link.rel = 'noopener';
      link.className = 'map-link';
      link.textContent = 'GOOGLE MAPS';
      link.title = 'Apre Google Maps in una nuova scheda';
      loc.appendChild(link);
    } else {
      loc.textContent = 'Posizione non disponibile.';
    }
    wrap.appendChild(loc);

    var section = el('div', 'detail-section');
    section.appendChild(el('h3', null, 'Chiamate aperte'));
    var open = [];
    state.incidents.forEach(function (incident) {
      if (incident.status !== 'closed' && incident.assignedDeviceIds && incident.assignedDeviceIds.indexOf(member.deviceId) >= 0) {
        open.push(incident);
      }
    });
    if (!open.length) {
      section.appendChild(el('div', 'muted', 'Nessuna chiamata assegnata.'));
    }
    open.forEach(function (incident) {
      var chip = el('span', 'chip clickable', incident.id + ' · ' + incident.title);
      chip.addEventListener('click', function () {
        selectIncident(incident.id);
      });
      section.appendChild(chip);
      section.appendChild(document.createElement('br'));
    });
    wrap.appendChild(section);

    var actions = el('div', 'detail-actions');
    var chat = el('button', 'primary mini', 'CHAT DIRETTA');
    chat.type = 'button';
    chat.addEventListener('click', function () {
      openContact(member.deviceId);
    });
    actions.appendChild(chat);
    var call = el('button', 'mini ghost', 'ASSEGNA A CHIAMATA');
    call.type = 'button';
    call.addEventListener('click', function () {
      var selected = state.selectedIncident ? state.incidents.get(state.selectedIncident) : null;
      var current = selected && selected.status !== 'closed' ? selected : openIncidents()[0];
      if (!current) {
        toast('Nessuna chiamata aperta.', 'warn');
        return;
      }
      var ids = (current.assignedDeviceIds || []).slice();
      pushUnique(ids, member.deviceId);
      wsSend({ type: 'incident_assign', incidentId: current.id, deviceIds: ids });
      toast(member.callsign + ' assegnata a ' + current.id);
    });
    actions.appendChild(call);
    wrap.appendChild(actions);
    return wrap;
  }

  function sendIncidentUpdate(id, patch) {
    var payload = { type: 'incident_update', incidentId: id };
    Object.keys(patch).forEach(function (key) {
      payload[key] = patch[key];
    });
    wsSend(payload);
  }

  function sendCoordinates(incident) {
    var assigned = incident.assignedDeviceIds || [];
    if (!assigned.length || incident.lat == null || incident.lng == null) {
      toast('Servono coordinate e almeno un\'unità assegnata.', 'warn');
      return;
    }
    var text = 'CHIAMATA ' + incident.id + ' · ' + incident.title + '\n' +
      (incident.locationLabel || 'Luogo indicato') + '\n' +
      'https://maps.google.com/?q=' + incident.lat + ',' + incident.lng;
    var delivered = 0;
    assigned.forEach(function (deviceId) {
      if (sendDirect(deviceId, text)) {
        delivered += 1;
      }
    });
    if (delivered) {
      toast('Coordinate inviate a ' + delivered + ' unità.');
    }
  }

  function selectIncident(id) {
    state.selectedIncident = id;
    state.selectedUnit = null;
    state.noteDraft = '';
    renderQueue();
    renderUnits();
    renderDetail();
    drawMap();
    if (state.section !== 'ops') {
      switchTab('ops');
    }
  }

  function selectUnit(id) {
    state.selectedUnit = id;
    state.selectedIncident = null;
    renderQueue();
    renderUnits();
    renderDetail();
    drawMap();
  }

  function openContact(deviceId) {
    state.contact = deviceId;
    state.unread.delete(deviceId);
    requestHistory(deviceId);
    switchTab('contacts');
    renderContacts();
    var input = $('messageInput');
    if (input) {
      input.focus();
    }
  }

  // ---------------------------------------------------------------------------
  // Mappa
  // ---------------------------------------------------------------------------

  function drawMap() {
    var canvas = $('mapCanvas');
    if (!canvas || state.section !== 'ops') {
      return;
    }
    var rect = canvas.getBoundingClientRect();
    var width = Math.max(1, Math.round(rect.width));
    var height = Math.max(1, Math.round(rect.height));
    var dpr = Math.min(2, window.devicePixelRatio || 1);
    if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
    }
    var ctx = canvas.getContext('2d');
    if (!ctx) {
      return;
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);
    ctx.fillStyle = '#060c08';
    ctx.fillRect(0, 0, width, height);

    var points = [];
    var list = units();
    list.forEach(function (member) {
      if (member.location && Number.isFinite(member.location.lat) && Number.isFinite(member.location.lng)) {
        points.push({ kind: 'unit', id: member.deviceId, lat: member.location.lat, lng: member.location.lng });
      }
    });
    state.incidents.forEach(function (incident) {
      if (incident.status !== 'closed' && Number.isFinite(incident.lat) && Number.isFinite(incident.lng)) {
        points.push({ kind: 'incident', id: incident.id, lat: incident.lat, lng: incident.lng });
      }
    });
    $('mapEmpty').hidden = points.length > 0;

    for (var x = 0; x < width; x += 44) {
      ctx.strokeStyle = 'rgba(134,255,174,0.055)';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(x + 0.5, 0);
      ctx.lineTo(x + 0.5, height);
      ctx.stroke();
    }
    for (var y = 0; y < height; y += 44) {
      ctx.strokeStyle = 'rgba(134,255,174,0.055)';
      ctx.beginPath();
      ctx.moveTo(0, y + 0.5);
      ctx.lineTo(width, y + 0.5);
      ctx.stroke();
    }

    if (!points.length) {
      ctx.strokeStyle = 'rgba(134,255,174,0.15)';
      ctx.beginPath();
      ctx.moveTo(width / 2 - 16, height / 2);
      ctx.lineTo(width / 2 + 16, height / 2);
      ctx.moveTo(width / 2, height / 2 - 16);
      ctx.lineTo(width / 2, height / 2 + 16);
      ctx.stroke();
      state.mapHits = [];
      return;
    }

    var minLat = Infinity;
    var maxLat = -Infinity;
    var minLng = Infinity;
    var maxLng = -Infinity;
    points.forEach(function (point) {
      minLat = Math.min(minLat, point.lat);
      maxLat = Math.max(maxLat, point.lat);
      minLng = Math.min(minLng, point.lng);
      maxLng = Math.max(maxLng, point.lng);
    });
    var latSpan = Math.max(0.004, maxLat - minLat);
    var lngSpan = Math.max(0.004, maxLng - minLng);
    minLat -= latSpan * 0.25;
    maxLat += latSpan * 0.25;
    minLng -= lngSpan * 0.25;
    maxLng += lngSpan * 0.25;
    var centerLat = (minLat + maxLat) / 2;
    var centerLng = (minLng + maxLng) / 2;
    var scale = Math.min(width / (maxLng - minLng), height / (maxLat - minLat)) * 0.84 * state.mapZoom;
    var hits = [];

    ctx.save();
    ctx.strokeStyle = 'rgba(134,255,174,0.07)';
    ctx.strokeRect(0.5, 0.5, width - 1, height - 1);
    ctx.restore();

    var project = function (lat, lng) {
      return {
        x: width / 2 + (lng - centerLng) * scale,
        y: height / 2 - (lat - centerLat) * scale
      };
    };

    var center = project(centerLat, centerLng);
    ctx.strokeStyle = 'rgba(101,199,255,0.18)';
    ctx.beginPath();
    ctx.moveTo(center.x - 7, center.y);
    ctx.lineTo(center.x + 7, center.y);
    ctx.moveTo(center.x, center.y - 7);
    ctx.lineTo(center.x, center.y + 7);
    ctx.stroke();

    ctx.font = '9px ui-monospace, monospace';
    ctx.textBaseline = 'middle';

    state.incidents.forEach(function (incident) {
      if (incident.status === 'closed' || !Number.isFinite(incident.lat) || !Number.isFinite(incident.lng)) {
        return;
      }
      var pos = project(incident.lat, incident.lng);
      var selected = incident.id === state.selectedIncident;
      var size = selected ? 8 : 6;
      ctx.save();
      ctx.translate(pos.x, pos.y);
      ctx.rotate(Math.PI / 4);
      ctx.fillStyle = priorityColor(incident.priority);
      ctx.globalAlpha = 0.9;
      ctx.fillRect(-size, -size, size * 2, size * 2);
      ctx.globalAlpha = 1;
      ctx.strokeStyle = selected ? '#ffffff' : 'rgba(0,0,0,0.6)';
      ctx.lineWidth = selected ? 2 : 1;
      ctx.strokeRect(-size, -size, size * 2, size * 2);
      ctx.restore();
      ctx.fillStyle = priorityColor(incident.priority);
      ctx.fillText(incident.id, pos.x + 11, pos.y - 8);
      hits.push({ kind: 'incident', id: incident.id, x: pos.x, y: pos.y, r: 15 });
    });

    state.members.forEach(function (member) {
      if (isConsole(member.deviceId)) {
        return;
      }
      var pos = member.location ? project(member.location.lat, member.location.lng) : null;
      if (!pos) {
        return;
      }
      var color = STATUS_COLOR[member.status] || '#4f6657';
      var selected = member.deviceId === state.selectedUnit;
      if (member.online) {
        ctx.beginPath();
        ctx.fillStyle = color;
        ctx.globalAlpha = 0.13;
        ctx.arc(pos.x, pos.y, 13, 0, Math.PI * 2);
        ctx.fill();
        ctx.globalAlpha = 1;
      }
      ctx.beginPath();
      ctx.fillStyle = member.online ? color : '#223027';
      ctx.arc(pos.x, pos.y, selected ? 7 : 5, 0, Math.PI * 2);
      ctx.fill();
      ctx.lineWidth = selected ? 2 : 1;
      ctx.strokeStyle = selected ? '#ffffff' : 'rgba(5,10,7,0.85)';
      ctx.stroke();
      ctx.fillStyle = member.online ? '#eaf5ec' : '#839e8b';
      ctx.fillText(member.callsign, pos.x + 10, pos.y - 4);
      var inc = incidentFor(member.deviceId);
      if (inc) {
        ctx.fillStyle = priorityColor(inc.priority);
        ctx.font = '8px ui-monospace, monospace';
        ctx.fillText(inc.id, pos.x + 10, pos.y + 6);
        ctx.font = '9px ui-monospace, monospace';
      }
      hits.push({ kind: 'unit', id: member.deviceId, x: pos.x, y: pos.y, r: 16 });
    });

    ctx.fillStyle = 'rgba(134,255,174,0.55)';
    ctx.font = '9px ui-monospace, monospace';
    ctx.fillText('N', width - 16, 15);
    ctx.fillStyle = 'rgba(131,158,139,0.7)';
    ctx.fillText('ZOOM ' + state.mapZoom.toFixed(1) + '×', 10, height - 12);

    state.mapHits = hits;
  }

  function handleMapClick(event) {
    var canvas = $('mapCanvas');
    var rect = canvas.getBoundingClientRect();
    var x = event.clientX - rect.left;
    var y = event.clientY - rect.top;
    var best = null;
    var bestDistance = 24;
    state.mapHits.forEach(function (hit) {
      var distance = Math.hypot(hit.x - x, hit.y - y);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = hit;
      }
    });
    if (!best) {
      return;
    }
    if (best.kind === 'incident') {
      selectIncident(best.id);
    } else {
      selectUnit(best.id);
    }
  }

  // ---------------------------------------------------------------------------
  // Contatti
  // ---------------------------------------------------------------------------

  function renderContacts() {
    var list = units();
    var wrap = $('contactList');
    clear(wrap);
    $('contactsCount').textContent = list.filter(function (member) { return member.online; }).length + '/' + list.length;
    $('contactEmpty').hidden = list.length > 0;
    list.forEach(function (member) {
      var row = el('button', 'contact-row' + (state.contact === member.deviceId ? ' selected' : ''));
      row.type = 'button';
      row.setAttribute('data-contact', member.deviceId);
      var initials = String(member.callsign || '?').replace(/[^A-Z0-9]/gi, '').slice(0, 2).toUpperCase() || '?';
      var avatar = el('span', 'contact-avatar' + (member.online ? ' online' : ''), initials);
      row.appendChild(avatar);
      var info = el('span', 'contact-info');
      info.appendChild(el('b', null, member.callsign));
      var last = state.chats.get(member.deviceId) || [];
      var preview = last.length ? last[last.length - 1].text : (member.online ? 'in linea' : 'ultimo accesso ' + ago(member.lastSeenAt));
      info.appendChild(el('small', null, preview));
      row.appendChild(info);
      var unread = state.unread.get(member.deviceId) || 0;
      if (unread) {
        row.appendChild(el('span', 'unread', String(unread)));
      } else {
        row.appendChild(el('span', 'unit-dot' + (member.online ? ' on' : '')));
      }
      wrap.appendChild(row);
    });
    var bRow = $('broadcastContact');
    bRow.classList.toggle('selected', state.contact === 'broadcast');
    renderThreadHead();
    renderThreadMessages();
    renderHeader();
    updatePttUi();
  }

  function renderThreadHead() {
    var head = $('threadHead');
    clear(head);
    if (!state.contact) {
      head.appendChild(el('span', 'eyebrow', 'Contatti'));
      head.appendChild(el('h2', null, 'Seleziona un\'unità'));
      return;
    }
    if (state.contact === 'broadcast') {
      var left = el('div');
      left.appendChild(el('span', 'eyebrow', 'Broadcast'));
      left.appendChild(el('h2', null, 'TUTTE LE UNITÀ'));
      left.appendChild(el('div', 'thread-sub', 'Messaggio a tutte le unità collegate · non è una conversazione privata'));
      head.appendChild(left);
      return;
    }
    var member = memberOf(state.contact);
    if (!member) {
      head.appendChild(el('span', 'eyebrow', 'Contatti'));
      head.appendChild(el('h2', null, 'Operatore non disponibile'));
      return;
    }
    var info = el('div');
    info.appendChild(el('span', 'eyebrow', 'Diretto · ' + roleLabel(member.role)));
    info.appendChild(el('h2', null, member.callsign));
    var sub = el('div', 'thread-sub', (member.online ? 'ONLINE' : 'OFFLINE') + ' · ' + (STATUS_LABEL[member.status] || '10-7') +
      ' · ' + (member.deviceName || 'dispositivo'));
    if (state.incomingPtt && state.incomingPtt.peer === member.deviceId) {
      sub.textContent += ' · IN RICEZIONE';
    }
    info.appendChild(sub);
    head.appendChild(info);
    var actions = el('div', 'thread-head-actions');
    var ptt = el('button', 'mini ghost', 'VAI ALLA MAPPA');
    ptt.type = 'button';
    ptt.addEventListener('click', function () {
      selectUnit(member.deviceId);
      switchTab('ops');
    });
    actions.appendChild(ptt);
    head.appendChild(actions);
  }

  function renderThreadMessages() {
    var wrap = $('threadMessages');
    clear(wrap);
    var empty = $('threadEmpty');
    var composer = $('composer');
    if (!state.contact) {
      empty.hidden = false;
      empty.textContent = 'Apri una conversazione dalla rubrica. I messaggi e il PTT diretti passano dal relay; la postazione CENTRALE li vede in chiaro.';
      wrap.hidden = true;
      composer.hidden = true;
      return;
    }
    composer.hidden = false;
    $('messageInput').placeholder = state.contact === 'broadcast' ? 'Scrivi a tutte le unità…' : 'Scrivi all\'unità…';
    var messages;
    if (state.contact === 'broadcast') {
      messages = state.broadcasts;
      $('pttRow').hidden = true;
    } else {
      messages = state.chats.get(state.contact) || [];
      $('pttRow').hidden = false;
    }
    if (!messages.length) {
      wrap.hidden = true;
      empty.hidden = false;
      empty.textContent = state.contact === 'broadcast'
        ? 'Nessun broadcast ancora inviato. Scrivi qui sotto per raggiungere tutte le unità.'
        : 'Nessun messaggio con ' + callSign(state.contact) + '. Scrivi o tieni premuto PTT per parlare.';
      return;
    }
    wrap.hidden = false;
    empty.hidden = true;
    messages.forEach(function (message) {
      var bubble = el('div', 'bubble' + (message.mine ? ' mine' : '') + (message.encrypted ? ' encrypted' : ''));
      bubble.appendChild(el('div', 'bubble-meta', (message.mine ? 'TU' : (message.fromCallsign || callSign(message.contact || ''))) + ' · ' + fmtTime(message.at)));
      bubble.appendChild(el('div', 'bubble-text', message.text));
      wrap.appendChild(bubble);
    });
    wrap.scrollTop = wrap.scrollHeight;
  }

  // ---------------------------------------------------------------------------
  // Configurazione (operatori, QR, canali, SOS)
  // ---------------------------------------------------------------------------

  function renderConfig() {
    var data = state.overview;
    if (!data) {
      return;
    }

    var channels = $('configChannels');
    clear(channels);
    (data.channels || []).forEach(function (channel) {
      var li = document.createElement('li');
      li.appendChild(el('b', null, channel.name));
      li.appendChild(el('span', null, channel.frequency + ' · ' + (channel.memberCount || 0) + ' op'));
      channels.appendChild(li);
    });

    renderConfigOperators(data.operators || []);
  }

  function renderConfigOperators(operators) {
    var wrap = $('configOperators');
    clear(wrap);
    $('configOperatorsEmpty').hidden = operators.length > 0;
    operators.forEach(function (operator) {
      var isSystem = isConsoleOperator(operator);
      var card = el('article', 'op' + (operator.online ? ' online' : ''));
      var head = el('div', 'op-head');
      var title = el('div', 'op-title');
      title.appendChild(el('strong', null, operator.callsign));
      title.appendChild(el('span', 'pill ' + (operator.online ? 'online' : 'offline'), operator.online ? 'ONLINE' : 'OFFLINE'));
      title.appendChild(el('span', 'pill role-' + operator.role, roleLabel(operator.role)));
      if (isSystem) {
        title.appendChild(el('span', 'pill system', 'SISTEMA'));
      }
      title.appendChild(el('span', 'pill', deviceCountLabel(operator.deviceCount)));
      head.appendChild(title);

      if (!isSystem) {
        var actions = el('div', 'op-actions');
        var pair = el('button', 'mini', 'QR DISPOSITIVO');
        pair.type = 'button';
        pair.setAttribute('data-action', 'pair');
        pair.setAttribute('data-op', operator.id);
        actions.appendChild(pair);
        var edit = el('button', 'mini ghost', 'MODIFICA');
        edit.type = 'button';
        edit.setAttribute('data-action', 'edit');
        edit.setAttribute('data-op', operator.id);
        actions.appendChild(edit);
        var remove = el('button', 'mini danger', 'ELIMINA');
        remove.type = 'button';
        remove.setAttribute('data-action', 'delete-op');
        remove.setAttribute('data-op', operator.id);
        actions.appendChild(remove);
        head.appendChild(actions);
      }
      card.appendChild(head);

      var meta = el('div', 'op-meta',
        operator.onlineCount + '/' + operator.deviceCount + ' online · canali ' +
        ((operator.channels || []).length ? operator.channels.map(channelLabel).join(' / ') : '—') +
        ' · ultimo contatto ' + fmtDateTime(operator.lastSeenAt));
      card.appendChild(meta);
      if (operator.notes) {
        card.appendChild(el('div', 'op-notes', operator.notes));
      }

      var devices = el('ul', 'devices');
      (operator.devices || []).forEach(function (device) {
        var li = el('li', 'device');
        li.appendChild(el('span', 'pill ' + (device.online ? 'online' : 'offline'), device.online ? 'LIVE' : 'OFF'));
        li.appendChild(el('span', 'dev-name', device.name));
        var bits = [];
        if (device.platform) {
          bits.push(String(device.platform).toUpperCase());
        }
        if (device.lastLocation) {
          bits.push(device.lastLocation.lat.toFixed(4) + ', ' + device.lastLocation.lng.toFixed(4));
        }
        bits.push('ultimo ' + fmtDateTime(device.lastSeenAt));
        li.appendChild(el('span', 'dev-meta', bits.join(' · ')));
        if (!isSystem && device.id !== state.deviceId && device.id !== state.consoleDeviceId) {
          var del = el('button', 'mini danger', 'RIMUOVI');
          del.type = 'button';
          del.setAttribute('data-action', 'delete-device');
          del.setAttribute('data-device', device.id);
          del.setAttribute('data-name', device.name);
          li.appendChild(del);
        }
        devices.appendChild(li);
      });
      if (!(operator.devices || []).length) {
        devices.appendChild(el('li', 'device', 'Nessun dispositivo. Usa QR dispositivo per aggiungerne uno.'));
      }
      card.appendChild(devices);
      wrap.appendChild(card);
    });
  }

  function openPair(operator) {
    state.pairOperator = operator;
    $('pairTitle').textContent = 'Aggiungi dispositivo · ' + operator.callsign;
    $('pairDeviceName').value = 'Dispositivo ' + ((operator.deviceCount || 0) + 1);
    $('pairResult').hidden = true;
    $('pairError').textContent = '';
    $('pairModal').hidden = false;
  }

  async function generatePairing() {
    if (!state.pairOperator) {
      return;
    }
    var button = $('pairGenerate');
    button.disabled = true;
    button.textContent = 'GENERAZIONE…';
    $('pairError').textContent = '';
    try {
      var data = await api('/operators/' + encodeURIComponent(state.pairOperator.id) + '/pairing', {
        method: 'POST',
        body: JSON.stringify({ deviceName: $('pairDeviceName').value.trim() })
      });
      $('pairQr').src = data.qrDataUrl;
      $('pairCode').textContent = data.code;
      $('pairExpiry').textContent = 'Scade: ' + fmtDateTime(data.expiresAt) + (data.deviceName ? ' · ' + data.deviceName : '');
      $('pairResult').hidden = false;
      $('pairResult').setAttribute('data-payload', data.payload);
    } catch (error) {
      $('pairError').textContent = humanError(error.message);
    } finally {
      button.disabled = false;
      button.textContent = 'GENERA QR';
    }
  }

  function openEdit(operator) {
    state.editing = operator;
    $('editTitle').textContent = 'Modifica · ' + operator.callsign;
    $('editCallsign').value = operator.callsign;
    $('editRole').value = operator.role;
    $('editNotes').value = operator.notes || '';
    var box = $('editChannels');
    clear(box);
    (state.overview.channels || []).forEach(function (channel) {
      var label = document.createElement('label');
      var input = document.createElement('input');
      input.type = 'checkbox';
      input.value = channel.id;
      input.checked = (operator.channels || []).indexOf(channel.id) >= 0;
      label.appendChild(input);
      label.appendChild(document.createTextNode(channel.name + ' · ' + channel.frequency));
      box.appendChild(label);
    });
    $('editError').textContent = '';
    $('operatorModal').hidden = false;
  }

  async function saveOperator(event) {
    event.preventDefault();
    if (!state.editing) {
      return;
    }
    var channels = [];
    $('editChannels').querySelectorAll('input:checked').forEach(function (input) {
      channels.push(input.value);
    });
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
      $('operatorModal').hidden = true;
      await refreshOverview(true);
    } catch (error) {
      $('editError').textContent = humanError(error.message);
    }
  }

  async function deleteOperator(operator) {
    var devices = Number(operator.deviceCount) === 1
      ? 'il suo dispositivo'
      : 'i suoi ' + operator.deviceCount + ' dispositivi';
    if (!window.confirm('Eliminare ' + operator.callsign + ' e ' + devices + '? L\'operazione non si può annullare.')) {
      return;
    }
    try {
      await api('/operators/' + encodeURIComponent(operator.id), { method: 'DELETE' });
      await refreshOverview(true);
    } catch (error) {
      toast(humanError(error.message), 'error');
    }
  }

  async function removeDevice(id, name) {
    if (!window.confirm('Rimuovere il dispositivo "' + name + '"? Verrà disconnesso subito.')) {
      return;
    }
    try {
      await api('/devices/' + encodeURIComponent(id), { method: 'DELETE' });
      await refreshOverview(true);
    } catch (error) {
      toast(humanError(error.message), 'error');
    }
  }

  function operatorById(id) {
    if (!state.overview) {
      return null;
    }
    return (state.overview.operators || []).find(function (operator) {
      return operator.id === id;
    }) || null;
  }

  // ---------------------------------------------------------------------------
  // Azioni globali
  // ---------------------------------------------------------------------------

  function switchTab(name) {
    state.section = name;
    document.querySelectorAll('.tab').forEach(function (tab) {
      tab.classList.toggle('active', tab.getAttribute('data-tab') === name);
    });
    document.querySelectorAll('.tab-panel').forEach(function (panel) {
      panel.hidden = panel.id !== 'tab-' + name;
    });
    if (name === 'ops') {
      renderSos();
      renderQueue();
      renderUnits();
      renderDetail();
      requestAnimationFrame(drawMap);
    } else if (name === 'contacts') {
      renderContacts();
    } else if (name === 'config') {
      refreshOverview(true).catch(function () {});
      renderConfig();
    }
  }

  function handleSosAck(message) {
    var event = state.sos.get(message.sosId);
    if (!event) {
      return;
    }
    var acknowledged = (event.acknowledgedBy || []).slice();
    if (message.deviceId) {
      pushUnique(acknowledged, message.deviceId);
    }
    event.acknowledgedBy = acknowledged;
    renderSos();
  }

  function submitIncident(event) {
    event.preventDefault();
    var title = $('incidentTitle').value.trim();
    if (title.length < 2) {
      $('incidentError').textContent = 'Inserisci almeno due caratteri nel titolo.';
      return;
    }
    var latRaw = $('incidentLat').value.trim();
    var lngRaw = $('incidentLng').value.trim();
    var lat = latRaw ? Number(latRaw.replace(',', '.')) : null;
    var lng = lngRaw ? Number(lngRaw.replace(',', '.')) : null;
    if ((latRaw && !Number.isFinite(lat)) || (lngRaw && !Number.isFinite(lng)) || ((latRaw && !lngRaw) || (!latRaw && lngRaw)) || (lat != null && (lat < -90 || lat > 90)) || (lng != null && (lng < -180 || lng > 180))) {
      $('incidentError').textContent = 'Coordinate non valide: inserisci entrambe.';
      return;
    }
    var payload = {
      type: 'incident_create',
      title: title,
      category: $('incidentCategory').value,
      priority: $('incidentPriority').value
    };
    var summary = $('incidentSummary').value.trim();
    var location = $('incidentLocation').value.trim();
    if (summary) {
      payload.summary = summary;
    }
    if (location) {
      payload.locationLabel = location;
    }
    if (lat != null && lng != null) {
      payload.lat = lat;
      payload.lng = lng;
    }
    state.pendingCreate = true;
    if (wsSend(payload)) {
      $('createModal').hidden = true;
      $('incidentForm').reset();
      $('incidentError').textContent = '';
    } else {
      state.pendingCreate = false;
    }
  }

  function openCreateIncident() {
    $('incidentForm').reset();
    $('incidentError').textContent = '';
    $('incidentPriority').value = 'P2';
    $('incidentCategory').value = 'other';
    $('createModal').hidden = false;
    setTimeout(function () {
      $('incidentTitle').focus();
    }, 50);
  }

  function useGeolocation() {
    if (!navigator.geolocation) {
      toast('Geolocalizzazione non disponibile.', 'warn');
      return;
    }
    navigator.geolocation.getCurrentPosition(
      function (position) {
        $('incidentLat').value = position.coords.latitude.toFixed(6);
        $('incidentLng').value = position.coords.longitude.toFixed(6);
        toast('Posizione acquisita. Verrà usata solo per questa chiamata.');
      },
      function () {
        toast('Posizione non disponibile. Inserisci l\'indirizzo a testo.', 'warn');
      },
      { enableHighAccuracy: true, timeout: 8000, maximumAge: 30000 }
    );
  }

  // ---------------------------------------------------------------------------
  // Event binding
  // ---------------------------------------------------------------------------

  $('loginForm').addEventListener('submit', function (event) {
    event.preventDefault();
    login();
  });

  $('logout').addEventListener('click', function () {
    logout('');
  });

  document.querySelectorAll('.tab').forEach(function (tab) {
    tab.addEventListener('click', function () {
      switchTab(tab.getAttribute('data-tab'));
    });
  });

  $('queue').addEventListener('click', function (event) {
    var card = event.target.closest('[data-incident]');
    if (card) {
      selectIncident(card.getAttribute('data-incident'));
    }
  });

  $('unitList').addEventListener('click', function (event) {
    var row = event.target.closest('[data-unit]');
    if (row) {
      selectUnit(row.getAttribute('data-unit'));
    }
  });

  $('sosStrip').addEventListener('click', function (event) {
    var ack = event.target.closest('[data-sos-ack]');
    if (ack) {
      wsSend({ type: 'sos_ack', sosId: ack.getAttribute('data-sos-ack') });
      return;
    }
    var button = event.target.closest('[data-sos-resolve]');
    if (button) {
      var sos = state.sos.get(button.getAttribute('data-sos-resolve'));
      if (!window.confirm('Chiudere il SOS' + (sos ? ' di ' + sos.callsign : '') + '?')) {
        return;
      }
      wsSend({ type: 'sos_resolve', sosId: button.getAttribute('data-sos-resolve') });
    }
  });

  $('contactList').addEventListener('click', function (event) {
    var row = event.target.closest('[data-contact]');
    if (row) {
      openContact(row.getAttribute('data-contact'));
    }
  });

  $('broadcastContact').addEventListener('click', function () {
    state.contact = 'broadcast';
    state.broadcastUnread = 0;
    switchTab('contacts');
    renderContacts();
    $('messageInput').focus();
  });

  $('newIncidentBtn').addEventListener('click', openCreateIncident);
  $('toggleClosed').addEventListener('click', function () {
    state.showClosed = !state.showClosed;
    $('toggleClosed').classList.toggle('selected', state.showClosed);
    renderQueue();
  });

  $('incidentForm').addEventListener('submit', submitIncident);
  $('useGeo').addEventListener('click', useGeolocation);

  document.querySelectorAll('[data-close]').forEach(function (button) {
    button.addEventListener('click', function () {
      var modal = $(button.getAttribute('data-close'));
      if (modal) {
        modal.hidden = true;
      }
    });
  });

  document.querySelectorAll('.modal').forEach(function (modal) {
    modal.addEventListener('click', function (event) {
      if (event.target === modal) {
        modal.hidden = true;
      }
    });
  });

  $('operatorForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var callsign = $('operatorCallsign').value.trim();
    if (!callsign) {
      return;
    }
    try {
      var data = await api('/operators', {
        method: 'POST',
        body: JSON.stringify({ callsign: callsign, role: $('operatorRole').value })
      });
      $('operatorCallsign').value = '';
      await refreshOverview(true);
      var created = operatorById(data.operator.id);
      if (created) {
        openPair(created);
      }
    } catch (error) {
      toast(humanError(error.message), 'error');
    }
  });

  $('channelForm').addEventListener('submit', async function (event) {
    event.preventDefault();
    var name = $('channelName').value.trim();
    var frequency = $('channelFreq').value.trim();
    if (!name || !frequency) {
      return;
    }
    try {
      await api('/channels', {
        method: 'POST',
        body: JSON.stringify({ name: name, frequency: frequency })
      });
      $('channelName').value = '';
      $('channelFreq').value = '';
      await refreshOverview(true);
    } catch (error) {
      toast(humanError(error.message), 'error');
    }
  });

  $('configOperators').addEventListener('click', function (event) {
    var button = event.target.closest('button[data-action]');
    if (!button) {
      return;
    }
    var action = button.getAttribute('data-action');
    var operator = operatorById(button.getAttribute('data-op'));
    if (action === 'pair' && operator) {
      openPair(operator);
    } else if (action === 'edit' && operator) {
      openEdit(operator);
    } else if (action === 'delete-op' && operator) {
      deleteOperator(operator);
    } else if (action === 'delete-device') {
      removeDevice(button.getAttribute('data-device'), button.getAttribute('data-name'));
    }
  });

  $('pairGenerate').addEventListener('click', generatePairing);
  $('copyPayload').addEventListener('click', async function () {
    var payload = $('pairResult').getAttribute('data-payload');
    if (!payload) {
      return;
    }
    try {
      await navigator.clipboard.writeText(payload);
      $('copyPayload').textContent = 'COPIATO';
      setTimeout(function () {
        $('copyPayload').textContent = 'COPIA PAYLOAD';
      }, 1500);
    } catch (error) {
      toast('Copia non disponibile.', 'warn');
    }
  });
  $('editForm').addEventListener('submit', saveOperator);

  $('sendMessage').addEventListener('click', function () {
    var input = $('messageInput');
    var text = input.value.trim();
    if (!text || !state.contact) {
      return;
    }
    var sent = state.contact === 'broadcast' ? sendBroadcast(text) : sendDirect(state.contact, text);
    if (sent) {
      input.value = '';
      input.focus();
    }
  });

  $('messageInput').addEventListener('keydown', function (event) {
    if (event.key === 'Enter') {
      event.preventDefault();
      $('sendMessage').click();
    }
  });

  var quickReplies = ['10-4', 'In posizione', 'Mi ricevi?', 'Richiedo supporto'];
  quickReplies.forEach(function (text) {
    var button = el('button', null, text);
    button.type = 'button';
    button.addEventListener('click', function () {
      if (!state.contact) {
        return;
      }
      var sent = state.contact === 'broadcast' ? sendBroadcast(text) : sendDirect(state.contact, text);
      if (sent) {
        toast('Inviato: ' + text);
      }
    });
    $('quickReplies').appendChild(button);
  });

  $('pttButton').addEventListener('pointerdown', function (event) {
    event.preventDefault();
    if (state.audio.ptt) {
      return;
    }
    $('pttButton').setPointerCapture(event.pointerId);
    beginPtt();
  });

  function stopPointerPtt() {
    state.audio.want = false;
    if (state.audio.ptt || state.outgoingPtt) {
      endPtt();
    } else if (state.audio.starting) {
      state.audio.starting = false;
    }
  }
  $('pttButton').addEventListener('pointerup', stopPointerPtt);
  $('pttButton').addEventListener('pointercancel', stopPointerPtt);
  $('pttButton').addEventListener('lostpointercapture', stopPointerPtt);
  $('pttButton').addEventListener('contextmenu', function (event) {
    event.preventDefault();
  });
  // Sblocca l'audio al primo gesto, senza chiedere il microfono.
  document.addEventListener('pointerdown', function () {
    ensureAudioContext();
  }, { passive: true });
  document.addEventListener('keydown', function () {
    ensureAudioContext();
  });
  window.addEventListener('pointerup', stopPointerPtt);
  window.addEventListener('blur', function () {
    state.audio.want = false;
    if (state.audio.ptt || state.outgoingPtt) {
      endPtt();
    } else if (state.audio.starting) {
      state.audio.starting = false;
    }
  });

  $('mapCanvas').addEventListener('click', handleMapClick);
  $('mapCanvas').addEventListener('wheel', function (event) {
    event.preventDefault();
    state.mapZoom = Math.max(0.5, Math.min(8, state.mapZoom * (event.deltaY > 0 ? 0.9 : 1.1)));
    drawMap();
  }, { passive: false });

  document.querySelectorAll('[data-map]').forEach(function (button) {
    button.addEventListener('click', function () {
      var action = button.getAttribute('data-map');
      if (action === 'in') {
        state.mapZoom = Math.min(8, state.mapZoom * 1.25);
      } else if (action === 'out') {
        state.mapZoom = Math.max(0.5, state.mapZoom / 1.25);
      } else {
        state.mapZoom = 1;
      }
      drawMap();
    });
  });

  window.addEventListener('resize', function () {
    if (state.section === 'ops') {
      drawMap();
    }
  });

  // ---------------------------------------------------------------------------
  // Avvio
  // ---------------------------------------------------------------------------

  if (state.token) {
    api('/overview')
      .then(function (data) {
        state.overview = data;
        state.server = data.server;
        applyOverview(data);
        showConsole();
        renderAll();
        connectWs();
      })
      .catch(function (error) {
        if (error.message !== 'unauthorized') {
          showLogin('Relay non raggiungibile.');
        }
      });
  } else {
    showLogin('');
  }
})();
