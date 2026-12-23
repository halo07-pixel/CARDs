/**
 * Core Chess rules and board representation for Chess x Yu-Gi-Oh.
 * Side 0 = White (bottom, rows 6-7 -> moves up r-1)
 * Side 1 = Black (top, rows 0-1 -> moves down r+1)
 */

export const PIECE_VALUES = {
  p: 1,
  n: 3,
  b: 3,
  r: 5,
  q: 9,
  k: 1000,
  a: 7, // Archbishop (Bishop + Knight)
  c: 9  // Chancellor (Rook + Knight)
};

export const PIECE_NAMES_VI = {
  p: 'Tốt',
  n: 'Mã',
  b: 'Tượng',
  r: 'Xe',
  q: 'Hậu',
  k: 'Vua',
  a: 'Tổng Giám Mục',
  c: 'Tể Tướng'
};

export const KNIGHT_DIRS = [
  [1, 2], [2, 1], [-1, 2], [-2, 1],
  [1, -2], [2, -1], [-1, -2], [-2, -1]
];
export const DIAG_DIRS = [[1, 1], [1, -1], [-1, 1], [-1, -1]];
export const ORTHO_DIRS = [[1, 0], [-1, 0], [0, 1], [0, -1]];

export const row = (i) => i >> 3;
export const col = (i) => i & 7;
export const sqName = (i) => 'abcdefgh'[i & 7] + (8 - (i >> 3));
export const isAdjacent = (i, j) =>
  i !== j && Math.abs(row(i) - row(j)) < 2 && Math.abs(col(i) - col(j)) < 2;

export function createInitialBoard() {
  const B = Array(64).fill(null);
  B.ep = null;
  const backRank = ['r', 'n', 'b', 'q', 'k', 'b', 'n', 'r'];
  backRank.forEach((t, c) => {
    B[c] = { s: 1, t, m: 0 };
    B[8 + c] = { s: 1, t: 'p', m: 0 };
    B[48 + c] = { s: 0, t: 'p', m: 0 };
    B[56 + c] = { s: 0, t, m: 0 };
  });
  return B;
}

export function cloneBoard(B) {
  const n = B.map((p) => (p ? { ...p } : null));
  n.ep = null;
  return n;
}

export function cloneBoardPreserveEp(B) {
  const n = B.map((p) => (p ? { ...p } : null));
  n.ep = B.ep ?? null;
  return n;
}

/**
 * Generates pseudo-legal target square indices for piece at `i`.
 * Respects `frozen` (cannot move), `el` (Elite pawn moves/captures like king too),
 * and target `sh` (Fortress shield: cannot be captured straight ahead on same file).
 */
export function pseudoMoves(B, i, ignoreFrozen = false) {
  const p = B[i];
  if (!p) return [];
  if (!ignoreFrozen && p.frozen) return [];

  const out = [];
  const f = p.s ? 1 : -1;
  const r = row(i);
  const c = col(i);

  const add = (nr, nc, mode) => {
    if (nr < 0 || nr > 7 || nc < 0 || nc > 7) return false;
    const j = nr * 8 + nc;
    const t = B[j];
    if (t && t.s === p.s) return false;
    if (t && mode === 'move') return false;
    if (!t && mode === 'eat') return true;
    // Fortress shield: target with `sh` cannot be captured from straight ahead
    if (t && t.sh && c === nc && (t.s ? r > nr : r < nr)) return false;
    out.push(j);
    return !t;
  };

  if (p.t === 'p') {
    if (add(r + f, c, 'move') && r === (p.s ? 1 : 6)) {
      add(r + 2 * f, c, 'move');
    }
    add(r + f, c - 1, 'eat');
    add(r + f, c + 1, 'eat');
    if (
      B.ep != null &&
      row(B.ep) === (p.s ? 5 : 2) &&
      row(B.ep) === r + f &&
      Math.abs(col(B.ep) - c) === 1
    ) {
      out.push(B.ep);
    }
    if (p.el) {
      [...ORTHO_DIRS, ...DIAG_DIRS].forEach(([dx, dy]) => add(r + dx, c + dy));
    }
  }

  if ('nac'.includes(p.t)) {
    KNIGHT_DIRS.forEach(([dx, dy]) => add(r + dx, c + dy));
  }

  if (p.t === 'k') {
    [...ORTHO_DIRS, ...DIAG_DIRS].forEach(([dx, dy]) => add(r + dx, c + dy));
    if (!p.m && c === 4) {
      for (const [rc, path, to] of [
        [7, [5, 6], 6],
        [0, [3, 2, 1], 2]
      ]) {
        const q = B[r * 8 + rc];
        if (q && q.s === p.s && q.t === 'r' && !q.m && !q.frozen && path.every((x) => !B[r * 8 + x])) {
          out.push(r * 8 + to);
        }
      }
    }
  }

  const lines = [
    ...('bqa'.includes(p.t) ? DIAG_DIRS : []),
    ...('rqc'.includes(p.t) ? ORTHO_DIRS : [])
  ];
  lines.forEach(([dx, dy]) => {
    for (let k = 1; add(r + dx * k, c + dy * k); k++);
  });

  return [...new Set(out)];
}

