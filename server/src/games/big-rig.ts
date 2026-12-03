// Big Rig Rally: a party of short trucking mini-games (CB slang, weigh station,
// dispatch map, highway run, brake check, hours of service, rule or bull).
// Every player plays the same mini-game on their own phone with the same seed,
// then sends their score. The server keeps the match: which mini-games, who has
// finished, totals, and bot drivers that fill empty seats.
//
// The mini-games themselves run on the phones (scores are trusted - these are
// sketches). games/big-rig/local_room.gd mirrors these rules for offline play
// against bots: keep the two in step.

import { type Ctx, type GameRules, RuleError } from "../rules";

type Level = "easy" | "normal" | "hard";

interface Bot {
  id: string;
  name: string;
  level: Level;
}

interface State {
  phase: "lobby" | "play" | "results" | "final";
  match: number; // counts matches in this room, so phones can tell rounds apart
  length: number; // mini-games per match
  rounds: string[];
  round: number;
  seed: number;
  bots: Bot[];
  nextBot: number;
  roster: string[]; // humans playing this match
  scores: Record<string, number>[]; // per round; includes bots once the round is over
  ready: string[];
}

// Mini-game ids and the score a good player gets (bots score around this).
export const PAR: Record<string, number> = {
  cb: 1300,
  scale: 950,
  dispatch: 1200,
  highway: 700,
  brakes: 750,
  hours: 700,
  rulebull: 900,
};
const SKILL: Record<Level, number> = { easy: 0.5, normal: 0.8, hard: 1.05 };
const BOT_NAMES = ["Big Earl", "Rosie Diesel", "Dusty Miles", "Tex Ramirez", "Mama Jo", "Cowboy Cal", "Night Owl Nate", "Lucky Lou"];
const MAX_DRIVERS = 8;

function botScore(game: string, level: Level, ctx: Ctx): number {
  const par = PAR[game] ?? 800;
  const raw = par * SKILL[level] * (0.75 + 0.5 * ctx.random());
  return Math.round(raw / 10) * 10;
}

function finishRound(state: State, ctx: Ctx): State {
  const game = state.rounds[state.round];
  const scores = state.scores.slice();
  const row = { ...scores[state.round] };
  for (const id of state.roster) if (!(id in row)) row[id] = 0;
  for (const b of state.bots) row[b.id] = botScore(game, b.level, ctx);
  scores[state.round] = row;
  return { ...state, scores, phase: "results", ready: [] };
}

function nextRound(state: State): State {
  if (state.round + 1 >= state.rounds.length) return { ...state, phase: "final", ready: [] };
  const scores = state.scores.slice();
  scores.push({});
  return { ...state, phase: "play", round: state.round + 1, scores, ready: [] };
}

export const bigRig: GameRules<State> = {
  minPlayers: 1,
  maxPlayers: MAX_DRIVERS,

  setup: () => ({
    phase: "lobby",
    match: 0,
    length: 5,
    rounds: [],
    round: 0,
    seed: 0,
    bots: [],
    nextBot: 1,
    roster: [],
    scores: [],
    ready: [],
  }),

  join(state, _player, ctx) {
    // Latecomers watch the current match and play from the next one.
    if (ctx.players.length + state.bots.length >= MAX_DRIVERS && state.bots.length > 0) {
      // Make room by sending a bot home (only between matches).
      if (state.phase === "lobby" || state.phase === "final") return { ...state, bots: state.bots.slice(0, -1) };
    }
    return state;
  },

  action(state, playerId, action, ctx) {
    const inLobby = state.phase === "lobby" || state.phase === "final";
    switch (action?.type) {
      case "length": {
        if (!inLobby) throw new RuleError("The match is on");
        const n = Math.round(Number(action.length));
        if (n !== 5 && n !== 7) throw new RuleError("5 or 7 stops");
        return { ...state, length: n };
      }
      case "addBot": {
        if (!inLobby) throw new RuleError("Add bots before the match");
        const level: Level = action.level === "easy" || action.level === "hard" ? action.level : "normal";
        if (ctx.players.length + state.bots.length >= MAX_DRIVERS) throw new RuleError("The lot is full (8 drivers)");
        const used = new Set(state.bots.map((b) => b.name));
        const name = BOT_NAMES.find((n) => !used.has(n)) ?? `Bot ${state.nextBot}`;
        const bot: Bot = { id: `bot${state.nextBot}`, name, level };
        return { ...state, bots: [...state.bots, bot], nextBot: state.nextBot + 1 };
      }
      case "removeBot": {
        if (!inLobby) throw new RuleError("Not during the match");
        return { ...state, bots: state.bots.filter((b) => b.id !== action.id) };
      }
      case "start": {
        if (!inLobby) throw new RuleError("The match is already on");
        if (ctx.players.length + state.bots.length < 2) throw new RuleError("Invite a friend or add a bot first");
        const rounds = ctx.shuffle(Object.keys(PAR)).slice(0, state.length);
        return {
          ...state,
          phase: "play",
          match: state.match + 1,
          rounds,
          round: 0,
          seed: Math.floor(ctx.random() * 1_000_000_000),
          roster: ctx.players.map((p) => p.id),
          scores: [{}],
          ready: [],
        };
      }
      case "score": {
        if (state.phase !== "play") throw new RuleError("No mini-game running");
        if (!state.roster.includes(playerId)) throw new RuleError("You're in the next match");
        if (Math.round(Number(action.round)) !== state.round || Math.round(Number(action.match)) !== state.match) return state; // late score from an old round
        if (playerId in state.scores[state.round]) return state;
        const points = Math.max(-5000, Math.min(5000, Math.round(Number(action.points) || 0)));
        const scores = state.scores.slice();
        scores[state.round] = { ...scores[state.round], [playerId]: points };
        const next = { ...state, scores };
        return state.roster.every((id) => id in scores[state.round]) ? finishRound(next, ctx) : next;
      }
      case "next": {
        if (state.phase !== "results") return state;
        const ready = state.ready.includes(playerId) ? state.ready : [...state.ready, playerId];
        const waiting = state.roster.filter((id) => !ready.includes(id) && ctx.players.some((p) => p.id === id));
        return waiting.length === 0 ? nextRound(state) : { ...state, ready };
      }
      case "skip": {
        // Don't wait for drivers who left or fell asleep.
        if (state.phase === "play") return finishRound(state, ctx);
        if (state.phase === "results") return nextRound(state);
        return state;
      }
      case "lobby": {
        if (state.phase !== "final") return state;
        return { ...state, phase: "lobby" };
      }
      default:
        throw new RuleError("Unknown action");
    }
  },

  view(state, playerId) {
    const done = state.phase === "play" ? Object.keys(state.scores[state.round] ?? {}) : [];
    // Scores of the round being played stay hidden until everyone is done.
    const shown = state.phase === "play" ? state.scores.slice(0, state.round) : state.scores;
    const totals: Record<string, number> = {};
    for (const row of shown) for (const [id, pts] of Object.entries(row)) totals[id] = (totals[id] ?? 0) + pts;
    return {
      phase: state.phase,
      match: state.match,
      length: state.length,
      rounds: state.rounds,
      round: state.round,
      seed: state.seed,
      bots: state.bots,
      roster: state.roster,
      inMatch: state.roster.includes(playerId),
      done,
      scores: shown,
      totals,
      ready: state.ready,
    };
  },
};
