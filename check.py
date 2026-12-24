#!/usr/bin/env python3
"""Comprobación reproducible de EVOL Engine: perfiles y compatibilidades de vistas 2D.

Uso:
    python check.py                 # todo (incluye estado de Git y sincronía con el remoto)
    python check.py --offline       # igual, pero no consulta el remoto con git ls-remote
    python check.py --skip-git      # omite las comprobaciones de Git
    python check.py --love=RUTA     # usa otro lovec.exe

Solo usa la biblioteca estándar de Python 3.10+. Las capturas PNG se validan
descomprimiendo sus chunks IDAT y reconstruyendo los píxeles (filtros PNG).
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import math
import re
import struct
import subprocess
import sys
import time
import traceback
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEFAULT_LOVE = ROOT / "tools" / "love-11.5" / "love-11.5-win64" / "lovec.exe"
ARTIFACTS = ROOT / "check_artifacts"

PROFILE_IDS = ["top", "side", "topdown", "aerial", "isometric", "dimetric45", "oblique"]
MOVEMENT_IDS = ["4way", "8way", "diagonal45", "free", "platformer", "beatEmUp", "aerial"]
EXPECTED_COUNTS = {"views": 7, "movements": 7, "families": 2, "gameTypes": 13, "systems": 13}
EXPECTED_TESTS = 129
EXPECTED_PROFILE_TESTS = 11
REPO_URL = "https://github.com/leonidas10009/EVOL-Engine"
ARTICLE_URL = "https://zaragozamakerspace.com/leccion/python-games-vistas-2d/"
CAPTURE_SIZE = (1280, 720)

# Matriz del artículo: Top-Down admite todos los movimientos de las vistas planas
# (incluido platformer de Side-Scroller), diagonales a 45°, beat 'em up y capa aérea.
EXPECTED_MOVEMENTS = {
    "top": {"4way", "8way", "diagonal45", "free"},
    "side": {"platformer"},
    "topdown": set(MOVEMENT_IDS),
    "aerial": set(MOVEMENT_IDS),
    "isometric": {"4way", "8way", "diagonal45", "free", "beatEmUp"},
    "dimetric45": {"4way", "8way", "diagonal45", "free", "beatEmUp"},
    "oblique": {"4way", "8way", "diagonal45", "free", "beatEmUp"},
}

EXPECTED_SYSTEMS = {
    "renderer": set(PROFILE_IDS),
    "animation": set(PROFILE_IDS),
    "physics": set(PROFILE_IDS),
    "vfx": set(PROFILE_IDS),
    "audio": set(PROFILE_IDS),
    "environment": {"top", "side", "topdown", "aerial"},
    "weather": {"side"},
    "topdown_weather": {"top", "topdown", "aerial"},
    "reactive_mist": {"side", "topdown", "aerial"},
    "topdown_depth": {"topdown", "aerial"},
    "sprite_collider": {"top", "side", "topdown", "aerial"},
    "deferred_lighting": {"topdown", "aerial"},
    "scene_editor": {"side"},
}

SUMMARY_RE = re.compile(r"=+\s*Resultado:\s*(\d+)\s+correctas,\s*(\d+)\s+fallidas(?:,\s*~?([\d.]+)\s*ms)?\s*=+")

LOVE = DEFAULT_LOVE


# === Utilidades generales ===

class Report:
    def __init__(self) -> None:
        self.rows: list[dict] = []

    def add(self, name: str, ok: bool, detail: str = "") -> bool:
        ok = bool(ok)
        self.rows.append({"name": name, "ok": ok, "detail": detail})
        line = f"[{'PASS' if ok else 'FAIL'}] {name}"
        if detail:
            line += f" — {detail}"
        print(line, flush=True)
        return ok

    def skip(self, name: str, detail: str = "") -> None:
        self.rows.append({"name": name, "ok": None, "detail": detail})
        line = f"[SKIP] {name}"
        if detail:
            line += f" — {detail}"
        print(line, flush=True)

    def failed(self) -> list[dict]:
        return [row for row in self.rows if row["ok"] is False]


def run_process(cmd: list[str], timeout: float, cwd: Path = ROOT) -> dict:
    start = time.perf_counter()
    try:
        done = subprocess.run(
            cmd, cwd=str(cwd), capture_output=True, text=True,
            encoding="utf-8", errors="replace", timeout=timeout,
        )
        return {
            "rc": done.returncode, "out": done.stdout or "", "err": done.stderr or "",
            "seconds": time.perf_counter() - start, "timedOut": False,
        }
    except subprocess.TimeoutExpired as exc:
        out = exc.stdout or ""
        err = exc.stderr or ""
        if isinstance(out, bytes):
            out = out.decode("utf-8", "replace")
        if isinstance(err, bytes):
            err = err.decode("utf-8", "replace")
        return {"rc": -999, "out": out, "err": err, "seconds": time.perf_counter() - start, "timedOut": True}
    except OSError as exc:
        return {"rc": -998, "out": "", "err": str(exc), "seconds": 0.0, "timedOut": False}


def run_love(args: list[str], timeout: float = 120) -> dict:
    if not LOVE.exists():
        return {"rc": -997, "out": "", "err": f"No existe lovec.exe en {LOVE}", "seconds": 0.0, "timedOut": False}
    return run_process([str(LOVE), "."] + args, timeout)


def parse_summary(text: str) -> tuple[int, int] | None:
    match = SUMMARY_RE.search(text)
    return (int(match[1]), int(match[2])) if match else None


def read_text(relative: str) -> str:
    path = ROOT / relative
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8-sig", errors="replace")


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def group(report: Report, name: str, func) -> None:
    try:
        ok, detail = func()
    except Exception as exc:  # noqa: BLE001 - se informa como fallo con traza
        traceback.print_exc()
        ok, detail = False, f"excepción {type(exc).__name__}: {exc}"
    report.add(name, ok, detail)


# === Validación PNG con biblioteca estándar ===

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
PNG_BPP = {0: 1, 2: 3, 4: 2, 6: 4}


def inspect_png(path: Path, decode: bool = True) -> dict:
    data = path.read_bytes()
    if not data.startswith(PNG_SIGNATURE):
        raise ValueError("firma PNG inválida")
    pos = 8
    ihdr = None
    idat = bytearray()
    chunks: list[bytes] = []
    seen_iend = False
    while pos < len(data):
        if pos + 8 > len(data):
            raise ValueError("cabecera de chunk truncada")
        length, ctype = struct.unpack(">I4s", data[pos:pos + 8])
        end = pos + 12 + length
        if end > len(data):
            raise ValueError(f"chunk {ctype!r} truncado")
        payload = data[pos + 8:pos + 8 + length]
        crc, = struct.unpack(">I", data[pos + 8 + length:end])
        if zlib.crc32(ctype + payload) & 0xFFFFFFFF != crc:
            raise ValueError(f"CRC inválido en {ctype.decode('latin1')}")
        chunks.append(ctype)
        if ctype == b"IHDR":
            if length != 13:
                raise ValueError("IHDR con longitud inesperada")
            ihdr = struct.unpack(">IIBBBBB", payload)
        elif ctype == b"IDAT":
            idat.extend(payload)
        elif ctype == b"IEND":
            seen_iend = True
            break
        pos = end
    if ihdr is None or not seen_iend:
        raise ValueError("faltan IHDR o IEND")
    width, height, depth, color, compression, filter_method, interlace = ihdr
    if compression != 0 or filter_method != 0:
        raise ValueError("compresión o filtro PNG no estándar")
    if interlace != 0:
        raise ValueError("PNG entrelazado no soportado")
    if depth != 8:
        raise ValueError(f"profundidad {depth} distinta de 8 bits")
    bpp = PNG_BPP.get(color)
    if bpp is None:
        raise ValueError(f"tipo de color PNG no soportado: {color}")
    result = {
        "width": width, "height": height, "color": color, "bpp": bpp,
        "bytes": len(data), "chunks": len(chunks), "sha256": hashlib.sha256(data).hexdigest(),
    }
    if not decode:
        return result
    raw = zlib.decompress(bytes(idat))
    stride = width * bpp
    if len(raw) != height * (stride + 1):
        raise ValueError(f"IDAT descomprimido con {len(raw)} bytes; se esperaban {height * (stride + 1)}")
    pixels = bytearray(height * stride)
    prev = bytearray(stride)
    pointer = 0
    for y in range(height):
        ftype = raw[pointer]
        pointer += 1
        row = bytearray(raw[pointer:pointer + stride])
        pointer += stride
        if ftype == 0:
            pass
        elif ftype == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 255
        elif ftype == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 255
        elif ftype == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 255
        elif ftype == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                up_left = prev[i - bpp] if i >= bpp else 0
                pa = abs(up - up_left)
                pb = abs(left - up_left)
                pc = abs(left + up - 2 * up_left)
                if pa <= pb and pa <= pc:
                    pred = left
                elif pb <= pc:
                    pred = up
                else:
                    pred = up_left
                row[i] = (row[i] + pred) & 255
        else:
            raise ValueError(f"filtro PNG desconocido: {ftype}")
        pixels[y * stride:(y + 1) * stride] = row
        prev = row
    result["pixels"] = pixels
    return result


def pixel_stats(png: dict, step: int = 4) -> dict:
    width, height, bpp, pixels = png["width"], png["height"], png["bpp"], png["pixels"]
    counts: dict[int, int] = {}
    total = 0
    lum_sum = 0.0
    lum_sq = 0.0
    for y in range(0, height, step):
        base = y * width * bpp
        for x in range(0, width, step):
            offset = base + x * bpp
            if bpp >= 3:
                r, g, b = pixels[offset], pixels[offset + 1], pixels[offset + 2]
            else:
                r = g = b = pixels[offset]
            key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
            counts[key] = counts.get(key, 0) + 1
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            lum_sum += lum
            lum_sq += lum * lum
            total += 1
    mean = lum_sum / total
    variance = max(0.0, lum_sq / total - mean * mean)
    return {
        "samples": total, "colors": len(counts), "meanLum": round(mean, 1),
        "stdLum": round(math.sqrt(variance), 1),
        "topShare": round(max(counts.values()) / total, 3),
    }


def validate_capture(path: Path, expect_size: tuple[int, int] | None = CAPTURE_SIZE,
                     min_colors: int = 64, min_std: float = 6.0, max_top: float = 0.90) -> tuple[dict, list[str]]:
    problems: list[str] = []
    if not path.exists():
        return {}, [f"no existe {path.name}"]
    png = inspect_png(path, decode=True)
    if expect_size and (png["width"], png["height"]) != expect_size:
        problems.append(f"tamaño {png['width']}×{png['height']} (se esperaba {expect_size[0]}×{expect_size[1]})")
    if png["bytes"] < 15000:
        problems.append(f"archivo demasiado pequeño ({png['bytes']} bytes)")
    stats = pixel_stats(png)
    png.update(stats)
    if stats["colors"] < min_colors:
        problems.append(f"solo {stats['colors']} colores cuantizados (mínimo {min_colors})")
    if stats["stdLum"] < min_std:
        problems.append(f"imagen casi uniforme (desviación de luminancia {stats['stdLum']})")
    if stats["topShare"] > max_top:
        problems.append(f"un color ocupa el {stats['topShare'] * 100:.1f} % (máximo {max_top * 100:.0f} %)")
    return png, problems


# === Comprobaciones ===

def check_files() -> tuple[bool, str]:
    required = [
        "conf.lua", "main.lua", "check.py", "PLAN.md", "PROGRESS.md", "README.md",
        "project_documentation.md", "development_plan.md",
        "src/engine/view_profiles.lua", "src/demo/view_lab.lua", "src/util/cli.lua", "tests/run.lua",
        "tools/lumen_mcp/integration_catalog.py", "tools/lumen_mcp/server.py",
        "docs/ViewProfiles.md", "docs/ViewProfilesCatalog.md", "docs/Reusable2D.md", "docs/MCP.md",
        "docs/Integracion_MotorGfx.md",
    ]
    required += [f"docs/capturas/perfil_{pid}.png" for pid in PROFILE_IDS]
    missing = [rel for rel in required if not (ROOT / rel).is_file()]
    if missing:
        return False, "faltan: " + ", ".join(missing)
    sizes = {
        "view_profiles.lua": len((ROOT / "src/engine/view_profiles.lua").read_text(encoding="utf-8").splitlines()),
        "view_lab.lua": len((ROOT / "src/demo/view_lab.lua").read_text(encoding="utf-8").splitlines()),
    }
    return True, f"{len(required)} archivos presentes; view_profiles.lua {sizes['view_profiles.lua']} líneas, view_lab.lua {sizes['view_lab.lua']} líneas"


def check_suite() -> tuple[bool, str]:
    result = run_love(["--test"], timeout=180)
    (ARTIFACTS / "check_suite.txt").write_text(result["out"] + "\n--- STDERR ---\n" + result["err"], encoding="utf-8", newline="\n")
    summary = parse_summary(result["out"])
    problems: list[str] = []
    if result["timedOut"]:
        problems.append("tiempo agotado")
    if result["rc"] != 0:
        problems.append(f"código de salida {result['rc']}")
    if summary is None:
        problems.append("no se encontró la línea == Resultado: ... ==")
    elif summary != (EXPECTED_TESTS, 0):
        problems.append(f"resultado {summary[0]} correctas / {summary[1]} fallidas (se esperaba {EXPECTED_TESTS}/0)")
    ok_lines = len(re.findall(r"^\s*\[OK\]", result["out"], re.M))
    fail_lines = len(re.findall(r"^\s*\[FALLO\]", result["out"], re.M))
    if ok_lines != EXPECTED_TESTS:
        problems.append(f"{ok_lines} líneas [OK] (se esperaban {EXPECTED_TESTS})")
    if fail_lines:
        problems.append(f"{fail_lines} líneas [FALLO]")
    if problems:
        return False, "; ".join(problems)
    return True, f"{summary[0]} correctas, {summary[1]} fallidas, {result['seconds']:.1f} s"


def check_profile_filter() -> tuple[bool, str]:
    result = run_love(["--test", "--test-filter=View profiles:"], timeout=120)
    (ARTIFACTS / "check_view_profiles.txt").write_text(result["out"] + "\n--- STDERR ---\n" + result["err"], encoding="utf-8", newline="\n")
    summary = parse_summary(result["out"])
    names = re.findall(r"^\s*\[OK\]\s+(View profiles:.*)$", result["out"], re.M)
    problems: list[str] = []
    if result["timedOut"] or result["rc"] != 0:
        problems.append(f"código de salida {result['rc']}" + (" (tiempo agotado)" if result["timedOut"] else ""))
    if summary != (EXPECTED_PROFILE_TESTS, 0):
        problems.append(f"resumen {summary} (se esperaba ({EXPECTED_PROFILE_TESTS}, 0))")
    if len(names) != EXPECTED_PROFILE_TESTS:
        problems.append(f"{len(names)} pruebas [OK] con prefijo 'View profiles:' (se esperaban {EXPECTED_PROFILE_TESTS})")
    if problems:
        return False, "; ".join(problems)
    return True, f"{len(names)} pruebas con prefijo 'View profiles:' en verde"


def fetch_catalog_json() -> dict:
    result = run_love(["--profiles=json"], timeout=60)
    if result["rc"] != 0:
        raise RuntimeError(f"--profiles=json salió con {result['rc']}: {(result['out'] + result['err']).strip()[:200]}")
    (ARTIFACTS / "check_profiles.json").write_text(result["out"], encoding="utf-8", newline="\n")
    return json.loads(result["out"])


def check_catalog_json() -> tuple[bool, str]:
    data = fetch_catalog_json()
    problems: list[str] = []

    def require(condition: bool, message: str) -> None:
        if not condition:
            problems.append(message)

    require(data.get("counts") == EXPECTED_COUNTS, f"counts={data.get('counts')}")
    views = data.get("views", [])
    movements = data.get("movements", [])
    games = data.get("gameTypes", [])
    systems = data.get("systems", [])
    require([v.get("id") for v in views] == PROFILE_IDS, "ids/orden de vistas inesperado")
    require([m.get("id") for m in movements] == MOVEMENT_IDS, "ids/orden de movimientos inesperado")
    require(len(games) == 13, f"{len(games)} tipos de juego")
    require(len(systems) == 13, f"{len(systems)} sistemas")

    compat = data.get("compatibility", {})
    require(set(compat.keys()) == set(PROFILE_IDS), "claves de compatibility inesperadas")
    for pid in PROFILE_IDS:
        actual = {mid for mid, ok in compat.get(pid, {}).items() if ok}
        require(actual == EXPECTED_MOVEMENTS[pid], f"compatibilidad {pid}: {sorted(actual)}")
        view = next((v for v in views if v.get("id") == pid), {})
        require(set(view.get("movements", [])) == EXPECTED_MOVEMENTS[pid], f"movements de {pid} no coincide con la matriz")
        require(view.get("defaultMovement") in EXPECTED_MOVEMENTS[pid], f"defaultMovement inválido en {pid}")

    # Reglas del artículo.
    require(set(EXPECTED_MOVEMENTS["side"]) <= EXPECTED_MOVEMENTS["topdown"], "Top-Down debe admitir los movimientos de Side-Scroller")
    require(set(EXPECTED_MOVEMENTS["top"]) <= EXPECTED_MOVEMENTS["topdown"], "Top-Down debe admitir los movimientos de Top")
    aerial = next((v for v in views if v.get("id") == "aerial"), {})
    topdown = next((v for v in views if v.get("id") == "topdown"), {})
    require(aerial.get("axes") == topdown.get("axes"), "Aérea debe compartir la proyección de Top-Down")
    require(set(topdown.get("movements", [])) == set(aerial.get("movements", [])), "Aérea y Top-Down comparten movimientos")
    for pid in ("isometric", "dimetric45", "oblique"):
        view = next((v for v in views if v.get("id") == pid), {})
        require(view.get("family") == "axonometrica", f"{pid} debe ser axonométrica")
        require(view.get("features", {}).get("frontPlaneFlat") is (pid == "oblique"), f"frontPlaneFlat incorrecto en {pid}")
        require(view.get("features", {}).get("wallCutaway") is True, f"{pid} requiere recorte de muros")
    require(topdown.get("features", {}).get("aerialShadows") is True, "Top-Down debe proyectar sombras aéreas")
    require(next((v for v in views if v.get("id") == "side"), {}).get("features", {}).get("parallax") is True, "Side-Scroller requiere parallax")
    for pid in ("top", "topdown", "aerial", "isometric", "dimetric45", "oblique"):
        view = next((v for v in views if v.get("id") == pid), {})
        require(view.get("features", {}).get("parallax") is False, f"parallax no debe estar activo en {pid}")
    require(next((v for v in views if v.get("id") == "top"), {}).get("features", {}).get("groundPlaneFlat") is True, "Top debe tener suelo 1:1")
    require(next((v for v in views if v.get("id") == "side"), {}).get("features", {}).get("frontPlaneFlat") is True, "Side debe tener frente 1:1")

    # Tipos de juego: vista primaria, alternativas y movimientos coherentes; cada perfil es primario de alguno.
    primary_views: set[str] = set()
    for game in games:
        gid = game.get("id", "?")
        profiles = game.get("profiles", [])
        primary = game.get("primary")
        primary_views.add(primary)
        require(primary in profiles and primary in PROFILE_IDS, f"tipo {gid}: primary inválido")
        require(profiles == [primary] + list(game.get("alternatives", [])), f"tipo {gid}: profiles no coincide con primary+alternatives")
        require(set(game.get("movements", [])) <= set(MOVEMENT_IDS) and bool(game.get("movements")), f"tipo {gid}: movimientos inválidos")
        for pid in profiles:
            require(pid in PROFILE_IDS, f"tipo {gid}: perfil desconocido {pid}")
            for mid in game.get("movements", []):
                require(compat.get(pid, {}).get(mid) is True, f"tipo {gid}: {pid} no admite {mid}")
    require(primary_views == set(PROFILE_IDS), f"perfiles sin tipo de juego primario: {sorted(set(PROFILE_IDS) - primary_views)}")

    # Sistemas del motor.
    for sys_entry in systems:
        sid = sys_entry.get("id")
        expected = EXPECTED_SYSTEMS.get(sid)
        require(expected is not None, f"sistema inesperado: {sid}")
        if expected is not None:
            require(set(sys_entry.get("views", [])) == expected, f"sistema {sid}: vistas {sys_entry.get('views')}")

    if problems:
        return False, "; ".join(problems[:8])
    cells = sum(1 for p in PROFILE_IDS for m in MOVEMENT_IDS if compat[p][m])
    return True, f"7 vistas, 7 movimientos, 13 tipos, 13 sistemas; {cells} celdas compatibles"


def check_catalog_md() -> tuple[bool, str]:
    result = run_love(["--profiles=md"], timeout=60)
    problems: list[str] = []
    if result["rc"] != 0:
        problems.append(f"--profiles=md salió con {result['rc']}")
    markdown = result["out"]
    (ARTIFACTS / "check_profiles.md").write_text(markdown, encoding="utf-8", newline="\n")
    headings = [
        "# Perfiles de vista 2D", "## Perfiles de vista", "## Movimientos",
        "## Matriz de compatibilidad vista ↔ movimiento", "## Tipos de juego",
        "## Características por vista", "## Reutilización de sprites entre vistas",
        "## Sistemas del motor compatibles",
    ]
    for heading in headings:
        if heading not in markdown:
            problems.append(f"falta sección '{heading}'")
    for pid in PROFILE_IDS:
        if f"| `{pid}` |" not in markdown:
            problems.append(f"falta fila de {pid}")
    if markdown.count("\n| `4way` |") < 1:
        problems.append("falta la fila 4way")
    default_md = run_love(["--profiles"], timeout=60)
    alias_md = run_love(["--profiles=markdown"], timeout=60)
    if default_md["rc"] != 0 or default_md["out"] != markdown:
        problems.append("--profiles sin valor no coincide con --profiles=md")
    if alias_md["rc"] != 0 or alias_md["out"] != markdown:
        problems.append("--profiles=markdown no coincide con --profiles=md")
    doc_path = ROOT / "docs" / "ViewProfilesCatalog.md"
    if not doc_path.exists():
        problems.append("no existe docs/ViewProfilesCatalog.md")
    else:
        doc_text = doc_path.read_text(encoding="utf-8-sig")
        if doc_text != markdown:
            problems.append("docs/ViewProfilesCatalog.md no está sincronizado con --profiles=md (regenéralo)")
    if problems:
        return False, "; ".join(problems)
    return True, f"{len(markdown.encode('utf-8'))} bytes, {len(headings)} secciones; docs/ViewProfilesCatalog.md sincronizado"


def check_cli() -> tuple[bool, str]:
    problems: list[str] = []

    def case(name: str, args: list[str], expected_rc: int, needle: str) -> None:
        result = run_love(args, timeout=40)
        haystack = result["out"] + "\n" + result["err"]
        if result["timedOut"]:
            problems.append(f"{name}: tiempo agotado")
        elif result["rc"] != expected_rc:
            problems.append(f"{name}: código {result['rc']} (se esperaba {expected_rc})")
        elif needle not in haystack:
            problems.append(f"{name}: falta el texto {needle!r}")

    help_result = run_love(["--help"], timeout=30)
    help_text = help_result["out"]
    for flag in ("--profile=PERFIL", "--profile-movement=MOV", "--profiles[=md|json]"):
        if help_result["rc"] != 0 or flag not in help_text:
            problems.append(f"--help no documenta {flag}")

    case("catálogo con formato inválido", ["--profiles=yaml"], 2, "Formato de catálogo inválido: yaml")
    case("perfil desconocido", ["--profile=inexistente"], 2, "Perfil de vista desconocido: inexistente")
    case("movimiento desconocido", ["--profile=top", "--profile-movement=teletransporte"], 2, "Movimiento de perfil desconocido")
    case("movimiento sin perfil", ["--profile-movement=8way"], 2, "--profile-movement requiere --profile")
    case("movimiento incompatible", ["--profile=top", "--profile-movement=aerial"], 2, "El perfil top no admite el movimiento aerial")
    case("lateral con aerial", ["--profile=side", "--profile-movement=aerial"], 2, "El perfil side no admite el movimiento aerial")
    case("perfil con test", ["--profile=top", "--test"], 2, "--profile requiere un modo independiente")
    case("perfil con benchmark", ["--profile=top", "--benchmark"], 2, "--profile requiere un modo independiente")
    case("perfil con catálogo", ["--profile=top", "--profiles=json"], 2, "--profiles requiere un modo independiente")
    case("catálogo con test", ["--profiles", "--test"], 2, "--profiles requiere un modo independiente")
    case("catálogo con captura", ["--profiles=json", "--screenshot=x.png"], 2, "--profiles requiere un modo independiente")
    case("catálogo con movimiento sin perfil", ["--profiles=json", "--profile-movement=8way"], 2, "--profile-movement requiere --profile")
    case("sin signo igual en --profile", ["--profile"], 2, "Perfil de vista desconocido")
    case("sin signo igual en --profile-movement", ["--profile-movement"], 2, "Movimiento de perfil desconocido")
    if problems:
        return False, "; ".join(problems[:8])
    return True, "ayuda, 3 errores de formato/valor y 11 conflictos comprobados (códigos 0/2)"


def check_doc_captures() -> tuple[bool, str]:
    problems: list[str] = []
    hashes: dict[str, str] = {}
    details: list[str] = []
    for pid in PROFILE_IDS:
        path = ROOT / "docs" / "capturas" / f"perfil_{pid}.png"
        try:
            png, issues = validate_capture(path)
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{pid}: {exc}")
            continue
        if issues:
            problems.append(f"{pid}: " + ", ".join(issues))
        else:
            hashes[pid] = png["sha256"]
            details.append(f"{pid} {png['colors']} colores")
    if len(set(hashes.values())) != len(hashes):
        problems.append("hay capturas duplicadas entre perfiles")
    contact = ROOT / "docs" / "capturas" / "perfiles_contacto.png"
    try:
        sheet = inspect_png(contact, decode=False)
        if (sheet["width"], sheet["height"]) != (2600, 744):
            problems.append(f"hoja de contacto {sheet['width']}×{sheet['height']} (se esperaba 2600×744)")
    except Exception as exc:  # noqa: BLE001
        problems.append(f"hoja de contacto: {exc}")
    if problems:
        return False, "; ".join(problems[:8])
    return True, f"7 PNG 1280×720 válidos y distintos ({details[0]}, {details[-1]}); hoja de contacto 2600×744"


def check_fresh_captures() -> tuple[bool, str]:
    problems: list[str] = []
    details: list[str] = []
    hud0 = ARTIFACTS / "check_topdown_hud0.png"
    hud1 = ARTIFACTS / "check_topdown_hud1.png"
    aerea = ARTIFACTS / "check_aerea_movil.png"
    cases = [
        ("topdown --hud=0", ["--profile=topdown", f"--screenshot={hud0.relative_to(ROOT).as_posix()}", "--frames=3", "--hud=0"], hud0),
        ("topdown --hud=1", ["--profile=topdown", f"--screenshot={hud1.relative_to(ROOT).as_posix()}", "--frames=3", "--hud=1"], hud1),
        ("alias aérea + movimiento aerial", ["--profile=aerea", "--profile-movement=aerial", f"--screenshot={aerea.relative_to(ROOT).as_posix()}", "--frames=3", "--hud=0"], aerea),
    ]
    digests: dict[str, str] = {}
    for name, args, path in cases:
        if path.exists():
            path.unlink()
        result = run_love(args, timeout=45)
        haystack = result["out"] + "\n" + result["err"]
        if result["timedOut"]:
            problems.append(f"{name}: tiempo agotado")
            continue
        if result["rc"] != 0:
            problems.append(f"{name}: código {result['rc']} ({haystack.strip()[:160]})")
            continue
        if "CAPTURA_OK" not in haystack:
            problems.append(f"{name}: no imprime CAPTURA_OK")
        try:
            png, issues = validate_capture(path)
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{name}: {exc}")
            continue
        if issues:
            problems.append(f"{name}: " + ", ".join(issues))
            continue
        digests[name] = png["sha256"]
        details.append(f"{name} → {png['colors']} colores")
    if len(digests) == 3:
        if digests["topdown --hud=0"] == digests["topdown --hud=1"]:
            problems.append("el conmutador --hud no cambia la captura")
        if digests["topdown --hud=0"] == digests["alias aérea + movimiento aerial"]:
            problems.append("el perfil aerial produce la misma imagen que topdown")
    if problems:
        return False, "; ".join(problems[:8])
    return True, "; ".join(details)


def check_docs() -> tuple[bool, str]:
    problems: list[str] = []
    expectations = {
        "README.md": [REPO_URL, "docs/ViewProfiles.md", "79", "View profiles:", "docs/capturas/perfiles_contacto.png"],
        "docs/ViewProfiles.md": [
            REPO_URL, ARTICLE_URL, "src/engine/view_profiles.lua", "src/demo/view_lab.lua",
            "--profile=PERFIL", "--profiles=md", "--profiles=json", "check.py", "79",
            "View profiles:", "Aérea", "Isométrica", "Dimétrica 45°", "Oblicua",
        ],
        "project_documentation.md": ["79", "view_profiles.lua", "ViewProfiles.md", REPO_URL],
        "development_plan.md": ["79", "ViewProfiles.md", "view_profiles.lua"],
        "docs/Reusable2D.md": ["ViewProfiles.md", "view_profiles.lua"],
        "docs/Integracion_MotorGfx.md": [
            "motor_gfx", "src/engine/postfx.lua", "Deferred.makeLUT", "frame.distortion", "docs/PostProcessing.md",
        ],
        "docs/MCP.md": ["view_profiles", "View profiles:"],
        "docs/ViewProfilesCatalog.md": ["# Perfiles de vista 2D", "## Perfiles de vista", "## Matriz de compatibilidad"],
        "PLAN.md": ["- [x] 8."],
        "PROGRESS.md": ["## Cierre", "check.py"],
    }
    for relative, needles in expectations.items():
        text = read_text(relative)
        if not text:
            problems.append(f"falta o está vacío {relative}")
            continue
        for needle in needles:
            if needle not in text:
                problems.append(f"{relative}: falta {needle!r}")

    view_doc = read_text("docs/ViewProfiles.md")
    for pid in PROFILE_IDS:
        if f"perfil_{pid}.png" not in view_doc:
            problems.append(f"docs/ViewProfiles.md no referencia perfil_{pid}.png")
    links = re.findall(r"\]\(([^)]+)\)", view_doc)
    broken: list[str] = []
    for target in links:
        if target.startswith(("http://", "https://", "#", "mailto:")):
            continue
        clean = target.split("#", 1)[0]
        if not clean or not clean.lower().endswith((".md", ".png", ".lua", ".py")):
            continue
        if not (ROOT / "docs" / clean).exists():
            broken.append(target)
    if broken:
        problems.append("enlaces rotos en docs/ViewProfiles.md: " + ", ".join(broken[:6]))

    plan_text = read_text("PLAN.md")
    if re.search(r"^\s*-\s*\[ \]", plan_text, re.M):
        problems.append("PLAN.md conserva pasos sin marcar")
    marked = len(re.findall(r"^\s*-\s*\[[xX]\]", plan_text, re.M))
    if marked < 9:
        problems.append(f"PLAN.md solo tiene {marked} pasos marcados (se esperan 9)")

    progress = read_text("PROGRESS.md")
    if "PASS" not in progress:
        problems.append("PROGRESS.md no registra el resultado PASS de check.py")
    if problems:
        return False, "; ".join(problems[:8])
    return True, f"{len(expectations)} documentos coherentes; {len(links)} enlaces revisados; PLAN.md con {marked} pasos marcados"


def check_mcp_catalog() -> tuple[bool, str]:
    problems: list[str] = []
    catalog_path = ROOT / "tools" / "lumen_mcp" / "integration_catalog.py"
    spec = importlib.util.spec_from_file_location("evol_integration_catalog", catalog_path)
    if spec is None or spec.loader is None:
        return False, "no se pudo cargar integration_catalog.py"
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    catalog = getattr(module, "CATALOG", {})
    entry = catalog.get("view_profiles")
    if not isinstance(entry, dict):
        problems.append("CATALOG no contiene view_profiles")
    else:
        if entry.get("module") != "src.engine.view_profiles":
            problems.append("module incorrecto")
        if entry.get("authoring") != "src.demo.view_lab":
            problems.append("authoring incorrecto")
        if entry.get("compatible_views") != PROFILE_IDS:
            problems.append(f"compatible_views={entry.get('compatible_views')}")
        if entry.get("validation_filters") != ["View profiles:"]:
            problems.append(f"validation_filters={entry.get('validation_filters')}")
        if entry.get("review_tools") != []:
            problems.append(f"review_tools={entry.get('review_tools')}")
        for param in ("profile", "profileMovement", "hud", "frames", "simTime"):
            if param not in entry.get("parameters", []):
                problems.append(f"falta el parámetro {param}")
        if not entry.get("limitations"):
            problems.append("falta el campo limitations")
    server_text = read_text("tools/lumen_mcp/server.py")
    match = re.search(r"async def validate_engine_integration\((?P<sig>.*?)\)", server_text, re.S)
    if not match or '"view_profiles"' not in match.group("sig"):
        problems.append("server.py no admite view_profiles en validate_engine_integration")
    if "from integration_catalog import CATALOG" not in server_text:
        problems.append("server.py no importa CATALOG")
    if "<TAB>" in read_text("tools/lumen_mcp/server.py"):
        problems.append("marcador inesperado en server.py")
    if problems:
        return False, "; ".join(problems)
    return True, f"integración view_profiles registrada ({len(catalog)} integraciones en total); filtro 'View profiles:'"


def check_git(remote: bool, offline: bool) -> tuple[bool, str, bool]:
    """Devuelve (ok, detalle, es_omitida)."""
    problems: list[str] = []
    head_result = run_process(["git", "rev-parse", "--is-inside-work-tree"], 20)
    if head_result["rc"] != 0 or head_result["out"].strip() != "true":
        return False, "la carpeta no es un repositorio Git", False
    url_result = run_process(["git", "remote", "get-url", "origin"], 20)
    url = url_result["out"].strip()
    normalized = url.rstrip("/")
    if normalized.endswith(".git"):
        normalized = normalized[:-4]
    if url_result["rc"] != 0 or normalized != REPO_URL:
        problems.append(f"origin={url!r} (se esperaba {REPO_URL})")
    status_result = run_process(["git", "status", "--porcelain"], 30)
    if status_result["out"].strip():
        dirty = [line[:70] for line in status_result["out"].splitlines()[:5]]
        problems.append("árbol de trabajo con cambios sin confirmar: " + " | ".join(dirty))
    head = run_process(["git", "rev-parse", "HEAD"], 20)["out"].strip()
    remote_ref = run_process(["git", "rev-parse", "origin/main"], 20)
    if remote_ref["rc"] != 0 or remote_ref["out"].strip() != head:
        problems.append("HEAD no coincide con origin/main")
    tracked = set(run_process(["git", "ls-files"], 30)["out"].splitlines())
    required = [
        "check.py", "main.lua", "src/util/cli.lua", "src/engine/view_profiles.lua",
        "src/demo/view_lab.lua", "tests/run.lua", "PLAN.md", "PROGRESS.md", "README.md",
        "docs/ViewProfiles.md", "docs/ViewProfilesCatalog.md",
        "tools/lumen_mcp/integration_catalog.py", "tools/lumen_mcp/server.py",
    ] + [f"docs/capturas/perfil_{pid}.png" for pid in PROFILE_IDS]
    missing = [rel for rel in required if rel not in tracked]
    if missing:
        problems.append("archivos sin rastrear en Git: " + ", ".join(missing[:6]))
    heavy_prefixes = ("tools/love-11.5/", "runtime/", "love-main/", "love-main.zip", ".venv-mcp/", "appdata/", "LOVE/")
    leaked = sorted(path for path in tracked if path.startswith(heavy_prefixes))
    if leaked:
        problems.append("runtimes pesados rastreados en Git: " + ", ".join(leaked[:4]))
    detail = f"rama main @ {head[:7]}, {len(tracked)} archivos rastreados"
    if remote and not offline:
        try:
            remote_result = run_process(["git", "ls-remote", "origin", "refs/heads/main"], 40)
            tokens = remote_result["out"].split()
            if remote_result["rc"] != 0:
                problems.append("git ls-remote falló: " + remote_result["err"].strip()[:140])
            elif not tokens or tokens[0] != head:
                problems.append("el remoto no tiene el commit HEAD (falta git push)")
            else:
                detail += ", remoto sincronizado"
        except Exception as exc:  # noqa: BLE001
            problems.append(f"git ls-remote: {exc}")
    if problems:
        return False, "; ".join(problems), False
    return True, detail, False


def main() -> int:
    global LOVE
    parser = argparse.ArgumentParser(description="Comprobación reproducible de EVOL Engine (perfiles de vista 2D).")
    parser.add_argument("--love", default=str(DEFAULT_LOVE), help="ruta a lovec.exe")
    parser.add_argument("--skip-git", action="store_true", help="omite las comprobaciones de Git")
    parser.add_argument("--offline", action="store_true", help="no consulta el remoto con git ls-remote")
    parser.add_argument("--no-captures", action="store_true", help="omite las capturas nuevas de comprobación")
    args = parser.parse_args()
    LOVE = Path(args.love).resolve()
    ARTIFACTS.mkdir(parents=True, exist_ok=True)

    try:
        if hasattr(sys.stdout, "reconfigure"):
            sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # noqa: BLE001
        pass

    report = Report()
    print("== EVOL Engine · check.py ==", flush=True)
    group(report, "archivos base", check_files)
    group(report, f"suite completa ({EXPECTED_TESTS} pruebas)", check_suite)
    group(report, f"filtro 'View profiles:' ({EXPECTED_PROFILE_TESTS} pruebas)", check_profile_filter)
    group(report, "catálogo JSON (--profiles=json)", check_catalog_json)
    group(report, "catálogo Markdown (--profiles=md) y sincronía", check_catalog_md)
    group(report, "CLI: ayuda, validaciones y conflictos", check_cli)
    group(report, "capturas de documentación (7 perfiles)", check_doc_captures)
    if args.no_captures:
        report.skip("capturas nuevas (HUD y alias)", "omitido con --no-captures")
    else:
        group(report, "capturas nuevas (HUD y alias)", check_fresh_captures)
    group(report, "documentación y enlaces", check_docs)
    group(report, "catálogo MCP", check_mcp_catalog)
    if args.skip_git:
        report.skip("repositorio Git y publicación", "omitido con --skip-git")
    else:
        try:
            ok, detail, skipped = check_git(remote=not args.offline, offline=args.offline)
        except Exception as exc:  # noqa: BLE001
            traceback.print_exc()
            ok, detail, skipped = False, f"excepción {type(exc).__name__}: {exc}", False
        if skipped:
            report.skip("repositorio Git y publicación", detail)
        else:
            report.add("repositorio Git y publicación", ok, detail)

    passed = sum(1 for row in report.rows if row["ok"] is True)
    failed = len(report.failed())
    skipped = sum(1 for row in report.rows if row["ok"] is None)
    total = len(report.rows)
    verdict = "PASS" if failed == 0 else "FAIL"
    summary = {"verdict": verdict, "passed": passed, "failed": failed, "skipped": skipped, "total": total, "checks": report.rows}
    (ARTIFACTS / "check_report.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8", newline="\n")
    suffix = f", {skipped} omitidas" if skipped else ""
    print(f"== check.py: {verdict} — {passed}/{total - skipped} comprobaciones ({failed} fallos{suffix}) ==", flush=True)
    if failed:
        print("Fallos:", flush=True)
        for row in report.failed():
            print(f"  - {row['name']}: {row['detail']}", flush=True)
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
