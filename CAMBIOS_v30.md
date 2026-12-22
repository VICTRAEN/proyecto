# v30 - CALAMIDADES (eventos de dificultad aumentada)

Eventos SERIOS: lo normal es perder si no vas muy bien preparado. Cada evento tiene varios STAGES
(se abren en orden) y cada stage tiene sus MISIONES, que se consultan ANTES de entrar.

## Que hay
- Modo nuevo **CALAMIDADES** (Modos de juego > "CALAMIDADES (DIFICULTAD AUMENTADA)").
- Evento 1 **Calamidad: el Rey de las Maldiciones** (5 stages): Stage 1 Derrota a Sukuna (jefe de 4 fases),
  2 Geto, 3 Vegeta, 4 Los Reyes Malditos (Sukuna + Geto a la vez), 5 La Calamidad final (3 enemigos).
- Evento 2 **Calamidad: el Trio del Rencor** (3 stages).
- Cada stage: boton **MISIONES a/b** (despliega la lista con premio de cada una) y boton ENTRAR.
  Ejemplos: "Derrota a Sukuna con 2 o mas personajes STR", "con un equipo de 4 tipos distintos",
  "en 5 turnos o menos", "sin que caiga ningun aliado", "con 6 o mas criticos", "con un equipo de un solo tipo",
  "con 3 o mas de la categoria Shonen"...
- Premios: primer clear del stage, cada mision (una sola vez, se cobra sola al cumplirla en una VICTORIA),
  evento completado (titulo incluido) y bonus por TODAS las misiones del evento.
- Se puede repetir un stage ya superado para cobrar misiones pendientes (p.ej. volver y hacerlo en menos turnos).
- Enemigos muy escalados (vida/ataque/defensa x1.5-x40 segun stage): con equipo nivel 1 se pierde; con el roster
  inicial al nivel 100 sin equipo se superan los primeros stages y los ultimos exigen equipo/sinergias.

## Datos
`data/hard_events/calamidades.json` (ver `data/SCHEMA.md`). Anadir un evento o stage = anadir JSON.

## Codigo
`core/game_modes.gd`: `MODE_CALAMITY`, `calamity_events/event/stage/record`, `calamity_stage_unlocked`,
`calamity_mission_met`, `calamity_mission_progress`, `start_calamity`, `_pay_calamity`, guardado en `calamities`,
validacion en `data_problems()`. Pantalla `scenes/screens/mode_calamity.gd/.tscn`.

## Pruebas
`--dbg39` (73 comprobaciones): datos, cada tipo de mision, combate real perdido, pago exacto, misiones sin repetir,
evento completo, guardado, pantalla y hub.
