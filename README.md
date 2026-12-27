# Pvp Arena

A small 1v1 arena fighter made with [Godot 4.8](https://godotengine.org/download/windows/)
(the standard edition, not .NET). You play a Vanguard, a melee fighter, against a
computer rival. Everything is drawn with simple shapes for now.

## Play it

1. On this page, click the green **Code** button, then **Download ZIP**.
2. Right-click the downloaded file, choose **Extract All**, and remember the folder.
3. Start Godot. In its project list click **Import**, find the extracted folder, pick
   `project.godot`, and confirm. The first opening takes a minute.
4. Press **F5** (or the play button at the top right).

To close the game, choose Quit in its menu, or press F8 in Godot.

## Controls

| Key | Does |
| --- | --- |
| W / S | Run forward, back up |
| A / D | Sidestep |
| Left / Right arrow | Turn |
| Space | Jump |
| Right mouse + drag | Steer |
| Left mouse + drag | Look around |
| Both mouse buttons | Run |
| Mouse wheel | Zoom |
| Tab or left click | Target |
| Right click | Target and attack |
| 1 to 7 | Abilities |
| Esc | Pause |

Choose **Key bindings** in the main menu or the pause menu to change keys. Your choices
are saved on your computer. The defaults are in Godot under **Project > Project Settings >
Input Map**.

## Abilities

| Key | Ability | Use it to |
| --- | --- | --- |
| 1 | Heavy Strike | Spend Grit on damage. Your normal attacks earn Grit. |
| 2 | Leg Cut | Slow your rival so they can't get away |
| 3 | Bull Rush | Close a gap of 7 to 24 metres and stun briefly |
| 4 | Throat Jab | Interrupt a heal and block casting for a while |
| 5 | Skull Ringer | Stun for 3 seconds |
| 6 | Field Dressing | Heal. Takes 2 seconds standing still. |
| 7 | Break Free | Remove stuns and slows, even while stunned |

Pillars block sight, so hiding behind one is a good way to heal. Repeated stuns get
shorter and then stop working for a while.

## Change the game

No code needed: in Godot's file list (bottom left), double-click a file and edit its
numbers in the Inspector (right side). Save with Ctrl+S and press F5.

- `data/abilities/` has one file per ability. Tooltips update by themselves.
- `data/heroes/vanguard.tres` has health, speed, normal attacks and the ability order.

## How the code is laid out

- `sim/` is the rules of a match, with no graphics. Only the server runs it.
- `net/match_link.gd` carries requests to the server and results back. Practice mode
  runs both sides on one computer.
- `client/` is what you see: menu, controls, camera, fighters, bars.
- `tests/run_tests.gd` checks the rules, bot matches and a real network connection:
  `godot --headless --path . -s tests/run_tests.gd`

There is no online menu yet. Before playing over the internet, movement also needs
smoothing for lag.
