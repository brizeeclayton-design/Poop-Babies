// Poop Babies room server. One Room object per room code.
//
// A player opens a WebSocket to /host or /join/CODE. Text frames are the server talking
// to the game. Binary frames are game data: the first byte is who it is for on the way in
// (0 = the host, 255 = everyone) and who it came from on the way out. The server never
// looks inside. The game itself runs on the host player's machine.
import { DurableObject } from "cloudflare:workers";

const MAX_PLAYERS = 6;
const MAX_BYTES = 64 * 1024;
const LETTERS = "BCDFGHJKLMNPQRSTVWXZ"; // no vowels, so codes never spell anything

function newCode() {
  const r = crypto.getRandomValues(new Uint32Array(5));
  return [...r].map((n) => LETTERS[n % LETTERS.length]).join("");
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Poop Babies room server is running.");
    }
    if (pathname === "/host") {
      for (let i = 0; i < 5; i++) {
        const code = newCode();
        const room = env.ROOMS.get(env.ROOMS.idFromName(code));
        const res = await room.fetch(new Request(`https://room/host/${code}`, request));
        if (res.status === 101) return res;
      }
      return new Response("No free room", { status: 503 });
    }
    const join = pathname.match(/^\/join\/([A-Za-z]{5})$/);
    if (join) {
      const code = join[1].toUpperCase();
      const room = env.ROOMS.get(env.ROOMS.idFromName(code));
      return room.fetch(new Request(`https://room/join/${code}`, request));
    }
    return new Response("Not found", { status: 404 });
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    // Answered without waking the room, so quiet lobbies cost nothing.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  // Player number of every open socket. It lives on the socket, so it survives sleep.
  players() {
    const out = new Map();
    for (const ws of this.ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a && !a.gone && ws.readyState === WebSocket.OPEN) out.set(a.id, ws);
    }
    return out;
  }

  async fetch(request) {
    const [, role, code] = new URL(request.url).pathname.split("/");
    const players = this.players();
    if (role === "host" && players.size) return new Response("Taken", { status: 409 });
    const [client, server] = Object.values(new WebSocketPair());
    let problem = "";
    if (role === "join" && !players.has(0)) problem = "no_room";
    else if (role === "join" && players.size >= MAX_PLAYERS) problem = "full";
    if (problem) {
      // Browsers hide HTTP errors on WebSockets, so say it over the socket.
      server.accept();
      server.send(JSON.stringify({ t: "error", why: problem }));
      server.close(4000, problem);
      return new Response(null, { status: 101, webSocket: client });
    }
    let id = 0;
    while (players.has(id)) id++;
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id });
    server.send(JSON.stringify({ t: "welcome", id, code }));
    if (id !== 0) players.get(0).send(JSON.stringify({ t: "join", id }));
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(ws, message) {
    if (typeof message === "string" || message.byteLength < 2) return;
    if (message.byteLength > MAX_BYTES) return ws.close(1009, "too big");
    const from = ws.deserializeAttachment().id;
    const bytes = new Uint8Array(message);
    const to = bytes[0];
    bytes[0] = from;
    const players = this.players();
    if (from !== 0) return void players.get(0)?.send(bytes); // guests only talk to the host
    for (const [id, other] of players) {
      if (id !== 0 && (to === 255 || to === id)) other.send(bytes);
    }
  }

  webSocketClose(ws) { this.leave(ws); }
  webSocketError(ws) { this.leave(ws); }

  leave(ws) {
    const a = ws.deserializeAttachment();
    if (!a || a.gone) return;
    ws.serializeAttachment({ ...a, gone: true });
    try { ws.close(1000, "bye"); } catch {}
    const players = this.players();
    if (a.id === 0) {
      for (const other of players.values()) {
        other.send(JSON.stringify({ t: "error", why: "host_left" }));
        other.close(4001, "host_left");
      }
    } else {
      players.get(0)?.send(JSON.stringify({ t: "leave", id: a.id }));
    }
  }
}
