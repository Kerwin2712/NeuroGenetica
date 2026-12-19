# AGENTS.md

Juego de carreras con dos front-ends separados compartiendo un núcleo de IA en C++. **Todo el código, comentarios, UI, docs, mensajes de commit y respuestas en conversación deben estar en español.**

## Convención de commits

Los mensajes de commit deben ser en español y cumplir:
- **Resumen general**: primera línea describe el cambio a grandes rasgos (ej. `feat: integrar reductor de velocidad`).
- **Detalle**: cuerpo del commit explica qué se modificó, por qué y cualquier consecuencia (ej. archivos afectados, comportamientos cambiados, migraciones requeridas).

## Dos aplicaciones

- **Godot 4.7 3D (activa, rama `development`)** — `godot_project/`. Escena principal `scenes/AppRoot.tscn`; autoloads `GameSession` y `SceneRouter` rutean entre `Menu.tscn` y `Race3D.tscn`/`SimulationManager3D` o `Highway3D.tscn`/`HighwayManager3D`. `SceneRouter.start_race(RaceConfig)` valida la config y crea la carrera; solo una capa poblada a la vez. Modalidades, circuitos, vehículos y equipos vienen de `godot_project/scripts/catalogs/*.gd`.
- **Raylib 2D simulación escritorio** — entrada `src/main.cpp` → `Simulation`; física/geometría en `src/core`, IA en `src/ai`, render Raylib en `src/graphics`. Compila con CMake.
- Las dos comparten `src/ai/NeuralNetwork`. Solo `GodotBrain` (`src/godot/`) se expone a GDScript, así que cambios en `src/ai` requieren reconstruir **ambos** targets (CMake y SCons).
- `scenes/Main.tscn`, `scenes/Main3D.tscn`, `scripts/Car.gd`, `scripts/SimulationManager.gd` son legacy/experimental y no forman parte del flujo runtime; no basarse en ellos.
- Cabeceras C++ en `include/{core,ai,graphics}` incluidas **sin** prefijo de subdirectorio (ej. `#include "NeuralNetwork.hpp"`). Bindings Godot son la excepción: `.hpp` en `src/godot/`.

## Comandos

Desktop (Windows, MinGW/Ninja en `build/`):

```powershell
cmake -B build
cmake --build build
ctest --test-dir build --output-on-failure
.\build\NeuroGenetica.exe
```

Suites C++ individuales: `build\QuadTreeTests.exe`, `build\NeuralNetworkTests.exe`, `build\GeneticAlgorithmTests.exe`.

Godot:

```powershell
.\compilar_libreria_godot.bat   # clona godot-cpp 4.3 si falta, luego: scons platform=windows target=template_debug -j6
.\ejecutar_juego_godot.bat      # ejecuta juego (busca Godot 4.7.2 o `godot` en PATH)
.\abrir_editor_godot.bat        # abre editor
.\entrenar_modelos_ia.bat       # entrenamiento headless 4 dificultades (Novatos → Maestros IA)
```

Entrenamiento headless directo:

```powershell
godot --headless --path godot_project --script tools/train_teams.gd
```

Pruebas headless Godot (extienden `SceneTree`):

```powershell
godot --headless --path godot_project --script tests/smoke_flow.gd
godot --headless --path godot_project --script tests/smoke_highway.gd
```

Archivos de prueba: `smoke_flow.gd`, `smoke_menu_ui.gd`, `smoke_race_lifecycle.gd`, `smoke_highway.gd`, `test_speed_reducer.gd`, `test_turbo_obstacle.gd`, `test_oil_trap.gd`, `test_oil_trap_vehicle_body.gd`, `test_vehicle_body_turbo.gd`, `test_efecto_visual_turbo.gd`, `test_vehicle_body_ai.gd`, `test_audio_vehiculos.gd`, `test_race_positions.gd`, `test_color_personalizacion.gd`, `test_respawn_system.gd`, `test_vidas_autopista_2p.gd`, `test_power_system.gd`, `test_power_integration.gd`, `test_track_turbo_boxes.gd`, `test_track_start_obstacles.gd`. Requieren `godot_project/bin/*.dll` recién compilado; sin él GDScript falla con `Could not find type "GodotBrain"`.

Los tests que simulan controles del jugador deben enviar **teclas físicas** (`InputEventKey` con `physical_keycode` + `Input.flush_buffered_events()`), no acciones `ui_*`: `LocalPlayerControls3D` lee `Input.is_physical_key_pressed` (A/D/W/S). Ignorar el flush deja la entrada acumulada y el vehículo no reacciona en headless.

## Modalidades de juego (ModeCatalog)

| ID | Nombre | Disponible | Pasos menú |
|---|---|---|---|
| `cup` | 🏆 Modo Copa | ✅ | circuit → vehicle → team → options |
| `spectator` | 👁️ Modo Espectador IA | ✅ | circuit → team → options |
| `endless` | 🛣️ Supervivencia Autopista | ✅ | vehicle → team |

