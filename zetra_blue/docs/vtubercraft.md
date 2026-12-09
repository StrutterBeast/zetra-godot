# VTuberCraft (Zetra Red > vrTuber)

Face tracking for VTuber avatars. It reads the data of **OpenSeeFace**, an open-source webcam face tracker, and turns it into head rotation, blinks and mouth values.

**How to use it**
1. Run OpenSeeFace's tracker on its own (it is a separate program). By default it sends UDP data to `127.0.0.1`, port `11573`.
2. In VTuberCraft press **Listen**. The meters on the left show what it sees: head pitch / yaw / roll, both eyes, mouth open and mouth wide. If a packet is not the expected size it says so.
3. Tune smoothing, gains and the invert boxes on the right until the meters move the way you want. Set the blend shape names your model's face mesh uses.
4. Press **Build**. It writes `res://vtubercraft/settings.json` and `res://vtubercraft/vtuber_tracker.gd` and installs the autoload `VTuberTracker`. Stop **Listen** before you run a game, so the port is free.
5. In your game: `VTuberTracker.bind_head(head_node)` and `VTuberTracker.bind_mesh(face_mesh)`. The raw values are `VTuberTracker.head_euler`, `eye_open_left`, `eye_open_right`, `mouth_open` and `mouth_wide`, and the signals are `tracking_updated` and `tracking_lost`.

**What it is not**
- It does not track your face itself and does not include OpenSeeFace. Nothing from OpenSeeFace, VPuppr or OpenVT is bundled; this is original code that reads the same packets.
- The packet layout was written from the public description of OpenSeeFace's format, not tested against a live tracker. If the meters stay empty and the status shows a packet size, tell me the number.
- It does not draw a model. Use it with your own avatar.

It sits in the vrTuber category with **DropCraft**. They work together: when DropCraft drops something on your head, it bonks the head through `VTuberTracker.extra_euler`. Each one also works without the other.
