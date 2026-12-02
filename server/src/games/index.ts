// Registry of multiplayer games. The key is the game id the Godot client sends
// (RoomClient.game_id) – use the game's folder name.

import type { GameRules } from "../rules";
import { highcard } from "./highcard";
import { lifeTogether } from "./life-together";

export const games: Record<string, GameRules<any>> = {
  highcard,
  "life-together": lifeTogether,
};
