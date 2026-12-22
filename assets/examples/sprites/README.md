# Catálogo de sprites para ejemplos de EVOL Engine

Recursos de la carpeta de pruebas aportada por Leonidas. Cada categoría conserva los PNG exportados y su `sprites.json` original. La carpeta `sheets/` contiene las seis hojas originales con nombres estables.

| Categoría | PNG recortados | Contenido |
| --- | ---: | --- |
| `characters/` | 42 | Personaje, poses y fotogramas de movimiento y salto. |
| `enemies/` | 48 | Seis familias de enemigos, con poses de movimiento y otras acciones. |
| `environment/` | 8 | Nubes y franjas de paisaje para capas de fondo. |
| `backgrounds/` | 4 | Paisajes panorámicos con distintas paletas. |
| `animated-objects/` | 68 | Muelles, portales, antorchas, banderas, cajas y efectos. |
| `tiles-and-props/` | 92 | Baldosas de tierra y piedra, pendientes, plataformas, obstáculos y decoraciones. |

Los 262 recortes sirven para cargar imágenes individuales. Las seis hojas y los metadatos sirven para futuros ejemplos de importación de atlas. Los nombres `sprite_NNN.png` conservan la relación con el manifiesto de cada familia.

[Estación de salto](../../../src/demo/platformer.lua) combina personajes, fondo, baldosas, plataformas, caja, trampolín, portal, antorcha animada y un escarabajo de muestra. El escarabajo es decorativo. Los colliders se pueden inspeccionar con **F3**.

Los grupos de fotogramas para objetos y enemigos están inventariados en [Animación 2D](../../../docs/Animation2D.md#secuencias-del-catálogo).

Las condiciones de redistribución del arte siguen pendientes de verificar.
