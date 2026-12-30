# Poop Babies

Play in a browser: https://brizeeclayton-design.github.io/Poop-Babies/

Open the folder in Godot 4.8 and press F5.

| Key | Action |
|---|---|
| WASD, mouse | Move, look |
| Space | Jump |
| Left click | Reach into the diaper and throw. Hold to aim and add power. With a weapon, use it |
| Right click | Punch |
| F | Headbutt |
| Q / E | Grab with the left / right hand. Hold it and walk to drag people or climb |
| G | Drop the weapon |
| Esc | Pause |

## Where to change things

- **Physics feel:** `scripts/fighter/ragdoll_fighter.gd`. All settings and tuning notes are at the top.
- **Weapons:** the `DEFS` table in `scripts/weapons/weapon.gd`.
- **Maps:** `scripts/world/`, one file per stage type.
- **Sounds:** replace any file in `audio/` with your own, same name. Add `fart_5.wav` and it joins the mix.
- **Online:** the code is in `scripts/net/`, the room server is in `server/`, and `ONLINE.md` explains both.

## Tests

Run `tests/physics_test.tscn` with F6 after changing the physics settings.
`tests/online_test.sh` plays a host and two guests against each other through a local room server.