- **Copa**: jugador humano vs 9 IAs, puntos por ronda, evolución entre rondas con MaxHeap elitista.
- **Espectador**: 10 IAs, cámara libre isométrica.
- **Autopista (endless)**: 4 carriles infinitos, 6 segmentos reciclables, obstáculos (reductores/barreras), 6 autos IA con `GodotBrain`, velocidad y densidad progresivas, fin al morir jugador (HP=0). En 2P (pantalla dividida) cada humano tiene 3 vidas, pierde una al quedarse sin salud o al alejarse más de 100 m del rival, reaparece detrás del líder con 3 s de modo fantasma y gana automáticamente cuando el otro queda eliminado.

## Personalización de color

- **Catálogo editable** `scripts/catalogs/ColorCatalog.gd` (`class_name ColorCatalog`): `PLAYER_COLORS` (Rojo por defecto) alimenta los selectores del menú; `AI_COLORS` es la paleta exclusiva de las IAs. `ai_palette(reserved_colors)`/`shuffled_ai_palette(...)` excluyen los colores reservados por jugadores y nunca entregan colores de jugador a los rivales.
- `RaceConfig` transporta `player1_color` y `player2_color` (por defecto Rojo y Azul del catálogo) con `get_player_color(slot)`/`set_player_color(slot, color)`; `GameSession.store_config()` los copia.
- `MenuController.gd` añade la sección `PlayerColorsSection` debajo de la cantidad de jugadores cuando la modalidad define `"player_colors": true` (Copa y Autopista). El selector de P2 (`Player2ColorRow`) se muestra automáticamente sólo al elegir 2 jugadores; las vistas previas `Player*ColorPreview` reflejan el color elegido.
- `SimulationManager3D` y `HighwayManager3D` aplican los colores humanos con `set_car_color()` después de la asignación automática; los coches IA reciben exclusivamente colores de `ColorCatalog.AI_COLORS`.
- Test headless: `tests/test_color_personalizacion.gd` (marcador `COLOR_PERSONALIZACION_RESULT=`), que cubre catálogo, configuración, UI de Copa/Autopista, visibilidad de P2, persistencia y colores reales en ambos vehículos.

## Entrenamiento evolutivo (`tools/train_teams.gd`)

- 4 tiers estrictamente escalonados: **Novatos** (12 gens, 62-88 km/h), **GT Pro** (14 gens, 92-114 km/h), **Elite** (18 gens, 112-130 km/h), **Maestros IA** (24 gens, 124-140+ km/h).
- Parrilla real de 10 autos CON colisiones físicas; fitness combina progreso real (`Track3D.puntuacion_progreso(race_progress)`), salud, supervivencia, banda de velocidad por tier y penalización por choques.
- Selección elitista con **MaxHeap** (O(k log N)), cruce uniforme + mutación gaussiana con tasas decrecientes.
- Guarda parrilla completa ordenada (10 genomas + stats) en `res://saved_teams/Escuderia_*.json`.
- Opción `--only-extreme` para re-entrenar solo Maestros IA cargando tiers previos.
- Benchmark final de validación (82s, tráfico real) imprime resumen comparativo 4 dificultades.

Equipos guardados (4): `Escuderia_Novatos.json`, `Escuderia_GT_Pro.json`, `Escuderia_Elite_Leyendas.json`, `Escuderia_Maestros_IA.json`. Jugador guarda (`G`) en `user://saved_teams/`.

## Estructuras de datos avanzadas (GDScript)

- **`SpatialTree3D`** (`scripts/SpatialTree3D.gd`): árbol de partición espacial 3D (AABB) para indexar geometría de pista; podado O(log N) para raycasting y consulta de pista. Cero alloc, salida temprana O(1) en pista.
- **`MaxHeap`** (`scripts/MaxHeap.gd`): cola de prioridad genérica; push/pop/peek_max en O(log N), get_top_k en O(k log N). Usado en selección elitista (entrenador y copa), no para clasificar carreras.
- **`VehicleInteractionProfile`** (`scripts/VehicleInteractionProfile.gd`): Resource configurable de daño por impacto (velocidad relativa, umbral, cooldown, máx). Usado por `scenes/vehicle_body_3d.gd`, que calcula daño en `body_entered`, controla salud/muerte y restaura el vehículo al reiniciarlo. `ReductorVelocidad.gd` aplica modificadores a los vehículos mediante `add_speed_modifier`/`remove_speed_modifier`.
- `RaceVehicle3D` (`VehicleBody3D`) usa cinco rayos de distancia y la velocidad normalizada como seis entradas para `GodotBrain` (arquitectura fija 6 → 8 → 2; 74 pesos). Tiene el frente en su eje local `+Z`; sus sensores y cálculos de velocidad deben respetar esa orientación.

## Progreso y clasificación de carrera

