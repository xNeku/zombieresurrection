# AGENTS.md: reglas del proyecto Zombie Resurrection

Este archivo lo leen **todas** las IAs que trabajan en el repo (Claude Code, Codex...) y también las personas.
Si cambias una convención, actualiza este archivo en el mismo commit.

## Contexto

- Motor: **Godot 4.7.2**, GDScript con tipado estático, renderer *Compatibility* (OpenGL).
- Juego: supervivencia por rondas **coop** (local en pantalla compartida y online) con **cámara isométrica** estilo
  Diablo. Mecánicas del género de zombis por rondas + capa roguelike (bufos). Diseño en `docs/GDD.md`, tareas en
  `docs/BACKLOG.md`.
- Base técnica copiada de GreedIT (red, cámara, vista pixelada, shader único, personaje). **No se toca GreedIT.**
- Idioma: comentarios, docs y textos del juego en **español**. Identificadores de código en **inglés**.
- Nombres propios: bebidas, armas, potenciadores y jefes tienen **nombres originales** (nada de marcas de otros juegos).

## Prioridades

1. **Rendimiento** antes que nada: el juego tiene que aguantar 150-300 zombis a la vez (ver "Rendimiento").
2. Las decisiones de arte las toma el dueño. La dirección actual (elegida por él): oscuro y sombrío, colores de
   Diablo 2, niebla por el suelo, mucho gore, interfaz de piedra y bronce. Nada de estética genérica ("slop").
   Si cambias el aspecto de algo, enséñale capturas y que elija.

## Regla de oro: escenas y nodos reales

- Todo lo que se ve o se toca en el editor **es una escena (`.tscn`) o un recurso (`.tres`)**. Nada de construir
  árboles de nodos, animaciones o UI por código en `_ready()`. El código **instancia** escenas.
- Las animaciones viven en `AnimationPlayer`/`AnimationTree` dentro de la escena. Los números de balance viven en
  recursos (`WeaponData`, `PerkData`, `BuffData`, `ZombieType`, `PowerUpData`).
- Excepción medida y documentada: los zombis normales **no son nodos**. Viven como datos en `ZombieHorde` (arrays
  empaquetados, uno por campo) y los dibuja `ZombieRenderer` (MultiMesh con su modelo 3D horneado a VAT). Es la única
  forma de llegar a 2000 a la vez. El aspecto se edita en su `ZombieType` (.tres) y en `tools/blender/bake_zombies.py`.
  Los élites y el jefe sí son nodos (`Zombie`, `Boss`).

## Estructura

```
assets/
  models/quaternius/      cuerpo base y Universal Animation Library (animaciones del personaje)
  models/kaykit_adventurers/ animaciones de armas (KayKit_Animations.glb) y el cuchillo
  models/lowpoly_environment/ árboles, rocas, arbustos (pack del dueño)
  models/survivors/       ropa rota y cuerpo de zombi generados con Blender (tools/blender/make_clothes.py)
  models/retarget/        mapas de huesos (todas las animaciones valen para todos los personajes)
  materials/world_lit.gdshader  EL material de todo el juego
  models/zombies/         zombis 3D horneados a VAT (malla + texturas de animación; tools/blender/bake_zombies.py)
  fonts/                  Cinzel (OFL)
src/
  autoload/   Events (bus de señales), GameFeel (hitstop, pantalla completa), Net (solo / host / unirse)
  characters/ Avatar3D, Survivor (AnimationTree piernas/tronco), zombie/ (modelo 3D + ZombiePoser), ropa (.tres)
  player/     Player, PlayerInput (teclado o mando concreto), GamepadBindings
  weapons/    WeaponData + un .tres por arma, WeaponCatalog, modelos (models/*.tscn)
  zombies/    ZombieHorde (zombis normales como datos), Zombie y Boss (élites y jefe, nodos), ZombieType (.tres en types/), ZombieRenderer, ZombieNav, ZombieSpawn, hoja (layout)
  interact/   Interactable y sus tipos: BuyDoor, WallWeapon, PerkMachine, PowerSwitch, MysteryBox, UpgradeForge,
              Barricade, ReviveSpot
  perks/ buffs/ (+ team/) powerups/   datos de bebidas, bufos y potenciadores
  fx/         Gore (partículas y manchas), BulletFX, Grenade, Explosion, Telegraph, Shockwave, Lava, niebla
  game/       Game (game.tscn: la partida), RoundDirector (rondas), GroupCamera3D, PixelView, filtro final
  map/        GameMap, RoofHider, materiales del mapa; town/town.tscn = el pueblo
  ui/         menú, HUD, panel por jugador, tarjetas de bufo, tema estilo Diablo 2
tools/        blender/ (ropa, zombis VAT y ciudades de terraprinter: import_city.py), zombie_types.py (datos VAT a los .tres), capture/ (capturas)
tests/        smoke_test, net_test (host + cliente), perf_test
```

