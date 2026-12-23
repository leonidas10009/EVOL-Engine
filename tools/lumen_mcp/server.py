"""Local MCP entry point for the EVOL Engine development tools."""

import asyncio
import csv
import hashlib
import importlib.util
import io
import json
import re
import subprocess
import sys
import tempfile
import threading
from pathlib import Path
from typing import Any, Literal

from mcp.server.fastmcp import FastMCP, Image
from pydantic import Field
from integration_catalog import CATALOG


ROOT = Path(__file__).resolve().parents[2]
LOVEC = ROOT / "tools/love-11.5/love-11.5-win64/lovec.exe"
LEVEL = ROOT / "src/demo/levels/jump_station.csv"
OBJECTS = ROOT / "src/demo/levels/jump_station_objects.csv"
EXAMPLES = ROOT / "assets/examples/sprites"
CANOPY_MAP = ROOT / "src/demo/levels/canopy_ruins.csv"
USER_MAPS = ROOT / "appdata/evol-engine/maps"
MECHANICS = ROOT / "assets/platformer/mechanics.tsv"
SUMMARY = re.compile(r"== Resultado: (\d+) correctas, (\d+) fallidas, ([\d.]+) ms ==")
EDIT_LOCK = threading.Lock()

server = FastMCP(
    "EVOL Engine",
    instructions="Consulta módulos del motor (PBR, JFA/SDF, TerrainBlend, VfxEffek, UI Toolkit), audita escenas y UI, valida niveles CSV y prueba las demos de EVOL Engine.",
)


@server.tool(structured_output=True)
def list_engine_integrations() -> dict[str, Any]:
    """Descubre módulos, vistas compatibles y herramientas de verificación y guardado."""
    return {"schema_version": 1, "integrations": CATALOG}


def validate_integration_suite(name: str) -> dict[str, Any]:
    entry = CATALOG[name]
    checks = []
    for filter_name in entry["validation_filters"]:
        result = run_love("--test", f"--test-filter={filter_name}")
        match = SUMMARY.search(result.stdout)
        passed, failed = (int(match[1]), int(match[2])) if match else (0, 0)
        checks.append({
            "filter": filter_name, "ok": result.returncode == 0 and passed > 0 and failed == 0,
            "passed": passed, "failed": failed, "exit_code": result.returncode,
            "log": result.stdout + result.stderr,
        })
    return {
        "integration": name, "ok": all(check["ok"] for check in checks),
        "checks": checks, "review_tools": entry["review_tools"],
    }


@server.tool(structured_output=True)
async def validate_engine_integration(
    integration: Literal[
        "view_profiles", "environment", "vfx", "weather", "reactive_mist", "topdown_weather",
        "lighting", "colliders", "animation", "scene_editor",
        "pbr_lighting", "terrain_blend", "vfx_effek", "ui_toolkit", "scene_audit", "ruins_demo", "atmosphere", "water", "trigger_zone",
    ],
) -> dict[str, Any]:
    """Ejecuta los controles del módulo. Una suite vacía no cuenta como válida."""
    return await asyncio.to_thread(validate_integration_suite, integration)


def run_love(*args: str) -> subprocess.CompletedProcess[str]:
    if not LOVEC.is_file():
        raise RuntimeError(f"No se encontró el runtime LÖVE: {LOVEC}")
    try:
        return subprocess.run(
            [str(LOVEC), ".", *args],
            cwd=ROOT,
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            timeout=30,
            check=False,
        )
    except subprocess.TimeoutExpired as error:
        raise RuntimeError("LÖVE no terminó en 30 segundos.") from error


def read_markdown(name: str) -> str:
    return (ROOT / "docs" / name).read_text(encoding="utf-8-sig")


def parse_objects(contents: bytes) -> list[dict[str, str]]:
    source = io.StringIO(contents.decode("utf-8"), newline="")
    if source.readline().strip() != "version,1":
        raise ValueError("Unsupported object file version")
    return list(csv.DictReader(source))


