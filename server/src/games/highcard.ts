// High Card: everyone gets one hidden card, players reveal, highest rank wins.
// Exists mainly to prove the multiplayer pipeline works end to end.

import { type GameRules, RuleError } from "../rules";

export interface Card {
  rank: number; // 2..14 (11 J, 12 Q, 13 K, 14 A)
  suit: "S" | "H" | "D" | "C";
}

interface State {
  phase: "lobby" | "playing" | "done";
  round: number;
  hands: Record<string, Card>;
  revealed: Record<string, boolean>;
  winners: string[];
}

const SUITS: Card["suit"][] = ["S", "H", "D", "C"];

export const highcard: GameRules<State> = {
  minPlayers: 2,
  maxPlayers: 8,

  setup: () => ({ phase: "lobby", round: 0, hands: {}, revealed: {}, winners: [] }),

  // Anyone can join at any time; latecomers play from the next deal.

  action(state, playerId, action, ctx) {
    switch (action?.type) {
      case "deal": {
        if (state.phase === "playing") throw new RuleError("A round is already in progress");
        if (ctx.players.length < this.minPlayers) throw new RuleError("Waiting for more players");
        const deck = ctx.shuffle(SUITS.flatMap((suit) => Array.from({ length: 13 }, (_, i) => ({ rank: i + 2, suit }))));
        const hands: Record<string, Card> = {};
        ctx.players.forEach((p, i) => (hands[p.id] = deck[i]));
        return { phase: "playing", round: state.round + 1, hands, revealed: {}, winners: [] };
      }
      case "reveal": {
        if (state.phase !== "playing") throw new RuleError("Nothing to reveal");
        if (!state.hands[playerId]) throw new RuleError("You're not in this round");
        if (state.revealed[playerId]) throw new RuleError("Already revealed");
        const revealed = { ...state.revealed, [playerId]: true };
        const inRound = Object.keys(state.hands);
        if (!inRound.every((id) => revealed[id])) return { ...state, revealed };
        const best = Math.max(...inRound.map((id) => state.hands[id].rank));
        return { ...state, revealed, phase: "done", winners: inRound.filter((id) => state.hands[id].rank === best) };
      }
      default:
        throw new RuleError("Unknown action");
    }
  },

  view(state, playerId, ctx) {
    const table: Record<string, { inRound: boolean; revealed: boolean; card: Card | null }> = {};
    for (const p of ctx.players) {
      const revealed = !!state.revealed[p.id];
      table[p.id] = { inRound: p.id in state.hands, revealed, card: revealed ? state.hands[p.id] : null };
    }
    return {
      phase: state.phase,
      round: state.round,
      myCard: state.hands[playerId] ?? null, // only ever your own hidden card
      table,
      winners: state.winners,
    };
  },
};
