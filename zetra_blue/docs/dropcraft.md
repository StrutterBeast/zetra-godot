# DropCraft (Zetra Red > vrTuber)

A node graph that drops things on your VTuber: an anvil on a chat command, a rain of balls for bits, your own image for a redeem.

**The graph**
- **Trigger** (start of every chain): Kind is `command` (value like `!anvil`), `bits` (value = the least bits, such as `100`), `redeem` (value = the redeem name, empty = any), `hotkey` (value = a key such as `F5`), `raid`, or `manual`.
- **Logic** (optional, in any order): **Cooldown** (seconds between runs), **Chance** (percent), **Scale by bits** (one item per N bits, up to a maximum).
- **Drop item** (end of a chain): item, count, spread, fall speed, start height and an optional sound (`res://` path).
Drag from a node's right dot to the next node's left dot. Select a node and press Delete to remove it. Add nodes with the list and **Add node** at the top left.

**Items** tab: one per line, `id | anvil, ball, crate or an image path | size`. **Test drop** (top bar) drops the chosen item in the preview.

**Packs** tab: **Export pack** writes `res://dropcraft/packs/<name>.dropkit.json`, one file holding your items (images included) and nodes, to share. **Import pack** adds a pack's items and nodes to your graph (below your existing nodes).

**Settings** tab: the port, your Twitch channel and whether it starts with the game.

**Build** (the one button) writes `res://dropcraft/graph.json`, the stage and the runtime, and installs the autoload `DropCraft`.

**In your game or stream overlay**
- `DropCraft.bind_target($Avatar/Head)` tells it where items land (a Control, Node2D or Node3D). `DropCraft.fire("manual", "anvil")` runs a trigger from code.
- **Twitch:** chat commands and bits are read from your channel's chat (read only, no login). A redeem that asks viewers for text arrives as `kind=redeem` with the reward's id as its value.
- **Redeems, Streamer.bot, Stream Deck:** have the tool open `http://127.0.0.1:8750/fire?kind=redeem&value=Anvil&amount=1` (use your port). This way it does not depend on Twitch's redeem API.
- With **VTuberCraft** in the project, every hit also bonks the head. Without it, items just fall.

**Not done**
- It has not been run against Twitch or Streamer.bot. The graph logic is not testable in the editor preview (the preview only shows the drop animation).
- Hotkeys only work while the game window has focus.
- The drop looks (anvil, ball, crate) are drawn shapes. Add images on the Items tab for anything nicer.