- **Puertas con dirección** (`Track3D.gd`): cada checkpoint guarda posición y `checkpoint_tangents`. `checkpoint_crossed(desde, hasta, idx)` detecta el cruce del segmento entre la posición física anterior y la actual de atrás hacia adelante, dentro del ancho de pista (`track_width*0.5 + 1 m`). Marcha atrás, pasto o saltos laterales no cuentan. `track_length` es la longitud horizontal de la línea central.
- **Progreso continuo** (`race_progress`, en vueltas): `current_lap + (current_checkpoint + fracción_del_tramo) / total_checkpoints`, con `get_checkpoint_fraction()` en `Track3D.gd`. Se calcula en `vehicle_body_3d.gd`, que resetea `race_progress`, `race_finished`, `finish_time` y `_max_race_progress` en `reset_car()`.
- **Distancia real** (`distance_traveled`): sólo suma incrementos de `race_progress` por encima de `_max_race_progress` multiplicados por `track_length`; girar en círculos, derrapar, retroceder o repetir un tramo no suma. Sin pista asignada se conserva el fallback `abs(speed)*delta` para pruebas aisladas.
- **Llegada**: con `laps_to_finish > 0` (la copa lo asigna en `SimulationManager3D`), al cruzar meta en la vuelta final se marca `race_finished` y `finish_time = race_time`. La carrera termina cuando terminan todos los jugadores humanos, cuando todos los coches vivos terminan, cuando mueren todos los humanos o al alcanzar `max_round_time`.
- **Clasificación**: `SimulationManager3D.sort_cars_by_race_position()` ordena terminados por `finish_time` ascendente y no terminados por `race_progress` descendente (vivos antes que DEAD en empate), con `car_id` como desempate. Se usa en `show_race_results()`, el HUD de posiciones y la telemetría; los puntos de copa se asignan a ese orden. El `fitness` sólo se usa para evolución/élite.
- **Fitness compartido**: `Track3D.puntuacion_progreso(race_progress)` devuelve `max(race_progress,0) * PROGRESO_POR_VUELTA` (8000.0). `vehicle_body_3d.gd` y `tools/train_teams.gd` usan esa misma base; el entrenamiento conserva sus términos de salud, supervivencia, banda de velocidad y choques.
- Test headless: `tests/test_race_positions.gd` (marcador `RACE_POSITIONS_RESULT=`) cubre puertas con dirección, anti-farming de distancia, vueltas, `finish_time` y clasificación de resultados en `RaceVehicle3D`.

## Gotchas

- `CMakeLists.txt` usa `file(GLOB_RECURSE SOURCES "src/*.cpp")`, que también captura `src/godot/*.cpp`. Esos necesitan headers de godot-cpp no presentes en la ruta include de CMake; **configure fresco falla** hasta excluir `src/godot` del glob (build dir existente puede funcionar porque GLOB no tiene `CONFIGURE_DEPENDS`).
- `SConstruct` enumera fuentes explícitamente — nuevo `.cpp` de GDExtension invisible al build hasta agregarlo a `sources`.
- Genoma de red fijo por tests y equipos guardados: 6 entradas → 8 ocultas → 2 salidas = **74 pesos planos**. No cambiar topología u orden sin migrar `godot_project/saved_teams/*.json` y actualizar tests.
- Tests C++ usan `assert` bare y prints `[PASS]`. Build Debug (cache actual Debug); en Release los asserts se compilan fuera y `ctest` puede pasar vacuamente.
- Tests smoke Godot señalan resultado con marcadores impresos (`FLOW_BEGIN`/`FLOW_FAIL`, `SPEED_REDUCER_TEST_RESULT=`, etc.). Juzgar pass/fail por esos marcadores, **no por exit code** — el engine emite errores leak/RID al cierre forzando exit ≠ 0.
- Actualizar `godot_project/bin/libneurogenetica.windows.template_debug.x86_64.dll` recompilando, no a mano; el `.gdextension` mapea nombres DLL debug/release explícitamente.
- En Windows con **Smart App Control** activado, un DLL recién compilado puede bloquearse con el error `4551` ("Una directiva de Control de aplicaciones bloqueó este archivo"). Si ocurre, permite el DLL en Seguridad de Windows o compila/ejecuta en un equipo con esa directiva desactivada; no es un fallo del código.
- Rama actual de trabajo: **`development`** (main protegida, solo releases).

## Sistema de Turbo

El motor incluye un **turbo consumible** que se restablece al 100 % al inicio de cada carrera.  
- **Variables expositoras**:  
  - `turbo_max` (100 %)  
  - `turbo_boost_factor` (1.25 → +25 % de velocidad máxima)  
  - `turbo_accel_boost_factor` (1.5 → +50 % de fuerza de aceleración)
  - `turbo_drain_rate` (20 %/s al usar turbo; una carga completa dura ~5 s).
  - `turbo_extra_force_factor` (2.0, sólo `VehicleBody3D`): empuje adicional al centro de masa como proporción de `potencia` mientras el turbo está activo y el motor entrega fuerza; complementa el `engine_force` para que el turbo se note con claridad.
- **Comportamiento**:  
  - Se activa con `Shift` mientras se acelera.  
  - Se consume a 20 % por segundo; al agotarse el turbo se desactiva.
  - El método `recharge_turbo(percent)` permite a otros sistemas (p. ej. `TurboObstacle`) recargar el tanque sin pasarse de `turbo_max`.
  - Durante la activación, el coche recibe `+25 %` de velocidad máxima efectiva y `+50 %` de fuerza de aceleración. En `VehicleBody3D` además recibe el empuje central de `turbo_extra_force_factor`; el tiempo 0-50 km/h se mide en `tests/test_vehicle_body_turbo.gd`.
  - Mientras un jugador usa turbo, `scripts/ui/DesenfoqueTurbo.gd` aplica desenfoque radial suave debajo del HUD en `Race3D`, `Highway3D` y `TestWorld3D`; `CameraRig3D.gd` añade una sacudida sutil a la cámara que sigue al jugador. Ambos efectos se funden al activarse y desactivarse.
  - Los valores se muestran en el HUD de `Race3D`, `Highway3D` y `TestWorld3D`. `RaceVehicle3D` (`VehicleBody3D`) permite recargar y consumir turbo.
  - Si el coche se congela o muere el turbo se desactiva.  