## Convenciones de código

- `snake_case` para archivos, variables y funciones. `PascalCase` para nodos y `class_name`.
- Tipado estático siempre. `class_name` en scripts reutilizables.
- Valores ajustables con `@export` (agrupados con `@export_group`) y un comentario `##` que explique qué hacen.
- Comunicación entre sistemas con **señales**; lo global por `Events`. Nada de rutas `/root/...`: `@export var x: Node`,
  `%UniqueName` o `Game.current` (la partida en curso).

## Red: el juego SIEMPRE es coop

En solo se usa un `OfflineMultiplayerPeer` (eres el peer 1 y mandas sobre todo). **Todo lo nuevo respeta esto:**

1. **Quién manda**: cada jugador manda sobre su `Player` (authority = su peer). El **host** manda sobre zombis,
   rondas, puertas, caja, barricadas, potenciadores.
2. **Coop local**: un peer puede tener varios jugadores (mando: START para unirse). Nodo "peer_índice" ("1_0", "1_1").
   Cada uno lee su `PlayerInput` (teclado+ratón o un mando concreto). La cámara (`GroupCamera3D`) encuadra a todos los
   del ordenador y no deja que se separen más de la pantalla (`leash`).
3. **Zombis**: solo el host simula. Los normales los crea `ZombieHorde.spawn` y todo viaja **por tandas**: altas,
   muertes y golpes en lotes (`_spawn_batch`, `_death_batch`, `_hit_batch`) y la posición comprimida (11 bytes por
   zombi, `_sync_batch`, 10 veces por segundo, en paquetes de 110). Cada hueco lleva un contador `gen` para no confundir
   un zombi muerto con el siguiente que ocupa su hueco. Élites y jefe: `RoundDirector._spawn_zombie` (nodo "Z<id>") y
   `_sync_zombies`. Nunca un MultiplayerSynchronizer por zombi.
4. **Daño**: lo calcula quien dispara (balas al instante, raycast) y llama a `ZombieHorde.request_hit()` (o `Zombie.request_hit()` en élites y jefe), que lo reenvía al
   host si hace falta. El daño a jugadores lo manda el host con `Player.take_damage.rpc_id(dueño)`. Puntos:
   `Player.add_points.rpc_id(dueño)`.
5. **Compras**: el jugador paga en su ordenador (`Interactable.interact`) y pide al host el cambio del mundo
   (`ask_host`); el host lo avisa a todos con una RPC `call_local`.
6. **Estado continuo** del jugador → su nodo `Sync`. **Momentos** (disparos, efectos) → RPC (`Player._fire_fx`).
   Animación del jugador en `net_anim` ("piernas|tronco|contador|cuerpo entero|velocidades").
7. Lo local de cada jugador (bufos, bebidas, munición, HUD) vive en su ordenador. Los bufos de grupo los vota todo el
   mundo y los aplica cada uno (`RoundDirector.team_buffs`).

## El juego

