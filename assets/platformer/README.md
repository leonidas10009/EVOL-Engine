# Assets de ejemplo del plataformas

Selección de PNG aportados por Leonidas en la carpeta `sprites pruebas`. Los archivos del proyecto son copias con nombres de uso interno. La demo los carga desde rutas relativas al proyecto.

| Archivos | Uso | Procedencia |
| --- | --- | --- |
| `player_idle_0.png` a `player_idle_3.png` | Reposo, 4 fotogramas | `player/AquaFlow_Sprites`, imágenes 001–004 |
| `player_run_0.png` a `player_run_5.png` | Desplazamiento, 6 fotogramas | `player/AquaFlow_Sprites`, imágenes 007–012 |
| `player_air_0.png` y `player_air_1.png` | Subida y caída | `player/AquaFlow_Sprites`, imágenes 020 y 023 |
| [`sprite_024.png`](../examples/sprites/characters/sprite_024.png) | Aterrizaje | Catálogo de personajes, imagen 024 |
| `cloud.png` | Decoración de fondo | `entorno/AquaFlow_Sprites`, imagen 003 |

Estación de salto carga PNG individuales. Los pivotes del personaje se definen en píxeles de cada PNG y se dibujan en el punto inferior central del collider. Al sustituir un fotograma, ajusta su pivote a la nueva imagen. Las dimensiones físicas se configuran en la demo. [Definiciones de los clips](../../src/demo/platformer_animations.lua) · [Guía de pivotes](../../docs/Animation2D.md#pivotes-y-escala)

El [catálogo completo de ejemplos](../examples/sprites/README.md) incluye también enemigos, escenarios, fondos, objetos animados, baldosas y hojas originales.

La selección se incorporó para pruebas. La carpeta de origen no incluía archivos de licencia en las dos subcarpetas de las que se tomaron los PNG. Antes de redistribuir estos ejemplos fuera del proyecto, queda pendiente identificar las condiciones de uso del arte.