- **Ventajas**:  
  - Diferenciar las dos métricas (velocidad máxima vs. aceleración) permite afinar el gameplay sin romper el equilibrio de la IA o la progresión de la pista.  
  - Exponer los factores facilita futuros ajustes y tunning por parte del diseñador.

### Obstáculo de Turbo (`TurboObstacle`)

- Implementación **activa en GDScript**: `scripts/obstacles/turbo_obstacle.gd` (extiende `Node3D`). Se usa esta versión porque Windows Smart App Control bloquea los DLL de GDExtension recién compilados (Error 4551) en algunos equipos; así el obstáculo funciona con el DLL ya existente.
- Existe además una implementación **C++ de referencia** `TurboObstacle` en `src/godot/TurboObstacle.{hpp,cpp}` (registrada en `register_types.cpp` y `SConstruct`) para builds nativos en equipos sin esa directiva. La escena usa la versión GDScript.
- Escena base `scenes/obstacles/turbo_obstacle.tscn` (nodo raíz `Node3D` con el script):
  - `Area3D` + `CollisionShape3D`: sólo detección, capa 0 / máscara 1 (cuerpos de vehículos). No frena físicamente al coche.
  - `VisualIntact` (instancia de `scenes/obstacles/caja_madera.tscn`): estado sano usando la caja de madera (`res://textures/Obstacules/Caja de Madera/Caja_de_madera.glb`). La escena conserva su escala, su `Area3D` y sus máscaras de colisión.
  - `VisualDestroyed` (`Node3D`): oculto al inicio y con una caja de madera destruida (`scenes/obstacles/caja_madera_destruida.tscn`) del mismo tamaño, color y textura que la caja intacta.
- Al recibir `body_entered`, el obstáculo desactiva su `Area3D`, llama a `recharge_turbo(percent)` del vehículo, alterna `VisualIntact`/`VisualDestroyed` y arranca un `Timer` interno; al expirar hace `queue_free()`. La búsqueda del coche es por `has_method("recharge_turbo")`, sin acoplarse a la clase `RaceVehicle3D`.
- Propiedades del Inspector:
  - `turbo_recharge_percent` (float, 25 por defecto): puntos porcentuales de turbo que recarga.
  - `destroy_disappear_delay` (float, 3 s por defecto): tiempo que permanece visible la versión destruida.
- El código no conoce mallas ni tamaños: sólo alterna la visibilidad de los dos `Node3D`. Para reemplazar los prototipos visuales basta con editar/instanciar los hijos de `VisualIntact`/`VisualDestroyed` en la escena.
- Integrado en `HighwayManager3D.gd`: las oleadas de obstáculos eligen ~18 % de turbo, ~34 % reductores y ~52 % barreras; las trampas de aceite ya **no** aparecen automáticamente en las oleadas. La escena es GDScript, así que se carga siempre sin depender de `ClassDB.class_exists("TurboObstacle")`.
- En la pista de Copa (`Track3D.gd`), `place_turbo_boxes()` reparte `turbo_box_count` (4 por defecto) cajas aleatorias dentro del contenedor `TurboBoxes`. Parámetros exportados: `turbo_box_count`, `turbo_box_min_distance` (55 m), `turbo_box_lateral_margin` (2.5 m), `turbo_box_safe_zone_fraction` (0.08), `turbo_box_obstacle_clearance` (16 m) y `turbo_box_random_seed` (`0` = aleatoria). Evita reductores, trampas de púas, recogibles y las posiciones reservadas para las bases de poderes; cada caja guarda `track_fraction` como metadata.
- Instanciado de ejemplo en `scenes/TestWorld3D.tscn` como nodo `TurboObstacleTest` (posición (0, 0, -3)) para pruebas manuales.
- Tests headless: `tests/test_turbo_obstacle.gd` (marcador `TURBO_OBSTACLE_RESULT=`) y `tests/test_track_turbo_boxes.gd` (marcador `TRACK_TURBO_BOXES_RESULT=`).

### Trampa de Aceite (`OilTrap`)

