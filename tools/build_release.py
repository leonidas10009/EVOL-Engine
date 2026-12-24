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
import ctypes
import shutil
import struct
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOVE_DIR = ROOT / "tools" / "love-11.5" / "love-11.5-win64"

EXCLUDE_DIRS = {
    ".git", ".github", ".agents", ".venv-mcp", ".vscode", "dist", "docs",
    "tests", "tools", "sdk", "scripts_cs", "scripts", "appdata", "__pycache__",
    "check_artifacts", "LOVE", "love-main", "runtime", "lua",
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


def embed_windows_icon(exe_path: Path, png_path: Path) -> bool:
    """Reemplaza el icono PE de love.exe por el PNG oficial de EVOL Engine (256x256) antes de fusionar el .love."""
    if sys.platform != "win32" or not png_path.is_file():
        return False

    png_bytes = png_path.read_bytes()
    if len(png_bytes) < 24 or png_bytes[:8] != b"\x89PNG\r\n\x1a\n":
        return False
    w, h = struct.unpack(">II", png_bytes[16:24])
    bw = 0 if w >= 256 else w
    bh = 0 if h >= 256 else h

    k32 = ctypes.windll.kernel32
    k32.LoadLibraryExW.restype = ctypes.c_void_p
    k32.LoadLibraryExW.argtypes = [ctypes.c_wchar_p, ctypes.c_void_p, ctypes.c_uint32]
    k32.EnumResourceNamesW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
    k32.EnumResourceLanguagesW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
    k32.FreeLibrary.argtypes = [ctypes.c_void_p]
    k32.BeginUpdateResourceW.restype = ctypes.c_void_p
    k32.BeginUpdateResourceW.argtypes = [ctypes.c_wchar_p, ctypes.c_bool]
    k32.UpdateResourceW.restype = ctypes.c_bool
    k32.UpdateResourceW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint16, ctypes.c_void_p, ctypes.c_uint32]
    k32.EndUpdateResourceW.restype = ctypes.c_bool
    k32.EndUpdateResourceW.argtypes = [ctypes.c_void_p, ctypes.c_bool]

    RT_ICON = 3
    RT_GROUP_ICON = 14
    LOAD_LIBRARY_AS_DATAFILE = 0x00000002

    # 1. Enumerar los iconos y lenguajes existentes en el ejecutable base
    existing: list[tuple[int, int | str, int]] = []
    hmod = k32.LoadLibraryExW(str(exe_path.resolve()), None, LOAD_LIBRARY_AS_DATAFILE)
    if hmod:
        NAME_CB = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
        LANG_CB = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint16, ctypes.c_void_p)
        for rtype in (RT_GROUP_ICON, RT_ICON):
            names: list[int | str] = []
            def _on_name(_m, _t, n, _l):
                names.append(n if n < 65536 else ctypes.wstring_at(n))
                return True
            k32.EnumResourceNamesW(hmod, ctypes.c_void_p(rtype), NAME_CB(_on_name), 0)
            for nm in names:
                langs: list[int] = []
                def _on_lang(_m, _t, _n, lang, _l):
                    langs.append(int(lang))
                    return True
                nm_arg = ctypes.c_void_p(nm) if isinstance(nm, int) else ctypes.c_wchar_p(nm)
                k32.EnumResourceLanguagesW(hmod, ctypes.c_void_p(rtype), nm_arg, LANG_CB(_on_lang), 0)
                for lang in (langs or [1033]):
                    existing.append((rtype, nm, lang))
        k32.FreeLibrary(hmod)

    # 2. Actualizar recursos PE: limpiar iconos de LÖVE e incrustar el icono EVOL
    hupd = k32.BeginUpdateResourceW(str(exe_path.resolve()), False)
    if not hupd:
        return False

    lang_id = 1033
    for rtype, nm, lang in existing:
        if rtype == RT_GROUP_ICON and nm == 1:
            lang_id = lang
        nm_arg = ctypes.c_void_p(nm) if isinstance(nm, int) else ctypes.c_wchar_p(nm)
        k32.UpdateResourceW(hupd, ctypes.c_void_p(rtype), nm_arg, lang, None, 0)

    # RT_ICON #1 = PNG 256x256
    icon_buf = ctypes.create_string_buffer(png_bytes, len(png_bytes))
    ok1 = k32.UpdateResourceW(hupd, ctypes.c_void_p(RT_ICON), ctypes.c_void_p(1), lang_id, icon_buf, len(png_bytes))

    # RT_GROUP_ICON #1 = GRPICONDIR (6 bytes) + 1 GRPICONDIRENTRY (14 bytes)
    grp_bytes = struct.pack("<HHH", 0, 1, 1) + struct.pack("<BBBBHHIH", bw, bh, 0, 0, 1, 32, len(png_bytes), 1)
    grp_buf = ctypes.create_string_buffer(grp_bytes, len(grp_bytes))
    ok2 = k32.UpdateResourceW(hupd, ctypes.c_void_p(RT_GROUP_ICON), ctypes.c_void_p(1), lang_id, grp_buf, len(grp_bytes))

    ok_end = k32.EndUpdateResourceW(hupd, not (ok1 and ok2))
    return bool(ok1 and ok2 and ok_end)


def build_release(name: str, out_root: Path, include_onnx: bool = False, dry_run: bool = False, boot_studio: bool = False) -> Path:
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
        if boot_studio:
            zf.writestr("evol_boot_defaults.lua", 'return { "--ruins", "--studio" }\n')

    try:
        # 1. Copiar love.exe e incrustar el icono oficial de EVOL Engine ANTES de fusionar el .love
        shutil.copy2(love_exe, final_exe)
        icon_png = ROOT / "assets" / "branding" / "evol-engine-icon.png"
        icon_ok = embed_windows_icon(final_exe, icon_png)

        # 2. Fusión binaria oficial love.exe (con icono EVOL) + juego.love -> juego.exe
        with open(final_exe, "ab") as out_f:
            out_f.write(love_pkg.read_bytes())
    finally:
        if love_pkg.exists():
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
    print(f"[build_release] OK -> {final_exe} ({len(files)} archivos empaquetados, icono EVOL: {'SI' if icon_ok else 'NO'})")
    return final_exe


def main() -> int:
    ap = argparse.ArgumentParser(description="Empaquetador Release Windows x64 para EVOL Engine")
    ap.add_argument("--name", default="EVOL_Engine", help="Nombre del ejecutable final")
    ap.add_argument("--out", default="dist", help="Carpeta destino de salida")
    ap.add_argument("--include-onnx", action="store_true", help="Incluir DLLs de ONNX Runtime")
    ap.add_argument("--studio", action="store_true", help="Arrancar directamente en EVOL Studio (--ruins --studio) al abrir sin argumentos")
    ap.add_argument("--dry-run", action="store_true", help="Simular sin escribir archivos")
    args = ap.parse_args()

    out_path = Path(args.out)
    if not out_path.is_absolute():
        out_path = ROOT / out_path
    build_release(args.name, out_path, include_onnx=args.include_onnx, dry_run=args.dry_run, boot_studio=args.studio)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
