// Shared room server for all multiplayer sketches.
//
// Client connects: wss://<worker>/ws?game=<id>&room=<CODE|new>&player=<id>&name=<name>
// Server -> client:  {"type":"welcome", room, game, you}
//                    {"type":"state", version, players:[{id,name,online}], view}
//                    {"type":"error", message, fatal?}   (fatal: socket closes, don't reconnect)
// Client -> server:  {"type":"action", action:{...}}   and "ping" (answered with "pong")
//
// Each room is a Durable Object. State lives in its storage, so players can close
// the tab and rejoin with the same player id. Rooms delete themselves after
// ROOM_TTL_MS without activity.

import { DurableObject } from "cloudflare:workers";
import { games } from "./games";
import { type Ctx, type Player, RuleError } from "./rules";

const CODE_CHARS = "ABCDEFGHJKMNPQRSTUVWXYZ"; // no I, L, O – easy to read out loud
const ROOM_TTL_MS = 3 * 24 * 60 * 60 * 1000;
const CLOSE_FATAL = 4000; // client must not reconnect (bad room, full, ...)
const CLOSE_REPLACED = 4001; // same player opened the game somewhere else

interface Meta {
  code: string;
  game: string;
  players: Player[];
  version: number;
}

interface Attachment {
  playerId: string;
}

function randomInt(n: number): number {
  const a = new Uint32Array(1);
  crypto.getRandomValues(a);
  return a[0] % n;
}

function makeCtx(players: Player[]): Ctx {
  return {
    players,
    random: () => {
      const a = new Uint32Array(1);
      crypto.getRandomValues(a);
      return a[0] / 2 ** 32;
    },
    shuffle: <T>(items: T[]): T[] => {
      const a = [...items];
      for (let i = a.length - 1; i > 0; i--) {
        const j = randomInt(i + 1);
        [a[i], a[j]] = [a[j], a[i]];
      }
      return a;
    },
  };
}

function errorMessage(message: string, fatal = false): string {
  return JSON.stringify({ type: "error", message, fatal });
}

/** Accept a socket only to tell the client why it can't join, then close it. */
function refuse(message: string): Response {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.send(errorMessage(message, true));
  server.close(CLOSE_FATAL, message.slice(0, 100));
  return new Response(null, { status: 101, webSocket: client });
}

export default {
  async fetch(request, env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/") {
      return new Response(`game-rooms is running. Games: ${Object.keys(games).join(", ")}\n`);
    }
    if (url.pathname !== "/ws") return new Response("Not found", { status: 404 });
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("Expected a WebSocket", { status: 426 });
    }

    const params = url.searchParams;
    const game = params.get("game") ?? "";
    const player = params.get("player") ?? "";
    const room = (params.get("room") ?? "").toUpperCase();
    if (!Object.hasOwn(games, game)) return refuse(`Unknown game "${game.slice(0, 30)}"`);
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(player)) return refuse("Bad player id");

    let code = room;
    if (room === "NEW") {
      code = "";
      for (let i = 0; i < 20 && !code; i++) {
        const candidate = Array.from({ length: 4 }, () => CODE_CHARS[randomInt(CODE_CHARS.length)]).join("");
        if (await env.ROOMS.get(env.ROOMS.idFromName(candidate)).isFree()) code = candidate;
      }
      if (!code) return refuse("Couldn't create a room, try again");
    } else if (!/^[A-Z]{4}$/.test(room)) {
      return refuse("Room codes are 4 letters");
    }

    const forward = new URL(request.url);
    forward.searchParams.set("room", code);
    forward.searchParams.set("create", room === "NEW" ? "1" : "0");
    return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(forward, request));
  },
} satisfies ExportedHandler<Env>;

