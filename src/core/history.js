/**
 * Match History persistence in localStorage (Zero-Cost).
 */

const HISTORY_KEY = 'chess_yugioh_match_history_v1';
const MAX_RECORDS = 50;

export function loadMatchHistory() {
  try {
    const raw = localStorage.getItem(HISTORY_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export function saveMatchRecord(record) {
  const list = loadMatchHistory();
  const entry = {
    id: record.id || String(Date.now()),
    timestamp: record.timestamp || new Date().toISOString(),
    modeLabel: record.modeLabel || 'Không rõ',
    deck0Name: record.deck0Name || 'Mặc định',
    deck1Name: record.deck1Name || 'Mặc định',
    result: record.result, // 'win' | 'loss' | 'draw' | 'pvp_w' | 'pvp_b'
    resultText: record.resultText || '',
    turns: record.turns || 1,
    logs: Array.isArray(record.logs) ? record.logs : []
  };
  list.unshift(entry);
  if (list.length > MAX_RECORDS) list.length = MAX_RECORDS;
  try {
    localStorage.setItem(HISTORY_KEY, JSON.stringify(list));
  } catch {
    // ignore quota errors
  }
  return entry;
}

export function clearMatchHistory() {
  try {
    localStorage.removeItem(HISTORY_KEY);
  } catch {
    // ignore
  }
}

/**
 * Result of a finished match. vsAI and Online are seen from the local player's side;
 * a shared-screen match records which colour won.
 */
export function resultCode(winner, { vsAI, mySide }) {
  if (winner === 'draw') return 'draw';
  const me = vsAI ? 0 : mySide;
  if (me == null) return winner === 0 ? 'pvp_w' : 'pvp_b';
  return winner === me ? 'win' : 'loss';
}

export function getMatchStats(history) {
  const stats = { total: history.length, wins: 0, losses: 0, draws: 0 };
  for (const item of history) {
    if (item.result === 'win' || item.result === 'pvp_w') stats.wins++;
    else if (item.result === 'loss' || item.result === 'pvp_b') stats.losses++;
    else stats.draws++;
  }
  return stats;
}
