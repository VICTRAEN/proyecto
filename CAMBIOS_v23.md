# v23 - Recompensa diaria, insignias y mas ritmo de combate

- **Recompensa diaria con racha** (`core/daily_login.gd`, `data/daily/login_rewards.json`): ciclo de 7 dias; la ventana sale al abrir el menu si hay algo por reclamar (RECLAMAR / CERRAR). Saltarse un dia reinicia la racha. Se guarda en la partida (`daily_login`).
- **Insignias rojas "!"** en el menu: numero de misiones/logros listos para cobrar (MISIONES) y niveles/colecciones pendientes (PERFIL).
- **Combate**: aviso grande de RONDA al empezar cada ronda, aviso **COMBO xN** (golpes aliados seguidos, desde 3) y **MVP** del combate al ganar (el aliado que mas dano hizo).
- Tests: nueva suite `--dbg35` (28 comprobaciones). Regresion dbg17-dbg34 en verde.
