# AGENTS.md

Juego de carreras con dos front-ends separados compartiendo un núcleo de IA en C++. **Todo el código, comentarios, UI, docs, mensajes de commit y respuestas en conversación deben estar en español.**

## Convención de commits

Los mensajes de commit deben ser en español y cumplir:
- **Resumen general**: primera línea describe el cambio a grandes rasgos (ej. `feat: integrar reductor de velocidad`).
- **Detalle**: cuerpo del commit explica qué se modificó, por qué y cualquier consecuencia (ej. archivos afectados, comportamientos cambiados, migraciones requeridas).

## Two applications

- **Godot 4.7 3D game (active)** — `godot_project/`. Main scene `scenes/AppRoot.tscn`; autoloads `GameSession` and `SceneRouter` route between `Menu.tscn` and `Race3D.tscn`/`SimulationManager3D`. `SceneRouter.start_race(RaceConfig)` validates the config and creates the race; only one layer is populated at a time. Modes, circuits, vehicles, and teams come from `godot_project/scripts/catalogs/*.gd`.
- **Raylib 2D desktop simulation** — entry `src/main.cpp` → `Simulation`; core physics/geometry in `src/core`, AI in `src/ai`, Raylib rendering in `src/graphics`. Built with CMake.
- The two share `src/ai/NeuralNetwork`. Only `GodotBrain` (`src/godot/`) is exposed to GDScript, so changes under `src/ai` must be rebuilt in **both** the CMake and SCons targets.
- `scenes/Main.tscn`, `scenes/Main3D.tscn`, `scripts/Car.gd`, and `scripts/SimulationManager.gd` are legacy/experimental and not part of the runtime flow; don't build on them.
- C++ headers live in `include/{core,ai,graphics}` and are included **without** a subdirectory prefix (e.g. `#include "NeuralNetwork.hpp"`). Godot bindings are the exception: `.hpp` files live in `src/godot/`.

## Commands

Desktop (Windows, MinGW/Ninja in `build/`):

```powershell
cmake -B build
cmake --build build
ctest --test-dir build --output-on-failure
.\build\NeuroGenetica.exe
```

Individual C++ suites: `build\QuadTreeTests.exe`, `build\NeuralNetworkTests.exe`, `build\GeneticAlgorithmTests.exe`.

Godot:

```powershell
.\compilar_libreria_godot.bat   # clones godot-cpp 4.3 if missing, then: scons platform=windows target=template_debug -j6
.\ejecutar_juego_godot.bat      # run game (finds Godot 4.7.2 or `godot` on PATH)
.\abrir_editor_godot.bat        # open editor
```

Headless Godot tests (they `extend SceneTree`):

```powershell
godot --headless --path godot_project --script tests/smoke_flow.gd
```

Files: `smoke_flow.gd`, `smoke_menu_ui.gd`, `smoke_race_lifecycle.gd`, `test_speed_reducer.gd`. They need the freshly built `godot_project/bin/*.dll`; without it GDScript fails with `Could not find type "GodotBrain"`.

## Gotchas

- `CMakeLists.txt` uses `file(GLOB_RECURSE SOURCES "src/*.cpp")`, which also matches `src/godot/*.cpp`. Those need godot-cpp headers not on the CMake include path, so a **fresh** desktop configure fails until `src/godot` is excluded from that glob (an existing build dir may still work because GLOB has no `CONFIGURE_DEPENDS`).
- `SConstruct` lists sources explicitly — a new GDExtension `.cpp` is invisible to the build until it is added to `sources`.
- The network genome is fixed by tests and saved teams: 6 inputs → 8 hidden → 2 outputs = **74 flat weights**. Don't change topology or weight ordering without migrating `godot_project/saved_teams/*.json` and updating tests.
- Bundled rival teams are read from `res://saved_teams/`; player saves (`G`) go to `user://saved_teams/`.
- C++ tests use bare `assert` and print `[PASS]` lines. Build Debug (the current cache is Debug); in Release assertions are compiled out and `ctest` can pass vacuously.
- Godot smoke tests signal results with printed markers (`FLOW_BEGIN`/`FLOW_FAIL`, `SPEED_REDUCER_TEST_RESULT=`, etc.). Judge pass/fail by those markers, not the process exit code — the engine emits leak/RID errors on shutdown that force a non-zero exit.
- Update `godot_project/bin/libneurogenetica.windows.template_debug.x86_64.dll` by rebuilding, not by hand; the `.gdextension` file maps debug/release DLL names explicitly.

## Git workflow

`feature/*` → `development` → `main` (protected, releases only). Don't commit directly to `main`.
