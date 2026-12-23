#!/usr/bin/env python3
"""
EVOL Engine — Empaquetador de Release Standalone Windows x64 (tools/build_release.py) [P1.4]
Genera un ejecutable independiente `.exe` listo para distribuir sin exponer archivos de desarrollo:
  1. Empaqueta el proyecto limpio en `<nombre>.love` (excluyendo .git, tests, docs, tools, .venv-mcp, sdk, etc.).
  2. Fusiona `love.exe` + `<nombre>.love` en `dist/<nombre>/<nombre>.exe`.
  3. Copia las DLLs necesarias del runtime LÖVE 11.5 (y opcionalmente ONNX Runtime).

Uso:
  python tools/build_release.py --name EVOL_LastLantern --out dist
  python tools/build_release.py --name EVOL_LastLantern --dry-run
"""

from __future__ import annotations

import argparse
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOVE_DIR = ROOT / "tools" / "love-11.5" / "love-11.5-win64"

EXCLUDE_DIRS = {
    ".git", ".github", ".agents", ".venv-mcp", "dist", "docs",
    "tests", "tools", "sdk", "scripts_cs", "appdata", "__pycache__",
}

EXCLUDE_EXTS = {".pyc", ".pyo", ".zip", ".log", ".tmp"}

RUNTIME_DLLS = [
    "love.dll", "lua51.dll", "SDL2.dll", "OpenAL32.dll",
    "mpg123.dll", "msvcp120.dll", "msvcr120.dll", "license.txt",
]


def collect_game_files(root: Path) -> list[Path]:
    files: list[Path] = []
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in EXCLUDE_DIRS for part in rel.parts):
            continue
        if path.suffix.lower() in EXCLUDE_EXTS:
            continue
        files.append(path)
    return files


def build_release(name: str, out_root: Path, include_onnx: bool = False, dry_run: bool = False) -> Path:
    love_exe = LOVE_DIR / "love.exe"
    if not love_exe.is_file():
        raise FileNotFoundError(f"No se encontró love.exe en {love_exe}")

    files = collect_game_files(ROOT)
    target_dir = out_root / name
    love_pkg = target_dir / f"{name}.love"
    final_exe = target_dir / f"{name}.exe"

    if dry_run:
        print(f"[build_release] DRY-RUN: {len(files)} archivos listos para {final_exe}")
        return final_exe

    target_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(love_pkg, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for f in files:
            zf.write(f, f.relative_to(ROOT).as_posix())

    # Fusión binaria oficial love.exe + juego.love -> juego.exe
    with open(final_exe, "wb") as out_f:
        out_f.write(love_exe.read_bytes())
        out_f.write(love_pkg.read_bytes())
    love_pkg.unlink()

    for dll in RUNTIME_DLLS:
        src = LOVE_DIR / dll
        if src.is_file():
            shutil.copy2(src, target_dir / dll)

    if include_onnx:
        onnx_src = ROOT / "runtime" / "onnx"
        if onnx_src.is_dir():
            for dll in onnx_src.glob("*.dll"):
                shutil.copy2(dll, target_dir / dll.name)

    (target_dir / "LEEME.txt").write_text(
        f"{name} — Compilado con EVOL Engine\nEjecuta {name}.exe para iniciar.\n",
        encoding="utf-8",
    )
    print(f"[build_release] OK -> {final_exe} ({len(files)} archivos empaquetados)")
    return final_exe


def main() -> int:
    ap = argparse.ArgumentParser(description="Empaquetador Release Windows x64 para EVOL Engine")
    ap.add_argument("--name", default="EVOL_Engine", help="Nombre del ejecutable final")
    ap.add_argument("--out", default="dist", help="Carpeta destino de salida")
    ap.add_argument("--include-onnx", action="store_true", help="Incluir DLLs de ONNX Runtime")
    ap.add_argument("--dry-run", action="store_true", help="Simular sin escribir archivos")
    args = ap.parse_args()

    out_path = Path(args.out)
    if not out_path.is_absolute():
        out_path = ROOT / out_path
    build_release(args.name, out_path, include_onnx=args.include_onnx, dry_run=args.dry_run)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
