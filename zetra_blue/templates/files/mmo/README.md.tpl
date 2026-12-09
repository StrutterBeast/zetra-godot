# {{TITLE}} (MMO starter)

Made with Zetra Templates. Everything is in `main.gd`.

## Run it
- **Test on one computer:** Debug > Customize Run Instances... > Enable Multiple Instances (2), press Play. In one window press **Host a game**; in the other press **Join** (address `127.0.0.1`).
- **Dedicated server (no window):** `godot --headless --path <your project> res://templates/mmo/main.tscn -- --server --port=7777`
- **Friends over the internet:** forward UDP port {{PORT}} on the server's router, then they Join `your.public.ip:{{PORT}}`.

## How it works
The server owns the truth (positions, monsters, hit points, levels, chat). Clients send small requests (`srv_input`, `srv_attack`, `srv_chat`, `srv_join`) and draw the world the server sends back 20 times a second (`cl_state`). Clients smooth the motion so it looks fluid.

## What is in it
- **Accounts and saving:** the first login with a name and password creates the account. Level, XP, gold and potions are saved by the server to `user://mmo_accounts.json` (autosave every 30 s, and when a player leaves). Passwords are stored as salted SHA-256 hashes.
- **Zones:** four quadrants (Meadow, Forest, Ruins, Peak). Monsters stay in their zone; each zone is tougher and pays more.
- **Items and skills:** monsters drop gold and sometimes potions. `Q` fireball (burst around you), `E` heal, `1` drink a potion.
- **Interest management:** each player's snapshot only contains what is within `INTEREST` pixels of them.

## What a real MMO still needs
- **Encryption:** ENet traffic is not encrypted, so passwords travel readable. Add DTLS or a secure tunnel before a public launch. Use a stronger password hash (many rounds) for real accounts.
- **Anti-cheat and limits:** the server owns the rules and checks chat length and rate; add checks for every new request you add.
- **Bigger worlds:** split zones into separate server processes, and replace the distance loop in `_broadcast` with a spatial grid.
- **A database:** replace the JSON file with SQLite or a web service once you have more than a few hundred accounts.
- **Content:** inventory slots, equipment, quests, more monster kinds. Add them on the server first, then draw them in the client.
