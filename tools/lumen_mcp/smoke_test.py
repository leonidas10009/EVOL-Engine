"""Verify the Lumen MCP server through the official stdio client."""

import asyncio
import base64
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client
from pydantic import AnyUrl

from server import OBJECTS, edit_pressure_plate, parse_objects
from server import load_canopy_map, save_canopy_map


async def main() -> None:
    source = (
        "id,kind,x,y,w,h,min_x,max_x\n"
        "start,spawn,24,480,0,0,0,0\n"
        "finish,portal,96,480,0,0,0,0\n"
        "floor,ground,0,480,128,60,0,0\n"
    )
    with tempfile.TemporaryDirectory(prefix="evol-map-test-") as directory:
        with patch("server.USER_MAPS", Path(directory)):
            created = await save_canopy_map("station-test", source)
            assert created["saved"], created
            loaded = load_canopy_map("station-test")
            assert loaded["level_csv"] == source and loaded["revision"] == created["revision"]
            moved = source.replace("finish,portal,96", "finish,portal,80")
            conflict = await save_canopy_map("station-test", moved)
            assert conflict["conflict"] and load_canopy_map("station-test") == loaded
            invalid = await save_canopy_map("station-test", "invalid", loaded["revision"])
            assert not invalid["saved"] and load_canopy_map("station-test") == loaded
            updated = await save_canopy_map("station-test", moved, loaded["revision"])
            assert updated["saved"] and load_canopy_map("station-test")["level_csv"] == moved
            stale = await save_canopy_map("station-test", source, loaded["revision"])
            assert stale["conflict"] and load_canopy_map("station-test")["level_csv"] == moved
            try:
                load_canopy_map("../outside")
            except ValueError:
                pass
            else:
                raise AssertionError("A map name must not contain a path")
    original = OBJECTS.read_bytes()
    with tempfile.TemporaryDirectory(prefix="lumen-edit-test-") as directory:
        copy = Path(directory) / OBJECTS.name
        copy.write_bytes(original)
        edit = edit_pressure_plate(copy, 224, True)
        assert edit["valid"] and edit["saved"], edit
        expected = parse_objects(original)
        next(row for row in expected if row["type"] == "plate")["x"] = "224"
        assert parse_objects(copy.read_bytes()) == expected

        fixture = OBJECTS.parents[3] / "tests" / "fixtures" / "two_gates.csv"
        copy.write_bytes(fixture.read_bytes())
        before = copy.read_bytes()
        preview = edit_pressure_plate(copy, None, False, "aux_plate", "station_gate")
        assert preview["valid"] and not preview["saved"] and copy.read_bytes() == before
        invalid = edit_pressure_plate(copy, None, True, "aux_plate", "station_crate")
        assert not invalid["valid"] and not invalid["saved"] and copy.read_bytes() == before
        linked = edit_pressure_plate(copy, None, True, "aux_plate", "station_gate")
        assert linked["valid"] and linked["saved"], linked
        assert next(row for row in parse_objects(copy.read_bytes()) if row["id"] == "aux_plate")["target"] == "station_gate"

    config = StdioServerParameters(
        command=sys.executable,
        args=[str(Path(__file__).with_name("server.py"))],
    )
    async with stdio_client(config) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            discovered = await session.list_tools()
            assert {tool.name for tool in discovered.tools} == {
                "inspect_platformer", "list_example_assets", "run_game_tests", "capture_platformer",
                "move_pressure_plate", "link_pressure_plate", "list_platformer_presets", "validate_platformer_map",
                "review_animation",
                "move_canopy_object",
                "load_canopy_map", "save_canopy_map",
                "audit_sprite_collider",
                "configure_canopy_weather",
                "review_topdown_weather",
                "review_radiance_lighting",
                "review_scene_lighting",
                "list_engine_integrations", "validate_engine_integration", "review_vfx", "review_environment",
                "audit_scene_layout", "capture_ruins", "compile_csharp_scripts", "list_unity_api",
            }
            for view in ("side", "topdown"):
                ambient = await session.call_tool("review_environment", {
                    "view": view, "preset": "tormenta", "hour": 20,
                })
                assert not ambient.isError, ambient
                assert any(item.type == "image" and base64.b64decode(item.data).startswith(b"\x89PNG")
                           for item in ambient.content)
            integrations = await session.call_tool("list_engine_integrations")
            assert not integrations.isError
            entries = integrations.structuredContent["integrations"]
            names = {tool.name for tool in discovered.tools}
            for entry in entries.values():
                assert set(entry["review_tools"] + entry.get("save_tools", [])) <= names
            check = await session.call_tool("validate_engine_integration", {"integration": "vfx"})
            assert not check.isError and check.structuredContent["ok"], check
            assert all(item["passed"] > 0 for item in check.structuredContent["checks"])
            preview = await session.call_tool("review_vfx", {"preset": "flame_graph", "seed": 7, "frame": 24})
            replay = await session.call_tool("review_vfx", {"preset": "flame_graph", "seed": 7, "frame": 24})
            assert not preview.isError and not replay.isError
            assert preview.content[0].data == replay.content[0].data
            direct = await session.call_tool("review_scene_lighting", {"indirect": False})
            indirect = await session.call_tool("review_scene_lighting", {"indirect": True})
            assert not direct.isError and not indirect.isError
            assert direct.content[0].data != indirect.content[0].data
            light = await session.call_tool("review_radiance_lighting", {"bounce": 0.65})
            assert not light.isError, light
            assert any(item.type == "image" and base64.b64decode(item.data).startswith(b"\x89PNG")
                       for item in light.content)
            weather = await session.call_tool("review_topdown_weather", {
                "effects": ["lluvia", "niebla", "noche"],
            })
            assert not weather.isError, weather
            assert any(item.type == "image" and base64.b64decode(item.data).startswith(b"\x89PNG")
                       for item in weather.content)
            storm = await session.call_tool("configure_canopy_weather", {
                "level_csv": source, "effects": {"lluvia": 155, "rayo": 0.045}, "wind": -24,
            })
            assert not storm.isError and storm.structuredContent["ok"], storm
            assert "weather,lluvia,155" in storm.structuredContent["level_csv"]
            rejected_weather = await session.call_tool("configure_canopy_weather", {
                "level_csv": source, "effects": {"lluvia": 900},
            })
            assert not rejected_weather.isError and not rejected_weather.structuredContent["ok"]
            audit = await session.call_tool("audit_sprite_collider", {"sprite": 79})
            assert not audit.isError, audit
            result = audit.structuredContent
            assert result["status"] == "accepted" and len(result["candidates"]) == 17
            best = result["best_candidate"]
            assert best["pieces"] < best["base_pieces"] and best["passes_probes"]
            strict = await session.call_tool("audit_sprite_collider", {"sprite": 83, "max_pieces": 1})
            assert not strict.isError and strict.structuredContent["status"] == "needs_review"
            edited = await session.call_tool("move_canopy_object", {
                "level_csv": source, "object_id": "finish", "x": 80, "y": 480,
            })
            assert not edited.isError and edited.structuredContent["ok"], edited
            data = edited.structuredContent
            assert "finish,portal,80,480" in data["level_csv"]
            reverted = await session.call_tool("move_canopy_object", {
                "level_csv": data["level_csv"], **data["undo"],
            })
            assert not reverted.isError and reverted.structuredContent["level_csv"] == source
            for animation in ("flag", "goal"):
                review = await session.call_tool("review_animation", {"animation": animation})
                assert not review.isError, review
                assert any(
                    item.type == "image" and base64.b64decode(item.data).startswith(b"\x89PNG\r\n\x1a\n")
                    for item in review.content
                )
            resources = await session.list_resources()
            assert len(resources.resources) == 2
            guide = await session.read_resource(AnyUrl("lumen://docs/physics"))
            assert "--platformer" in guide.contents[0].text

            scene = await session.call_tool("inspect_platformer")
            assert not scene.isError and scene.structuredContent["terrain"]
            objects = scene.structuredContent["objects"]
            plate = next(item for item in objects if item["type"] == "plate")
            assert any(row["id"] == plate["target"] and row["type"] == "gate" for row in objects)
            assets = await session.call_tool("list_example_assets")
            assert not assets.isError and len(assets.structuredContent) == 6
            catalog = await session.call_tool("list_platformer_presets")
            assert not catalog.isError
            presets = catalog.structuredContent["presets"]
            assert presets["wingbox"]["reward"] == "double_jump" and presets["wingbox"]["seconds"] == 18
            assert presets["shieldbox"]["example"]["w"] == 0 and presets["shieldbox"]["width"] == 33
            sample = "\n".join((
                ",".join(catalog.structuredContent["csv_columns"]),
                "spawn,90,466,0,0,0,0",
                "ground,0,466,960,74,0,0",
                "shieldbox,200,466,0,0,0,0",
                "beetle,530,466,0,0,440,650",
                "portal,850,466,0,0,0,0",
            ))
            candidate = await session.call_tool("validate_platformer_map", {"level_csv": sample})
            assert not candidate.isError and candidate.structuredContent["ok"], candidate
            invalid = await session.call_tool("validate_platformer_map", {
                "level_csv": sample.replace("shieldbox", "unknownbox"),
            })
            assert not invalid.isError and not invalid.structuredContent["ok"], invalid
            assert "unknownbox" in invalid.structuredContent["log"]

            tests = await session.call_tool("run_game_tests", {"suite": "platformer"})
            assert not tests.isError and tests.structuredContent["ok"], tests
            assert tests.structuredContent["passed"] == 1
            assert "pressure plate" in tests.structuredContent["log"]
            canopy = await session.call_tool("run_game_tests", {"suite": "canopy"})
            assert not canopy.isError and canopy.structuredContent["ok"], canopy
            assert canopy.structuredContent["passed"] >= 2

            image = await session.call_tool("capture_platformer")
            assert not image.isError, image
            png = image.content[0]
            assert png.type == "image" and png.mimeType == "image/png"
            assert base64.b64decode(png.data).startswith(b"\x89PNG\r\n\x1a\n")

            preview = await session.call_tool("move_pressure_plate", {"x": 224})
            assert not preview.isError and preview.structuredContent["valid"], preview
            assert preview.structuredContent["saved"] is False
            rejected = await session.call_tool("move_pressure_plate", {"x": 620, "apply": True})
            assert not rejected.isError and rejected.structuredContent["valid"] is False, rejected
            assert rejected.structuredContent["saved"] is False
    assert OBJECTS.read_bytes() == original
    print("MCP OK: presets, valid and invalid maps, gameplay tests, PNG and isolated edits")


if __name__ == "__main__":
    asyncio.run(main())