def edit_pressure_plate(
    path: Path, x: int | None, apply: bool, plate_id: str | None = None,
    target: str | None = None,
) -> dict[str, Any]:
    with EDIT_LOCK:
        original = path.read_bytes()
        objects = parse_objects(original)
        plates = [
            entry for entry in objects
            if entry["type"] == "plate" and (plate_id is None or entry["id"] == plate_id)
        ]
        if len(plates) != 1:
            raise ValueError("Select exactly one pressure plate by ID")
        plate = plates[0]
        old_x = int(plate["x"])
        old_target = plate["target"]
        if x is not None:
            plate["x"] = str(x)
        if target is not None:
            plate["target"] = target
        output = io.StringIO(newline="")
        newline = "\r\n" if b"\r\n" in original else "\n"
        output.write("version,1" + newline)
        writer = csv.DictWriter(output, fieldnames=list(plate), lineterminator=newline)
        writer.writeheader()
        writer.writerows(objects)

        with tempfile.TemporaryDirectory(prefix=".lumen-edit-", dir=path.parent) as directory:
            candidate = Path(directory) / path.name
            candidate.write_bytes(output.getvalue().encode("utf-8"))
            validation = run_love(
                "--test", "--test-filter=Platformer links:", f"--platformer-objects={candidate}",
            )
            match = SUMMARY.search(validation.stdout)
            valid = validation.returncode == 0 and match is not None and int(match[1]) > 0
            saved = False
            if valid and apply and (int(plate["x"]) != old_x or plate["target"] != old_target):
                if path.read_bytes() != original:
                    raise RuntimeError("The level changed during verification. Read it again before editing.")
                candidate.replace(path)
                saved = True
        return {
            "id": plate["id"], "target": plate["target"], "previous_target": old_target,
            "previous_x": old_x, "proposed_x": int(plate["x"]),
            "valid": valid, "saved": saved, "log": validation.stdout + validation.stderr,
        }


@server.resource("lumen://docs/physics", mime_type="text/markdown")
def physics_guide() -> str:
    """Guía de física, controles y objetos de Estación de salto."""
    return read_markdown("Physics.md")


@server.resource("lumen://docs/roadmap", mime_type="text/markdown")
def roadmap() -> str:
    """Comparativa con Unity y prioridades de desarrollo."""
    return read_markdown("COMPARATIVA_UNITY_Y_HOJA_DE_RUTA.md")


@server.tool(structured_output=True)
def inspect_platformer() -> dict[str, Any]:
    """Devuelve el terreno y los objetos guardados de Estación de salto."""
    with LEVEL.open(encoding="utf-8", newline="") as stream:
        terrain = [
            dict(zip(("x", "y", "width", "height"), (int(value) for value in row)))
            for row in csv.reader(stream)
        ]
    return {
        "scene": "platformer",
        "level_file": LEVEL.relative_to(ROOT).as_posix(),
        "objects_file": OBJECTS.relative_to(ROOT).as_posix(),
        "units": "pixels; rectangles are centered on x and y",
        "terrain": terrain,
        "objects": [
            {key: float(value) if key in {"x", "y", "width", "height", "speed", "limit_y"} else value
             for key, value in item.items() if value}
            for item in parse_objects(OBJECTS.read_bytes())
        ],
        "controls": {"move": "A/D or arrow keys", "jump": "Up or Space", "colliders": "F3",
                     "restart": "R", "exit": "Esc"},
        "interactions": {
            "pressure_plate": "The crate opens the gate while it overlaps the plate. "
                              "The gate closes once the plate and doorway are clear.",
            "trampoline": "Launches the player when approached from above while falling.",
            "lift": "A kinematic moving platform.",
        },
    }