- Implementación **C++ GDExtension**: `src/godot/OilTrap.{hpp,cpp}` (hereda de `Node3D`), registrada en `register_types.cpp` y en `SConstruct`. La escena `scenes/Trampas/oil_trap.tscn` usa directamente la clase nativa (`type="OilTrap"`), por lo que requiere el DLL recompilado.
- Escena base `scenes/Trampas/oil_trap.tscn`:
  - `Area3D` + `CollisionShape3D`: sólo detección, capa 0 / máscara 1 (cuerpos de vehículos). No frena físicamente al coche. `OilTrap.cpp` fija esos valores en `NOTIFICATION_READY` con la constante `VEHICLE_COLLISION_LAYER = 1`, así que la escena y el binario no pueden desincronizarse.
  - El volumen de detección es un `CylinderShape3D` de radio 1.6 y altura 0.6 centrado en `Y = 0.3`: cubre el ancho del `VehicleBody3D` y llega hasta su chasis sin asomar por encima del coche.
  - `VisualContainer` (`Node3D`): contiene un `MeshInstance3D` (`PuddleMesh`) con un `PlaneMesh` horizontal y `ShaderMaterial` (`resources/shaders/oil_puddle.gdshader`): charco oscuro procedural con borde irregular y brillo húmedo en `Y≈0`. Se puede sustituir por cualquier modelo `.glb` desde el editor sin tocar C++ ni el shader.
  - **Importante de formato**: en los `.tscn` los `[sub_resource]` deben ir siempre antes de los `[node]`; si no, Godot falla al cargar con `Parse Error: Unknown tag 'sub_resource'`.
- Al recibir `body_entered`, `OilTrap` resuelve el vehículo con `find_car()`: acepta cualquier nodo con `apply_oil_effect`, subiendo primero por los padres del cuerpo que entró y después por la cadena de `owner` de escena. Con `VehicleBody3D` el propio cuerpo raíz ya tiene el método, así que la detección es directa. Después invoca `apply_oil_effect(effect_duration)`. Si `consume_on_trigger` es `true`, oculta el visual, desactiva `monitoring`/`monitorable` de forma diferida y hace `queue_free()`; el flag `triggered` evita una doble activación durante el mismo frame.
- Cualquier cuerpo de la capa 1 sin `apply_oil_effect` (por ejemplo un `StaticBody3D` de prueba) entra en el área sin romper nada: simplemente no consume el charco.
- Efecto en `scenes/vehicle_body_3d.gd`:
  - Mientras `oil_effect_remaining > 0`, se invierte el giro. Pisar otro charco sólo reinicia el temporizador, sin volver a invertir.
  - En `vehicle_body_3d.gd` la inversión pasa por `_get_oil_adjusted_steering()`, que se aplica justo antes del `lerpf` que mueve la dirección de las ruedas: así la entrada invertida llega de verdad al `VehicleBody3D` y no sólo a una variable interna.
  - El temporizador se actualiza al principio de `_physics_process`, incluso si el vehículo está congelado o destruido, para que la mancha no se quede atascada.
  - Si el vehículo afectado es el jugador humano (`is_player`), se actualiza la mancha en pantalla; los autos IA no la muestran.
  - `clear_oil_effect()` cancela el efecto de inmediato (se llama en `reset_car` y en `die()`, y `_exit_tree` retira la mancha al abandonar la escena).
- UI: `scripts/ui/OilOverlay.gd` en un `CanvasLayer` del grupo `oil_overlay` con `layer = 0` (por debajo del HUD, que va en la capa 1) y un `TextureRect` llamado `Smudge` oculto, con un `GradientTexture2D` radial y `mouse_filter = IGNORE`. Está añadido a `Race3D.tscn`, `Highway3D.tscn` y `TestWorld3D.tscn`. El alfa se desvanece en los últimos `fade_out_time` segundos.
- Propiedades del Inspector:
  - `effect_duration` (float, 5.0 por defecto): duración de la inversión de controles y de la mancha.
  - `consume_on_trigger` (bool, `true` por defecto): si el charco desaparece al pisarlo o permanece para otros corredores.
  - En `OilOverlay`: `max_alpha` (0.5), `fade_out_time` (0.6 s) y `smudge_color` (tinte de la mancha).
- Instanciado de ejemplo en `scenes/TestWorld3D.tscn` como nodo `OilTrapTest` (posición (-8.5, 0, -5.76)) con `consume_on_trigger = false` para poder repetir la prueba manual sin reiniciar la escena.
- Test headless: `tests/test_oil_trap.gd` (marcador `OIL_TRAP_RESULT=`), que valida propiedades, doble activación, efecto en `RaceVehicle3D`/IA y mancha en pantalla, y `tests/test_oil_trap_vehicle_body.gd` (marcador `OIL_TRAP_VEHICLE_BODY_RESULT=`), que comprueba la detección **real** por `Area3D` con `VehicleBody3D`: máscara de la capa de vehículos, geometría del cilindro, `body_entered` sin llamadas manuales, liberación del charco consumible, que el charco no frena al coche y que un cuerpo ajeno de la capa 1 no lo consume.

### Trampa de Púas (`SpikeTrap`)

