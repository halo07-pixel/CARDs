/**
 * GameEngine: Yu-Gi-Oh Lite Turn-Phase State Machine + Trap Response Window.
 * Phases: 'MAIN' -> 'BATTLE' -> ('TRAP_PROMPT') -> next turn 'DRAW' -> 'MAIN' ...
 */

import {
  createInitialBoard,
  cloneBoard,
  row,
  sqName,
  applyMove,
  hasKing,
  inCheck,
  legalMoves,
  hasAnyLegalMove,
  checkDrawReason,
  PIECE_NAMES_VI
} from './chess.js';
import { CARD_MAP, getValidCardPicks } from './cards.js';
import { STARTER_DECKS, shuffleDeck } from './decks.js';

export const MAX_HAND = 3;
const TURN1_RESTRICTED_SPELLS = new Set(['freeze', 'gust']);

export class GameEngine {
  constructor({ vsAI = true, aiLevel = 2, decks = null } = {}) {
    this.vsAI = vsAI;
    this.aiLevel = aiLevel;
    const d0 = decks?.[0] || STARTER_DECKS[0].cards;
    const d1 = decks?.[1] || STARTER_DECKS[1].cards;
    this.initialDecks = [d0, d1];
    this.reset();
  }

  reset() {
    this.B = createInitialBoard();
    this.decks = [shuffleDeck(this.initialDecks[0]), shuffleDeck(this.initialDecks[1])];
    this.hands = [[], []];
    this.traps = [[], []]; // up to 2 face-down trap card ids per side
    this.graveyards = [[], []]; // captured pieces (type chars)
    this.cardGraveyards = [[], []]; // used/negated card ids
    this.side = 0; // 0 = White, 1 = Black
    this.turn = 1;
    this.phase = 'MAIN'; // 'MAIN' | 'BATTLE' | 'TRAP_PROMPT' | 'GAME_OVER'
    this.usedMainCard = false;
    this.halfMoves = 0;
    this.seen = {};
    this.lastMove = [];
    this.logs = [];
    this.message = 'Lượt 1 — Trắng (Main Phase).';
    this.winner = null; // 0 | 1 | 'draw' | null
    this.pendingTrap = null;

    // Starting hand: 3 cards each
    for (let k = 0; k < 3; k++) {
      this.drawCard(0);
      this.drawCard(1);
    }
  }

  drawCard(s) {
    if (this.decks[s].length > 0 && this.hands[s].length < MAX_HAND) {
      this.hands[s].push(this.decks[s].pop());
      return true;
    }
    return false;
  }

  /**
   * A side without a legal move must play a card: nothing else may use up the Main Phase.
   */
  _noMoveError() {
    if (hasAnyLegalMove(this.B, this.side)) return null;
    const error = 'Không còn nước đi: hãy dùng lá bài giải chiếu hoặc mở đường.';
    this.message = error;
    return { ok: false, error };
  }

  canCycleCard() {
    return this.canUseMainCard() && this.hands[this.side].length >= MAX_HAND && this.decks[this.side].length > 0;
  }

  cycleCard(handIdx) {
    if (!this.canCycleCard()) return { ok: false, error: 'Chỉ đổi bài khi tay đủ 3 lá và Deck còn bài.' };
    const cardId = this.hands[this.side][handIdx];
    const card = CARD_MAP[cardId];
    if (!card) return { ok: false, error: 'Lá bài không hợp lệ.' };
    const stuck = this._noMoveError();
    if (stuck) return stuck;
    this.hands[this.side].splice(handIdx, 1);
    this.cardGraveyards[this.side].push(cardId);
    this.drawCard(this.side);
    this.usedMainCard = true;
    this.logs.push({
      turn: this.turn,
      side: this.side,
      kind: 'cycle',
      text: `${this.sideName(this.side)} bỏ "${card.name}" để rút lá mới.`
    });
    this.enterBattlePhase();
    return { ok: true };
  }

  canUseMainCard() {
    return this.phase === 'MAIN' && !this.usedMainCard;
  }