@server.tool(structured_output=True)
async def move_pressure_plate(
    x: int = Field(ge=0, le=960), apply: bool = False, plate_id: str | None = None,
) -> dict[str, Any]:
    """Valida una posición horizontal en el suelo de la caja. Con apply=true, guarda tras pasar la prueba."""
    return await asyncio.to_thread(edit_pressure_plate, OBJECTS, x, apply, plate_id)


@server.tool(structured_output=True)
async def link_pressure_plate(plate_id: str, gate_id: str, apply: bool = False) -> dict[str, Any]:
    """Valida un vínculo por ID y, con apply=true, guarda el nivel validado."""
    return await asyncio.to_thread(edit_pressure_plate, OBJECTS, None, apply, plate_id, gate_id)


@server.tool(structured_output=True)
def list_example_assets() -> dict[str, Any]:
    """Lista las categorías, recortes y manifiestos de los assets de ejemplo."""
    categories = {}
    for manifest in sorted(EXAMPLES.glob("*/sprites.json")):
        doc = json.loads(manifest.read_text(encoding="utf-8-sig"))
        categories[manifest.parent.name] = {
            "manifest": manifest.relative_to(ROOT).as_posix(),
            "sprites": [item["file"] for item in doc["sprites"]],
        }
    return categories


@server.tool(structured_output=True)
def list_platformer_presets() -> dict[str, Any]:
    """Devuelve las plantillas que carga LÖVE y ejemplos reales de colocación del nivel Ruinas del Dosel."""
    with MECHANICS.open(encoding="utf-8", newline="") as stream:
        presets = {item["id"]: item for item in csv.DictReader(stream, delimiter="\t")}
    with CANOPY_MAP.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        columns = reader.fieldnames
        examples: dict[str, dict[str, Any]] = {}
        for item in reader:
            examples.setdefault(item["kind"], {"kind": item["kind"], **{
                key: int(value) for key, value in item.items() if key != "kind"
            }})
    for kind, preset in presets.items():
        for key in ("width", "height", "seconds"):
            preset[key] = int(preset[key])
        if kind in examples:
            preset["example"] = examples[kind]
    return {
        "catalog_file": MECHANICS.relative_to(ROOT).as_posix(),
        "reference_level": CANOPY_MAP.relative_to(ROOT).as_posix(),
        "csv_columns": columns,
        "required": ["spawn", "ground or ledge", "portal"],
        "controls": {"jump": "Up or Space", "attack": "X", "walk": "A/D or Left/Right"},
        "presets": presets,
    }


@server.tool(structured_output=True)
async def validate_platformer_map(level_csv: str = Field(min_length=1, max_length=16000)) -> dict[str, Any]:
    """Abre y dibuja un CSV de plantillas en LÖVE sobre una copia temporal. Devuelve errores de carga o dibujo."""
    with tempfile.TemporaryDirectory(prefix="lumen-map-") as directory:
        path = Path(directory) / "level.csv"
        image = Path(directory) / "preview.png"
        path.write_text(level_csv, encoding="utf-8")
        result = await asyncio.to_thread(
            run_love, "--canopy", f"--canopy-map={path}", "--size=960x540",
            "--audio=0", "--vsync=0", "--frames=2", f"--screenshot={image}",
        )
        return {
            "ok": result.returncode == 0 and image.is_file(),
            "exit_code": result.returncode,
            "log": result.stdout + result.stderr,
        }