/**
 * Applies a move from `i` to `j` on a cloned board (clearing `ep` unless double-pawn push).
 */
export function applyMove(B, i, j, promo) {
  const n = cloneBoard(B);
  const p = { ...n[i], m: 1 };
  const t = n[j];

  if (p.t === 'p' && row(j) === (p.s ? 7 : 0)) {
    p.t = promo || 'q';
    delete p.el;
    delete p.bomb;
  }

  n[i] = null;
  n[j] = p;

  // En passant capture
  if (p.t === 'p' && j === B.ep) {
    const taken = j + (p.s ? -8 : 8);
    if (n[taken]?.bomb) n[j] = null; // Martyr also blows up an en passant attacker
    n[taken] = null;
  }
  // Double pawn push sets ep
  if (p.t === 'p' && Math.abs(j - i) === 16) {
    n.ep = (i + j) / 2;
  }
  // Castling rook move
  if (p.t === 'k' && Math.abs(j - i) === 2) {
    const rookFrom = j > i ? i + 3 : i - 4;
    n[(i + j) / 2] = { ...n[rookFrom], m: 1 };
    n[rookFrom] = null;
  }
  // Martyr bomb: attacker also destroyed
  if (t && t.bomb) {
    n[j] = null;
  }

  return n;
}

export const hasKing = (B, s) => B.some((p) => p && p.s === s && p.t === 'k');

export function inCheck(B, s) {
  const k = B.findIndex((p) => p && p.s === s && p.t === 'k');
  if (k < 0) return true;
  // Frozen enemy pieces cannot deliver check? In Yu-Gi-Oh Freeze locks movement,
  // so a frozen piece cannot capture the king next turn.
  return B.some((p, i) => p && p.s !== s && pseudoMoves(B, i).includes(k));
}

export function legalMoves(B, i) {
  const p = B[i];
  if (!p || p.frozen) return [];
  return pseudoMoves(B, i).filter((j) => {
    if (B[j]?.t === 'k') return false; // Never allow direct king capture in legal moves
    if (
      p.t === 'k' &&
      Math.abs(j - i) === 2 &&
      (inCheck(B, p.s) || inCheck(applyMove(B, i, (i + j) / 2), p.s))
    ) {
      return false;
    }
    const n = applyMove(B, i, j);
    return hasKing(n, p.s) && !inCheck(n, p.s);
  });
}

export function hasAnyLegalMove(B, s) {
  return B.some((p, i) => p && p.s === s && legalMoves(B, i).length > 0);
}

export function getBoardSignature(B, side, extraSig = '') {
  return (
    side +
    '|' +
    (B.ep ?? '') +
    '|' +
    extraSig +
    '|' +
    B.map((p) =>
      p
        ? p.s +
          p.t +
          (p.sh ? 's' : '') +
          (p.bomb ? 'b' : '') +
          (p.el ? 'e' : '') +
          (p.frozen ? 'f' : '') +
          ('kr'.includes(p.t) && !p.m ? 'c' : '')
        : ''
    ).join(',')
  );
}

export function checkDrawReason(B, side, halfMoves, seenMap, extraSig = '') {
  const key = getBoardSignature(B, side, extraSig);
  seenMap[key] = (seenMap[key] || 0) + 1;
  if (seenMap[key] >= 3) return 'lặp lại thế cờ 3 lần';
  if (halfMoves >= 100) return 'luật 50 nước';

  const nonKings = B.map((p, i) =>
    p && p.t !== 'k' ? { t: p.t, c: (row(i) + col(i)) % 2 } : null
  ).filter(Boolean);

  if (
    !nonKings.length ||
    (nonKings.length === 1 && 'nb'.includes(nonKings[0].t)) ||
    nonKings.every((q) => q.t === 'b' && q.c === nonKings[0].c)
  ) {
    return 'không đủ quân để chiếu hết';
  }
  return null;
}