  enterBattlePhase() {
    if (this.phase !== 'MAIN') return { ok: false };
    const stuck = !this.usedMainCard && this._noMoveError();
    if (stuck) return stuck;
    this.phase = 'BATTLE';
    this.message = `${this.sideName(this.side)} — Battle Phase (chọn quân để đi).`;
    return { ok: true };
  }

  /**
   * Called once the Main card is spent. Without a legal move the turn cannot reach a chess move:
   * it is checkmate when in check, otherwise the turn is passed.
   */
  _continueAfterCard() {
    if (hasAnyLegalMove(this.B, this.side)) {
      this.phase = 'MAIN';
      return this.enterBattlePhase();
    }
    if (inCheck(this.B, this.side)) {
      this.phase = 'GAME_OVER';
      this.winner = 1 - this.side;
      this.message = `Chiếu hết! ${this.sideName(this.winner)} thắng.`;
      return { ok: true, gameOver: true };
    }
    return this._finishTurn();
  }

  sideName(s) {
    if (this.vsAI) return s === 0 ? 'Bạn' : 'Máy';
    return s === 0 ? 'Trắng' : 'Đen';
  }

  /**
   * Sets a Trap card face-down in Trap Zone during MAIN phase.
   */
  setTrap(handIdx) {
    if (!this.canUseMainCard()) return { ok: false, error: 'Không thể úp Bẫy lúc này.' };
    const cardId = this.hands[this.side][handIdx];
    const card = CARD_MAP[cardId];
    if (!card || card.type !== 'trap') return { ok: false, error: 'Đây không phải lá Bẫy.' };
    if (this.traps[this.side].length >= 2) return { ok: false, error: 'Khu vực Bẫy đã đầy (tối đa 2).' };
    const stuck = this._noMoveError();
    if (stuck) return stuck;

    this.hands[this.side].splice(handIdx, 1);
    this.traps[this.side].push(cardId);
    this.usedMainCard = true;
    this.logs.push({
      turn: this.turn,
      side: this.side,
      kind: 'trap_set',
      text: `${this.sideName(this.side)} úp 1 lá Bẫy xuống sân.`
    });
    this.enterBattlePhase();
    return { ok: true };
  }

  /**
   * Activates a Fusion or Spell card during MAIN phase.
   */
  playCard(handIdx, picks) {
    if (!this.canUseMainCard()) return { ok: false, error: 'Không thể dùng bài lúc này.' };
    const cardId = this.hands[this.side][handIdx];
    const card = CARD_MAP[cardId];
    if (!card || card.type === 'trap') return { ok: false, error: 'Lá bài không hợp lệ.' };
    if (this.turn === 1 && this.side === 0 && TURN1_RESTRICTED_SPELLS.has(cardId)) {
      return { ok: false, error: 'Lượt 1 của Trắng không được dùng Phép khống chế.' };
    }
    if (!this._isValidPicks(cardId, picks)) return { ok: false, error: 'Mục tiêu không hợp lệ.' };

    // Remove from hand
    this.hands[this.side].splice(handIdx, 1);
    this.usedMainCard = true;

    // Check opponent's Magic Jammer trap if this is a Spell
    const opp = 1 - this.side;
    const jammerIdx = this.traps[opp].findIndex((tid) => {
      const t = CARD_MAP[tid];
      return t?.trigger === 'on_enemy_spell' && t.canTrigger({ card });
    });

    if (jammerIdx !== -1) {
      this.pendingTrap = {
        trapOwner: opp,
        trapIdx: jammerIdx,
        trapId: this.traps[opp][jammerIdx],
        kind: 'spell',
        cardId,
        picks,
        resumePhase: 'BATTLE'
      };
      this.phase = 'TRAP_PROMPT';
      this.message = `${this.sideName(opp)} có thể kích hoạt Bẫy "${CARD_MAP[this.traps[opp][jammerIdx]].name}"!`;
      return { ok: true, trapPrompt: true };
    }

    const res = this._applyCardEffect(cardId, picks);
    return this._afterMainCard(res, cardId);
  }

