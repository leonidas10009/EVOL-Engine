# Perfiles de vista 2D — EVOL Engine

Catálogo generado por `src/engine/view_profiles.lua`: **7 vistas**, **7 movimientos**, **13 tipos de juego** y **13 sistemas** del motor.

Convenio: mundo `(X derecha, Y profundidad, Z altura)` → pantalla `(U derecha, V abajo)`.

## Perfiles de vista

| Vista | Nombre | Familia | Ejes X / Y / Z en pantalla | Profundidad | Oclusión | Parallax | Movimiento por defecto |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `top` | Top | Vista plana | `(1.00, 0.00)` / `(0.00, 1.00)` / `—` | Sin orden por profundidad (capas) | No requiere recorte | no | `4way` |
| `side` | Side-Scroller | Vista plana | `(1.00, 0.00)` / `—` / `(0.00, -1.00)` | Por capas (parallax) | No requiere recorte | sí | `platformer` |
| `topdown` | Top-Down | Vista plana | `(1.00, 0.00)` / `(0.00, 0.62)` / `(0.00, -1.00)` | Por Y del punto de apoyo | Recorte de muros delanteros | no | `4way` |
| `aerial` | Aérea | Vista plana | `(1.00, 0.00)` / `(0.00, 0.62)` / `(0.00, -1.00)` | Por Y del punto de apoyo | Recorte de muros delanteros | no | `aerial` |
| `isometric` | Isométrica | Vista axonométrica | `(0.87, 0.50)` / `(-0.87, 0.50)` / `(0.00, -1.00)` | Por X + Y + Z | Recorte de muros delanteros | no | `8way` |
| `dimetric45` | Dimétrica 45° | Vista axonométrica | `(0.71, 0.71)` / `(-0.71, 0.71)` / `(0.00, -1.15)` | Por X + Y + Z | Recorte de muros delanteros | no | `8way` |
| `oblique` | Oblicua (caballera) | Vista axonométrica | `(1.00, 0.00)` / `(-0.65, 0.45)` / `(0.00, -1.00)` | Por eje Y (profundidad), desempate Z | Recorte de muros delanteros | no | `8way` |

## Movimientos

| Movimiento | Nombre | Plano | Salto | Altitud | Descripción |
| --- | --- | --- | --- | --- | --- |
| `4way` | 4 direcciones | suelo | no | no | Arriba, abajo, izquierda y derecha sobre el plano del suelo; sin diagonales. |
| `8way` | 8 direcciones | suelo | no | no | Cardinales y diagonales sobre el suelo, normalizadas. |
| `diagonal45` | Diagonal 45° | suelo | no | no | Solo diagonales a 45° para movimiento u orientación, como variante de Top-Down. |
| `free` | Libre 360° | suelo | no | no | Dirección continua de 360° sobre el suelo (twin-stick, analógico, puntería libre). |
| `platformer` | Lateral con salto | lateral | sí | no | Correr en horizontal, saltar y caer con gravedad (side-scroller). |
| `beatEmUp` | Lateral con profundidad | suelo | sí | no | Izquierda/derecha, carriles de profundidad y salto: el movimiento lateral de Side-Scroller sobre un suelo Top-Down. |
| `aerial` | Vuelo con altitud | suelo | no | sí | Desplazamiento en el plano y altitud (subir/bajar) con sombra proyectada. |

## Matriz de compatibilidad vista ↔ movimiento

| Movimiento | `top` | `side` | `topdown` | `aerial` | `isometric` | `dimetric45` | `oblique` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `4way` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `8way` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `diagonal45` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `free` | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `platformer` | — | ✓ | ✓ | ✓ | — | — | — |
| `beatEmUp` | — | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| `aerial` | — | — | ✓ | ✓ | — | — | — |

Regla del artículo: **Top-Down** admite los movimientos de todas las vistas planas (Top, Side-Scroller y Top-Down) y añade las diagonales a 45°, el estilo beat 'em up y la capa aérea. **Aérea** es un caso especial de Top-Down y comparte su proyección.

## Tipos de juego

