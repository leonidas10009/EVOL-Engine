#!/usr/bin/env python3
"""
EVOL Engine — Generador / Sincronizador de GitHub Wiki desde docs/
Genera Home.md, _Sidebar.md, _Footer.md y todas las páginas Markdown de docs/
en un directorio destino (por defecto un clon de EVOL-Engine.wiki.git).

Uso:
  python tools/sync_wiki.py <carpeta_destino_wiki>
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"

SECTIONS = [
    ("EVOL Studio y UI", [
        ("EVOL Studio IDE (Guía Visual)", "EVOL_Studio"),
        ("Investigación UI y evol.Canvas", "UI_Canvas_Investigacion"),
    ]),
    ("API y Scripting", [
        ("Fachada del Runtime (`evol.*`)", "EVOL_Facade_API"),
        ("EVOL Scripting API (C# → Lua)", "Scripting_UnityAPI_Investigacion"),
        ("Ejemplos de Código (C# y Lua)", "Ejemplos_Codigo"),
        ("Comparativa y Hoja de Ruta", "COMPARATIVA_UNITY_Y_HOJA_DE_RUTA"),
    ]),
    ("Gráficos e Iluminación", [
        ("Integración del Motor Gráfico PBR", "Integracion_MotorGfx"),
        ("Iluminación Diferida 2D", "Lighting"),
        ("Iluminación Avanzada y Sombras", "AdvancedLighting"),
        ("Posproceso HDR y AgX", "PostProcessing"),
        ("EVOL Shader Graph (Nodos 2D)", "Shader_Graph"),
        ("Sistema VFX y Partículas", "VFX"),
    ]),
    ("Sistemas 2D y Física", [
        ("Sistemas Comerciales P0 (Escenas, Guardado, A*, Audio, Input)", "Sistemas_Comerciales_P0"),
        ("Sistemas Comerciales P1 (Profiler, I18n, Diálogos, Assets, Release)", "Sistemas_Comerciales_P1"),
        ("Sistemas Comerciales P2 (Editor, Esqueleto 2D, Multijugador)", "Sistemas_Comerciales_P2"),
        ("Física 2D (Box2D y Colliders)", "Physics"),
        ("Triggers y Volúmenes de Zona", "Triggers_y_Volumenes"),
        ("Animación 2D por Estados", "Animation2D"),
        ("Sistemas de Plataformas", "PlatformerSystems"),
        ("Módulos 2D Reutilizables", "Reusable2D"),
        ("Perfiles de Vista 2D", "ViewProfiles"),
        ("Catálogo de Perfiles", "ViewProfilesCatalog"),
    ]),
    ("IA, MCP y Rendimiento", [
        ("Auditoría Nivel Comercial y Hoja de Ruta", "Auditoria_Motor_Comercial"),
        ("Servidor MCP Local", "MCP"),
        ("IA Local (ONNX Runtime)", "ONNX"),
        ("Benchmark 720p", "benchmark"),
        ("Benchmark 1080p", "benchmark_1080p"),
    ]),
]


def build_sidebar() -> str:
    lines = ["### EVOL Engine Wiki", "", "- **[Inicio](Home)**", "- [Portal Web (GitHub Pages)](https://leonidas10009.github.io/EVOL-Engine/)", ""]
    for title, items in SECTIONS:
        lines.append(f"#### {title}")
        for label, slug in items:
            lines.append(f"- [{label}]({slug})")
        lines.append("")
    return "\n".join(lines)


def build_footer() -> str:
    return (
        "EVOL Engine · [Repositorio](https://github.com/leonidas10009/EVOL-Engine) · "
        "[Documentación Web](https://leonidas10009.github.io/EVOL-Engine/)\n"
    )


def sync_wiki(target_dir: Path) -> int:
    target_dir.mkdir(parents=True, exist_ok=True)
    count = 0

    # Portada Home.md desde docs/index.md (adaptando enlaces relativos .md -> slugs Wiki)
    index_src = DOCS / "index.md"
    if index_src.is_file():
        home = index_src.read_text(encoding="utf-8")
        for _, items in SECTIONS:
            for _, slug in items:
                home = home.replace(f"({slug}.md)", f"({slug})")
        home = home.replace(
            "(capturas/",
            "(https://raw.githubusercontent.com/leonidas10009/EVOL-Engine/main/docs/capturas/",
        )
        (target_dir / "Home.md").write_text(home, encoding="utf-8")
        count += 1

    # Copiar todas las páginas de docs/*.md excepto index.md (convirtiendo rutas relativas de capturas a URLs raw)
    for md in sorted(DOCS.glob("*.md")):
        if md.name == "index.md":
            continue
        text = md.read_text(encoding="utf-8")
        text = text.replace(
            "(capturas/",
            "(https://raw.githubusercontent.com/leonidas10009/EVOL-Engine/main/docs/capturas/",
        )
        (target_dir / md.name).write_text(text, encoding="utf-8")
        count += 1

    (target_dir / "_Sidebar.md").write_text(build_sidebar(), encoding="utf-8")
    (target_dir / "_Footer.md").write_text(build_footer(), encoding="utf-8")
    return count


def main() -> int:
    if len(sys.argv) < 2:
        print("Uso: python tools/sync_wiki.py <carpeta_destino_wiki>", file=sys.stderr)
        return 1
    dst = Path(sys.argv[1])
    total = sync_wiki(dst)
    print(f"[sync_wiki] Generadas {total} páginas + _Sidebar.md y _Footer.md en {dst}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