  /** Targets may come from the network: check each one in the order it was picked. */
  _isValidPicks(cardId, picks) {
    if (!Array.isArray(picks) || picks.length !== CARD_MAP[cardId].picks) return false;
    const graveyard = this.graveyards[this.side];
    return picks.every((sq, n) =>
      getValidCardPicks(this.B, this.side, cardId, picks.slice(0, n), graveyard).includes(sq)
    );
  }

  _applyCardEffect(cardId, picks) {
    const card = CARD_MAP[cardId];
    const nextB = cloneBoard(this.B);
    nextB.ep = this.B.ep;
    const res = card.resolve(nextB, picks, this.side, this.graveyards[this.side]) || {};
    this.B = nextB;
    this.cardGraveyards[this.side].push(cardId);
    this.halfMoves = 0;
    this.lastMove = picks.slice(-1);
    const targetSq = sqName(picks[picks.length - 1]);
    this.logs.push({
      turn: this.turn,
      side: this.side,
      kind: 'card',
      text: `${this.sideName(this.side)} kích hoạt "${card.name}" tại ${targetSq}.`
    });
    return res;
  }

  _afterMainCard(effectRes = {}, cardId = null) {
    const opp = 1 - this.side;

    // Rule: Trap Hole triggers if a piece was summoned/moved into opponent's half via card
    if (effectRes.summonedSq != null && this.B[effectRes.summonedSq]) {
      const sq = effectRes.summonedSq;
      const inOppHalf = this.side === 0 ? row(sq) < 4 : row(sq) > 3;
      if (inOppHalf) {
        const holeIdx = this.traps[opp].findIndex((tid) => {
          const t = CARD_MAP[tid];
          return t?.trigger === 'on_enemy_enter_half' && t.canTrigger({ enteredHalf: true, movedPiece: this.B[sq] });
        });
        if (holeIdx !== -1) {
          this.pendingTrap = {
            trapOwner: opp,
            trapIdx: holeIdx,
            trapId: this.traps[opp][holeIdx],
            kind: 'summon_hole',
            cardId,
            sq
          };
          this.phase = 'TRAP_PROMPT';
          this.message = `${this.sideName(opp)} có thể kích hoạt Bẫy "${CARD_MAP[this.traps[opp][holeIdx]].name}"!`;
          return { ok: true, trapPrompt: true };
        }
      }
    }

    return this._finalizeMainCardPhase(cardId);
  }

  _finalizeMainCardPhase(cardId = null) {
    const opp = 1 - this.side;
    const card = cardId ? CARD_MAP[cardId] : null;

    if (!this.canSideAct(opp) && inCheck(this.B, opp)) {
      this.phase = 'GAME_OVER';
      this.winner = this.side;
      this.message = `Chiếu hết bằng thẻ bài! ${this.sideName(this.side)} thắng.`;
      return { ok: true, gameOver: true };
    }
    // Custom Rule: If a card puts the opponent's King in check, turn ends immediately so opponent must respond
    if (inCheck(this.B, opp)) {
      this.logs.push({
        turn: this.turn,
        side: this.side,
        kind: 'card',
        text: `Thẻ bài tạo thế Chiếu! Chuyển lượt để ${this.sideName(opp)} giải chiếu.`
      });
      return this._finishTurn();
    }
    // Tempo Balance Rule: Heavy cards ("Instead of a move") end the turn immediately
    if (card?.speed === 'heavy') {
      this.logs.push({
        turn: this.turn,
        side: this.side,
        kind: 'card',
        text: `"${card.name}" là Thẻ Trọng (Thay nước đi) — kết thúc lượt.`
      });
      return this._finishTurn();
    }
    return this._continueAfterCard();
  }

