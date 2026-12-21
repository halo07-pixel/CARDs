import { row, col, sqName, inCheck, legalMoves, PIECE_NAMES_VI } from '../core/chess.js';
import { CARDS, CARD_MAP, getValidCardPicks } from '../core/cards.js';
import { STARTER_DECKS, DECK_SIZE, MAX_COPIES, loadSavedDeck, saveCustomDeck, validateDeck } from '../core/decks.js';
import { loadMatchHistory, saveMatchRecord, clearMatchHistory, getMatchStats } from '../core/history.js';
import { GameEngine, MAX_HAND } from '../core/engine.js';
import { chooseMainAction, chooseBattleMove, shouldActivateTrap } from '../core/ai.js';
import { P2PClient, generateRoomCode } from '../core/net.js';
import { PIECE_IMAGES, CARD_ICONS } from './pieces.js';
import { playMoveSound, playCheckSound, playCardSound, playTrapSound } from './audio.js';

const $ = (id) => document.getElementById(id);
const ACTIVE_MATCH_KEY = 'chess_yugioh_active_match_v1';

function saveActiveMatch() {
  if (!engine) return;
  try {
    if (engine.phase === 'GAME_OVER') {
      localStorage.removeItem(ACTIVE_MATCH_KEY);
    } else {
      localStorage.setItem(
        ACTIVE_MATCH_KEY,
        JSON.stringify({
          modeLabel: currentModeLabel,
          deckNames: currentDeckNames,
          engine: engine.toJSON()
        })
      );
    }
    updateResumeButton();

// === Online P2P Multiplayer ===
function broadcastState({ spotlight = null, sound = null } = {}) {
  if (netMode !== 'host' || !p2p) return;
  p2p.send({
    type: 'STATE',
    engine: engine.toJSON(),
    spotlight,
    sound
  });
}

function handleP2PMessage(data) {
  if (!data || !data.type) return;

  if (netMode === 'host') {
    if (data.type === 'HELLO') {
      const hostDeck = getDeckById($('deckSelect0').value);
      const guestDeck = Array.isArray(data.deck) ? data.deck : STARTER_DECKS[1].cards;
      gameId++;
      historySaved = false;
      currentModeLabel = 'Online P2P';
      currentDeckNames = ['Chủ phòng', 'Khách'];
      engine = new GameEngine({ vsAI: false, decks: [hostDeck, guestDeck] });
      mySide = 0;
      selectedSq = null;
      selectedHandIdx = null;
      pickedSquares = [];
      busy = false;
      $('onlineDialog').close();
      $('menu').hidden = true;
      $('game').hidden = false;
      $('restartBtn').hidden = true;
      broadcastState({});
      render();
      return;
    }

    if (data.type === 'ACTION' && engine) {
      if (data.action === 'trapDecision' && engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
        const pt = engine.pendingTrap;
        const trapCard = CARD_MAP[pt.trapId];
        const spotlight = data.activate
          ? { actor: 'Đối thủ (Đen) lật Bẫy!', cardId: trapCard.id, subtitle: trapCard.description }
          : null;
        if (data.activate) {
          playTrapSound();
          showCardSpotlight({ ...spotlight, card: trapCard });
        }
        engine.resolveTrapDecision(Boolean(data.activate));
        broadcastState({ spotlight, sound: data.activate ? 'trap' : null });
        render();
        return;
      }

      if (engine.side !== 1) return;

      if (data.action === 'enterBattle') {
        engine.enterBattlePhase();
        broadcastState({});
        render();
      } else if (data.action === 'cycleCard') {
        const res = engine.cycleCard(data.handIdx);
        if (res.ok) {
          playCardSound();
          broadcastState({ sound: 'card' });
        }
        render();
      } else if (data.action === 'setTrap') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.setTrap(data.handIdx);
        if (res.ok && card) {
          playCardSound();
          const spotlight = { actor: 'Đối thủ (Đen)', cardId: card.id, subtitle: 'Úp 1 lá Bẫy xuống sân' };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
        }
        render();
      } else if (data.action === 'playCard') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.playCard(data.handIdx, data.picks);
        if (res.ok && card) {
          playCardSound();
          const sq = sqName(data.picks[data.picks.length - 1]);
          const speedNote = card.speed === 'heavy' ? ' (Thay lượt)' : '';
          const spotlight = { actor: `Đối thủ kích hoạt ${card.type.toUpperCase()}`, cardId: card.id, subtitle: `${card.name} tại ${sq}${speedNote}` };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      } else if (data.action === 'playMove') {
        const cap = Boolean(engine.B[data.to]);
        const res = engine.playMove(data.from, data.to, data.promo);
        if (res.ok) {
          animMove = [data.from, data.to];
          playMoveSound(cap);
          broadcastState({ sound: cap ? 'cap' : 'move' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      }
    }
    return;
  }

  if (netMode === 'guest' && data.type === 'STATE') {
    engine = GameEngine.fromJSON(data.engine, true);
    mySide = 1;
    selectedSq = null;
    selectedHandIdx = null;
    pickedSquares = [];
    busy = false;
    $('onlineDialog').close();
    $('menu').hidden = true;
    $('game').hidden = false;
    $('restartBtn').hidden = true;
    if (data.sound === 'card') playCardSound();
    else if (data.sound === 'trap') playTrapSound();
    else if (data.sound === 'cap') playMoveSound(true);
    else if (data.sound === 'move') playMoveSound(false);
    if (data.spotlight) {
      const card = CARD_MAP[data.spotlight.cardId];
      if (card) showCardSpotlight({ ...data.spotlight, card });
    }
    if (engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
      handleTrapPrompt();
    } else {
      render();
    }
  }
}

function initP2PClient() {
  if (p2p) p2p.close();
  p2p = new P2PClient({
    onStatus: (txt) => { $('onlineStatus').textContent = txt; },
    onOpen: () => {
      if (netMode === 'guest') {
        const guestDeck = getDeckById($('deckSelect0').value);
        p2p.send({ type: 'HELLO', deck: guestDeck });
      }
    },
    onMessage: handleP2PMessage,
    onClose: () => {
      if (engine) {
        engine.message = 'Đối thủ đã ngắt kết nối P2P.';
        render();
      }
    },
    onError: (err) => {
      $('onlineStatus').textContent = err;
    }
  });
}

$('openOnlineBtn').onclick = () => {
  $('onlineStatus').textContent = 'Tạo phòng mới để lấy mã gửi bạn bè, hoặc nhập mã phòng để tham gia.';
  $('hostRoomCode').textContent = '';
  $('copyRoomLinkBtn').hidden = true;
  $('onlineDialog').showModal();
};

$('createRoomBtn').onclick = () => {
  netMode = 'host';
  mySide = 0;
  initP2PClient();
  const code = generateRoomCode();
  try {
    p2p.hostRoom(code);
    $('hostRoomCode').textContent = `Mã phòng: ${code}`;
    $('copyRoomLinkBtn').hidden = false;
    $('copyRoomLinkBtn').onclick = () => {
      const url = `${location.origin}${location.pathname}?room=${code}`;
      navigator.clipboard?.writeText(url);
      $('onlineStatus').textContent = `Đã copy link mời: ${url}`;
    };
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('joinRoomBtn').onclick = () => {
  const code = $('joinRoomInput').value.trim();
  if (!code) {
    $('onlineStatus').textContent = 'Vui lòng nhập mã phòng.';
    return;
  }
  netMode = 'guest';
  mySide = 1;
  initP2PClient();
  try {
    p2p.joinRoom(code);
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('onlineCloseBtn').onclick = () => {
  if (p2p && !engine) {
    p2p.close();
    p2p = null;
    netMode = null;
  }
  $('onlineDialog').close();
};

// Auto-open Online modal if invited via ?room=COBAI-XXXX
const urlRoom = new URLSearchParams(location.search).get('room');
if (urlRoom) {
  $('joinRoomInput').value = urlRoom.toUpperCase();
  $('onlineDialog').showModal();
}
  } catch {
    // ignore storage errors
  }
}

function loadActiveMatch() {
  try {
    const raw = localStorage.getItem(ACTIVE_MATCH_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    if (!parsed?.engine?.B) return null;
    return parsed;
  } catch {
    return null;
  }
}

function updateResumeButton() {
  const saved = loadActiveMatch();
  const btn = $('resumeBtn');
  if (btn) btn.hidden = !saved;
}

let engine = null;
let selectedSq = null;
let selectedHandIdx = null;
let pickedSquares = [];
let busy = false;
let animMove = null;
let gameId = 0;
let historySaved = false;
let currentModeLabel = '';
let currentDeckNames = ['', ''];
let spotlightTimer = null;
let netMode = null; // null | 'host' | 'guest'
let mySide = null; // 0 (host) | 1 (guest) | null (local)
let p2p = null;

function canControlSide(s) {
  if (!engine) return false;
  if (netMode) return s === mySide;
  if (engine.vsAI) return s === 0;
  return true;
}

const AI_SPEEDS = {
  slow: { start: 850, spotlight: 2200, move: 850 },
  normal: { start: 550, spotlight: 1450, move: 550 },
  fast: { start: 250, spotlight: 800, move: 250 }
};

function getAiTiming() {
  const mode = $('aiSpeedSel')?.value || 'slow';
  return AI_SPEEDS[mode] || AI_SPEEDS.slow;
}

function showCardSpotlight({ actor, card, subtitle, duration }) {
  const box = $('cardSpotlight');
  if (!box || !card) return;
  if (spotlightTimer) clearTimeout(spotlightTimer);

  const ms = duration || getAiTiming().spotlight;
  const isHiddenTrap = subtitle === 'Úp 1 lá Bẫy xuống sân';
  const artHtml = isHiddenTrap
    ? `<span style="font-weight:800;letter-spacing:1px;color:#f9a8d4;">TRAP</span>`
    : card.art
      ? `<img src="${card.art}" alt="${card.name}" />`
      : (CARD_ICONS[card.id] || '✦');

  box.innerHTML = `
    <div class="spotlight-card" data-type="${card.type}">
      <div class="spotlight-actor">${actor}</div>
      <div class="spotlight-art">${artHtml}</div>
      <div class="spotlight-title">${isHiddenTrap ? 'Lá Bẫy Úp' : card.name}</div>
      <div class="spotlight-desc">${subtitle}</div>
      <div style="font-size:10px;color:var(--muted);margin-top:6px;">(Bấm để đóng nhanh)</div>
    </div>
  `;
  box.hidden = false;
  box.onclick = () => {
    if (spotlightTimer) clearTimeout(spotlightTimer);
    box.hidden = true;
  };
  spotlightTimer = setTimeout(() => {
    box.hidden = true;
  }, ms);
}

// === Deck Selectors & Builder ===
function populateDeckSelects() {
  const custom = loadSavedDeck();
  const options = [
    ...STARTER_DECKS.map((d) => ({ id: d.id, label: `${d.name} (${d.cards.length} lá)`, cards: d.cards })),
    ...(custom ? [{ id: 'custom', label: 'Bộ bài tự xếp (Đã lưu)', cards: custom }] : [])
  ];
  for (const selId of ['deckSelect0', 'deckSelect1']) {
    const sel = $(selId);
    const prev = sel.value;
    sel.innerHTML = '';
    options.forEach((opt, idx) => {
      const o = document.createElement('option');
      o.value = opt.id;
      o.textContent = opt.label;
      if (prev ? opt.id === prev : (selId === 'deckSelect1' && idx === 1)) o.selected = true;
      sel.appendChild(o);
    });
  }
}

function getDeckById(id) {
  if (id === 'custom') return loadSavedDeck() || STARTER_DECKS[0].cards;
  return (STARTER_DECKS.find((d) => d.id === id) || STARTER_DECKS[0]).cards;
}

let draftDeck = {};
function openDeckBuilder() {
  const base = loadSavedDeck() || STARTER_DECKS[0].cards;
  draftDeck = {};
  base.forEach((id) => (draftDeck[id] = (draftDeck[id] || 0) + 1));
  renderDeckBuilder();
  $('deckDialog').showModal();
}

function renderDeckBuilder() {
  const list = Object.entries(draftDeck).flatMap(([id, qty]) => Array(qty).fill(id));
  $('deckCount').textContent = String(list.length);
  $('deckError').textContent = '';

  const grid = $('deckGrid');
  grid.innerHTML = '';
  for (const c of CARDS) {
    const qty = draftDeck[c.id] || 0;
    const el = document.createElement('div');
    el.className = 'deck-card-row';
    el.innerHTML = `
      <div style="display:flex;justify-content:space-between;font-weight:700;">
        <span>${c.name}</span>
        <span>${c.type.toUpperCase()}</span>
      </div>
      <div style="color:var(--muted);">${c.description}</div>
      <div class="deck-qty">
        <button type="button" class="btn btn-secondary btn-sm dec">-</button>
        <span><b>${qty}</b>/${MAX_COPIES}</span>
        <button type="button" class="btn btn-secondary btn-sm inc">+</button>
      </div>
    `;
    el.querySelector('.dec').onclick = () => {
      if (qty > 0) {
        draftDeck[c.id] = qty - 1;
        renderDeckBuilder();
      }
    };
    el.querySelector('.inc').onclick = () => {
      if (qty < MAX_COPIES && list.length < DECK_SIZE) {
        draftDeck[c.id] = qty + 1;
        renderDeckBuilder();
      }
    };
    grid.appendChild(el);
  }
}

$('openDeckBuilder').onclick = openDeckBuilder;
$('deckClearBtn').onclick = () => { draftDeck = {}; renderDeckBuilder(); };
$('deckCancelBtn').onclick = () => $('deckDialog').close();
$('deckSaveBtn').onclick = () => {
  const list = Object.entries(draftDeck).flatMap(([id, qty]) => Array(qty).fill(id));
  const res = saveCustomDeck(list);
  if (!res.ok) {
    $('deckError').textContent = res.error;
    return;
  }
  populateDeckSelects();
  $('deckSelect0').value = 'custom';
  $('deckDialog').close();
};

// === Game Start & Rendering ===
function startGame(aiLevel) {
  if (p2p) { p2p.close(); p2p = null; }
  netMode = null;
  mySide = null;
  gameId++;
  historySaved = false;
  const vsAI = aiLevel > 0;
  const modeNames = { 0: '2 Người', 1: 'Máy: Dễ', 2: 'Máy: Vừa', 3: 'Máy: Khó' };
  currentModeLabel = modeNames[aiLevel] || 'Máy';
  const sel0 = $('deckSelect0');
  const sel1 = $('deckSelect1');
  currentDeckNames = [
    sel0.options[sel0.selectedIndex]?.textContent || 'Mặc định',
    sel1.options[sel1.selectedIndex]?.textContent || 'Mặc định'
  ];
  const d0 = getDeckById(sel0.value);
  const d1 = getDeckById(sel1.value);
  engine = new GameEngine({ vsAI, aiLevel, decks: [d0, d1] });
  selectedSq = null;
  selectedHandIdx = null;
  pickedSquares = [];
  busy = false;
  animMove = null;
  $('menu').hidden = true;
  $('game').hidden = false;
  $('restartBtn').hidden = false;
  render();
}

function getTargets() {
  if (!engine) return [];
  if (selectedHandIdx !== null) {
    const cardId = engine.hands[engine.side][selectedHandIdx];
    return getValidCardPicks(engine.B, engine.side, cardId, pickedSquares, engine.graveyards[engine.side]);
  }
  if (selectedSq !== null) {
    return legalMoves(engine.B, selectedSq);
  }
  return [];
}

function render() {
  if (!engine) return;
  const T = getTargets();
  const boardEl = $('board');
  boardEl.innerHTML = '';

  for (let i = 0; i < 64; i++) {
    const p = engine.B[i];
    const btn = document.createElement('button');
    const isDark = (row(i) + col(i)) % 2 === 1;
    const isPicked = pickedSquares.includes(i);
    const isSelected = i === selectedSq;
    const isTarget = T.includes(i);

    btn.className = [
      isDark ? 'd' : '',
      isSelected ? 'on' : '',
      isPicked ? 'picked' : '',
      engine.lastMove.includes(i) ? 'last' : '',
      isTarget ? (selectedHandIdx !== null ? 'on' : 't' + (p ? ' cap' : '')) : '',
      p && p.t === 'k' && inCheck(engine.B, p.s) ? 'chk' : '',
      p && p.frozen ? 'frozen-sq' : ''
    ].filter(Boolean).join(' ');

    btn.dataset.i = String(i);
    btn.setAttribute('aria-label', sqName(i));

    if (col(i) === 0) btn.innerHTML += `<small>${8 - row(i)}</small>`;
    if (row(i) === 7) btn.innerHTML += `<small class="f">${'abcdefgh'[col(i)]}</small>`;

    if (p) {
      const mark =
        (p.t === 'a' || p.t === 'c' ? '+♞' : '') +
        (p.el ? '★' : '') +
        (p.bomb ? '✸' : '') +
        (p.sh ? '▲' : '') +
        (p.frozen ? '❄' : '');
      btn.innerHTML += `<img alt="" draggable="false" src="${PIECE_IMAGES[p.s + p.t]}" />` +
        (mark ? `<sup>${mark}</sup>` : '');
    }

    btn.onpointerdown = (ev) => { ev.preventDefault(); handleSquareTap(i); };
    btn.onclick = (ev) => { if (!ev.detail) handleSquareTap(i); };
    boardEl.appendChild(btn);
  }

  if (animMove) {
    const [from, to] = animMove;
    animMove = null;
    const sqEl = boardEl.children[to];
    const img = sqEl?.querySelector('img');
    if (img) {
      img.animate([
        { transform: `translate(${(col(from) - col(to)) * sqEl.offsetWidth}px, ${(row(from) - row(to)) * sqEl.offsetHeight}px)` },
        { transform: 'none' }
      ], 170);
    }
  }

  // Status & Phase Bar
  $('statusMsg').textContent = engine.message;
  document.querySelectorAll('.phase-pill').forEach((pill) => {
    pill.classList.toggle('active', pill.dataset.phase === engine.phase);
  });
  $('toBattleBtn').disabled = busy || engine.phase !== 'MAIN' || !canControlSide(engine.side);

  // Strips, Traps & Hands
  for (const s of [0, 1]) {
    const isTurn = s === engine.side && engine.phase !== 'GAME_OVER';
    const label = netMode
      ? (s === mySide ? 'Bạn' : 'Đối thủ (Online)')
      : engine.sideName(s);
    $(`name${s}`).textContent = label + (isTurn ? ' (đang đi)' : '');
    $(`deck${s}`).textContent = `Deck: ${engine.decks[s].length}`;
    $(`grave${s}`).textContent = `Mộ: ${engine.graveyards[s].length}`;
    $(`handCount${s}`).textContent = `${engine.hands[s].length}/${MAX_HAND} lá`;

    const trapsEl = $(`traps${s}`);
    trapsEl.innerHTML = '';
    for (let slot = 0; slot < 2; slot++) {
      const tid = engine.traps[s][slot];
      const div = document.createElement('div');
      div.className = 'trap-slot' + (tid ? ' filled' : '');
      div.textContent = tid ? 'TRAP' : '—';
      if (tid && canControlSide(s)) {
        div.title = `${CARD_MAP[tid].name}: ${CARD_MAP[tid].description}`;
      }
      trapsEl.appendChild(div);
    }

    const handEl = $(`hand${s}`);
    handEl.innerHTML = '';
    engine.hands[s].forEach((cardId, idx) => {
      const c = CARD_MAP[cardId];
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'card-btn' + (s === engine.side && selectedHandIdx === idx ? ' selected' : '');
      btn.dataset.type = c.type;
      const artHtml = c.art
        ? `<img src="${c.art}" alt="${c.name}" />`
        : `<span>${CARD_ICONS[c.id] || '✦'}</span>`;
      const speedPill = c.type === 'trap'
        ? `<span>${c.badge}</span>`
        : c.speed === 'heavy'
          ? `<span class="speed-pill heavy">THAY LƯỢT</span>`
          : `<span class="speed-pill quick">NHANH</span>`;
      btn.innerHTML = `
        <div class="card-head"><span>${c.type.toUpperCase()}</span>${speedPill}</div>
        <div class="card-art">${artHtml}</div>
        <div class="card-name">${c.name}</div>
        <div class="card-desc">${c.description}</div>
      `;
      const interactive = !busy && canControlSide(s) && s === engine.side && engine.canUseMainCard();
      btn.disabled = !interactive;
      if (canControlSide(s)) {
        btn.onclick = () => onCardClick(idx);
      }
      handEl.appendChild(btn);
    });
  }

  $('cycleCardBtn').hidden = !(
    engine.canCycleCard() &&
    selectedHandIdx !== null &&
    canControlSide(engine.side)
  );

  const tagLabels = {
    move: 'CỜ',
    card: 'BÀI',
    trap_set: 'ÚP BẪY',
    trap_trigger: 'LẬT BẪY',
    cycle: 'ĐỔI BÀI'
  };
  $('logBox').innerHTML = engine.logs.length
    ? engine.logs
        .map(
          (entry) => `
          <div class="log-entry">
            <span class="log-turn">L${entry.turn}</span>
            <span class="log-tag ${entry.kind}">${tagLabels[entry.kind] || 'LOG'}</span>
            <span>${entry.text}</span>
          </div>`
        )
        .join('')
    : '<div style="color:var(--muted);">Chưa có hành động nào.</div>';
  $('logBox').scrollTop = $('logBox').scrollHeight;

  if (engine.phase === 'GAME_OVER' && !historySaved) {
    historySaved = true;
    localStorage.removeItem(ACTIVE_MATCH_KEY);
    updateResumeButton();

// === Online P2P Multiplayer ===
function broadcastState({ spotlight = null, sound = null } = {}) {
  if (netMode !== 'host' || !p2p) return;
  p2p.send({
    type: 'STATE',
    engine: engine.toJSON(),
    spotlight,
    sound
  });
}

function handleP2PMessage(data) {
  if (!data || !data.type) return;

  if (netMode === 'host') {
    if (data.type === 'HELLO') {
      const hostDeck = getDeckById($('deckSelect0').value);
      const guestDeck = Array.isArray(data.deck) ? data.deck : STARTER_DECKS[1].cards;
      gameId++;
      historySaved = false;
      currentModeLabel = 'Online P2P';
      currentDeckNames = ['Chủ phòng', 'Khách'];
      engine = new GameEngine({ vsAI: false, decks: [hostDeck, guestDeck] });
      mySide = 0;
      selectedSq = null;
      selectedHandIdx = null;
      pickedSquares = [];
      busy = false;
      $('onlineDialog').close();
      $('menu').hidden = true;
      $('game').hidden = false;
      $('restartBtn').hidden = true;
      broadcastState({});
      render();
      return;
    }

    if (data.type === 'ACTION' && engine) {
      if (data.action === 'trapDecision' && engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
        const pt = engine.pendingTrap;
        const trapCard = CARD_MAP[pt.trapId];
        const spotlight = data.activate
          ? { actor: 'Đối thủ (Đen) lật Bẫy!', cardId: trapCard.id, subtitle: trapCard.description }
          : null;
        if (data.activate) {
          playTrapSound();
          showCardSpotlight({ ...spotlight, card: trapCard });
        }
        engine.resolveTrapDecision(Boolean(data.activate));
        broadcastState({ spotlight, sound: data.activate ? 'trap' : null });
        render();
        return;
      }

      if (engine.side !== 1) return;

      if (data.action === 'enterBattle') {
        engine.enterBattlePhase();
        broadcastState({});
        render();
      } else if (data.action === 'cycleCard') {
        const res = engine.cycleCard(data.handIdx);
        if (res.ok) {
          playCardSound();
          broadcastState({ sound: 'card' });
        }
        render();
      } else if (data.action === 'setTrap') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.setTrap(data.handIdx);
        if (res.ok && card) {
          playCardSound();
          const spotlight = { actor: 'Đối thủ (Đen)', cardId: card.id, subtitle: 'Úp 1 lá Bẫy xuống sân' };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
        }
        render();
      } else if (data.action === 'playCard') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.playCard(data.handIdx, data.picks);
        if (res.ok && card) {
          playCardSound();
          const sq = sqName(data.picks[data.picks.length - 1]);
          const speedNote = card.speed === 'heavy' ? ' (Thay lượt)' : '';
          const spotlight = { actor: `Đối thủ kích hoạt ${card.type.toUpperCase()}`, cardId: card.id, subtitle: `${card.name} tại ${sq}${speedNote}` };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      } else if (data.action === 'playMove') {
        const cap = Boolean(engine.B[data.to]);
        const res = engine.playMove(data.from, data.to, data.promo);
        if (res.ok) {
          animMove = [data.from, data.to];
          playMoveSound(cap);
          broadcastState({ sound: cap ? 'cap' : 'move' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      }
    }
    return;
  }

  if (netMode === 'guest' && data.type === 'STATE') {
    engine = GameEngine.fromJSON(data.engine, true);
    mySide = 1;
    selectedSq = null;
    selectedHandIdx = null;
    pickedSquares = [];
    busy = false;
    $('onlineDialog').close();
    $('menu').hidden = true;
    $('game').hidden = false;
    $('restartBtn').hidden = true;
    if (data.sound === 'card') playCardSound();
    else if (data.sound === 'trap') playTrapSound();
    else if (data.sound === 'cap') playMoveSound(true);
    else if (data.sound === 'move') playMoveSound(false);
    if (data.spotlight) {
      const card = CARD_MAP[data.spotlight.cardId];
      if (card) showCardSpotlight({ ...data.spotlight, card });
    }
    if (engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
      handleTrapPrompt();
    } else {
      render();
    }
  }
}

function initP2PClient() {
  if (p2p) p2p.close();
  p2p = new P2PClient({
    onStatus: (txt) => { $('onlineStatus').textContent = txt; },
    onOpen: () => {
      if (netMode === 'guest') {
        const guestDeck = getDeckById($('deckSelect0').value);
        p2p.send({ type: 'HELLO', deck: guestDeck });
      }
    },
    onMessage: handleP2PMessage,
    onClose: () => {
      if (engine) {
        engine.message = 'Đối thủ đã ngắt kết nối P2P.';
        render();
      }
    },
    onError: (err) => {
      $('onlineStatus').textContent = err;
    }
  });
}

$('openOnlineBtn').onclick = () => {
  $('onlineStatus').textContent = 'Tạo phòng mới để lấy mã gửi bạn bè, hoặc nhập mã phòng để tham gia.';
  $('hostRoomCode').textContent = '';
  $('copyRoomLinkBtn').hidden = true;
  $('onlineDialog').showModal();
};

$('createRoomBtn').onclick = () => {
  netMode = 'host';
  mySide = 0;
  initP2PClient();
  const code = generateRoomCode();
  try {
    p2p.hostRoom(code);
    $('hostRoomCode').textContent = `Mã phòng: ${code}`;
    $('copyRoomLinkBtn').hidden = false;
    $('copyRoomLinkBtn').onclick = () => {
      const url = `${location.origin}${location.pathname}?room=${code}`;
      navigator.clipboard?.writeText(url);
      $('onlineStatus').textContent = `Đã copy link mời: ${url}`;
    };
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('joinRoomBtn').onclick = () => {
  const code = $('joinRoomInput').value.trim();
  if (!code) {
    $('onlineStatus').textContent = 'Vui lòng nhập mã phòng.';
    return;
  }
  netMode = 'guest';
  mySide = 1;
  initP2PClient();
  try {
    p2p.joinRoom(code);
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('onlineCloseBtn').onclick = () => {
  if (p2p && !engine) {
    p2p.close();
    p2p = null;
    netMode = null;
  }
  $('onlineDialog').close();
};

// Auto-open Online modal if invited via ?room=COBAI-XXXX
const urlRoom = new URLSearchParams(location.search).get('room');
if (urlRoom) {
  $('joinRoomInput').value = urlRoom.toUpperCase();
  $('onlineDialog').showModal();
}
    const resCode =
      engine.winner === 'draw'
        ? 'draw'
        : engine.vsAI
          ? engine.winner === 0
            ? 'win'
            : 'loss'
          : engine.winner === 0
            ? 'pvp_w'
            : 'pvp_b';
    saveMatchRecord({
      modeLabel: currentModeLabel,
      deck0Name: currentDeckNames[0],
      deck1Name: currentDeckNames[1],
      result: resCode,
      resultText: engine.message,
      turns: engine.turn,
      logs: engine.logs.map((l) => `[L${l.turn}] ${l.text}`)
    });
  } else if (engine.phase !== 'GAME_OVER' && engine.phase !== 'TRAP_PROMPT') {
    saveActiveMatch();
  }
}

function onCardClick(idx) {
  if (busy || !engine.canUseMainCard() || !canControlSide(engine.side)) return;
  const cardId = engine.hands[engine.side][idx];
  const card = CARD_MAP[cardId];

  if (card.type === 'trap') {
    if (netMode === 'guest') {
      p2p.send({ type: 'ACTION', action: 'setTrap', handIdx: idx });
      selectedHandIdx = null;
      pickedSquares = [];
      return;
    }
    const res = engine.setTrap(idx);
    if (!res.ok) {
      engine.message = res.error;
    } else {
      playCardSound();
      selectedHandIdx = null;
      pickedSquares = [];
      const spotlight = { actor: engine.sideName(engine.side), cardId: card.id, subtitle: 'Úp 1 lá Bẫy xuống sân' };
      showCardSpotlight({ ...spotlight, card });
      if (netMode === 'host') broadcastState({ spotlight, sound: 'card' });
    }
    render();
    return;
  }

  selectedHandIdx = selectedHandIdx === idx ? null : idx;
  selectedSq = null;
  pickedSquares = [];
  if (selectedHandIdx !== null) {
    const avail = getTargets();
    engine.message = avail.length
      ? `Chọn ${card.picks} mục tiêu cho "${card.name}".`
      : `Chưa đủ điều kiện dùng "${card.name}".`;
  }
  render();
}

function handleSquareTap(i) {
  if (!engine || busy || engine.phase === 'GAME_OVER' || engine.phase === 'TRAP_PROMPT') return;
  if (!canControlSide(engine.side)) return;

  // Selecting card targets
  if (selectedHandIdx !== null) {
    if (!getTargets().includes(i)) return;
    pickedSquares.push(i);
    const cardId = engine.hands[engine.side][selectedHandIdx];
    const card = CARD_MAP[cardId];
    if (pickedSquares.length < card.picks) {
      render();
      return;
    }
    if (netMode === 'guest') {
      p2p.send({ type: 'ACTION', action: 'playCard', handIdx: selectedHandIdx, picks: pickedSquares });
      selectedHandIdx = null;
      pickedSquares = [];
      return;
    }
    const res = engine.playCard(selectedHandIdx, pickedSquares);
    const targetSq = sqName(pickedSquares[pickedSquares.length - 1]);
    selectedHandIdx = null;
    pickedSquares = [];
    playCardSound();
    const speedNote = card.speed === 'heavy' ? ' (Thay nước đi — hết lượt)' : '';
    const spotlight = {
      actor: `${engine.sideName(engine.side)} kích hoạt ${card.type.toUpperCase()}`,
      cardId: card.id,
      subtitle: `${card.name} tại ${targetSq}${speedNote}`
    };
    showCardSpotlight({ ...spotlight, card });
    if (netMode === 'host') broadcastState({ spotlight, sound: 'card' });
    afterPlayerAction(res);
    return;
  }

  // Chess move execution
  if (selectedSq !== null && engine.B[selectedSq]?.s === engine.side && getTargets().includes(i)) {
    const from = selectedSq;
    const piece = engine.B[from];
    const needsPromo = piece.t === 'p' && row(i) === (engine.side ? 7 : 0);
    if (needsPromo) {
      askPromotion((promo) => executeMoveUI(from, i, promo));
      return;
    }
    executeMoveUI(from, i);
    return;
  }

  selectedSq = engine.B[i] && engine.B[i].s === engine.side ? i : null;
  render();
}

function executeMoveUI(from, to, promo) {
  if (netMode === 'guest') {
    p2p.send({ type: 'ACTION', action: 'playMove', from, to, promo });
    selectedSq = null;
    return;
  }
  const cap = Boolean(engine.B[to]);
  const res = engine.playMove(from, to, promo);
  selectedSq = null;
  animMove = [from, to];
  playMoveSound(cap);
  if (netMode === 'host') broadcastState({ sound: cap ? 'cap' : 'move' });
  afterPlayerAction(res);
}

function askPromotion(cb) {
  busy = true;
  const grid = $('promoGrid');
  grid.innerHTML = '';
  for (const t of ['q', 'r', 'b', 'n']) {
    const b = document.createElement('button');
    b.type = 'button';
    b.innerHTML = `<img src="${PIECE_IMAGES[engine.side + t]}" width="48" height="48" alt="${t}" />`;
    b.onclick = () => {
      $('promoDialog').close();
      busy = false;
      cb(t);
    };
    grid.appendChild(b);
  }
  $('promoDialog').showModal();
}

function afterPlayerAction(res) {
  if (res?.check) playCheckSound();
  if (engine.phase === 'TRAP_PROMPT') {
    handleTrapPrompt();
    return;
  }
  render();
  maybeRunAI();
}

function handleTrapPrompt() {
  const pt = engine.pendingTrap;
  if (!pt) return;

  // If trap owner is AI, decide automatically
  if (engine.vsAI && pt.trapOwner === 1) {
    const activate = shouldActivateTrap(engine, pt);
    if (activate) {
      playTrapSound();
      showCardSpotlight({
        actor: `${engine.sideName(1)} lật Bẫy!`,
        card: CARD_MAP[pt.trapId],
        subtitle: CARD_MAP[pt.trapId].description
      });
    }
    const res = engine.resolveTrapDecision(activate);
    if (res.check) playCheckSound();
    render();
    maybeRunAI();
    return;
  }

  // Online P2P: only the trapOwner sees the Trap Prompt
  if (netMode && pt.trapOwner !== mySide) {
    render();
    return;
  }

  // Human-in-the-Loop Trap Decision
  const trapCard = CARD_MAP[pt.trapId];
  $('trapTitle').textContent = `Kích hoạt Bẫy: ${trapCard.name}?`;
  $('trapDesc').textContent = trapCard.description;
  render();
  $('trapDialog').showModal();

  $('trapYesBtn').onclick = () => {
    $('trapDialog').close();
    if (netMode === 'guest') {
      p2p.send({ type: 'ACTION', action: 'trapDecision', activate: true });
      return;
    }
    playTrapSound();
    const spotlight = {
      actor: `${engine.sideName(pt.trapOwner)} lật Bẫy!`,
      cardId: trapCard.id,
      subtitle: trapCard.description
    };
    showCardSpotlight({ ...spotlight, card: trapCard });
    const res = engine.resolveTrapDecision(true);
    if (res.check) playCheckSound();
    if (netMode === 'host') broadcastState({ spotlight, sound: 'trap' });
    render();
    maybeRunAI();
  };
  $('trapNoBtn').onclick = () => {
    $('trapDialog').close();
    if (netMode === 'guest') {
      p2p.send({ type: 'ACTION', action: 'trapDecision', activate: false });
      return;
    }
    const res = engine.resolveTrapDecision(false);
    if (res.check) playCheckSound();
    if (netMode === 'host') broadcastState({});
    render();
    maybeRunAI();
  };
}

function maybeRunAI() {
  if (!engine || !engine.vsAI || engine.side !== 1 || engine.phase === 'GAME_OVER' || engine.phase === 'TRAP_PROMPT') {
    return;
  }
  busy = true;
  render();
  const gid = gameId;
  const timing = getAiTiming();

  const runBattleMove = () => {
    if (gid !== gameId) return;
    if (engine.phase !== 'BATTLE') {
      busy = false;
      render();
      return;
    }
    setTimeout(() => {
      if (gid !== gameId) return;
      const mv = chooseBattleMove(engine, engine.aiLevel);
      busy = false;
      if (mv) {
        const cap = Boolean(engine.B[mv[1]]);
        animMove = mv;
        const res = engine.playMove(mv[0], mv[1]);
        playMoveSound(cap);
        if (res.check) playCheckSound();
        if (res.trapPrompt) {
          handleTrapPrompt();
          return;
        }
      }
      render();
    }, timing.move);
  };

  setTimeout(() => {
    if (gid !== gameId) return;
    let cardDelay = 0;

    if (engine.phase === 'MAIN') {
      const mainAct = chooseMainAction(engine, engine.aiLevel);
      if (mainAct.action === 'card') {
        const card = CARD_MAP[engine.hands[1][mainAct.handIdx]];
        const targetSq = sqName(mainAct.picks[mainAct.picks.length - 1]);
        playCardSound();
        const res = engine.playCard(mainAct.handIdx, mainAct.picks);
        const speedNote = card.speed === 'heavy' ? ' (Thay lượt)' : '';
        showCardSpotlight({
          actor: `Máy kích hoạt ${card.type.toUpperCase()}`,
          card,
          subtitle: `${card.name} tại ${targetSq}${speedNote}`,
          duration: timing.spotlight
        });
        render();
        if (res.trapPrompt) {
          busy = false;
          setTimeout(() => {
            if (gid === gameId) handleTrapPrompt();
          }, Math.min(1200, timing.spotlight));
          return;
        }
        cardDelay = timing.spotlight;
      } else if (mainAct.action === 'trap') {
        const card = CARD_MAP[engine.hands[1][mainAct.handIdx]];
        playCardSound();
        engine.setTrap(mainAct.handIdx);
        showCardSpotlight({
          actor: 'Máy',
          card,
          subtitle: 'Úp 1 lá Bẫy xuống sân',
          duration: timing.spotlight
        });
        render();
        cardDelay = timing.spotlight;
      } else {
        engine.enterBattlePhase();
        render();
      }
    }

    setTimeout(runBattleMove, cardDelay);
  }, timing.start);
}

// === Global Controls ===
document.addEventListener('pointerup', (ev) => {
  if (!engine || busy || selectedHandIdx !== null || selectedSq === null) return;
  const sqBtn = document.elementFromPoint(ev.clientX, ev.clientY)?.closest('#board button');
  if (!sqBtn) return;
  const target = Number(sqBtn.dataset.i);
  if (target !== selectedSq && getTargets().includes(target)) {
    handleSquareTap(target);
  }
});

$('toBattleBtn').onclick = () => {
  if (!engine || busy || !canControlSide(engine.side)) return;
  if (netMode === 'guest') {
    p2p.send({ type: 'ACTION', action: 'enterBattle' });
    return;
  }
  engine.enterBattlePhase();
  selectedHandIdx = null;
  pickedSquares = [];
  if (netMode === 'host') broadcastState({});
  render();
};

$('cycleCardBtn').onclick = () => {
  if (!engine || busy || selectedHandIdx === null || !canControlSide(engine.side)) return;
  if (netMode === 'guest') {
    p2p.send({ type: 'ACTION', action: 'cycleCard', handIdx: selectedHandIdx });
    selectedHandIdx = null;
    pickedSquares = [];
    return;
  }
  const res = engine.cycleCard(selectedHandIdx);
  if (res.ok) {
    playCardSound();
    selectedHandIdx = null;
    pickedSquares = [];
    if (netMode === 'host') broadcastState({ sound: 'card' });
  } else {
    engine.message = res.error;
  }
  render();
};

$('restartBtn').onclick = () => {
  if (netMode) return; // Disable local restart during P2P
  startGame(engine?.vsAI ? engine.aiLevel : 0);
};
$('backBtn').onclick = () => {
  gameId++;
  if (p2p) { p2p.close(); p2p = null; }
  netMode = null;
  mySide = null;
  $('menu').hidden = false;
  $('game').hidden = true;
  $('statusMsg').textContent = 'Kết hợp Cờ Vua 8×8 với Dung hợp, Phép thuật & Bẫy úp.';
};

$('themeBtn').onclick = () => {
  document.body.classList.toggle('theme-classic');
};

$('openRulesBtn').onclick = () => $('rulesDialog').showModal();
$('rulesCloseBtn').onclick = () => $('rulesDialog').close();

// === Graveyard Inspector ===
function openGraveyardModal(s) {
  if (!engine) return;
  $('graveTitle').textContent = `Nghĩa trang của ${engine.sideName(s)}`;
  const pieces = engine.graveyards[s];
  const cards = engine.cardGraveyards[s];
  const revivable = pieces.filter((t) => 'rnb'.includes(t));

  const pieceText = pieces.length
    ? pieces.map((t) => PIECE_NAMES_VI[t] || t).join(', ')
    : 'Chưa có quân cờ nào bị mất.';
  const reviveText = revivable.length
    ? revivable.map((t) => PIECE_NAMES_VI[t] || t).join(', ')
    : 'Không có (chỉ hồi sinh Xe / Tượng / Mã).';
  const cardText = cards.length
    ? cards.map((id) => CARD_MAP[id]?.name || id).join(', ')
    : 'Chưa có thẻ bài nào đã dùng.';

  $('graveContent').innerHTML = `
    <div><b>Quân cờ đã mất (${pieces.length}):</b> ${pieceText}</div>
    <div><b>Hồi Sinh Từ Mộ có thể gọi:</b> ${reviveText}</div>
    <div><b>Thẻ bài đã dùng / bị hủy (${cards.length}):</b> ${cardText}</div>
  `;
  $('graveDialog').showModal();
}

$('grave0').onclick = () => openGraveyardModal(0);
$('grave1').onclick = () => openGraveyardModal(1);
$('graveCloseBtn').onclick = () => $('graveDialog').close();

$('resumeBtn').onclick = () => {
  const saved = loadActiveMatch();
  if (!saved) return;
  gameId++;
  historySaved = false;
  currentModeLabel = saved.modeLabel || 'Tiếp tục';
  currentDeckNames = saved.deckNames || ['Mặc định', 'Mặc định'];
  engine = GameEngine.fromJSON(saved.engine);
  selectedSq = null;
  selectedHandIdx = null;
  pickedSquares = [];
  busy = false;
  animMove = null;
  $('menu').hidden = true;
  $('game').hidden = false;
  $('restartBtn').hidden = false;
  render();
  maybeRunAI();
};

updateResumeButton();

// === Online P2P Multiplayer ===
function broadcastState({ spotlight = null, sound = null } = {}) {
  if (netMode !== 'host' || !p2p) return;
  p2p.send({
    type: 'STATE',
    engine: engine.toJSON(),
    spotlight,
    sound
  });
}

function handleP2PMessage(data) {
  if (!data || !data.type) return;

  if (netMode === 'host') {
    if (data.type === 'HELLO') {
      const hostDeck = getDeckById($('deckSelect0').value);
      const guestDeck = Array.isArray(data.deck) ? data.deck : STARTER_DECKS[1].cards;
      gameId++;
      historySaved = false;
      currentModeLabel = 'Online P2P';
      currentDeckNames = ['Chủ phòng', 'Khách'];
      engine = new GameEngine({ vsAI: false, decks: [hostDeck, guestDeck] });
      mySide = 0;
      selectedSq = null;
      selectedHandIdx = null;
      pickedSquares = [];
      busy = false;
      $('onlineDialog').close();
      $('menu').hidden = true;
      $('game').hidden = false;
      $('restartBtn').hidden = true;
      broadcastState({});
      render();
      return;
    }

    if (data.type === 'ACTION' && engine) {
      if (data.action === 'trapDecision' && engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
        const pt = engine.pendingTrap;
        const trapCard = CARD_MAP[pt.trapId];
        const spotlight = data.activate
          ? { actor: 'Đối thủ (Đen) lật Bẫy!', cardId: trapCard.id, subtitle: trapCard.description }
          : null;
        if (data.activate) {
          playTrapSound();
          showCardSpotlight({ ...spotlight, card: trapCard });
        }
        engine.resolveTrapDecision(Boolean(data.activate));
        broadcastState({ spotlight, sound: data.activate ? 'trap' : null });
        render();
        return;
      }

      if (engine.side !== 1) return;

      if (data.action === 'enterBattle') {
        engine.enterBattlePhase();
        broadcastState({});
        render();
      } else if (data.action === 'cycleCard') {
        const res = engine.cycleCard(data.handIdx);
        if (res.ok) {
          playCardSound();
          broadcastState({ sound: 'card' });
        }
        render();
      } else if (data.action === 'setTrap') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.setTrap(data.handIdx);
        if (res.ok && card) {
          playCardSound();
          const spotlight = { actor: 'Đối thủ (Đen)', cardId: card.id, subtitle: 'Úp 1 lá Bẫy xuống sân' };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
        }
        render();
      } else if (data.action === 'playCard') {
        const card = CARD_MAP[engine.hands[1][data.handIdx]];
        const res = engine.playCard(data.handIdx, data.picks);
        if (res.ok && card) {
          playCardSound();
          const sq = sqName(data.picks[data.picks.length - 1]);
          const speedNote = card.speed === 'heavy' ? ' (Thay lượt)' : '';
          const spotlight = { actor: `Đối thủ kích hoạt ${card.type.toUpperCase()}`, cardId: card.id, subtitle: `${card.name} tại ${sq}${speedNote}` };
          showCardSpotlight({ ...spotlight, card });
          broadcastState({ spotlight, sound: 'card' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      } else if (data.action === 'playMove') {
        const cap = Boolean(engine.B[data.to]);
        const res = engine.playMove(data.from, data.to, data.promo);
        if (res.ok) {
          animMove = [data.from, data.to];
          playMoveSound(cap);
          broadcastState({ sound: cap ? 'cap' : 'move' });
          if (engine.phase === 'TRAP_PROMPT') handleTrapPrompt();
        }
        render();
      }
    }
    return;
  }

  if (netMode === 'guest' && data.type === 'STATE') {
    engine = GameEngine.fromJSON(data.engine, true);
    mySide = 1;
    selectedSq = null;
    selectedHandIdx = null;
    pickedSquares = [];
    busy = false;
    $('onlineDialog').close();
    $('menu').hidden = true;
    $('game').hidden = false;
    $('restartBtn').hidden = true;
    if (data.sound === 'card') playCardSound();
    else if (data.sound === 'trap') playTrapSound();
    else if (data.sound === 'cap') playMoveSound(true);
    else if (data.sound === 'move') playMoveSound(false);
    if (data.spotlight) {
      const card = CARD_MAP[data.spotlight.cardId];
      if (card) showCardSpotlight({ ...data.spotlight, card });
    }
    if (engine.phase === 'TRAP_PROMPT' && engine.pendingTrap?.trapOwner === 1) {
      handleTrapPrompt();
    } else {
      render();
    }
  }
}

function initP2PClient() {
  if (p2p) p2p.close();
  p2p = new P2PClient({
    onStatus: (txt) => { $('onlineStatus').textContent = txt; },
    onOpen: () => {
      if (netMode === 'guest') {
        const guestDeck = getDeckById($('deckSelect0').value);
        p2p.send({ type: 'HELLO', deck: guestDeck });
      }
    },
    onMessage: handleP2PMessage,
    onClose: () => {
      if (engine) {
        engine.message = 'Đối thủ đã ngắt kết nối P2P.';
        render();
      }
    },
    onError: (err) => {
      $('onlineStatus').textContent = err;
    }
  });
}

$('openOnlineBtn').onclick = () => {
  $('onlineStatus').textContent = 'Tạo phòng mới để lấy mã gửi bạn bè, hoặc nhập mã phòng để tham gia.';
  $('hostRoomCode').textContent = '';
  $('copyRoomLinkBtn').hidden = true;
  $('onlineDialog').showModal();
};

$('createRoomBtn').onclick = () => {
  netMode = 'host';
  mySide = 0;
  initP2PClient();
  const code = generateRoomCode();
  try {
    p2p.hostRoom(code);
    $('hostRoomCode').textContent = `Mã phòng: ${code}`;
    $('copyRoomLinkBtn').hidden = false;
    $('copyRoomLinkBtn').onclick = () => {
      const url = `${location.origin}${location.pathname}?room=${code}`;
      navigator.clipboard?.writeText(url);
      $('onlineStatus').textContent = `Đã copy link mời: ${url}`;
    };
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('joinRoomBtn').onclick = () => {
  const code = $('joinRoomInput').value.trim();
  if (!code) {
    $('onlineStatus').textContent = 'Vui lòng nhập mã phòng.';
    return;
  }
  netMode = 'guest';
  mySide = 1;
  initP2PClient();
  try {
    p2p.joinRoom(code);
  } catch (e) {
    $('onlineStatus').textContent = e.message;
  }
};

$('onlineCloseBtn').onclick = () => {
  if (p2p && !engine) {
    p2p.close();
    p2p = null;
    netMode = null;
  }
  $('onlineDialog').close();
};

// Auto-open Online modal if invited via ?room=COBAI-XXXX
const urlRoom = new URLSearchParams(location.search).get('room');
if (urlRoom) {
  $('joinRoomInput').value = urlRoom.toUpperCase();
  $('onlineDialog').showModal();
}

document.querySelectorAll('[data-mode]').forEach((btn) => {
  btn.onclick = () => startGame(Number(btn.dataset.mode));
});

// === Match History Modal ===
function renderHistoryModal() {
  const history = loadMatchHistory();
  const stats = getMatchStats(history);
  $('historyStats').innerHTML = `
    <span class="zone-badge">Tổng: <b>${stats.total}</b></span>
    <span class="zone-badge badge-win">Thắng: <b>${stats.wins}</b></span>
    <span class="zone-badge badge-loss">Thua: <b>${stats.losses}</b></span>
    <span class="zone-badge badge-draw">Hòa: <b>${stats.draws}</b></span>
  `;

  const listEl = $('historyList');
  if (!history.length) {
    listEl.innerHTML = `<div style="color:var(--muted);padding:12px 0;">Chưa có ván đấu nào được lưu.</div>`;
    return;
  }

  listEl.innerHTML = '';
  history.forEach((item) => {
    const div = document.createElement('div');
    div.className = 'history-item';
    const badgeClass =
      item.result === 'win' || item.result === 'pvp_w'
        ? 'badge-win'
        : item.result === 'draw'
          ? 'badge-draw'
          : 'badge-loss';
    const dateStr = new Date(item.timestamp).toLocaleString('vi-VN');
    div.innerHTML = `
      <div class="history-head">
        <span class="${badgeClass}">${item.resultText || item.result}</span>
        <span style="color:var(--muted);font-weight:400;font-size:11px;">${dateStr}</span>
      </div>
      <div style="color:var(--muted);margin-top:3px;">
        ${item.modeLabel} · ${item.turns} lượt · ${item.logs.length} hành động
      </div>
      <details style="margin-top:6px;">
        <summary style="cursor:pointer;color:var(--accent);">Xem chi tiết nước đi (${item.logs.length})</summary>
        <div class="history-logs">${item.logs.length ? item.logs.join(' → ') : 'Không có dữ liệu.'}</div>
      </details>
    `;
    listEl.appendChild(div);
  });
}

$('openHistoryBtn').onclick = () => {
  renderHistoryModal();
  $('historyDialog').showModal();
};
$('historyClearBtn').onclick = () => {
  clearMatchHistory();
  renderHistoryModal();
};
$('historyCloseBtn').onclick = () => $('historyDialog').close();

populateDeckSelects();
