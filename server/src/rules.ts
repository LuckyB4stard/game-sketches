// The contract between the shared room server and one game's rules.
// Each multiplayer game adds a file in ./games/ that exports a GameRules object
// and registers it in ./games/index.ts.

export interface Player {
  id: string;
  name: string;
}

export interface Ctx {
  /** Everyone who has joined the room, in join order (first = room creator). */
  players: Player[];
  /** Cryptographically random float in [0, 1). */
  random(): number;
  /** Returns a shuffled copy. */
  shuffle<T>(items: T[]): T[];
}

/** Throw this from join/action to reject a move. The message is shown to that player only. */
export class RuleError extends Error {}

export interface GameRules<S> {
  minPlayers: number;
  maxPlayers: number;
  /** State of a fresh room, before anyone joins. Must be JSON-serializable. */
  setup(ctx: Ctx): S;
  /** A new player is joining. Throw RuleError to refuse (e.g. game in progress). */
  join?(state: S, player: Player, ctx: Ctx): S;
  /** A player sent an action. Validate it, then return the new state. Throw RuleError if not allowed. */
  action(state: S, playerId: string, action: any, ctx: Ctx): S;
  /**
   * What this player may see. Everything returned is sent to their phone,
   * so never include other players' hidden information.
   */
  view(state: S, playerId: string, ctx: Ctx): unknown;
}