  /**
   * Executes a chess move during MAIN (auto-advances) or BATTLE phase.
   */
  playMove(from, to, promo) {
    if (this.phase !== 'MAIN' && this.phase !== 'BATTLE') return { ok: false, error: 'Chưa đến Battle Phase.' };
    // Moves may come from the network: check owner, target and promotion before changing anything
    const legal =
      Number.isInteger(from) &&
      this.B[from]?.s === this.side &&
      legalMoves(this.B, from).includes(to) &&
      (promo == null || ['q', 'r', 'b', 'n'].includes(promo));
    if (!legal) return { ok: false, error: 'Nước đi không hợp lệ.' };
    this.phase = 'BATTLE';

    const movingPiece = this.B[from];
    const captured = this.B[to];
    const prevBoard = this.B;
    const opp = 1 - this.side;

    const nextBoard = applyMove(this.B, from, to, promo);
    const attackerSurvives = Boolean(nextBoard[to]);

    // Check capture traps first (Negate Attack or Mirror Force)
    if (captured) {
      const capTrapIdx = this.traps[opp].findIndex((tid) => {
        const t = CARD_MAP[tid];
        if (t?.trigger !== 'on_enemy_capture' || !t.canTrigger({ captured, attackerSurvives, movingPiece })) return false;
        // The attacker's King must not end up in check because of the trap
        let result = prevBoard;
        if (tid === 'mirror_force') {
          result = cloneBoard(nextBoard);
          result[to] = null;
        }
        return !inCheck(result, this.side);
      });
      if (capTrapIdx !== -1) {
        this.pendingTrap = {
          trapOwner: opp,
          trapIdx: capTrapIdx,
          trapId: this.traps[opp][capTrapIdx],
          kind: 'capture',
          from,
          to,
          promo,
          prevBoard,
          nextBoard,
          movingPiece,
          captured
        };
        this.phase = 'TRAP_PROMPT';
        this.message = `${this.sideName(opp)} có thể kích hoạt Bẫy "${CARD_MAP[this.traps[opp][capTrapIdx]].name}"!`;
        return { ok: true, trapPrompt: true };
      }
    }

    // Check enter-half trap (Trap Hole)
    const wasInOppHalf = this.side === 0 ? row(from) < 4 : row(from) > 3;
    const nowInOppHalf = this.side === 0 ? row(to) < 4 : row(to) > 3;
    const enteredHalf = !wasInOppHalf && nowInOppHalf && attackerSurvives;
    if (enteredHalf) {
      const holeIdx = this.traps[opp].findIndex((tid) => {
        const t = CARD_MAP[tid];
        return t?.trigger === 'on_enemy_enter_half' && t.canTrigger({ enteredHalf, movedPiece: nextBoard[to] });
      });
      if (holeIdx !== -1) {
        this.pendingTrap = {
          trapOwner: opp,
          trapIdx: holeIdx,
          trapId: this.traps[opp][holeIdx],
          kind: 'enter_half',
          from,
          to,
          nextBoard,
          movingPiece,
          captured
        };
        this.phase = 'TRAP_PROMPT';
        this.message = `${this.sideName(opp)} có thể kích hoạt Bẫy "${CARD_MAP[this.traps[opp][holeIdx]].name}"!`;
        return { ok: true, trapPrompt: true };
      }
    }

    this._commitMove(from, to, movingPiece, captured, nextBoard);
    return { ok: true };
  }

