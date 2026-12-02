# Nightmare Toolkit for Godot 4

A Godot 4.2+ plugin (built for 4.4) focused on three nodes for 3D horror/platformer games with a side-view camera:

| Node | What it is |
|---|---|
| **`CharacterSystem`** | A complete playable character with a visual configuration window (double-click) |
| **`CSCamera`** | The camera that follows the character |
| **`NTEnemy`** | An enemy that sees, hears, patrols and chases |

Everything else in the plugin supports these three: visual scripting (Behavior Graph), animation states and bone sockets, death/respawn, noise, editor tools.

---

## Installation

1. Copy `addons/nightmare_toolkit` into your project. When updating, **paste over** the old folder and replace the files. If an update removed files, delete them manually.
2. **Project → Project Settings → Plugins** → enable **Nightmare Toolkit**.
3. Enabling the plugin:
   - registers the `NTGame` autoload (death, respawn, flags, save) and the `NTNoise` autoload (noise);
   - creates the `nt_*` input actions (keyboard + gamepad);
   - adds settings under **nightmare_toolkit/**;
   - opens the **Nightmare** dock and the **Behavior** bottom panel.

> This repository is also a ready Godot project: run `demo/demo_level.tscn`.

---

## 🧍 CharacterSystem

### Add it
**+ (Add Node)** → search **`CharacterSystem`**, or use the **Character System** button in the dock. The node **builds itself**: collision, placeholder visual, AnimationPlayer, camera (if the scene has none) and Behavior.

### What it does
- Moves: walk, run, crouch (silent), depth movement (W/S).
- Jumps with coyote time and jump buffer, with heavier falls.
- **Ledge grab** and climb.
- **Noise** on footsteps and landings, which `NTEnemy` can hear.
- **Push & pull:**
  - Walking against a wall or object counts as **pushing**, and RigidBody3D objects get pushed.
  - Holding **E** (`nt_interact`) with an object in front **grabs** it.
  - Walking backwards while grabbing **pulls** the object, which comes along. Walking forward while grabbing pushes it.
  - Settings are in Configurator → Character → Push & Pull.
- Can be **hidden** from enemies: `set_hide_source(source, true)` or the **Set Hidden** node.
- Optional fall death.
- Footstep/jump/land/death sounds.
- **Ability toggles:** run, jump, crouch, ledges, noise.

### 🧗 Ledge Grab & Climb
A socket-based ledge system with smart detection, hand placement and climbing.

1. **Hand sockets:** Configurator → Character → *Ledge Grab & Climb* → **✋ Create Hand Sockets Automatically**. This creates `LeftHand` / `RightHand` on the hand bones. You can also make them by hand in Animation Editor → Sockets and pick them in the dropdowns.
2. **Interactive collision:** dock → **Climbable Ledge** creates a `CSClimbable` (Area3D + box). Place it so the **top of the box sits on the ledge**; the yellow line in the viewport is the edge. Per object you can set:
   - allow hang / climb up / shimmy;
   - its own hang and climb animations;
   - a climb time;
   - a ledge drop (lip) and the top inset.
3. **Detection:** when the character jumps into a CSClimbable, the system checks the hand sockets. The edge must be **within reach of the hands** (+ *Reach above the hands*), close to the wall and in front of the character. *Detect ledges on* chooses between **Climbable zones + any wall**, **Only Climbable zones** and **Any wall (raycast)**.
4. **Grab (hands measured on the skeleton):** the character faces the wall and the body is placed so that **the hands of the hanging animation are exactly on the edge**. The hand bones are measured straight from the animation data (forward kinematics), so it works with any model size and any hanging animation. Then **both hands are locked on the edge with IK** (SkeletonIK3D, one per arm, root = *Arm bones in IK chain* above the hand). Spacing and offsets (*Hand offset up / out*) are configurable. *Feet-to-ledge (fallback)* is only used when the hands can't be measured (no skeleton, no hand bones or no hanging animation).
5. **While hanging** the character **stays on the ledge even with no keys pressed**:
   - **W** (`nt_move_forward`) **climbs up** with **motion warping**: the Climbing animation plays and the system corrects, little by little, the difference between what the animation does and what this ledge needs. At the start the hands stay where they were; at the end the **hips are exactly at standing height on the top** (measured from the idle animation), so the feet touch the surface; the hands let go at 60%. The duration follows the climbing animation (*Climb duration = climb animation*);
   - works **with or without root motion**: with root motion the warping follows the animation's own rise and forward movement (most natural result); without it the body rises first and then moves onto the top (*Rise part of the climb*);
   - at the end the idle animation blends in while the model settles smoothly (no pop); the camera follows the body during the whole climb;
   - **S** (`nt_move_back`) **drops** from the ledge;
   - **A / D** shimmy along the edge (limited to the box ends);
   - if W/S was already held while jumping, release it and press it again;
   - options: *Climb up automatically after grabbing* (also per CSClimbable) and *Hold toward wall to climb (s)*.
6. **Animations:** the states **Hanging**, **Shimmy Left**, **Shimmy Right** and **Climbing** (Animation Editor → Create Default States). Mixamo names like *Hanging Idle*, *Left/Right Shimmy* and *Braced Hang To Crouch* are detected. A CSClimbable can override them.
7. **Graph:**
   - events: **On Ledge Grabbed** (ledge point + climbable), **On Climbed Up**, **On Ledge Released**;
   - actions: **Climb Up**, **Drop From Ledge**, **Try Grab Ledge**;
   - values: **Is Hanging**, **Get Ledge Point**.

### Character Configurator (double-click the node)
| Left: **Components** | Center: **Viewport / Behavior** | Right: **Details** |
|---|---|---|
| Click a component to see its details; **+** buttons; **Swap 3D Model** | Orbitable 3D preview (green capsule = collision, blue arrow = front) and the graph editor | Options of the selected component, with ⓘ tooltips |

| Component | Details |
|---|---|
| Character | Abilities, movement, jump, crouch, ledges, noise, controls, sounds |
| Collision | Body height and width |
| Visual / Model | Model size, rotation and height |
| Animations | Simple per-state mapping, or open the **Animation Editor** |
| Camera | All CSCamera options |
| Behavior | Enable, debug log, open graph, variables |

Top bar: Undo/Redo, Save Scene, ▶ Play Scene, 🎞 Animations & Sockets.

### 🎨 Materials
Click **🎨 Materials** in the Components list, or **→ Materials** in the character details. Every mesh of the character is listed with its **material slots**. For each slot you can:
- **swap the whole material** by dragging a material onto it;
- edit **Color, Texture, Normal map, Roughness and Metallic** directly. An editable copy of the original material is created, so the model file is never changed;
- click **Reset to original**, or open the material in the Inspector.

Each slot has a number (`#0`, `#1`...) that is used **in game** by the graph nodes **Set Material Slot**, **Set Material Slot Color** and **Get Material Slot Count**, or in code with `set_material_slot(index, material)` and `set_material_slot_color(index, color)`.

### 🎞 Animation Editor
**Animation States:** add as many as you want. Each state has:
- a **name** (e.g. "Pull Object");
- an **animation**;
- **when to play**: Idle, Walking, Running, Walking in depth, Turning, Crouch idle/walk, Jumping, Falling, Landing, Hanging, Climbing, Hidden, **Pushing**, **Pulling**, **Grabbing**, Dead, Always, **Manual** (from graph/code) or **Graph Variable is true**;
- **loop**, **speed**, **blend time** and **play to end**.

**The list order is the priority**: the first state whose condition is true plays.

- **Create Default States** builds the basic list and guesses animations by name.
- **📥 Import Animations** binds animations from other files (e.g. Mixamo FBX *Without Skin*) to the character skeleton:
  - asks **who the animations belong to**;
  - shows bone compatibility (`65/65 ✔`);
  - options: in place, rotations only, keep hips height, auto-create states;
  - saves to `<name>_animations.res`.
- **Root motion:** Mixamo animations without *In Place* (e.g. climbs) move the hips. Because the CharacterSystem also moves the body, the character floats or slides. To fix it:
  - on an imported animation: select its state → **Root Motion → Remove Horizontal (XZ)** for walk/run/push, or **Remove All (XYZ)** for climb/vault/hang. The animation file is saved;
  - when importing: *Root motion* = **Auto** removes all axes from climb/vault/hang animations and the horizontal axes from the others;
  - climbing animations can also **keep** their root motion: the ledge system warps it to the real ledge height (see *Ledge Grab & Climb*).
- **🔧 Fix Animation Tracks:** if you see `couldn't resolve track` warnings (for example after swapping or renaming the model), this rebinds every animation to the current skeleton and removes tracks of bones the skeleton doesn't have. It also runs automatically when you swap the model or click *Reconnect to Skeleton*.
- **Sockets:** attach objects to bones.
  1. Click **+ New Socket**.
  2. Pick the bone.
  3. Pick the object.
  4. Adjust position, rotation and size.

  In game: **Attach to Socket** / **Detach from Socket** nodes, or `attach_to_socket("Hand", scene)`.

**Animation logic:**
1. In the graph, use **Event Update Animation** to compute Boolean variables (e.g. `is_running`).
2. Create animation states with the condition **Graph Variable is true**.

---

## 🧩 Behavior Graph (visual scripting)

Open it from the **Behavior** bottom panel or the Configurator tab.

### Wires and pins
- **White wires = execution**: events → actions.
- **Colored wires = data**, colored by type:

| Type | Color | Holds |
|---|---|---|
| Boolean | 🔴 red | true / false |
| Byte | 🟢 dark green | integer 0–255 |
| Integer | 🩵 cyan | whole numbers |
| Float | 🍏 light green | decimals |
| Name | 🟣 lilac | identifiers (bones, tags) |
| String | 🩷 magenta | plain text |
| Text | 🌸 pink | translatable UI text |
| Vector | 🟡 yellow | X, Y, Z |
| Rotator | 🟪 purple | Pitch, Yaw, Roll |
| Transform | 🟠 orange | location + rotation + scale |
| Object Reference | 🔷 light blue | a node |
| Array | ⬜ | a list of values |

- Unconnected inputs show an **editable default value** on the node, which hides when you connect a wire.
- Connections are type-checked. Numbers connect to each other, and anything connects to text.
- **Pure nodes** (green title, no white pins) are computed on demand: math, logic, getters.

### Nodes
| Category | Nodes |
|---|---|
| **Events** | Event BeginPlay, Event Tick (Delta), Every X Seconds, Input Action Pressed/Released, On Jumped, On Landed (Fall Speed), On Footstep, On State Changed, On Hidden/Unhidden, On Death, On Respawn, **On Body Entered/Exited (Overlap)**, **Custom Event (typed parameters)**, **Call Custom Event**, **Set Timer by Event**, Clear Timer, Send Event (by name) |
| **Flow Control** | **Branch**, **Is Valid (Branch)**, **Sequence** (Then 0–3), **FlipFlop**, **ForLoop**, **ForEachLoop**, **WhileLoop**, **Delay**, **DoOnce** (with Reset), **Gate** (Enter/Open/Close/Toggle), **Switch on Int / String / Character State**, Random Branch, Quick Condition |
| **Variables** | **Get / Set** (from the **My Variables** panel), Increment Variable, Get/Set Global Flag |
| **Math** | Add, Subtract, Multiply, Divide, Modulo, Min, Max, Absolute, Round, Floor, Ceil, Sign, Power, Square Root, Sin, Cos, Clamp, Lerp, **Map Range Clamped**, Random Float/Integer, To Float, To Integer |
| **Logic** | == != > < >= <=, **AND, OR, XOR, NOT**, In Range, Nearly Equal, Select |
| **Vectors** | Make/Break Vector, Vector + − ×, Vector Lerp, Dot Product, Length, Distance, Normalize, Make/Break Rotator, Get Forward Vector, Make/Break Transform |
| **Arrays** | Make Array, Length, Get, Contains, Add, Remove, Clear |
| **Text** | Append, String Contains, String Length, To String, To Name, To Text, Format Text |
| **Character** | Self, **Get Player Character**, **Get Input Axis**, Get Velocity/Speed/Location/Rotation/Transform, Is On Floor/Falling/Crouching/Hidden, Get Character State, Is Input Action Pressed, Set Location, Set Transform, Set Hidden, Set Input Enabled, Set Respawn Point, Kill Character |
| **Movement** | On Ledge Grabbed, On Climbed Up, On Ledge Released, Climb Up, Drop From Ledge, Try Grab Ledge, Is Hanging, Get Ledge Point, **Input Axis Move** (event with Axis X/Y and World Direction), **Add Movement Input**, Add Movement Input (Axes), **Jump**, Launch Jump (Force), **Set Running**, **Set Crouching**, **Launch Character**, Set Velocity, Stop Movement Immediately, Face Direction, Set Speeds, Set Gravity Scale, **Set Built-in Input Enabled**, Get Movement Input, Is Moving, Is Running, **Is Pushing**, **Is Pulling**, Get Grabbed Object, **Set Grabbing**, Get Facing Direction |
| **Animation** | Set Material Slot, Set Material Slot Color, Get Material Slot Count, Event Update Animation, On Animation State Changed, Get Animation State, Play/Stop Animation State, Play Animation, Set Animation Play Rate, Attach to/Detach from Socket |
| **Camera** | Camera Shake, Set Camera Shake Enabled, Stop Camera Shake, Camera Focus On, Camera Release Focus, Set/Reset Camera Framing |
| **Effects** | Print String, Make Noise, Play Sound, Spawn Scene |
| **Advanced** | Get Node by Path, Is Valid, **Get/Set Variable (Other Graph)**, **Destroy Node**, Get Distance To, Get/Set Property, Call Function, Set Visibility |
| **Organization** | Comment, **Reroute** |

### Custom Events with parameters
1. Side panel → **Custom Events → + Event**, or search "Custom Event".
2. Name it and click **+ Add Parameter**. Each parameter has a name and a type (Boolean, Integer, Float, Vector, Object...) and becomes an **output pin** of the event.
3. Call it with **Call Custom Event**: pick the event in the list (or search "Call event_name") and it gets one **input pin per parameter**. **→** jumps to the event.
   - **Target** (Object): calls the event on another object's graph (the object itself or its Behavior child).
   - **Call on all graphs**: broadcasts to every graph.
4. **Set Timer by Event** calls a Custom Event after N seconds, optionally looping. **Clear Timer** stops it.
5. From code: `runner.send_event("take_damage", null, {"amount": 10.0})`.

Renaming the event or changing its parameters updates every Call node automatically; wires to removed parameters are dropped. The starter graph has an example: `take_damage(amount: Float)`, called after a hard landing.

The Behavior Graph also works on **level objects**. Add a Behavior node (dock → *Add Behavior to Selected*) to an Area3D, door or platform and use **On Body Entered/Exited**, **Get Player Character**, **Destroy Node**, **Get/Set Variable (Other Graph)** and **Call Custom Event** with a Target.

### Editor features
- **My Variables** panel: create typed variables (Boolean, Integer, Float, Vector...), then use **Get ▸** / **Set ▸** or search "Get name".
- **Right click** or **drag a wire into empty space** opens the node search. The search only shows nodes compatible with the wire type and connects automatically. This works from inputs too.
- Ctrl+C/V/D, Delete, **Ctrl+Z**.
- ⚠ warnings on unconnected nodes.
- Frame All and a minimap.
- Save the graph as a reusable `.tres` file.
- **● LIVE:** run the game (F5) and executing nodes light up.

**Example:** `On Landed` → (Fall Speed `>` 7) → `Branch` → True → `Camera Shake`

### Controlling movement from the graph
By default the CharacterSystem moves by itself with keyboard/gamepad (**Built-in keyboard/gamepad movement**, in Configurator → Controls). You can:
- **Add on top of it:** e.g. `Event Tick` → `Add Movement Input` (wind pushing the character), `Launch Character` (trampoline), `Set Running` (forced run in a chase).
- **Take full control:** turn off *Built-in keyboard/gamepad movement* (or use `Set Built-in Input Enabled` = false), then rebuild the controls in the graph:
  - `Input Axis Move` → (Axis X × 0.5 for a slow walk) → `Add Movement Input (Axes)`;
  - `Input Action Pressed (nt_jump)` → `Jump`;
  - `Input Action Pressed/Released (nt_run)` → `Set Running` true/false;
  - `Input Action Pressed/Released (nt_crouch)` → `Set Crouching` true/false.

  The character still applies its rules: speeds, acceleration, gravity, ledges, noise and animations.

---

## 🎥 CSCamera
- Smooth follow, the same at any FPS, with look-ahead.
- **Does not bob with jumps** (it follows ground changes and climbs).
- Reacts to the character: closer when crouching or hidden, wider FOV when running.
- Optional dead zone, bounds and handheld sway.
- Wall avoidance (off by default because of invisible front walls).
- `set_framing()` / `reset_framing()`.
- `focus_on(node, seconds)` / `release_focus()`.
- **Camera shake:**
  - shake with `shake(0.5)` or `get_tree().call_group("nt_camera", "shake", 0.5)`;
  - disable per camera with `shake_enabled = false`, or weaken it with `shake_intensity`;
  - disable globally with `CSCamera.set_shake_globally(false)` or the project setting `nightmare_toolkit/camera/shake_enabled`.

## 👹 NTEnemy
States: `IDLE → PATROL → INVESTIGATE → CHASE → SEARCH → RETURN`, then `CATCH`.
- **Sight:** cone, range and line of sight blocked by walls, plus close-range sensing.
- **Suspicion meter:** investigates first, then chases.
- **Hearing:** footsteps and any `NTNoise.emit_noise()`.
- Can't see a hidden character, unless it hid while being chased.
- Patrols a `Path3D` (loop or ping-pong), with an optional `NavigationAgent3D`.
- Catching the player calls `NTGame.kill_player()`, which fades and respawns.
- **Editor gizmos:** sight cone and hearing radius in the viewport.
- `debug_label` shows the state and suspicion above the enemy.

## ⚙️ Support systems
- **`NTGame`:** death with fade, respawn point (`set_respawn_point()` or the **Set Respawn Point** node), progress flags, `save_game()` / `load_game()`.
- **`NTNoise`:** `NTNoise.emit_noise(position, radius)`.
- **Settings** (`nightmare_toolkit/`): reload scene on death, death/fade times, global camera shake, debug drawing.
- The autoloads are repaired automatically when the plugin folder is replaced.

## 🛠️ Nightmare dock
- **Create:** Character System, Enemy + Patrol, Camera (CSCamera), **Climbable Ledge**.
- **Character Template:** a reusable `.tscn`, or Add Behavior to Selected.
- **Level design:** Snap to Floor, Align Depth.
- **Validate Scene:** catches common mistakes. Double-click an item to select the node.

## Default controls
| Action | Keyboard | Gamepad |
|---|---|---|
| Move | A/D (or ←/→) | Left stick / D-pad |
| Depth | W/S (or ↑/↓) | Left stick |
| Jump / climb ledge | Space | A |
| Run | Shift | RT |
| Crouch / drop ledge | Ctrl or C | B |
| Interact (free to use in the graph) | E | LT or RB |
