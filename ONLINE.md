# Playing online

One player hosts and gets a five-letter room code. Up to five friends join with it, from a
browser or the desktop game. Bots fill the empty places. Someone who joins in the middle
of a round watches it and plays the next one. If a guest leaves, a bot takes over. If the
host leaves, the game ends.

The host's computer runs the fight, so the host should keep the game in front: browsers
pause tabs that are hidden.

## Switching it on

Players find each other through a small room server in `server/`. It runs on Cloudflare's
free plan.

1. Deploy it:
   [![Deploy to Cloudflare](https://deploy.workers.cloudflare.com/button)](https://deploy.workers.cloudflare.com/?url=https://github.com/brizeeclayton-design/Poop-Babies/tree/main/server)
2. In the Worker's Settings, under Domains & Routes, make sure `workers.dev` is enabled.
   Copy its address, such as `https://poop-babies-rooms.yourname.workers.dev`.
3. In Godot, open Project Settings, turn on Advanced Settings, and set
   `poop_babies/online/server_url` to that address with `wss://` in place of `https://`.
4. Export the web version again.

## How it works

| Part | File |
|---|---|
| Rooms, codes, sending and receiving | `scripts/net/net.gd` |
| Packing the fight into packets and unpacking it | `scripts/net/match_sync.gd` |
| Host, join and lobby screens | `scripts/ui/online_menu.gd` |
| Room server | `server/src/index.js` |

- Guests send 7 bytes of input 20 times a second. The host sends back where everyone and
  everything is, also 20 times a second. Only the host decides hits, knockouts and wins.
- Both sides build the map from the same seed, so maps are never sent.
- In browsers, players connect to each other directly (WebRTC) when their networks allow
  it. Otherwise, and in the desktop game, everything goes through the room server.
- A direct link needs a computer at each end to know the other's internet address, as with
  any game hosted by a player. Share codes with people you know.
- When you change what is sent, raise `VERSION` in `net.gd`, so old and new copies refuse
  to mix.

## Trying it on one computer

Run `npm install` and `npx wrangler dev --port 8787` in `server/`, then start two copies of
the game with `-- --server=ws://localhost:8787` at the end of the command.