@server.tool(structured_output=True)
async def move_canopy_object(
    level_csv: str = Field(min_length=1, max_length=16000),
    object_id: str = Field(pattern=r"^[A-Za-z0-9_-]+$", max_length=80),
    x: int = Field(ge=0, le=20000),
    y: int = Field(ge=0, le=540),
) -> dict[str, Any]:
    """Prepara y valida un movimiento por ID. Devuelve el CSV candidato y las coordenadas para deshacer."""
    lines = level_csv.splitlines()
    header_index = int(bool(lines and lines[0].startswith("grid,")))
    header = "id,kind,x,y,w,h,min_x,max_x"
    if len(lines) <= header_index or lines[header_index] != header:
        raise ValueError(f"El mapa editable necesita la cabecera {header}")
    matches = [
        (index, line.split(","))
        for index, line in enumerate(lines)
        if index > header_index and line.split(",", 1)[0] == object_id
        and not line.startswith("tile,")
    ]
    if len(matches) != 1 or len(matches[0][1]) != 8:
        raise ValueError("El ID debe identificar exactamente un objeto válido")
    index, fields = matches[0]
    previous = {"object_id": object_id, "x": int(fields[2]), "y": int(fields[3])}
    fields[2:4] = [str(x), str(y)]
    lines[index] = ",".join(fields)
    newline = "\r\n" if "\r\n" in level_csv else "\n"
    candidate = newline.join(lines)
    if level_csv.endswith("\n"):
        candidate += newline
    result = await validate_platformer_map(candidate)
    if result["ok"]:
        result.update(level_csv=candidate, undo=previous)
    return result


@server.tool(structured_output=True)
async def configure_canopy_weather(
    effects: dict[Literal["hojas", "niebla", "nieve", "lluvia", "noche", "luciernagas", "rayo"], float],
    level_csv: str = Field(min_length=1, max_length=16000),
    wind: float = Field(default=42, ge=-200, le=200),
) -> dict[str, Any]:
    """Reemplaza la combinación ambiental del CSV y valida la escena. Devuelve el borrador listo para guardar."""
    lines = [line for line in level_csv.splitlines() if not line.startswith("weather,")]
    newline = "\r\n" if "\r\n" in level_csv else "\n"
    profile = ["weather,clear,1", f"weather,wind,{wind:g}"]
    profile.extend(f"weather,{name},{value:g}" for name, value in sorted(effects.items()))
    candidate = newline.join([*lines, *profile]) + newline
    result = await validate_platformer_map(candidate)
    if result["ok"]:
        result.update(level_csv=candidate, effects=effects, wind=wind)
    return result


def user_map_path(name: str) -> Path:
    if not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,47}", name):
        raise ValueError("Usa de 1 a 48 caracteres: minúsculas, números, guiones o guiones bajos.")
    return USER_MAPS / f"map-{name}.csv"


def map_revision(contents: bytes) -> str:
    return hashlib.sha256(contents).hexdigest()


def commit_user_map(path: Path, contents: bytes, expected_revision: str | None) -> str | None:
    with EDIT_LOCK:
        current = map_revision(path.read_bytes()) if path.exists() else None
        if current != expected_revision:
            return None
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".evol-map-", dir=path.parent) as directory:
            candidate = Path(directory) / path.name
            candidate.write_bytes(contents)
            candidate.replace(path)
        return map_revision(contents)


@server.tool(structured_output=True)
def load_canopy_map(name: str) -> dict[str, Any]:
    """Carga un mapa de usuario por nombre y devuelve su revisión para futuras ediciones."""
    path = user_map_path(name)
    if not path.is_file():
        return {"found": False, "name": name}
    contents = path.read_bytes()
    return {
        "found": True, "name": name, "path": str(path),
        "revision": map_revision(contents), "level_csv": contents.decode("utf-8"),
    }


@server.tool(structured_output=True)
async def save_canopy_map(
    name: str,
    level_csv: str = Field(min_length=1, max_length=16000),
    expected_revision: str | None = None,
) -> dict[str, Any]:
    """Valida y guarda un mapa de usuario. Para reemplazarlo, indica la revisión obtenida al cargarlo."""
    path = user_map_path(name)
    validation = await validate_platformer_map(level_csv)
    if not validation["ok"]:
        return {**validation, "saved": False, "name": name}
    revision = await asyncio.to_thread(commit_user_map, path, level_csv.encode("utf-8"), expected_revision)
    if revision is None:
        return {
            "ok": False, "saved": False, "conflict": True, "name": name,
            "message": "El mapa ya existe o ha cambiado. Carga la versión actual antes de guardarlo.",
        }
    return {"ok": True, "saved": True, "name": name, "path": str(path), "revision": revision}


