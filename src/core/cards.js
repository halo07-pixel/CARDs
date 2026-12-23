/**
 * 16-Card Catalog & Card DSL for Chess x Yu-Gi-Oh.
 * Categories:
 * - 'fusion': Summon / Fusion / Tribute monsters
 * - 'spell': Immediate tactical spells
 * - 'trap': Set face-down in Trap Zone, trigger on opponent actions
 */

import { row, isAdjacent, inCheck, cloneBoardPreserveEp } from './chess.js';

const ownPawn = (B, pk, i) => B[i]?.t === 'p';
const twoMovedAdjacent = (types) => (B, pk, i) => {
  const p = B[i];
  if (!p || !p.m) return false;
  if (!pk.length) return types.includes(p.t);
  return isAdjacent(pk[0], i) && p.t === types.replace(B[pk[0]].t, '');
};

const becomePiece = (t, extra = {}) => (B, pk) => {
  const s = B[pk[0]].s;
  const targetSq = pk[pk.length - 1];
  pk.forEach((idx) => {
    B[idx] = null;
  });
  B[targetSq] = { s, t, m: 1, ...extra };
  return { summonedSq: targetSq };
};

export const CARDS = [
  // === FUSION / TRIBUTE (6) ===
  {
    id: 'cavalry',
    name: 'Kỵ Binh',
    type: 'fusion',
    badge: '★ 3',
    art: 'assets/cards/cavalry.jpg',
    picks: 1,
    description: 'Hiến 1 Tốt để triệu hồi Mã tại ô đó.',
    canPick: ownPawn,
    resolve: becomePiece('n')
  },
  {
    id: 'crusade',
    name: 'Thánh Chiến',
    type: 'fusion',
    badge: '★ 3',
    art: 'assets/cards/crusade.jpg',
    picks: 2,
    description: 'Hiến 2 Tốt bất kỳ để triệu hồi Tượng tại ô chọn sau.',
    canPick: ownPawn,
    resolve: becomePiece('b')
  },
  {
    id: 'fortress',
    name: 'Pháo Đài',
    type: 'fusion',
    speed: 'heavy',
    badge: '★ 5',
    art: 'assets/cards/fortress.jpg',
    picks: 2,
    description: 'Hiến 2 Tốt đứng kề để triệu hồi Xe có Khiên (▲ không bị ăn từ thẳng phía trước).',
    canPick: (B, pk, i) => B[i]?.t === 'p' && (!pk.length || isAdjacent(pk[0], i)),
    resolve: becomePiece('r', { sh: 1 })
  },
  {
    id: 'archbishop',
    name: 'Tổng Giám Mục',
    type: 'fusion',
    speed: 'heavy',
    badge: '★ 7',
    art: 'assets/cards/archbishop.jpg',
    picks: 2,
    description: 'Dung hợp Mã + Tượng đứng kề (đã đi) thành Tượng+Mã. Tối đa 1 quân trên bàn.',
    canPick: (B, pk, i, side) =>
      !B.some((q) => q && q.s === side && q.t === 'a') && twoMovedAdjacent('nb')(B, pk, i),
    resolve: becomePiece('a')
  },
  {
    id: 'chancellor',
    name: 'Tể Tướng',
    type: 'fusion',
    speed: 'heavy',
    badge: '★ 9',
    art: 'assets/cards/chancellor.jpg',
    picks: 2,
    description: 'Dung hợp Xe + Mã đứng kề (đã đi) thành Xe+Mã. Tối đa 1 quân trên bàn.',
    canPick: (B, pk, i, side) =>
      !B.some((q) => q && q.s === side && q.t === 'c') && twoMovedAdjacent('rn')(B, pk, i),
    resolve: becomePiece('c')
  },
  {
    id: 'queen_return',
    name: 'Nữ Hoàng Trở Lại',
    type: 'fusion',
    speed: 'heavy',
    badge: '★ 9',
    art: 'assets/cards/queen_return.jpg',
    picks: 3,
    description: 'Khi đã mất Hậu: hiến 3 quân (trừ Vua) để triệu hồi lại Hậu.',
    canPick: (B, pk, i) => {
      const p = B[i];
      return p && p.t !== 'k' && !B.some((q) => q && q.s === p.s && q.t === 'q');
    },
    resolve: becomePiece('q')
  },

  // === SPELL (6) ===
  {
    id: 'elite',
    name: 'Tinh Nhuệ',
    type: 'spell',
    badge: '✦',
    art: 'assets/cards/elite.jpg',
    picks: 1,
    description: 'Chọn 1 Tốt: được đi và ăn thêm 8 ô xung quanh như Vua (★).',
    canPick: (B, pk, i) => B[i]?.t === 'p' && !B[i].el,
    resolve: (B, [i]) => {
      B[i] = { ...B[i], el: 1 };
    }
  },
  {
    id: 'martyr',
    name: 'Tử Sĩ',
    type: 'spell',
    badge: '✦',
    picks: 1,
    description: 'Chọn 1 Tốt đã qua nửa bàn: ai ăn nó sẽ bị tiêu diệt cùng (✸).',
    canPick: (B, pk, i) => {
      const p = B[i];
      return p && p.t === 'p' && !p.bomb && (p.s ? row(i) > 3 : row(i) < 4);
    },
    resolve: (B, [i]) => {
      B[i] = { ...B[i], bomb: 1 };
    }
  },
  {
    id: 'switch_places',
    name: 'Hoán Đổi Vị Trí',
    type: 'spell',
    badge: '✦',
    art: 'assets/cards/switch_places.jpg',
    picks: 2,
    description: 'Đổi chỗ 2 quân bất kỳ của bạn (không làm Vua bị chiếu, không đưa Tốt vào hàng đầu hoặc hàng cuối).',
    canPick: (B, pk, i) => {
      if (!B[i]) return false;
      if (!pk.length) return true;
      const edge = (sq) => row(sq) === 0 || row(sq) === 7;
      return !(B[pk[0]].t === 'p' && edge(i)) && !(B[i].t === 'p' && edge(pk[0]));
    },
    resolve: (B, [i, j]) => {
      const tmp = B[i];
      B[i] = { ...B[j], m: 1 };
      B[j] = { ...tmp, m: 1 };
    }
  },
  {
    id: 'freeze',
    name: 'Băng Giá',
    type: 'spell',
    badge: '✦',
    picks: 1,
    targetMode: 'enemy',
    description: 'Đóng băng 1 quân thường (Tốt/Mã/Tượng/Xe) của địch — khóa đi 1 lượt (❄).',
    canPick: (B, pk, i, side) => {
      const p = B[i];
      return p && p.s !== side && 'pnbr'.includes(p.t) && !p.frozen;
    },
    resolve: (B, [i]) => {
      B[i] = { ...B[i], frozen: 1 };
    }
  },
  {
    id: 'monster_reborn',
    name: 'Hồi Sinh Từ Mộ',
    type: 'spell',
    speed: 'heavy',
    badge: '✦',
    art: 'assets/cards/monster_reborn.jpg',
    picks: 1,
    targetMode: 'empty_home',
    description: 'Chọn ô trống ở 2 hàng sân nhà để hồi sinh Xe/Tượng/Mã mạnh nhất từ Mộ.',
    canPick: (B, pk, i, side, graveyard = []) => {
      if (B[i] !== null) return false;
      const r = row(i);
      const inHome = side === 0 ? r >= 6 : r <= 1;
      if (!inHome) return false;
      return graveyard.some((t) => 'rnb'.includes(t));
    },
    resolve: (B, [i], side, graveyard = []) => {
      const priority = ['r', 'b', 'n'];
      let pickedType = null;
      for (const t of priority) {
        const idx = graveyard.indexOf(t);
        if (idx !== -1) {
          pickedType = graveyard.splice(idx, 1)[0];
          break;
        }
      }
      if (pickedType) {
        B[i] = { s: side, t: pickedType, m: 1 };
      }
      return { summonedSq: i };
    }
  },
  {
    id: 'gust',
    name: 'Cuồng Phong',
    type: 'spell',
    badge: '✦',
    art: 'assets/cards/gust.jpg',
    picks: 1,
    targetMode: 'enemy',
    description: 'Đẩy lùi 1 quân đối phương (trừ Vua) lùi lại 1 ô về phía sân họ nếu ô đó trống.',
    canPick: (B, pk, i, side) => {
      const p = B[i];
      if (!p || p.s === side || p.t === 'k') return false;
      const pushDir = p.s === 1 ? -1 : 1; // push back toward enemy back rank
      const nr = row(i) + pushDir;
      if (nr < 0 || nr > 7) return false;
      const dest = nr * 8 + (i & 7);
      return B[dest] === null;
    },
    resolve: (B, [i]) => {
      const p = B[i];
      const pushDir = p.s === 1 ? -1 : 1;
      const dest = (row(i) + pushDir) * 8 + (i & 7);
      B[dest] = { ...p, m: 1 };
      B[i] = null;
    }
  },

  // === TRAP (4) ===
  {
    id: 'mirror_force',
    name: 'Gương Phản Đòn',
    type: 'trap',
    badge: '⛨',
    art: 'assets/cards/mirror_force.jpg',
    trigger: 'on_enemy_capture',
    description: 'Bẫy úp: Khi đối phương ăn quân (không phải Tốt) của bạn, tiêu diệt luôn quân tấn công (trừ Vua; không dùng được nếu việc đó làm Vua địch bị chiếu).',
    canTrigger: (ctx) => ctx.captured && ctx.captured.t !== 'p' && ctx.attackerSurvives && ctx.movingPiece?.t !== 'k'
  },
  {
    id: 'trap_hole',
    name: 'Hố Sập',
    type: 'trap',
    badge: '⛨',
    art: 'assets/cards/trap_hole.jpg',
    trigger: 'on_enemy_enter_half',
    description: 'Bẫy úp: Khi quân địch tiến vào nửa bàn bên bạn (trừ Vua), khóa quân đó hết lượt kế tiếp của chủ quân và xóa buff.',
    canTrigger: (ctx) => ctx.enteredHalf && ctx.movedPiece && ctx.movedPiece.t !== 'k'
  },
  {
    id: 'negate_attack',
    name: 'Khiên Thánh',
    type: 'trap',
    badge: '⛨',
    trigger: 'on_enemy_capture',
    description: 'Bẫy úp: Khi đối phương định ăn Hậu hoặc Xe của bạn, vô hiệu hóa đòn ăn đó (không dùng được nếu việc đó làm Vua địch bị chiếu).',
    canTrigger: (ctx) => ctx.captured && ('qr'.includes(ctx.captured.t) || ctx.captured.t === 'c')
  },
  {
    id: 'magic_jammer',
    name: 'Phản Phép',
    type: 'trap',
    badge: '⛨',
    art: 'assets/cards/magic_jammer.jpg',
    trigger: 'on_enemy_spell',
    description: 'Bẫy úp: Khi đối phương kích hoạt Spell, vô hiệu hóa hoàn toàn lá Spell đó.',
    canTrigger: (ctx) => ctx.card && ctx.card.type === 'spell'
  }
];

