# v28 - Menus por categorias y mejoras de experiencia

- **Menu principal reorganizado**: de 12 mosaicos + 5 botones sueltos a **4 categorias** (AVENTURA, PERSONAJES, INVOCAR, CUENTA) que abren un submenu emergente con sus destinos. JUGAR, PERFIL y OBJETIVO siguen a la vista. La categoria CUENTA muestra una insignia con lo que hay por cobrar.
  - AVENTURA: Historia, Eventos, Torre, Modos de juego.
  - PERSONAJES: Equipo, Coleccion, Objetos equipables, Evolucion, Mutaciones, Inventario.
  - INVOCAR: Invocar, Tienda.
  - CUENTA: Misiones, Recompensa diaria, Ajustes, Como se juega.
- **Ajustes con pestanas** (AUDIO / COMBATE / INTERFAZ / ACCESIBILIDAD / CUENTA); CUENTA muestra version y estrellas y permite **ver la bienvenida otra vez** (sin regalo).
- **Consejo del dia** y version en el pie del menu (`data/guide/tips.json`, 12 consejos editables).
- **Salir con confirmacion**: ESC o el boton atras de Android en el menu principal piden "¿Salir del juego?" (antes cerraba directamente).
- Herramienta de desarrollo: `--dbgshot [pantalla] [categoria]` guarda una captura (SHOT_PATH).
- Tests: nueva suite `--dbg37` (27 comprobaciones); hito_c adaptada a las categorias.