@server.tool(structured_output=True)
async def run_game_tests(suite: Literal["all", "platformer", "canopy", "ruins", "engine"] = "platformer") -> dict[str, Any]:
    """Ejecuta la suite completa o las pruebas de Estación de salto, Ruinas del Dosel, Demo Ruinas RPG o auditoría."""
    args = ["--test", "--verbose"]
    if suite == "platformer":
        args.append("--test-filter=Platformer:")
    elif suite == "canopy":
        args.append("--test-filter=Canopy")
    elif suite == "ruins":
        args.append("--test-filter=Ruins:")
    elif suite == "engine":
        args.append("--test-filter=SceneAudit:")
    result = await asyncio.to_thread(run_love, *args)
    match = SUMMARY.search(result.stdout)
    response = {
        "suite": suite,
        "ok": result.returncode == 0 and match is not None,
        "exit_code": result.returncode,
        "log": result.stdout + result.stderr,
    }
    if match:
        response.update(passed=int(match[1]), failed=int(match[2]), duration_ms=float(match[3]))
    return response


@server.tool()
async def capture_platformer() -> Image:
    """Devuelve una imagen PNG de Estación de salto al inicio del nivel."""
    with tempfile.TemporaryDirectory(prefix="lumen-mcp-") as directory:
        path = Path(directory) / "platformer.png"
        result = await asyncio.to_thread(
            run_love, "--platformer", "--size=960x540", "--vsync=0",
            "--frames=10", f"--screenshot={path}",
        )
        if result.returncode != 0 or not path.is_file():
            raise RuntimeError(f"Falló la captura ({result.returncode}): {result.stdout}{result.stderr}")
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_topdown_weather(
    effects: list[Literal["niebla", "sombras", "lluvia", "nieve", "arena", "hojas", "noche"]]
    = Field(min_length=1, max_length=7),
) -> Image:
    """Renderiza una combinación de efectos cenitales y devuelve un PNG para revisión visual."""
    if len(set(effects)) != len(effects):
        raise ValueError("Cada efecto debe aparecer una sola vez.")
    with tempfile.TemporaryDirectory(prefix="evol-topdown-weather-") as directory:
        path = Path(directory) / "preview.png"
        result = await asyncio.to_thread(
            run_love, "--size=960x540", "--frames=12", "--hud=0", "--vsync=0",
            f"--topdown-weather={','.join(effects)}", f"--screenshot={path}",
        )
        if result.returncode or not path.is_file():
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_environment(
    view: Literal["side", "topdown"],
    preset: Literal["despejado", "lluvia", "tormenta", "nieve", "niebla", "otono"],
    hour: float = Field(default=14, ge=0, lt=24),
) -> Image:
    """Captura un perfil ambiental estabilizado en una vista lateral o cenital."""
    with tempfile.TemporaryDirectory(prefix="evol-environment-") as directory:
        path = Path(directory) / "preview.png"
        args = ["--canopy"] if view == "side" else []
        result = await asyncio.to_thread(
            run_love, *args, f"--environment={preset}", f"--environment-hour={hour:.8g}",
            "--size=960x540", "--frames=16", "--hud=0", f"--screenshot={path}",
        )
        if result.returncode or not path.is_file():
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_radiance_lighting(bounce: float = Field(default=0.65, ge=0, le=0.9)) -> Image:
    """Captura el laboratorio de luz indirecta tras estabilizar el rebote temporal."""
    with tempfile.TemporaryDirectory(prefix="evol-radiance-") as directory:
        path = Path(directory) / "preview.png"
        result = await asyncio.to_thread(
            run_love, "--radiance-lab", "--size=960x540", "--frames=16", "--hud=0", "--vsync=0",
            f"--radiance-bounce={bounce:.8g}", f"--screenshot={path}",
        )
        if result.returncode or not path.is_file():
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_vfx(
    preset: Literal["flame_graph", "smoke_drift", "sparks_trail", "magic_motes", "shock_burst"],
    seed: int = Field(default=7, ge=0, le=2147483647),
    frame: int = Field(default=24, ge=1, le=120),
) -> Image:
    """Renderiza el efecto con semilla y tiempo reproducibles a 60 pasos por segundo."""
    with tempfile.TemporaryDirectory(prefix="evol-vfx-") as directory:
        path = Path(directory) / "preview.png"
        result = await asyncio.to_thread(
            run_love, f"--vfx-review={preset}", f"--vfx-seed={seed}", f"--frames={frame}",
            "--size=960x540", "--vsync=0", f"--screenshot={path}",
        )
        if result.returncode or not path.is_file():
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_scene_lighting(indirect: bool = True) -> Image:
    """Captura la escena cenital con las mismas luces directas y con radiancia opcional."""
    with tempfile.TemporaryDirectory(prefix="evol-scene-lighting-") as directory:
        path = Path(directory) / "preview.png"
        args = ["--lighting", "--size=960x540", "--frames=8", "--hud=0", f"--screenshot={path}"]
        if indirect:
            args.append("--radiance")
        result = await asyncio.to_thread(run_love, *args)
        if result.returncode or not path.is_file() or "RADIANCE_ERROR" in result.stdout:
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool()
async def review_animation(animation: Literal["flag", "goal"]) -> Image:
    """Renderiza los fotogramas de la bandera o la puerta de meta en orden temporal.

    Cada celda del PNG tiene 128 píxeles. La prueba rechaza transiciones
    consecutivas sin cambio visible y verifica el disparador de la meta.
    """
    with tempfile.TemporaryDirectory(prefix="evol-animation-") as directory:
        path = Path(directory) / "frames.png"
        result = await asyncio.to_thread(
            run_love, "--test", f"--test-filter=Animation review {animation}", f"--screenshot={path}",
        )
        if result.returncode or not path.is_file():
            raise RuntimeError(result.stdout + result.stderr)
        return Image(data=path.read_bytes(), format="png")