export class Room extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    // Keep-alive pings are answered without waking the room up.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async isFree(): Promise<boolean> {
    return (await this.ctx.storage.get("meta")) === undefined;
  }

  async fetch(request: Request): Promise<Response> {
    const params = new URL(request.url).searchParams;
    const code = params.get("room")!;
    const gameId = params.get("game")!;
    const playerId = params.get("player")!;
    const name = (params.get("name") ?? "").trim().slice(0, 20) || "Player";
    const rules = games[gameId];

    let meta = await this.ctx.storage.get<Meta>("meta");
    let state = await this.ctx.storage.get<unknown>("state");
    if (!meta) {
      if (params.get("create") !== "1") return refuse(`Room ${code} doesn't exist (or has expired)`);
      meta = { code, game: gameId, players: [], version: 0 };
      state = rules.setup(makeCtx([]));
    } else if (meta.game !== gameId) {
      return refuse(`Room ${code} is for a different game`);
    }

    const existing = meta.players.find((p) => p.id === playerId);
    if (existing) {
      existing.name = name;
    } else {
      if (meta.players.length >= rules.maxPlayers) return refuse(`Room ${code} is full`);
      const player = { id: playerId, name };
      try {
        if (rules.join) state = rules.join(state, player, makeCtx(meta.players));
      } catch (e) {
        if (e instanceof RuleError) return refuse(e.message);
        throw e;
      }
      meta.players.push(player);
    }

    // One connection per player: the newest one wins.
    // (Close reasons carry the message too: some clients drop the last message before a close.)
    const replaced = "This game was opened in another tab or device";
    for (const old of this.ctx.getWebSockets(playerId)) {
      try {
        old.send(errorMessage(replaced, true));
        old.close(CLOSE_REPLACED, replaced);
      } catch {}
    }

    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server, [playerId]);
    server.serializeAttachment({ playerId } satisfies Attachment);

    meta.version++;
    await this.save(meta, state);
    server.send(JSON.stringify({ type: "welcome", room: code, game: gameId, you: playerId }));
    this.broadcast(meta, state);
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== "string") return;
    let msg: any;
    try {
      msg = JSON.parse(message);
    } catch {
      return;
    }
    if (msg?.type !== "action") return;

    const { playerId } = ws.deserializeAttachment() as Attachment;
    const meta = await this.ctx.storage.get<Meta>("meta");
    let state = await this.ctx.storage.get<unknown>("state");
    if (!meta) {
      ws.send(errorMessage("This room has expired", true));
      ws.close(CLOSE_FATAL, "This room has expired");
      return;
    }

    try {
      state = games[meta.game].action(state, playerId, msg.action, makeCtx(meta.players));
    } catch (e) {
      if (!(e instanceof RuleError)) console.error("rules error", meta.game, e);
      ws.send(errorMessage(e instanceof RuleError ? e.message : `Server error: ${e}`));
      return;
    }

    meta.version++;
    await this.save(meta, state);
    this.broadcast(meta, state);
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    try {
      ws.close(1000, "bye");
    } catch {}
    await this.broadcastStored(); // others see this player go offline
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    await this.webSocketClose(ws);
  }

  async alarm(): Promise<void> {
    if (this.openSockets().length > 0) {
      await this.ctx.storage.setAlarm(Date.now() + ROOM_TTL_MS);
    } else {
      await this.ctx.storage.deleteAll();
    }
  }

  private openSockets(): WebSocket[] {
    return this.ctx.getWebSockets().filter((ws) => ws.readyState === WebSocket.READY_STATE_OPEN);
  }

  private async save(meta: Meta, state: unknown): Promise<void> {
    await this.ctx.storage.put({ meta, state });
    await this.ctx.storage.setAlarm(Date.now() + ROOM_TTL_MS);
  }

  private async broadcastStored(): Promise<void> {
    const meta = await this.ctx.storage.get<Meta>("meta");
    if (meta) this.broadcast(meta, await this.ctx.storage.get<unknown>("state"));
  }

  /** Send every connected player their own view of the game. */
  private broadcast(meta: Meta, state: unknown): void {
    const rules = games[meta.game];
    const ctx = makeCtx(meta.players);
    const sockets = this.openSockets();
    const online = new Set(sockets.map((ws) => (ws.deserializeAttachment() as Attachment).playerId));
    const players = meta.players.map((p) => ({ ...p, online: online.has(p.id) }));
    for (const ws of sockets) {
      const { playerId } = ws.deserializeAttachment() as Attachment;
      try {
        const view = rules.view(state, playerId, ctx);
        ws.send(JSON.stringify({ type: "state", version: meta.version, players, view }));
      } catch (e) {
        console.error("view error", meta.game, e);
      }
    }
  }
}