- Implementación **C++ GDExtension**: `src/godot/SpikeTrap.{hpp,cpp}` (hereda de `Node3D`), registrada en `src/godot/register_types.cpp` y `SConstruct`. La escena `scenes/Trampas/trampa_puas.tscn` tiene raíz `type="SpikeTrap"` (requiere el DLL recompilado); el modelo `textures/Trampas/Trampa de puas/Trampa_puas.glb` no se modifica.
- **Animación original intacta**: `Ciclo_puas` reproduce `ciclo_puas` (4.0 s, en bucle). `SpikeTrap` lee de los keyframes de `Trampa-puas/Puas:position` el rango vertical real (`min_y = -0.4` retraída, `max_y = 0.25` extendida) y calcula el umbral activo con `active_extension_ratio` (0.70 por defecto → `y >= 0.055`). Retraída (`-0.4`) y aviso (`-0.25`) no dañan.
- **Daño**: `AreaDano` tiene `collision_layer = 0` y `collision_mask = 1` (capa física de vehículos), con `monitoring` conmutado de forma diferida sólo cuando las púas están activas. Al detectar un cuerpo (por `body_entered` y por sondeo de `get_overlapping_bodies()` mientras está activa) resuelve el vehículo subiendo por padres/responsable y llama a `take_damage(damage_amount)` (25 por defecto), válido para Jugador 1, Jugador 2 e IA. Un mapa de enfriamiento por `get_instance_id()` evita daño por frame y permite reimpactos cada `damage_cooldown` (0.9 s) si el coche se queda encima.
- **Alineación al ras**: `align_top_to_surface(surface_y, protrusion)` toma el AABB global de la malla `Bloque`, cuyo tope local es `1.0`, y coloca la raíz en `surface_y - 1.0 + surface_protrusion` (`surface_protrusion = 0.01` por defecto). Con `auto_align_to_ground = true` se alinea sola en `_ready` usando su `position.y` actual como superficie. `disable_block_solid_collision = true` (por defecto) anula capa/máscara y deshabilita el `CollisionShape3D` del `StaticBody3D` de `Bloque` para no dejar un bache sólido.
- Propiedades editables del Inspector: `damage_amount`, `damage_cooldown`, `active_extension_ratio`, `start_delay`, `auto_align_to_ground`, `surface_protrusion`, `disable_block_solid_collision`, `animation_name` y rutas opcionales `spikes_node_path`, `block_node_path`, `damage_area_node_path`, `animation_player_node_path`.
- **Integración**:
  - `scenes/TestWorld3D.tscn`: nodo `SpikeTrapTest` en `(0, 0, -14)`, enfrentado al avance inicial del coche (que nace en `(0, 1, 8)` mirando a `-Z`), sobre suelo plano en `Y = 0`.
  - Pista (`scripts/Track3D.gd`): `place_spike_traps()` se ejecuta una vez en `build_track()` tras colocar obstáculos y recogibles. Parámetros exportados: `spike_trap_count = 6`, `spike_trap_min_distance = 55 m`, `spike_trap_lateral_margin = 2.5 m`, `spike_trap_safe_zone_fraction = 0.08` (excluye salida/meta), `spike_trap_obstacle_clearance = 16 m` frente a `SPIKE_TRAP_AVOID_FRACTIONS` y `spike_trap_random_seed` (`0` = aleatoria). Usa el pool `SPIKE_TRAP_SCENE_PATHS`, alinea cada trampa a la `Y` del punto de línea central y le asigna `start_delay` aleatorio en `[0, 4)`.
  - Autopista (`scripts/HighwayManager3D.gd`): pool `SPIKE_TRAP_SCENE_PATHS` y `spike_trap_spawn_probability = 0.14` (exportado) dentro de `_spawn_obstacle_wave`; `_spawn_spike_trap` instancia en el carril elegido, alinea a `SPIKE_TRAP_SURFACE_Y = 0.02` y sortea `start_delay`. Las trampas van a `active_obstacles`, por lo que respetan el límite de carriles bloqueados, el reciclado/limpieza existente y la separación con bases de poderes.
- Test headless: `tests/test_spike_trap.gd` (marcador `SPIKE_TRAP_RESULT=`), que cubre rango/umbral, estados retraída/aviso/extendida, daño por `body_entered` y por vehículo encima al subir, enfriamiento, alineación y colisión del bloque, y la carga integrada en `TestWorld3D`, `ClassicTrack` y `Highway3D`.

## Sistema de Poderes (Bidón de Aceite)