@server.tool(structured_output=True)
async def audit_sprite_collider(
    sprite: Literal[34, 79, 83, 91],
    minimum_area: float = Field(default=0.93, gt=0, le=1),
    max_pieces: int = Field(default=32, ge=1, le=1000),
) -> dict[str, Any]:
    """Evalúa un sprite real y recomienda la malla más ligera que pasa las sondas y el presupuesto."""
    process = await asyncio.to_thread(run_love, f"--audit-colliders={sprite}")
    if process.returncode:
        raise RuntimeError(process.stdout + process.stderr)
    candidates = []
    for line in process.stdout.splitlines():
        fields = line.split("\t")
        if fields[0] == "COLLIDER":
            _, asset_id, tolerance, original, pieces, area = fields
            if int(asset_id) != sprite:
                raise RuntimeError("La revisión devolvió otro sprite.")
            candidates.append({
                "tolerance": float(tolerance), "base_pieces": int(original),
                "pieces": int(pieces), "retained_area": float(area), "probes": [],
            })
        elif fields[0] == "PROBE" and candidates:
            _, index, x, y, label, expected, base, optimized = fields
            candidates[-1]["probes"].append({
                "id": int(index), "x": int(x), "y": int(y), "label": label,
                "expected": expected == "1", "base": base == "1", "optimized": optimized == "1",
            })
    if len(candidates) != 17 or any(not item["probes"] for item in candidates):
        raise RuntimeError("La revisión devolvió resultados incompletos.")
    for item in candidates:
        item["passes_probes"] = all(
            probe["expected"] == probe["base"] == probe["optimized"] for probe in item["probes"]
        )
        item["passes_area"] = item["retained_area"] >= minimum_area
        item["passes_budget"] = item["pieces"] <= max_pieces
    valid = [item for item in candidates if item["passes_probes"] and item["passes_area"]]
    best = min(valid, key=lambda item: (item["pieces"], -item["retained_area"], item["tolerance"]), default=None)
    return {
        "sprite": sprite, "minimum_area": minimum_area, "max_pieces": max_pieces,
        "status": "accepted" if best and best["passes_budget"] else "needs_review",
        "best_candidate": best, "candidates": candidates,
    }


