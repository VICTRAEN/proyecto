# v32 - PACTOS (riesgo y recompensa opcionales)

Para que una misma batalla pueda rejugarse mas dificil cuando el equipo ya es fuerte (y que el contenido viejo no aburra).
- AVENTURA > **PACTOS**: 8 pactos, hasta 3 activos. Cada uno endurece a los enemigos (vida, ataque, defensa o velocidad;
  p.ej. Coloso vida x1,5; Cristal ataque x2 y vida x0,6; Titan vida x2,5; Abismo todo x1,5 + velocidad x1,2) y suma un % de monedas.
- Se aplican a batallas de **HISTORIA, STAGE sueltos y EVENTOS** (no torre, no modos, no barrido). Los multiplicadores de varios pactos se
  multiplican; los bonus de monedas se suman (tope +300 %).
- Al ganar: monedas extra (linea PACTOS en la pantalla de resultado) y **+10 gemas la primera vez** que ganas con cada pacto.
- Banner "PACTOS: ..." al empezar el combate; contador `victorias_con_pacto`; objetivo guiado y tema en COMO SE JUEGA.

Codigo: `core/pacts.gd` (GameState.pacts, guardado en `pacts`), `GameState.enemy_data()` escala, `grant_battle_rewards` paga,
pantalla `scenes/screens/pacts.gd/.tscn`, datos `data/pacts/pacts.json`.
Pruebas: `--dbg41` (43 comprobaciones, incluye combates reales de historia con y sin pactos).