  /**
   * Resolves the Trap Response Window (Human-in-the-Loop or AI decision).
   */
  resolveTrapDecision(activate) {
    if (this.phase !== 'TRAP_PROMPT' || !this.pendingTrap) return { ok: false };
    const pt = this.pendingTrap;
    this.pendingTrap = null;
    const trapCard = CARD_MAP[pt.trapId];

    if (activate) {
      this.traps[pt.trapOwner].splice(pt.trapIdx, 1);
      this.cardGraveyards[pt.trapOwner].push(pt.trapId);
      this.logs.push({
        turn: this.turn,
        side: pt.trapOwner,
        kind: 'trap_trigger',
        text: `${this.sideName(pt.trapOwner)} lật Bẫy "${trapCard.name}"!`
      });
    }

    if (pt.kind === 'spell') {
      if (activate) {
        this.cardGraveyards[this.side].push(pt.cardId);
        this.logs.push({
          turn: this.turn,
          side: pt.trapOwner,
          kind: 'trap_trigger',
          text: `Phép "${CARD_MAP[pt.cardId].name}" bị vô hiệu hóa!`
        });
        const next = this._continueAfterCard();
        if (this.phase === 'BATTLE') this.message = `${trapCard.name} đã vô hiệu hóa phép! Tiếp tục Battle Phase.`;
        return { ...next, negated: true };
      } else {
        const res = this._applyCardEffect(pt.cardId, pt.picks);
        return this._afterMainCard(res, pt.cardId);
      }
    }

    if (pt.kind === 'summon_hole') {
      if (activate && this.B[pt.sq]) {
        this.B[pt.sq] = {
          s: this.B[pt.sq].s,
          t: this.B[pt.sq].t,
          m: 1,
          frozen: 2
        };
      }
      return this._finalizeMainCardPhase(pt.cardId);
    }

    if (pt.kind === 'capture') {
      if (activate && pt.trapId === 'negate_attack') {
        this.B = pt.prevBoard;
        this.lastMove = [pt.from];
        this.logs.push({
          turn: this.turn,
          side: this.side,
          kind: 'move',
          text: `${this.sideName(this.side)} tấn công ${sqName(pt.to)} nhưng bị Khiên Thánh chặn!`
        });
        return this._finishTurn();
      }
      if (activate && pt.trapId === 'mirror_force') {
        const finalBoard = cloneBoard(pt.nextBoard);
        finalBoard.ep = pt.nextBoard.ep;
        // Destroy attacker too
        if (pt.captured && pt.captured.t !== 'p') this.graveyards[pt.trapOwner].push(pt.captured.t);
        if (pt.movingPiece && pt.movingPiece.t !== 'p') this.graveyards[this.side].push(pt.movingPiece.t);
        finalBoard[pt.to] = null;
        this.B = finalBoard;
        this.halfMoves = 0;
        this.lastMove = [pt.from, pt.to];
        const atkName = PIECE_NAMES_VI[pt.movingPiece.t] || pt.movingPiece.t;
        const capName = PIECE_NAMES_VI[pt.captured.t] || pt.captured.t;
        this.logs.push({
          turn: this.turn,
          side: this.side,
          kind: 'move',
          text: `${this.sideName(this.side)} dùng ${atkName} ăn ${capName} tại ${sqName(pt.to)} (cả hai cùng bị hủy!).`
        });
        return this._finishTurn();
      }
      this._commitMove(pt.from, pt.to, pt.movingPiece, pt.captured, pt.nextBoard);
      return { ok: true };
    }

    if (pt.kind === 'enter_half') {
      const finalBoard = cloneBoard(pt.nextBoard);
      finalBoard.ep = pt.nextBoard.ep;
      if (activate && finalBoard[pt.to]) {
        finalBoard[pt.to] = {
          s: finalBoard[pt.to].s,
          t: finalBoard[pt.to].t,
          m: 1,
          frozen: 2
        };
      }
      this._commitMove(pt.from, pt.to, pt.movingPiece, pt.captured, finalBoard);
      return { ok: true };
    }

    return { ok: true };
  }

  _commitMove(from, to, movingPiece, captured, nextBoard) {
    if (captured && captured.t !== 'p') {
      this.graveyards[1 - this.side].push(captured.t);
    }
    // If martyr bomb blew up the attacker too
    if (captured && captured.bomb && movingPiece.t !== 'p') {
      this.graveyards[this.side].push(movingPiece.t);
    }
    this.halfMoves = captured || movingPiece.t === 'p' ? 0 : this.halfMoves + 1;
    this.B = nextBoard;
    this.lastMove = [from, to];
    const pName = PIECE_NAMES_VI[movingPiece.t] || movingPiece.t;
    const capName = captured ? PIECE_NAMES_VI[captured.t] || captured.t : '';
    const actionText = captured
      ? `${this.sideName(this.side)} dùng ${pName} (${sqName(from)}) ăn ${capName} tại ${sqName(to)}.`
      : `${this.sideName(this.side)} đi ${pName} ${sqName(from)} → ${sqName(to)}.`;
    this.logs.push({
      turn: this.turn,
      side: this.side,
      kind: 'move',
      text: actionText
    });
    this._finishTurn();
  }