@server.tool(structured_output=True)
async def audit_scene_layout(scene: Literal["ruins"] = "ruins") -> dict[str, Any]:
    """Audita automáticamente relación de aspecto UI, contención de barras, slots y solapamientos de props sólidos."""
    process = await asyncio.to_thread(run_love, f"--audit-scene={scene}")
    summary = None
    issues = []
    for line in process.stdout.splitlines():
        fields = line.split("\t")
        if fields[0] == "AUDIT_SUMMARY" and len(fields) >= 6:
            summary = {
                "scene": fields[1],
                "status": fields[2],
                "ui_checked": int(fields[3]),
                "props_checked": int(fields[4]),
                "issue_count": int(fields[5]),
            }
        elif fields[0] == "AUDIT_ISSUE" and len(fields) >= 4:
            issues.append({"kind": fields[1], "element": fields[2], "detail": fields[3]})
    if summary is None:
        raise RuntimeError(f"La auditoría no devolvió resumen: {process.stdout}{process.stderr}")
    return {
        "ok": process.returncode == 0 and summary["issue_count"] == 0,
        **summary,
        "issues": issues,
    }


@server.tool()
async def capture_ruins(
    frames: int = Field(default=24, ge=2, le=120),
    hud: bool = False,
) -> Image:
    """Captura un fotograma PNG de la demo técnica RPG cenital (--ruins) con PBR, AgX y EVOL UI Toolkit."""
    with tempfile.TemporaryDirectory(prefix="evol-ruins-") as directory:
        path = Path(directory) / "ruins.png"
        result = await asyncio.to_thread(
            run_love, "--ruins", "--size=1280x720", "--vsync=0",
            f"--frames={frames}", f"--hud={1 if hud else 0}", f"--screenshot={path}",
        )
        if result.returncode != 0 or not path.is_file():
            raise RuntimeError(f"Falló la captura de Ruinas ({result.returncode}): {result.stdout}{result.stderr}")
        return Image(data=path.read_bytes(), format="png")


