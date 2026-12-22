# v31 - EXPEDICIONES (misiones por tiempo real)

Para que el juego tenga motivo para volver y los personajes que no estas usando sirvan para algo.
- AVENTURA > **EXPEDICIONES**: 3 huecos simultaneos, 5 expediciones (15 min, 1 h, 2 h, 4 h, 8 h).
- Elige 1-4 personajes (segun la expedicion). Los **favorecidos** (por tipo o categoria, marcados con *) suman +25 % cada uno;
  el nivel medio suma hasta +50 % (tope x3). Vista previa del premio al elegir el equipo.
- Corren en tiempo real aunque cierres el juego. Al volver: COBRAR / COBRAR TODO.
- **Hallazgo raro** (gemas extra) con probabilidad mayor si llevas favoritos; la tirada usa semilla guardada.
- **Terminar ya** por gemas (1 por cada 10 minutos que falten).
- Insignia "!" en AVENTURA cuando hay expediciones listas; 2 objetivos guiados; tema nuevo en COMO SE JUEGA.
- Los personajes en expedicion NO se bloquean para combatir (solo no pueden ir a otra expedicion a la vez).

Codigo: `core/expeditions.gd` (GameState.expeditions), pantalla `scenes/screens/expeditions.gd/.tscn`, datos `data/expeditions/`.
Pruebas: `--dbg40` (53 comprobaciones: reglas, reloj simulado, cobro, rush, favoritos, guardado, corrupcion, pantalla).
