/**
 * Card-aware Alpha-Beta AI for Chess x Yu-Gi-Oh.
 * Handles Main Phase (cards + setting traps), Battle Phase (chess moves),
 * and Trap Response Window decisions.
 */

import {
  PIECE_VALUES,
  row,
  col,
  pseudoMoves,
  applyMove,
  hasKing,
  legalMoves,
  hasAnyLegalMove,
  cloneBoardPreserveEp
} from './chess.js';
import { CARD_MAP, getCardCombos } from './cards.js';

export function scoreBoard(B) {
  let v = 0;
  for (let i = 0; i < 64; i++) {
    const p = B[i];
    if (!p) continue;
    const centerBonus = p.t === 'k' ? 0 : 14 - 2 * (Math.abs(3.5 - row(i)) + Math.abs(3.5 - col(i)));
    const buffBonus = (p.el ? 60 : 0) + (p.bomb ? 55 : 0) + (p.sh ? 65 : 0) - (p.frozen ? 90 : 0);
    const val = PIECE_VALUES[p.t] * 100 + centerBonus + buffBonus;
    v += p.s === 1 ? val : -val;
  }
  return v;
}

function allPseudoMoves(B, s) {
  const list = [];
  for (let i = 0; i < 64; i++) {
    const p = B[i];
    if (p && p.s === s) {
      for (const j of pseudoMoves(B, i)) {
        list.push([i, j]);
      }
    }
  }
  return list.sort((a, b) => (B[b[1]] ? PIECE_VALUES[B[b[1]].t] : 0) - (B[a[1]] ? PIECE_VALUES[B[a[1]].t] : 0));
}

function alphaBeta(B, depth, s, alpha, beta) {
  if (!hasKing(B, 0)) return 1e6 + depth;
  if (!hasKing(B, 1)) return -1e6 - depth;
  if (depth <= 0) return scoreBoard(B);

  const moves = allPseudoMoves(B, s);
  if (!moves.length) return scoreBoard(B);

  if (s === 1) {
    let maxEval = -Infinity;
    for (const [i, j] of moves) {
      const val = alphaBeta(applyMove(B, i, j), depth - 1, 0, alpha, beta);
      maxEval = Math.max(maxEval, val);
      alpha = Math.max(alpha, val);
      if (alpha >= beta) break;
    }
    return maxEval;
  } else {
    let minEval = Infinity;
    for (const [i, j] of moves) {
      const val = alphaBeta(applyMove(B, i, j), depth - 1, 1, alpha, beta);
      minEval = Math.min(minEval, val);
      beta = Math.min(beta, val);
      if (alpha >= beta) break;
    }
    return minEval;
  }
}

/**
 * Decides whether AI should play/set a card in MAIN phase before moving.
 * Returns { action: 'card' | 'trap' | 'skip', handIdx?, picks? }
 */
export function chooseMainAction(engine, level = 2) {
  const s = engine.side;
  const hand = engine.hands[s];
  if (!hand.length || engine.usedMainCard) return { action: 'skip' };

  const baseScore = scoreBoard(engine.B);
  // Opportunity cost baseline for Heavy Cards (which skip Battle Phase)
  const bestRegularMove = chooseBattleMove(engine, Math.min(2, level));
  const bestBattleScore = bestRegularMove
    ? scoreBoard(applyMove(engine.B, bestRegularMove[0], bestRegularMove[1]))
    : baseScore;

  let bestAction = { action: 'skip' };
  // Without a legal move a card is the only way out: take the best one, whatever it costs
  const mustPlayCard = !hasAnyLegalMove(engine.B, s);
  let bestGain = mustPlayCard ? -Infinity : level === 3 ? 25 : 40;

  // Evaluate Fusion & Spell cards
  hand.forEach((cardId, handIdx) => {
    const c = CARD_MAP[cardId];
    if (!c || c.type === 'trap') return;
    if (engine.turn === 1 && s === 0 && (cardId === 'freeze' || cardId === 'gust')) return;
    const combos = getCardCombos(engine.B, s, cardId, engine.graveyards[s]);
    const sample = combos.slice(0, 24);
    const refScore = c.speed === 'heavy' ? bestBattleScore : baseScore;

    for (const picks of sample) {
      const testB = cloneBoardPreserveEp(engine.B);
      const testGrave = [...engine.graveyards[s]];
      c.resolve(testB, picks, s, testGrave);
      const evalScore = alphaBeta(testB, Math.max(0, level - 2), 1 - s, -Infinity, Infinity);
      const gain = s === 1 ? evalScore - refScore : refScore - evalScore;
      if (gain > bestGain) {
        bestGain = gain;
        bestAction = { action: 'card', handIdx, picks };
      }
    }
  });

  if (bestAction.action === 'card') return bestAction;

  // Otherwise set a Trap if Trap Zone has room
  if (engine.traps[s].length < 2) {
    const trapIdx = hand.findIndex((id) => CARD_MAP[id]?.type === 'trap');
    if (trapIdx !== -1) {
      return { action: 'trap', handIdx: trapIdx };
    }
  }

  return { action: 'skip' };
}

/**
 * Picks the best legal chess move in BATTLE phase.
 */
export function chooseBattleMove(engine, level = 2) {
  const s = engine.side;
  const depth = Math.max(0, level - 1);
  let bestMove = null;
  let bestVal = s === 1 ? -Infinity : Infinity;
  const noise = level < 3 ? 35 : 6;

  for (let i = 0; i < 64; i++) {
    const p = engine.B[i];
    if (!p || p.s !== s) continue;
    for (const j of legalMoves(engine.B, i)) {
      const nextB = applyMove(engine.B, i, j);
      const val = alphaBeta(nextB, depth, 1 - s, -Infinity, Infinity) + (Math.random() - 0.5) * noise;
      if (s === 1 ? val > bestVal : val < bestVal) {
        bestVal = val;
        bestMove = [i, j];
      }
    }
  }
  return bestMove;
}

/**
 * Decides whether AI activates a triggered Trap.
 */
export function shouldActivateTrap(engine, pendingTrap) {
  if (!pendingTrap) return false;
  if (pendingTrap.trapId === 'negate_attack') return true;
  if (pendingTrap.trapId === 'mirror_force') {
    const capVal = PIECE_VALUES[pendingTrap.captured?.t || 'p'];
    const atkVal = PIECE_VALUES[pendingTrap.movingPiece?.t || 'p'];
    return atkVal >= 3 || capVal >= 5;
  }
  if (pendingTrap.trapId === 'trap_hole') {
    const pieceType = pendingTrap.movingPiece?.t || engine.B[pendingTrap.sq]?.t || 'p';
    return PIECE_VALUES[pieceType] >= 3;
  }
  if (pendingTrap.trapId === 'magic_jammer') {
    return true;
  }
  return true;
}