def _load_cs2lua():
    spec = importlib.util.spec_from_file_location("evol_cs2lua", ROOT / "tools/cs2lua/cs2lua.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("No se encontró tools/cs2lua/cs2lua.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


@server.tool(structured_output=True)
def compile_csharp_scripts(
    input_path: str = "scripts_cs",
    output_path: str = "scripts_gen",
) -> dict[str, Any]:
    """Transpila scripts C# estilo Unity (.cs) a Lua para EVOL Engine usando tools/cs2lua/cs2lua.py."""
    src = (ROOT / input_path).resolve()
    dst = (ROOT / output_path).resolve()
    if ROOT not in src.parents and src != ROOT:
        raise ValueError("input_path debe estar dentro del repositorio.")
    if ROOT not in dst.parents and dst != ROOT:
        raise ValueError("output_path debe estar dentro del repositorio.")
    if not src.exists():
        return {"ok": False, "compiled": [], "error": f"No existe la ruta: {input_path}"}

    cs2lua = _load_cs2lua()
    try:
        pairs = cs2lua.transpile_path(src, dst)
        return {
            "ok": True,
            "count": len(pairs),
            "compiled": [
                {
                    "source": str(s.relative_to(ROOT)).replace("\\", "/"),
                    "output": str(d.relative_to(ROOT)).replace("\\", "/"),
                }
                for s, d in pairs
            ],
            "error": None,
        }
    except cs2lua.ParseError as exc:
        return {
            "ok": False,
            "count": 0,
            "compiled": [],
            "error": str(exc),
            "line": exc.line,
            "col": exc.col,
        }


@server.tool(structured_output=True)
def list_unity_api() -> dict[str, Any]:
    """Devuelve el catálogo de módulos y firmas disponibles en EVOL Unity API (Lua y stubs C#)."""
    return {
        "facade": "src.engine.evol (global `evol`)",
        "lua_runtime": "src.engine.unity_api",
        "csharp_stubs": "sdk/csharp/EvolEngine.Stubs/EvolEngine.cs",
        "transpiler": "tools/cs2lua/cs2lua.py",
        "coordinate_convention": "+X right, +Y down (Vector2.up = (0, -1), Vector2.down = (0, 1))",
        "modules": {
            "Mathf": ["PI", "Deg2Rad", "Rad2Deg", "Clamp", "Clamp01", "Lerp", "LerpUnclamped", "LerpAngle", "InverseLerp", "MoveTowards", "MoveTowardsAngle", "SmoothStep", "SmoothDamp", "SmoothDampAngle", "Repeat", "PingPong", "DeltaAngle", "Approximately", "PerlinNoise"],
            "Vector2": ["zero", "one", "up", "down", "left", "right", "magnitude", "sqrMagnitude", "normalized", "Distance", "Dot", "Angle", "SignedAngle", "Perpendicular", "Reflect", "ClampMagnitude", "Lerp", "LerpUnclamped", "MoveTowards", "SmoothDamp", "Scale", "FromAngle"],
            "Time": ["deltaTime", "unscaledDeltaTime", "fixedDeltaTime", "time", "unscaledTime", "timeScale", "frameCount"],
            "Color": ["white", "black", "red", "green", "blue", "yellow", "cyan", "magenta", "gray", "clear", "Lerp", "FromHex"],
            "Random": ["InitState", "value", "Range", "RangeInt", "insideUnitCircle", "onUnitCircle"],
            "Transform": ["position", "localPosition", "rotation", "eulerAngles", "localScale", "parent", "Translate", "Rotate", "LookAt2D", "SetParent"],
            "GameObject": ["name", "tag", "layer", "ignoreRaycast", "CompareTag", "HasTag", "AddTag", "RemoveTag", "activeSelf", "SetActive", "AddComponent", "GetComponent", "TryGetComponent", "Find", "FindWithTag", "FindGameObjectsWithTag", "Instantiate", "Destroy"],
            "LayerMask": ["IgnoreRaycastLayer", "DefaultRaycastLayers", "Define", "NameToLayer", "LayerToName", "GetMask", "Exclude", "Matches"],
            "MonoBehaviour": ["Awake", "OnEnable", "Start", "FixedUpdate", "OnTriggerEnter2D", "OnTriggerStay2D", "OnTriggerExit2D", "Update", "LateUpdate", "OnDisable", "OnDestroy", "StartCoroutine", "StopCoroutine", "Invoke", "CancelInvoke"],
            "Coroutines": ["WaitForSeconds", "WaitForSecondsRealtime", "WaitUntil", "WaitWhile"],
            "HotReload": ["watch", "reload", "poll"],
            "Input": ["GetKey", "GetKeyDown", "GetKeyUp", "GetAxis", "GetAxisRaw", "GetMouseButton", "GetMousePosition", "GetMouseWorldPosition"],
            "Physics2D": ["OverlapCircle", "OverlapCircleAll", "Raycast", "RaycastAll"],
            "Debug": ["Log", "LogWarning", "LogError", "DrawLine"],
        },
    }


if __name__ == "__main__":
    server.run(transport="stdio")
