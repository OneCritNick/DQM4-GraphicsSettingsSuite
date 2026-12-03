# Mod sources

| Path | What |
|---|---|
| `GraphicsSettingsSuite/` | The mod (1.1.0, mouse menu): `Scripts/main.lua`, `Scripts/gss/*.lua`, `presets.lua`, `README.md` (player docs) |
| `FlatWorldProbe/` | Research probe (v17), not shipped. F5 Nanite modes, F6 post-process off, F7 WPO disable distance, F8 hide far objects, F9 curve settings, F10 view snapshot to `dumps/` |
| `RELEASE_README.md` | Readme placed next to the game exe by the main release zip |
| `RELEASE_README_MODONLY.md` | Readme of the mod-only zip (no UE4SS; for players who already have UE4SS 4.0.0) |
| `NEXUS_DESCRIPTION.bbcode` | Nexus page text: brief overview + detailed description (BBCode), not shipped |
| `deploy.sh` | `bash deploy.sh` checks (luacheck + `tools/scripts/sim_gss.py`) and deploys to the local copy in `game/`; `probe` / `both` also install the probe |

Release zip: `tools/pyenv/Scripts/python -I tools/scripts/build_release.py J:/DragonQuestWitheredWorld gss full` → `release/full/GraphicsSettingsSuite_v<version>.zip` (mod only: needs Mod Hub, which ships UE4SS). Install notes for the mod page: `mod/RELEASE_README.md`.
Probe smoke test: `tools/pyenv/Scripts/python -I tools/scripts/smoke_probe_v9.py mod/FlatWorldProbe/Scripts/main.lua`.
Findings and history: `MOD_PLAN.md`.
