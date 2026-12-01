# Backlog

Leyenda: `[ ]` pendiente · `[~]` en curso (pon tu nombre) · `[x]` hecho

## Hito 1: prototipo jugable (hecho)

- [x] Base de GreedIT: red (solo / host / unirse), cámara isométrica, vista pixelada, shader único, personaje animado
- [x] Ropa de calle rota generada en Blender (camiseta, chaqueta, pantalón, calzado) y cuerpo de zombi con heridas
- [x] Zombis horneados a sprites de 8 direcciones (3 tipos) con postura de zombi sobre cualquier animación
- [x] Supervivientes 3D (4 looks), piernas y tronco separados (correr y disparar a la vez)
- [x] Armas por datos (10), cuchillo, granadas, recarga, cambio de arma, Forja
- [x] Rondas, élite (5), jefe (10), bufos por ronda y votación de grupo cada 5
- [x] Bebidas, corriente, caja (con huida), armas de pared, escombros, barricadas con tablas, potenciadores
- [x] Caer, levantar, desangrarse, volver la ronda siguiente, fin de partida
- [x] Gore: gotas simuladas que dejan manchas, trozos, astillas, chispas, polvo; lava que se salta
- [x] Pueblo de 9 zonas en anillo; niebla, farolas, fuego, luz alrededor del jugador
- [x] Coop local (mandos, pantalla compartida) y online; HUD estilo Diablo 2
- [x] Tests: humo, red (host + cliente), rendimiento (150 zombis ≈ 3,4 ms)

## Pendiente

- [ ] Sonido (disparos, zombis, música): no hay ningún audio todavía
- [ ] Modelos de armas del dueño (sustituir `src/weapons/models/*.tscn`) y sus animaciones
- [ ] Revisar el aspecto con el dueño (luz, niebla, filtro, HUD) y ajustar en el inspector / Esc
- [ ] Mapas desde terraprinter.com: la web está bloqueada desde el contenedor; si el dueño exporta un mapa de alturas
      (PNG), cargarlo como terreno de un mapa nuevo
- [ ] Unirse a mitad de partida: hoy no se sincronizan puertas abiertas, corriente ni caja a quien entra tarde
- [ ] Zombis que se arrastran (sin piernas) y desmembramiento en la hoja de sprites
- [ ] Más tipos de zombi y de élite; jefe con fases
- [ ] Menú de opciones (volumen, brillo, controles)
