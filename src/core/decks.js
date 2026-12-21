/**
 * Starter Decks & LocalStorage Custom Deck Persistence (Zero-Cost).
 * Each deck has 20 cards, max 3 copies per card.
 */

import { CARD_MAP } from './cards.js';

export const DECK_SIZE = 20;
export const MAX_COPIES = 3;
const STORAGE_KEY = 'chess_yugioh_custom_decks_v1';

export const STARTER_DECKS = [
  {
    id: 'fusion_empire',
    name: 'Đế Chế Dung Hợp',
    description: 'Tập trung hiến tế Tốt và dung hợp Tổng Giám Mục / Tể Tướng.',
    cards: [
      'cavalry', 'cavalry', 'cavalry',
      'crusade', 'crusade',
      'fortress', 'fortress',
      'archbishop', 'archbishop',
      'chancellor', 'chancellor',
      'queen_return',
      'elite', 'elite',
      'switch_places', 'switch_places',
      'monster_reborn', 'monster_reborn',
      'mirror_force', 'negate_attack'
    ]
  },
  {
    id: 'trap_control',
    name: 'Bẫy & Phản Công',
    description: 'Khống chế đối thủ bằng Bẫy úp, Băng Giá và Cuồng Phong.',
    cards: [
      'mirror_force', 'mirror_force', 'mirror_force',
      'trap_hole', 'trap_hole', 'trap_hole',
      'negate_attack', 'negate_attack',
      'magic_jammer', 'magic_jammer',
      'freeze', 'freeze', 'freeze',
      'gust', 'gust',
      'martyr', 'martyr',
      'cavalry', 'fortress', 'monster_reborn'
    ]
  },
  {
    id: 'balanced_duel',
    name: 'Huyết Chiến Cân Bằng',
    description: 'Cân bằng giữa Tấn công, Phép hỗ trợ và Bẫy phòng thủ.',
    cards: [
      'cavalry', 'cavalry',
      'fortress', 'fortress',
      'archbishop', 'chancellor',
      'queen_return',
      'elite', 'elite',
      'martyr', 'martyr',
      'switch_places', 'freeze', 'monster_reborn', 'gust',
      'mirror_force', 'trap_hole', 'negate_attack', 'magic_jammer',
      'crusade'
    ]
  }
];

export function validateDeck(cardIds) {
  if (!Array.isArray(cardIds) || cardIds.length !== DECK_SIZE) {
    return { ok: false, error: `Bộ bài phải có đúng ${DECK_SIZE} lá.` };
  }
  const counts = {};
  for (const id of cardIds) {
    if (!CARD_MAP[id]) return { ok: false, error: `Không tìm thấy lá bài "${id}".` };
    counts[id] = (counts[id] || 0) + 1;
    if (counts[id] > MAX_COPIES) {
      return { ok: false, error: `Lá "${CARD_MAP[id].name}" vượt quá giới hạn ${MAX_COPIES} bản.` };
    }
  }
  return { ok: true };
}

export function loadSavedDeck() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    if (validateDeck(parsed).ok) return parsed;
  } catch {
    // ignore storage errors
  }
  return null;
}

export function saveCustomDeck(cardIds) {
  const check = validateDeck(cardIds);
  if (!check.ok) return check;
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(cardIds));
    return { ok: true };
  } catch {
    return { ok: false, error: 'Không thể lưu vào localStorage.' };
  }
}

export function shuffleDeck(cardIds) {
  const arr = [...cardIds];
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [arr[i], arr[j]] = [arr[j], arr[i]];
  }
  return arr;
}