- **Capas de física**: 1 world, 2 player, 3 enemies, 4 lava, 5 pickups, 8 interactables.
- **Look**: el mundo se pinta a 960x540 (`PixelView`) y se amplía sin suavizado; HUD a resolución normal.
  Un solo material (`world_lit.gdshader`): color, textura sin suavizar, luz por bandas (`light_bands`), ruido en
  coordenadas del mundo (paredes y suelos sin texturas), desgaste por colores de vértice (R mugre, G sangre,
  B cuadros), emisión y recorte de lo que tapa al jugador. Filtro final `pixel_post_material.tres`.
  Ambiente de noche: luna fría, luz cálida alrededor de cada jugador (radio de luz de Diablo), farolas, bidones con
  fuego, niebla en capas (`GroundFog`).
- **Cámara**: ortográfica isométrica (45°, 30°), zoom con `zoom_default`/`zoom_max`.
- **Sin patinar**: cada animación de andar/correr se reproduce a velocidad_real / lo que avanza la animación
  (`Survivor.strides`, y `stride` en `CLIPS` de bake_zombies.py para los zombis), medido sobre el esqueleto siguiendo el
  pie apoyado. Si cambias una animación de movimiento, mide su zancada.
- **Personajes**: `Survivor` (Avatar3D con la Universal Animation Library retargeteada + AnimationTree que separa
  piernas y tronco: corre en una dirección y dispara en otra). Cuatro looks (`survivor_1..4.tscn`). Las armas se
  pegan a `GripR` (cañón hacia +Z del modelo).
- **Zombis = 3D con animación en texturas (VAT)**: `tools/blender/bake_zombies.py` junta cada zombi (cuerpo, ropa, pelo,
  ojos), lo reduce a ~2.500 vértices y guarda la posición y normal de cada vértice en cada fotograma de sus animaciones
  (`CLIPS`: idle, walk, run... sacadas de los dos packs de Quaternius) en texturas PNG. `zombie_vat.gdshader` las lee en
  la tarjeta gráfica (interpola fotogramas y mezcla con la animación anterior); `ZombieRenderer` dibuja cada tipo en un
  MultiMesh. Para rehacerlos: `python tools/blender/bake_zombies.py` y luego `python3 tools/zombie_types.py`.
  Ojo: el MultiMesh lleva colores por instancia (blancos); sin ellos, en Compatibility el color de vértice llega mal.
- **Ropa**: `tools/blender/make_clothes.py` (Blender como módulo de Python `bpy`) saca prendas del cuerpo base con sus
  mismos pesos, las infla, las rompe y pinta mugre/sangre/cuadros en los vértices. El color de la tela va en el
  material (.tres), no en el modelo.
- **Mapa**: `src/map/town/town.tscn` (lo generó un script la primera vez; ahora se edita a mano en Godot). Zonas en
  anillo separadas por escombros comprables (`BuyDoor.opens_zones`). Los `ZombieSpawn` solo se usan con su zona
  abierta; con `barricade` el zombi sale fuera de la ventana y arranca las tablas. Los zombis caminan por una rejilla
  (`ZombieNav`, AStarGrid2D) hecha mirando la colisión del mapa: lo que bloquea es la capa 1 a la altura del pecho.
- **Lugo** (`src/map/lugo/lugo.tscn`, en pruebas): el casco amurallado a tamaño real (735 m), sacado de una maqueta de
  terraprinter.com con `tools/blender/import_city.py` (escala real, cuesta aplanada, parques y calles simplificados,
  trozos de 64 m con sufijo `-col` para la colisión). La maqueta original (120 MB) está en la release `mapa-lugo` de
  GitHub, no en el repo. Materiales propios en `src/map/lugo/materials/` (asignados en el `.import` del .glb).
  La altura de los edificios se cambia con la escala Y del nodo `City`. El mapa se elige en el menú (`Net.MAPS`,
  `Game.use_map`); en online, host y clientes tienen que elegir el mismo.
- **Bufos**: `BuffData` (rareza, estadísticas). Normales en `src/buffs/`, míticos en `src/buffs/mythic/` (tras el jefe),
  de grupo en `src/buffs/team/`. Las claves de estadística y su texto están en `BuffData.STAT_TEXT`; una nueva necesita
  también su efecto en `Player` (busca `stat("...")`). Se eligen en el `OfferPanel` (lado derecho, no para el juego).
