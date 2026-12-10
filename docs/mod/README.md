# Auto-Life-Mod (the `dnd` branch)

The TTRPG brother of Auto-Life: a world kit that builds a world from its lore and keeps it on that lore while it runs,
for tabletop games run through Alexandria. It lives on this `dnd` branch until it works as a full Alexandria mod; the
video-game Auto-Life stays on `main`. Design: [world-building.md](world-building.md).

It sits on top of the Auto-Life engine (`addons/auto_life_world/`) and needs only three small hooks in it, which do
nothing until an add-on uses them:
- `world.add_module(name, module)`, `world.module(name)`: an add-on's own modules, run after the built-in ones.
- `world.has_module(name)`: whether a module is in use (its data section is there, or an add-on put it in).
- `world.add_gate(callable)`, `world.allows(action, ctx)`: asked before war, peace, ruin, death, marry, pass_law,
  defect, found and happening. With no gates the world runs exactly as before (same fingerprint, same tests).

## Use

```gdscript
var w := LifeWorld.new(data)
var kit := LifeKit.attach(w)      # after a load too: LifeKit.attach(w), then w.from_bytes(save)
print(kit.report_text())          # every feature: on, partly on (and what it works without), off (and why), not built
```

## Built

| Feature | Data | State |
|---|---|---|
| kit manifest and report | `addons/auto_life_world_kit/kit.json` | built |
| world rules and protected | `canon` | built: `law` (world rules), `protected` with modes `law`, `fate_bound` (holds 99%, gives way to players), `players_only`; players act through `canon.as_player(...)`; breaks kept for fate |
| fate-bound arcs (roles, reroute, convergence, 1-10 tiers) | `arcs` | next |
| peoples | `peoples` | planned |
| causes and groups | `causes` | planned |
| feel sliders | `macros` | planned |

Tests: `godot --headless --path . -s tests/test_kit.gd` (44 checks, with a lore run on the continent that pushes the
rules hard).
