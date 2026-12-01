# GDD: Zombie Resurrection

## Idea
Zombis por rondas en un mapa grande, isométrico y oscuro, para jugar con amigos. Al principio se va lento y hay que
aguantar en la plaza; las rondas suben de ritmo y los bufos roguelike dan la movilidad que hace falta en las rondas
altas (más velocidad, esquivas, salto...). Cada partida es distinta por los bufos que salen.

## Bucle
1. Ronda: salen zombis (del suelo o arrancando tablas de las ventanas) en las zonas abiertas.
2. Matarlos da puntos (10 por golpe, 60 por muerte, 130 con cuchillo; x2 con Puntos Dobles).
3. Con puntos: abrir zonas (escombros), armas de pared, caja (950), bebidas, Forja (5000), reparar tablas.
4. Fin de ronda: cada jugador elige 1 de 3 bufos. Cada 5 rondas, el grupo vota un pacto (bufo de grupo).
5. Ronda 5, 15, 25...: sale El Carnicero (élite: carga, golpe en área, rugido que acelera a los demás).
   Ronda 10, 20...: El Coloso (jefe 3D: onda expansiva que se salta, salto aplastante, lava bajo los pies, esbirros).
6. Caer: te arrastras y disparas; un compañero te levanta (o te desangras y vuelves la ronda siguiente). Si caen
   todos, fin de la partida.

## Mapa: el pueblo (130 x 130 m, 9 zonas en anillo)
Plaza (inicio, autobús, cafetería) · Calle Mayor (bar, grieta de lava) · Iglesia (palanca de la corriente) ·
Gasolinera (charcos de lava) · Cementerio (Forja) · Granja · Aserradero · Vertedero · Bosque. Se puede dar la vuelta
entera para "entrenar" hordas.

## Bufos (como bebidas, pero se ganan al acabar cada ronda)
Panel pequeño a la derecha (no para el juego): 3 a elegir con clic, 1-2-3 o la cruceta. Rarezas como los objetos de
Diablo 2: común (blanco), mágico (azul), raro (amarillo), legendario (dorado) y mítico (naranja).
Normales: Titán (+80 vida, dos golpes más), Soda Relámpago (recarga), Doble Bala, Maratón (aguante y carrera),
Rebote de Pared (saltar contra una pared), Doble Salto, Pies Ligeros, Gatillo Loco, Ojo de Halcón, Cargador Hondo,
Plomo Pesado, Sangre Ajena, Esquiva Fantasma, Reflejos, Codicia, Filo Oxidado, Granadero, Pulso Firme, Carne Terca,
Mula de Carga, Estómago de Hierro y Pacto Oscuro.
Míticos (solo tras matar al jefe, rondas 10, 20...): Balas Volátiles (los críticos explotan), Rebote Infernal (la bala
salta a otro zombi), Balas de Fuego, Fénix, Segador, Frenesí, Lluvia de Plomo, Cadáveres Volátiles, Tormenta y Coloso.
Cada 5 rondas: botín de dinero para todos (1500, +500 cada vez) y votación de un pacto de grupo.

## Dificultad (`src/game/difficulty_normal.tres`)
Más zombis, más vida (lineal hasta la 9, luego x1,1 por ronda), más corredores desde la 3 y esprínters desde la 8,
todos un poco más rápidos cada ronda y algo más de daño desde la 8. Alta a propósito: los bufos son fuertes, pero si no
te mueves bien la horda te come.

## IA de los zombis: trenes
Si te ven, van a por ti; si no, siguen tu rastro (migas cada metro), así se ponen en fila detrás de ti como en los
juegos de zombis por rondas y se les puede "entrenar" en círculos. Giran con inercia (no se dan la vuelta en seco),
aceleran en los últimos metros y los que se quedan perdidos lejos reaparecen más cerca.

## Bebidas (necesitan corriente salvo Segundo Aliento)
Sangre de Toro (+150 vida) · Mano Rápida (recarga x2) · Doble Gatillo (cadencia y daño) · Segundo Aliento (levantar
rápido, autorrevivir) · Pies de Liebre (velocidad y aguante) · Tercera Mano (3 armas) · Piel de Ceniza (inmune a
explosiones y lava). Máximo 4 (ampliable con bufos). Se pierden al caer.

## La Forja (mejorar el arma)
Dejas el arma en el yunque, el martillo la golpea 4 veces con chispas y sale con otro nombre, el doble de daño, más
balas, balas rojas y una skin de vetas de lava. Si no la recoges en 12 s, se pierde.

## Personajes
Abuelo (gordo, negro, barba blanca y pelo canoso, rebeca de cuadros), Rapao (rapado, pendientes, camiseta de
tirantes, pantalón militar de camuflaje y botas), Chica (sujetador y chándal azul con rayas), Friki (gafas, camiseta
estampada, pantalón corto y mochila). Todos con la ropa rota y sucia.

## Armas
Pistola .45 (inicial), Revólver Mágnum, Escopeta, Recortada, Subfusil, Carabina (ráfaga), Fusil de asalto,
Ametralladora, Lanzagranadas y el Rayo Infernal (arma especial de la caja). Todas se mejoran en la Forja (nombre
nuevo, x2 daño, balas rojas). Modelos provisionales hasta que lleguen los del dueño.

## Potenciadores
Munición Máxima · Matanza (muerte instantánea) · Puntos Dobles · Purga (mata a todos, +400) · Carpintero
(repara ventanas, +200) · Liquidación (caja a 10 puntos).

## Estética
Oscuro, sombrío, Diablo 2: colores tierra, sangre y bronce; niebla por el suelo; luz cálida alrededor de cada jugador;
gore persistente (las manchas se quedan en el suelo). Mundo pixelado (960x540), zombis como sprites horneados de
modelos 3D (8 direcciones), supervivientes en 3D con ropa de calle rota.