export const CARD_MAP = Object.fromEntries(CARDS.map((c) => [c.id, c]));

/**
 * Computes valid square picks for a manual (fusion / spell) card.
 */
export function getValidCardPicks(B, side, cardId, pk = [], graveyard = []) {
  const c = CARD_MAP[cardId];
  if (!c || c.type === 'trap') return [];

  const mode = c.targetMode || 'own';
  const indices = [];
  for (let i = 0; i < 64; i++) {
    if (pk.includes(i)) continue;
    if (mode === 'own' && (!B[i] || B[i].s !== side)) continue;
    if (mode === 'enemy' && (!B[i] || B[i].s === side)) continue;
    if (mode === 'empty_home' && B[i] !== null) continue;

    if (!c.canPick(B, pk, i, side, graveyard)) continue;

    const next = [...pk, i];
    if (next.length < c.picks) {
      if (getValidCardPicks(B, side, cardId, next, graveyard).length > 0) {
        indices.push(i);
      }
    } else {
      const testBoard = cloneBoardPreserveEp(B);
      const testGrave = [...graveyard];
      c.resolve(testBoard, next, side, testGrave);
      if (!inCheck(testBoard, side)) {
        indices.push(i);
      }
    }
  }
  return indices;
}

export function getCardCombos(B, side, cardId, graveyard = [], pk = []) {
  const picks = getValidCardPicks(B, side, cardId, pk, graveyard);
  const c = CARD_MAP[cardId];
  if (!c) return [];
  return picks.flatMap((i) =>
    pk.length + 1 < c.picks
      ? getCardCombos(B, side, cardId, graveyard, [...pk, i])
      : [[...pk, i]]
  );
}