  canSideAct(s) {
    if (hasAnyLegalMove(this.B, s)) return true;
    // Can escape check or act using a card in hand?
    return this.hands[s].some((id) => {
      const c = CARD_MAP[id];
      if (!c || c.type === 'trap') return false;
      return getValidCardPicks(this.B, s, id, [], this.graveyards[s]).length > 0;
    });
  }

  /**
   * `frozen` is the number of its owner's turn-ends a piece stays locked for. It drops however
   * the turn ended (chess move, heavy card, pass).
   */
  _thaw(s) {
    this.B.forEach((p, i) => {
      if (!p || p.s !== s || !p.frozen) return;
      const next = { ...p, frozen: p.frozen - 1 };
      if (!next.frozen) delete next.frozen;
      this.B[i] = next;
    });
  }

  _finishTurn() {
    this._thaw(this.side);
    this.side = 1 - this.side;
    if (this.side === 0) this.turn++;

    const check = inCheck(this.B, this.side);
    const canAct = this.canSideAct(this.side);
    const sig = this.hands.map((h) => h.join(',')).join('/') + '|' + this.traps.map((t) => t.join(',')).join('/');
    const drawWhy = canAct ? checkDrawReason(this.B, this.side, this.halfMoves, this.seen, sig) : !check ? 'hết nước đi' : null;

    if (!canAct || drawWhy) {
      this.phase = 'GAME_OVER';
      this.winner = drawWhy ? 'draw' : 1 - this.side;
      this.message = drawWhy
        ? `Hòa: ${drawWhy}.`
        : `Chiếu hết! ${this.sideName(1 - this.side)} thắng.`;
      return { ok: true, gameOver: true };
    }

    // Draw Phase for the new active side
    this.drawCard(this.side);
    this.usedMainCard = false;
    this.phase = 'MAIN';
    this.message = (check ? 'Chiếu! ' : '') + `Lượt ${this.turn} — ${this.sideName(this.side)} (Main Phase).`;
    return { ok: true, check };
  }

  toJSON() {
    return {
      vsAI: this.vsAI,
      aiLevel: this.aiLevel,
      initialDecks: this.initialDecks,
      B: this.B,
      ep: this.B.ep ?? null,
      decks: this.decks,
      hands: this.hands,
      traps: this.traps,
      graveyards: this.graveyards,
      cardGraveyards: this.cardGraveyards,
      side: this.side,
      turn: this.turn,
      phase: this.phase,
      usedMainCard: this.usedMainCard,
      halfMoves: this.halfMoves,
      seen: this.seen,
      lastMove: this.lastMove,
      logs: this.logs,
      message: this.message,
      winner: this.winner,
      pendingTrapMeta: this.pendingTrap
        ? {
            trapOwner: this.pendingTrap.trapOwner,
            trapId: this.pendingTrap.trapId,
            kind: this.pendingTrap.kind
          }
        : null
    };
  }

  static fromJSON(data, preservePrompt = false) {
    const eng = new GameEngine({
      vsAI: data.vsAI,
      aiLevel: data.aiLevel,
      decks: data.initialDecks
    });
    eng.B = data.B.map((p) => (p ? { ...p } : null));
    eng.B.ep = data.ep ?? null;
    eng.decks = data.decks;
    eng.hands = data.hands;
    eng.traps = data.traps;
    eng.graveyards = data.graveyards;
    eng.cardGraveyards = data.cardGraveyards;
    eng.side = data.side;
    eng.turn = data.turn;
    eng.phase = !preservePrompt && data.phase === 'TRAP_PROMPT' ? 'MAIN' : data.phase;
    eng.usedMainCard = data.usedMainCard;
    eng.halfMoves = data.halfMoves;
    eng.seen = data.seen || {};
    eng.lastMove = data.lastMove || [];
    eng.logs = data.logs || [];
    eng.message = data.message || '';
    eng.winner = data.winner ?? null;
    eng.pendingTrap = preservePrompt ? data.pendingTrapMeta || null : null;
    return eng;
  }
}