- **Base recogible**: `PowerPickupBase` nativo (GDExtension) + `scenes/Poderes/Generadores/oil_power_pickup.tscn` (hereda de `power_pickup_base.tscn`), con `power_definition = resources/powers/oil_trap_power.tres`, `pickup_logic_enabled = true`, `allow_ai_pickup = true` y `respawn_time` de 8 s en Copa / 6 s en Autopista. Al pasar por encima añade un bidón al inventario del vehículo (humano o IA), oculta sólo `PickupAnchor`, desactiva el área de forma diferida y se rearma tras salir el vehículo cuando expira el temporizador.
- **Copa** (`SimulationManager3D`): `_rebuild_power_bases()` reconstruye `power_bases_root` con 5 bases `POWER_BASE_PLACEMENTS` repartidas por `track.centerline_points` dentro del ancho de pista; se llama desde `start_race_countdown()` (cubre `_ready`, `retry_current_race`, `advance_to_next_cup_round` y `reset_entire_simulation`). `Track3D` ya no genera bidones propios (`place_power_pickups` eliminado), evitando el bidón duplicado en la salida.
- **Recta inicial/meta**: `Track3D.place_start_straight_obstacles()` reparte obstáculos existentes (barreras, reductores, cajas de turbo y trampas de púas) de forma aleatoria dentro de `StartStraightObstacles`. Parámetros: `start_straight_obstacle_count` (5), `start_straight_min_fraction` (0.04), `start_straight_max_fraction` (0.19), `start_straight_lateral_margin` (2.5 m), `start_straight_obstacle_clearance` (14 m) y `start_straight_random_seed` (`0` = aleatoria). Evita la parrilla, las bases de poderes y el resto de obstáculos; cada nodo guarda `track_fraction` y `obstacle_kind` como metadata.
- **Autopista** (`HighwayManager3D`): `active_power_pickups` se genera por delante del líder y se libera detrás del rezagado (`_update_power_pickups`, `_clear_power_pickups`, `_spawn_power_pickup`), evitando obstáculos, otras bases y vehículos cercanos; se limpia/reinicia en `_start_countdown`.
- **Inventario**: `VehiclePowerSystem` (2 ranuras) es hijo de `RaceVehicle3D` (`vehicle_body_3d.tscn`). El input nativo C++ del nodo (E/K por `keycode`) se neutraliza con `set_process_unhandled_input(false)` en el `_ready` del vehículo. Los vehículos exponen `try_add_power`, `get_power_count`, `has_power` y `clear_powers`; `die()` y `reset_car()` vacían el inventario. Actualmente no hay activación manual ni uso automático por IA del bidón.
- **Sin despliegue manual**: se retiró la activación por teclas/IA y la creación de `scenes/Trampas/oil_trap.tscn` detrás del vehículo. Las trampas de aceite tampoco se generan automáticamente en Autopista.
- **HUD**: `PowerSlotsHud` (`scripts/ui/PowerSlotsHud.gd`, 2 ranuras con icono y estado) está en `hud_carrera_3d.tscn` y `HudCarrera3D._actualizar_poderes(auto)` lo vincula con `vincular_sistema(sistema, slot)`. En Autopista 1P, `HighwayManager3D` actualiza `PowerLabel`.
- **Atajos**: los sensores/depuración usan `F3` en `SimulationManager3D` y `HighwayManager3D`, y la velocidad de simulación de Copa usa `T`.
- Tests headless: `tests/test_power_system.gd` (marcador `POWER_SYSTEM_TEST_RESULT=`) y `tests/test_power_integration.gd` (marcador `POWER_INTEGRATION_RESULT=`), que cubre bases en Copa/Autopista, ausencia de aceite automático en oleadas, recogida física por jugador e IA, inventario, HUD 1P y limpieza en `reset_car`.

## Reaparición, antivuelco y modo fantasma

- La lógica vive en el vehículo: `RaceVehicle3D` (`scenes/vehicle_body_3d.gd`) expone `respawn_enabled` (true), `manual_respawn_enabled` (true), `respawn_delay` (0.75 s), `ghost_duration` (1.0 s), `flip_check_dot` (0.2) y `flip_respawn_delay` (1.5 s).
- **Respawn automático**: al agotar la salud (`die()` mantiene `is_alive=false`/`health=0` y marca `is_respawning=true`); al cumplirse `respawn_delay` se reubica, restaura salud al 100 %, velocidades a cero, limpia aceite/modificadores/impactos y activa el modo fantasma. Si el vehículo permanece volcado (`basis.y.dot(Vector3.UP) < flip_check_dot`) más de `flip_respawn_delay`, también reaparece (restaurando salud).
- **Respawn manual**: `R` (Jugador 1, ignorando `Shift+R`) y `P` (Jugador 2) mediante `LocalPlayerControls3D.is_respawn_pressed(slot)`, con detección de flanco. **No regenera la salud**: conserva el porcentaje actual y sólo reubica + activa el fantasma, para no explotar la mecánica como cura gratuita. Para liberar esas teclas: Copa fuerza resultados con `F6`; Copa y Autopista reintentan con `F5` o `Shift+R`; `TestWorld3D` reinicia con `F5`. En **Autopista 2P** el respawn manual queda desactivado (`manual_respawn_enabled=false`) porque lo sustituye el sistema de vidas.
- **Modo fantasma (1 s; 3 s en Autopista 2P)**: `is_ghost=true`, desactiva la capa de colisión 1 (otros vehículos/áreas dejan de detectarlo) y limita la máscara a la capa 2 (suelo/pista), aplica un parpadeo visible de transparencia en el visual (alterna `0.25`/`0.70` cada `0.09 s`) y es invulnerable a daño, aceite e impactos. Al expirar restaura capas, máscara y transparencia originales. `RaceVehicle3D.respawn_for_life(transform, segundos)` permite al gestor de Autopista fijar la duración exacta.
- **Posicionamiento externo mínimo**: solo los gestores calculan la posición segura mediante `get_respawn_transform(car)` — `SimulationManager3D` usa el último checkpoint/tangente (`5 m` detrás, frente en `+Z` de `RaceVehicle3D`); `HighwayManager3D` usa `LANE_CENTERS` y `z + 10 m` evitando obstáculos/vehículos cercanos. Sin gestor (TestWorld/tests) se usa el último transform seguro o uno de respaldo.
- El respawn no reinicia vueltas, progreso (`race_progress`), distancia ni cronómetro. `reset_car()` sí cancela respawn/fantasma y restablece todo.
- Las condiciones de fin de Copa y Autopista consideran activo a un vehículo con `is_alive or is_respawning`, para que la muerte temporal no termine la partida. Con `respawn_enabled=false`, `die()` sí finaliza la partida.
- Test headless: `tests/test_respawn_system.gd` (marcador `RESPAWN_SYSTEM_RESULT=`), y `smoke_highway.gd` verifica que la muerte temporal no termina la Autopista y que reaparece con fantasma.

