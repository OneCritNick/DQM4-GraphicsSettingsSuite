# Graphics Settings Suite 1.2.2

A graphics mod for **DRAGON QUEST MONSTERS: The Withered World (PC)**: it removes the rolling / curved world that many
players find nauseating, and lets you tune the view: curve strength (flat ... vanilla), distant terrain, fog, depth
blur, field of view, render distance and monster spawn distance. Presets plus your own custom presets.

Visual only: no game files are modified, and your save is not touched. Please play offline while using mods.

Requires **UE4SS v4.0.0** and **[Mod Hub](https://github.com/OneCritNick/DQM4-ModHub)** (the settings menu shared by
these mods; its normal package includes UE4SS).

## Installation

1. Install [Mod Hub](https://github.com/OneCritNick/DQM4-ModHub) first.
2. Download the [latest release](https://github.com/OneCritNick/DQM4-GraphicsSettingsSuite/releases/latest).
3. Open the game folder: in Steam, right-click the game > **Manage** > **Browse local files** (it contains
   `DragonQuestMonsters4.exe`).
4. Drag the `DragonQuestMonsters4` folder from the zip into that folder, so it merges with the existing one.
   Afterwards this folder must exist: `DragonQuestMonsters4\Binaries\Win64\ue4ss\Mods\GraphicsSettingsSuite\`
   
   <img width="657" height="198" alt="image" src="https://github.com/user-attachments/assets/086e3b88-0f84-4395-be4b-78e7139d983b" />

5. Start the game, open the Mod Hub menu (**F4**, or **R1 + L3** on a controller) and pick **Graphics Settings Suite**.

The mod folder contains an `enabled.txt`, so UE4SS loads it without changes to `mods.txt`. If your
`ue4ss\Mods\mods.txt` has a line `GraphicsSettingsSuite : 0`, change it to `GraphicsSettingsSuite : 1`.

The mod starts with the **Vanilla** preset, so nothing changes until you pick something: **Balanced** (20% curve) is a
good start, **Flat** or **Flat maximum** for a completely flat world.

## Using it

The options are on five tabs: **Curve**, **Terrain**, **Fog & blur**, **View** and **Monsters**. Drag a slider or use
`<` / `>` to step through an option's values; on/off options are checkboxes. Changes apply immediately and are saved
by Mod Hub. Point at an option (or move to it with the controller) and the panel at the bottom explains it. An option
that has no effect right now (for example View distance while "Remove object draw limits" is on) shows why in place of
its controls.

At the top of the page: **Mod active** (untick it to put everything back to vanilla; your settings are kept),
**Preset**, and **Save as** Custom 1 / 2 / 3. At the bottom: **Reset to game values** (asks first).

<img width="1112" height="713" alt="ModHub" src="https://github.com/user-attachments/assets/cf8b977a-2cd5-4ba0-8a54-c416c5d19583" />


## Options

In every option the vanilla value ("game") is at the left end (Field of view and the fog sliders: in the middle), and
further right moves away from vanilla.

| Option | What it does |
|---|---|
| Mod active | OFF puts everything back to vanilla (your settings are kept) |
| Preset | See *Presets* below. Custom 1-3 are always in the list and hold vanilla values until you save over them |
| Curve strength | "game" (vanilla) at the left; further right lowers it in 10% steps down to 0% = completely flat. Maps that are flat by design stay flat. |
| Curve edge fix | Ticked (default): only with a partial curve (10%-90%), stops far terrain, trees and bushes blinking out at the top of the screen near the horizon. The engine and the foliage system decide visibility from the unbent world, so this turns their culling off in that range. Costs some GPU there (everything within draw distance is drawn, also just off screen). At game or 0% curve it changes nothing. Unticked leaves culling alone |
| Distance rim light | The pale glow on far terrain made for the curved horizon; game, then 90% ... 0% in 10% steps. 0% looks best when flat. |
| Distance fog | Unticking it removes the map's depth fog: the fog is taken out of the weather tables (so rain/area changes don't bring it back) plus a per-frame check |
| Fog thickness | 200% ... 110% / game / 90% ... 10% in 10% steps: how thick the distance fog is (left thicker, right thinner; greyed out while Distance fog is off) |
| Fog distance | x0.5 ... x0.9 / game / x1.1 ... x2.0 in 10% steps, then x2.5, x3, x4, x5, x6: how far away the fog builds up (greyed out while Distance fog is off) |
| Depth blur (indoors) | The game's distance blur (depth of field) in dungeons and indoors. **Off in every preset except Vanilla**; x2/x4/x8 keeps it but pushes it farther away |
| Terrain full detail | Forces the terrain to its highest detail everywhere (removes the far artifacts; costs some GPU). Terrain detail distance is greyed out while this is ticked |
| Terrain detail distance | Keeps detailed terrain farther away; fixes most far terrain poking through cliffs |
| Field of view | Degrees added to the game's camera angle (vanilla 64), -10 to +30; zoom levels keep working. Battles and cutscenes keep the game's angle |
| Remove object draw limits | Every object is drawn at any distance. View distance is greyed out while this is ticked |
| View / foliage detail / mesh detail / shadow distance | Render distance tuning |
| Spawn distance | The spawn radius (vanilla 40 m; x4 gives about 90 m; x0.5 to x4). Read by the game at startup: restart the game after changing it (a flashing red "Restart the game to apply!" shows under it while a restart is pending) |
| Save as Custom 1-3 | Stores your current settings in that slot (overwrites it) |
| Reset to game values | Every option back to "game" (preset Vanilla); asks first, your Custom slots are kept |

## Presets

A fresh install starts with **Vanilla** (the game unchanged). The presets go from vanilla to flat step by step. The
less curve, the farther you can see, so view distance, terrain detail and monster spawn distance grow with each step:
monsters should appear around the edge of what you can see. Depth blur is off in all of them except Vanilla.

| Preset | Curve | What else it sets | Monster spawn distance |
|---|---|---|---|
| Vanilla | game | Everything as the game ships it | x1 |
| Light curve | 70% | Rim light 70%, terrain detail x2, view distance x3 | x1.5 |
| Gentle curve | 50% | Rim light 50%, terrain detail x4, fog 80% thick, view distance x4, foliage x2, shadows x2 | x2 |
| Balanced | 20% | Rim light 20%, terrain full detail, fog 60% thick, view distance x6, foliage x4, mesh detail 0.25, shadows x2 | x3 |
| Flat | 0% | Rim light off, terrain full detail, fog 60% thick and x1.5 farther, view distance x8, foliage x4, mesh detail 0.25, shadows x2 | x3 |
| Flat maximum | 0% | Rim light off, terrain full detail, fog off, no draw limits, foliage x4, mesh detail 0.1, shadows x4 (strong PCs) | x4 |
| Custom 1-3 | | Vanilla until you save over them | |

The curve presets use the Curve edge fix. Spawn distance only changes after a game restart.

## Files

* The settings (current values, preset, Custom 1-3) are stored by Mod Hub in
  `ue4ss/Mods/ModHub/settings/GraphicsSettingsSuite.lua`. Safe to edit while the game is closed; `"game"` means
  "leave this setting to the game", checkbox options are `true` / `false`.
* The presets are part of the mod (`GraphicsSettingsSuite/Scripts/gss/settings.lua`).
* If something goes wrong, `ue4ss/UE4SS.log` has the details (please include it in bug reports).

## Uninstall

Close the game and delete `ue4ss\Mods\GraphicsSettingsSuite\`. The game is back to vanilla (the mod never changes any
game file). Its settings stay in `ue4ss\Mods\ModHub\settings\GraphicsSettingsSuite.lua` until you delete that file too.

Built and tested for the full game (Steam, Unreal Engine 5.6), version of 2026-12-01. 

Not affiliated with Square Enix.
The Graphics Settings Suit was coded usign AI.
