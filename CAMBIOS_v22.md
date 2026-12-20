# v22 - Animaciones de ataque y mejora general

- **Animaciones de ataque** (`ui/attack_fx.gd`): 6 estilos generados por codigo (tajo, estocada, golpe, proyectil, rayo, explosion), elegidos por tipo; el atacante se lanza y los numeros de dano aparecen en el impacto. Criticos mas intensos. Personalizables por skill con `anim` y sustituibles por tus sprites (ver `art/fx/_pon_tus_animaciones_aqui.txt`).
- **Combate**: animacion de KO, latido rojo con vida < 25 %, velocidad **x3 (MAXIMA)**, sonido de turno.
- **Audio**: 7 sonidos nuevos (golpe, golpe fuerte, esquiva, KO, transformacion, dominio, turno); `gen_audio.py` regenera solo los pedidos.
- **Vibracion** en movil (transformacion, dominio), con interruptor en Ajustes.
- **Interfaz**: nueva pantalla **COMO SE JUEGA** (7 temas editables en `data/help/topics.json`) desde el menu principal.
- Tests: nueva suite `--dbg34` (56 comprobaciones); `hito_c` (17 botones) y `hito_h` (3 velocidades) actualizadas.
