# PROGRESS — Perfiles y compatibilidades de vistas 2D

Registro de intentos, resultados y lecciones. Se relee al inicio de cada iteración junto con `PLAN.md`.

## Línea base (antes de cambios)

- `lovec.exe . --test`: **65 correctas, 0 fallidas** (2497.5 ms).
- No había repositorio Git en la carpeta del proyecto.
- `tests/run.lua` es UTF-8 sin BOM con CRLF; las herramientas de consola muestran algunos acentos como `�`, pero el archivo es UTF-8 válido.
- El artículo de referencia define: vistas planas (Side-Scroller, Top, Top-Down), vista aérea como caso especial de Top-Down,
  y axonométricas (Isométrica, Dimétrica 45°, Oblicua/Caballera). Top-Down admite movimientos de cualquiera de las vistas
  planas y añade movimiento/orientación diagonal a 45°. Los espacios cerrados en Top-Down requieren ocultar/recortar muros.
  Side-Scroller consigue profundidad con capas de parallax. La isométrica reutiliza sprites por proporciones iguales;
  la caballera conserva sin deformación la cara frontal (curvas incluidas). Se pueden mezclar vistas.