| Tipo | Nombre | Vista principal | Alternativas | Movimientos | Ejemplos |
| --- | --- | --- | --- | --- | --- |
| `arcade` | Arcade clásico | `top` | — | 4way | Pong, Space Invaders |
| `shmup` | Matamarcianos | `top` | aerial | 8way, free | Galaga, Ikaruga, Geometry Wars |
| `plataformas` | Plataformas (side-scroller) | `side` | — | platformer | Super Mario Bros., Metroid, Celeste |
| `rpg-cenital` | RPG / aventura cenital | `topdown` | — | 4way, 8way, diagonal45 | The Legend of Zelda: A Link to the Past, Chrono Trigger, Stardew Valley |
| `twin-stick` | Shooter twin-stick | `topdown` | top, aerial | 8way, free | Robotron: 2084, Enter the Gungeon, Nuclear Throne |
| `beat-em-up` | Beat 'em up | `topdown` | oblique, aerial | beatEmUp | Double Dragon, Streets of Rage, Castle Crashers |
| `shooter-aereo` | Shooter aéreo | `aerial` | topdown | aerial, free | 1942, Sky Force, Fire Shark |
| `estrategia-isometrica` | Estrategia isométrica | `isometric` | dimetric45 | 4way, 8way | Age of Empires II, Into the Breach, Commandos |
| `puzzle-isometrico` | Puzzle isométrico | `isometric` | dimetric45, oblique | 4way, 8way | Q*bert, Marble Madness, Monument Valley |
| `granja-diorama` | Granja / diorama | `dimetric45` | isometric | 4way, 8way | SimCity 2000, Farm Together, The Sims |
| `arcade-dimetrico` | Arcade dimétrico | `dimetric45` | isometric | 8way, free | Snake Rattle 'n' Roll, Sonic 3D Blast, Marble Madness |
| `aventura-caballera` | Aventura caballera | `oblique` | — | 4way, 8way, free | Aventuras gráficas y exploración con fondos en caballera |
| `accion-caballera` | Acción caballera | `oblique` | topdown | beatEmUp | Beat 'em ups y acción lateral con carriles de profundidad |

## Características por vista

| Vista | Profundidad | Orden Z | Altura | Parallax | Sombras aéreas | Recorte de muros | Frente 1:1 | Suelo 1:1 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `top` | no | no | no | no | no | no | no | sí |
| `side` | no | no | sí | sí | no | no | sí | no |
| `topdown` | sí | sí | sí | no | sí | sí | no | no |
| `aerial` | sí | sí | sí | no | sí | sí | no | no |
| `isometric` | sí | sí | sí | no | no | sí | no | no |
| `dimetric45` | sí | sí | sí | no | no | sí | no | no |
| `oblique` | sí | sí | sí | no | no | sí | sí | no |

## Reutilización de sprites entre vistas

| Desde → hacia | `top` | `side` | `topdown` | `aerial` | `isometric` | `dimetric45` | `oblique` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `top` | total | — | — | — | — | — | — |
| `side` | — | total | — | — | — | — | frontal |
| `topdown` | — | — | total | total | — | — | — |
| `aerial` | — | — | total | total | — | — | — |
| `isometric` | — | — | — | — | total | — | — |
| `dimetric45` | — | — | — | — | — | total | — |
| `oblique` | — | frontal | — | — | — | — | total |

`total` = mismos ejes (Top-Down ↔ Aérea); `frontal` = solo la cara X/Z 1:1 (Side-Scroller ↔ Oblicua). El resto exige redibujar.

## Sistemas del motor compatibles

| Sistema | Vistas compatibles | Notas |
| --- | --- | --- |
| Renderizador 2D (sprites, cámara, lotes) (`renderer`) | `top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique` | Trabaja en coordenadas de pantalla; el perfil proyecta el mundo antes de dibujar. |
| Animador por estados y atlas (`animation`) | `top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique` | Independiente de la proyección: anima sprites ya proyectados. |
| Física Box2D (mundo lógico) (`physics`) | `top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique` | Box2D opera en el mundo lógico; la gravedad y los ejes de colisión se eligen según el movimiento. |
| VFX, partículas y luces temporales (`vfx`) | `top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique` | Efectos en pantalla compatibles con cualquier proyección. |
| Audio procedural (`audio`) | `top`, `side`, `topdown`, `aerial`, `isometric`, `dimetric45`, `oblique` | Sin dependencia de la vista. |
| Director ambiental (`environment`) | `top`, `side`, `topdown`, `aerial` | Usa el adaptador lateral (side) o el cenital (top/topdown/aerial); las axonométricas necesitan adaptador. |
| Clima lateral (weather / ambient_effects) (`weather`) | `side` | Lluvia, nieve, niebla, hojas, noche, luciérnagas y rayo sobre superficies laterales. |
| Clima cenital (topdown_weather) (`topdown_weather`) | `top`, `topdown`, `aerial` | Efectos en pantalla; comprobado en la demo cenital y reutilizable en Top y Aérea. |
| Niebla reactiva (reactive_clouds) (`reactive_mist`) | `side`, `topdown`, `aerial` | Niebla deformable en el plano de pantalla. |
| Profundidad por pivote (topdown.lua) (`topdown_depth`) | `topdown`, `aerial` | Pivote de suelo y elevación aparente; Aérea comparte la misma proyección. |
| Colliders por alfa (sprite_collider) (`sprite_collider`) | `top`, `side`, `topdown`, `aerial` | Máscaras en pantalla; en axonométricas conviene colisionar en el plano lógico (Box2D). |
| Iluminación diferida y radiancia (`deferred_lighting`) | `topdown`, `aerial` | G-buffer, luces, bloom y radiancia; el pipeline actual está verificado en la proyección cenital. |
| Editores de niveles laterales (`scene_editor`) | `side` | Estación de salto y Ruinas del Dosel. |