### Vidas en Autopista 2P (pantalla dividida)

- `HighwayManager3D` mantiene `vidas_jugador` (`[3, 3]`), `jugadores_eliminados`, `_esperando_reaparicion`, `_temporizador_reaparicion` y `_ganador_2p`. En 2P configura los vehículos humanos con `respawn_enabled=false`, `manual_respawn_enabled=false` y `ghost_duration=3.0`.
- **Pérdida de vida**: al morir (`is_alive=false`, con `respawn_enabled=false`) o cuando la diferencia de Z entre ambos jugadores activos supera `DISTANCIA_CRITICA_2P` (100 m; avance hacia -Z, pierde el que tiene mayor Z). Cada pérdida descuenta 1 vida y, si quedan vidas, programa la reaparición tras `RETRASO_REAPARICION_2P` (0.8 s).
- **Reaparición**: `respawn_for_life(transform, 3.0)` restaura salud, limpia modificadores y activa el fantasma de 3 s. La posición se calcula en `_get_respawn_life_transform(slot)`: `DISTANCIA_REAPARICION_LIDER_2P` (18 m) detrás del rival en el carril libre más cercano; si el rival no está activo, usa la propia posición + 10 m. El coche entra con velocidad hacia -Z.
- **Eliminación y victoria**: con 0 vidas el jugador queda `eliminado`, inmóvil y sin reaparición; la partida termina de inmediato, el otro jugador gana (`_ganador_2p = otro`) y se muestra el panel de resultados 2P (`split_screen.presentar_resultados`, sin botón de siguiente ronda, con reintentar/menú).
- **HUD 2P**: en pantalla dividida se oculta el HUD individual (`hud_principal`) y `SplitScreenManager3D.actualizar_huds_autopista(...)` actualiza cada `HudCarrera3D` con `actualizar_autopista(...)`: `VidasLabel` muestra `❤️` y vidas restantes, o `💀 ELIMINADO`; la clasificación en vivo incluye distancia/estado. Los avisos de pérdida de vida y el ganador se muestran en el banner global 2P.
- Al reintentar (`_start_countdown`) se restauran 3 vidas por jugador, se limpian eliminados/ganador y se oculta el panel de resultados.
- Test headless: `tests/test_vidas_autopista_2p.gd` (marcador `VIDAS_AUTOPISTA_2P_RESULT=`).

## Audio y SFX

- Assets en `godot_project/assets/audio/`: `motor_loop.wav` (bucle de motor, estéreo 48 kHz, ~20 s) y `sfx_crash_impact.wav` (impacto metálico, estéreo 48 kHz, ~1.5 s). Los `.import` están ignorados por git; en un clon limpio hay que ejecutar `godot --headless --path godot_project --import` una vez para generarlos en `.godot/imported/`.
- Componente reutilizable `AudioVehiculo3D` (`scripts/audio/AudioVehiculo3D.gd`, `extends Node3D`): añadido como nodo `AudioVehiculo3D` en `scenes/vehicle_body_3d.tscn`, por lo que cubre todas las escenas que instancian ese vehículo (`Race3D`, `Highway3D`, `TestWorld3D`). Debe seguir siendo `Node3D` para que el `AudioStreamPlayer3D` herede la posición del vehículo.
- Motor: `AudioStreamPlayer` no posicional creado en `_ready()` con una copia del WAV en `AudioStreamWAV.LOOP_FORWARD`; sólo suena para el jugador vivo (`is_player` y `is_alive`). `actualizar_motor()` interpola `pitch_scale` de `0.62` a `1.75` según velocidad normalizada, suma `+0.18` por carga de aceleración y `+0.25` con turbo; el volumen va de `-26` a `-5 dB` y suma `+3.5 dB` con turbo, suavizado exponencialmente (`suavizado_motor = 9.0`). Congelado deja el motor en ralentí bajo; IA, muerte, `die()` y `reset_car()` llaman a `detener_motor()`.
- Impacto: `AudioStreamPlayer3D` posicional (`unit_size = 8`, `max_distance = 140`, `max_polyphony = 4`) para todos los vehículos. `reproducir_impacto(intensidad)` modula volumen (`-10` a `0 dB`) y `pitch_scale` aleatorio (`0.88..1.08`). Se dispara en colisiones físicas con daño: `RaceVehicle3D._on_body_entered` lo llama vía `reproducir_sonido_impacto(velocidad_relativa)` (`intensidad = clamp(velocidad_relativa / 32.0, 0.2, 1.0)`). No se dispara con obstáculos de área (`TurboObstacle`, `OilTrap`, `ReductorVelocidad`).
- Test headless: `tests/test_audio_vehiculos.gd` (marcador `VEHICLE_AUDIO_RESULT=`) valida loop y modulación del motor, silencio de IA/muertos/congelados, posición 3D del impacto y disparo real en el vehículo.

## Flujo Git

`feature/*` → `development` → `main` (protegida, solo releases). No commitear directo a `main`.