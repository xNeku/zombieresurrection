# Backlog

Leyenda: `[ ]` pendiente · `[~]` en curso (pon tu nombre) · `[x]` hecho

## Hito 1: prototipo jugable (hecho)

- [x] Base de GreedIT: red (solo / host / unirse), cámara isométrica, vista pixelada, shader único, personaje animado
- [x] Ropa de calle rota generada en Blender (camiseta, chaqueta, pantalón, calzado) y cuerpo de zombi con heridas
- [x] Zombis horneados a sprites de 8 direcciones (sustituidos por VAT en el hito 3)
- [x] Supervivientes 3D (4 looks), piernas y tronco separados (correr y disparar a la vez)
- [x] Armas por datos (10), cuchillo, granadas, recarga, cambio de arma, Forja
- [x] Rondas, élite (5), jefe (10), bufos por ronda y votación de grupo cada 5
- [x] Bebidas, corriente, caja (con huida), armas de pared, escombros, barricadas con tablas, potenciadores
- [x] Caer, levantar, desangrarse, volver la ronda siguiente, fin de partida
- [x] Gore: gotas simuladas que dejan manchas, trozos, astillas, chispas, polvo; lava que se salta
- [x] Pueblo de 9 zonas en anillo; niebla, farolas, fuego, luz alrededor del jugador
- [x] Coop local (mandos, pantalla compartida) y online; HUD estilo Diablo 2
- [x] Tests: humo, red (host + cliente), rendimiento (150 zombis ≈ 3,4 ms)

## Hito 2: bufos, IA de trenes y personajes (hecho)

- [x] Bufos al estilo bebida (22) + míticos tras el jefe (10), rarezas de Diablo 2, panel lateral con clic/teclas/cruceta
- [x] Botín de dinero cada 5 rondas; votación de grupo con tarjetas
- [x] Doble bala, rebote, críticos que explotan, balas de fuego, frenesí, segador, fénix, doble salto, salto en la pared
- [x] Curva de dificultad en un recurso (`DifficultyData`)
- [x] IA: rastro de migas (trenes), giro con inercia, arrancada final, reciclado de perdidos
- [x] Forja con animación de martillo, recoger el arma y skin de lava animada
- [x] Fuego (llamas y ascuas en partículas, luz que parpadea), coches y hogueras ardiendo, ascuas en la lava, fogonazo
- [x] Temblor leve al disparar y matar, más fuerte y con microcongelado en los críticos
- [x] Personajes nuevos: Abuelo, Rapao, Chica y Friki (cuerpos deformados en Blender, ropa y accesorios nuevos)

## Hito 3: zombis 3D y taller de animaciones (hecho)

- [x] Zombis 3D con animación en texturas (VAT) en vez de sprites: giro suave, mezcla entre animaciones, sombras reales
- [x] Universal Animation Library 2 (zombie walk/idle/scratch, deslizar, salto ninja, trepar, beber, lanzar...)
- [x] Taller de animaciones (artefacto): elegir la animación de cada acción y retocarla

## Hito 4: hordas de miles (hecho)

- [x] `ZombieHorde`: zombis normales como datos (sin nodos), campo de flujo compartido, red por tandas comprimidas
- [x] Renderer con recorte de pantalla y modelo ligero lejos; 2000 zombis ≈ 10-12 ms de CPU en el contenedor
- [x] Rondas de Marea (cada 7): hasta 2000 vivos a la vez
- [x] Solo se encienden las luces cercanas (`LightCuller`), F3 con datos, andar y correr sin patinar

## Hito 5: Lugo (en curso)

- [x] Maqueta de terraprinter a mapa del juego (`tools/blender/import_city.py`): escala real, trozos, colisión
- [x] Elegir mapa en el menú; jugadores en D4, zombis alrededor
- [ ] Que el dueño elija altura de edificios, zoom y acabados (capturas)
- [ ] Cuestas reales (hoy se aplana: la rejilla de los zombis y la horda suponen suelo plano)
- [ ] Zonas por barrios con puertas, ventanas con barricadas, bebidas, caja y forja
- [ ] Subir a la muralla (escaleras/rampas en las puertas)
- [ ] El host manda el mapa a los clientes (ahora cada uno lo elige en su menú)
- [ ] Bajar el peso del .glb (28 MB): cuantizar o quitar normales

## Pendiente

- [ ] Medir la Marea en el PC y la tablet del dueño (F3) y ajustar `tide_*` y `detailed_max`

- [ ] Aplicar en el juego lo elegido en el Taller de animaciones (supervivientes y zombis)
- [ ] Mapa nuevo con principios de diseño de mapas de zombis por rondas (sala de inicio, cruce central, lava...)

- [ ] Kit de animaciones de parkour (público) para el salto en la pared y el doble salto (ahora usan Jump_Start)

- [ ] Sonido (disparos, zombis, música): no hay ningún audio todavía
- [ ] Modelos de armas del dueño (sustituir `src/weapons/models/*.tscn`) y sus animaciones
- [ ] Revisar el aspecto con el dueño (luz, niebla, filtro, HUD) y ajustar en el inspector / Esc
- [ ] Mapas desde terraprinter.com: la web está bloqueada desde el contenedor; si el dueño exporta un mapa de alturas
      (PNG), cargarlo como terreno de un mapa nuevo
- [ ] Unirse a mitad de partida: hoy no se sincronizan puertas abiertas, corriente ni caja a quien entra tarde
- [ ] Zombis que se arrastran (sin piernas) y desmembramiento en la hoja de sprites
- [ ] Más tipos de zombi y de élite; jefe con fases
- [ ] Menú de opciones (volumen, brillo, controles)