- **IA de trenes**: la horda sigue un **campo de flujo** compartido (`ZombieNav.flow_*`, un BFS desde los jugadores que
  se rehace poco a poco cada frame): un solo cálculo vale para 2000 zombis. Giran con `turn_rate`, se separan con una
  rejilla espacial y se reciclan si se pierden lejos. Élites y jefe siguen el rastro de migas (`trail`, `visible_crumb`).
- **Dificultad**: `src/game/difficulty_normal.tres` (`DifficultyData`): cantidad, vida, velocidad, daño, ritmo, botín.
- **Rondas** (`RoundDirector`): número y vida de zombis por ronda, % que corren y esprintan (sube con las rondas),
  élite en las 5, 15, 25..., jefe en las 10, 20... **Marea** cada `tide_every` rondas (7, 14, 21... si no toca élite ni
  jefe): `tide_count_factor` veces más zombis, más flojos, saliendo por tandas, hasta `tide_max_alive` (2000) vivos.
  Al acabar cada ronda, 3 bufos a elegir por jugador; cada 5, votación
  de un bufo de grupo.

## Rendimiento (cientos de zombis)

- Zombis normales **sin nodos ni física**: datos en `ZombieHorde` que se deslizan por la rejilla de `ZombieNav`. Las balas
  los encuentran con `horde.raycast`, las explosiones y golpes cuerpo a cuerpo con `horde.query_circle` (rejilla
  espacial). Piensan cada `think_interval`. Si añades algo que toca zombis, úsalo con la horda **y** con los nodos
  (`director.zombies`: élites y jefe).
- Dibujo: `ZombieRenderer` (por tipo de zombi, un MultiMesh con el modelo completo cerca de la cámara y otro ligero sin
  sombra para el resto; solo lo que cabe en pantalla), `Gore` (3 MultiMesh), `BulletFX` (una malla).
- Decoración estática dentro de un `StaticBatcher` (`Walls/Visual`, `Ground/Tiles`, `Nature`): el material va en la
  malla, no en `material_override` (si no, no se agrupa).
- Pocas luces: el renderer Compatibility repite el dibujo por luz (máximo 8 por objeto). El `LightCuller` de
  `game.tscn` solo enciende las `max_lights` luces (y las partículas) del mapa cercanas a la cámara; pon tantas como
  quieras en el mapa, pero no subas `max_lights` sin medir.
- **F3** en la partida enseña FPS, tiempos, llamadas de dibujo, triángulos, luces encendidas y zombis: pide esos
  números antes de optimizar a ciegas.
- Medir: `godot --headless --path . --fixed-fps 60 res://tests/perf_test.tscn -- --zombies=2000` (frame real).
  Referencia en el contenedor de desarrollo (lento): 500 zombis ≈ 4,3 ms, 1000 ≈ 5,8 ms, 2000 ≈ 10-12 ms (CPU).

## Verificar antes de hacer commit

```bash
godot --headless --path . --import
godot --headless --path . res://tests/smoke_test.tscn      # "SMOKE OK"
godot --headless --path . res://tests/net_test.tscn -- --role=host --port=7795 &
godot --headless --path . res://tests/net_test.tscn -- --role=client --port=7795   # "NET CLIENT OK" y "NET HOST OK"
```

Capturas para revisar el aspecto: `xvfb-run godot --path . --rendering-driver opengl3 --resolution 960x540
res://tools/capture/capture.tscn -- --out=/ruta/foto.png --zombies=40` (`--round=7 --start=1` empieza esa ronda de
verdad, p. ej. para ver una marea; `--map=res://src/map/lugo/lugo.tscn`, `--zoom=24` y `--city_height=0.45` para
probar el mapa de Lugo)

## Git

- Commits pequeños y descriptivos, en español. Commitea los `.uid`. No commitees `.godot/`.

## Trabajo entre IAs

- Antes de empezar, lee `docs/BACKLOG.md` y marca en qué estás (`[~]` + tu nombre). Al terminar, `[x]` y apunta lo
  pendiente.
