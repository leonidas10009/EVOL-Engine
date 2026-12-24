#!/usr/bin/env python3
"""
EVOL Hub — Gestor Externo de Proyectos para EVOL Engine (estilo Unity Hub)
  * Historial persistente en %APPDATA%/EVOL_Engine/hub_projects.json (favoritos, búsqueda, última apertura)
  * Creación de proyectos externos en cualquier carpeta desde 8 plantillas 2D oficiales
  * Apertura directa en EVOL Studio (EVOL_Studio.exe o love.exe) con --project=<ruta>
  * Lanzador de demos técnicas, pruebas automatizadas y compilador de Release (.exe)

Uso:
  python tools/evol_hub/evol_hub.py            # Abre la interfaz gráfica de EVOL Hub
  python tools/evol_hub/evol_hub.py --selftest # Ejecuta pruebas automatizadas del núcleo
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ENGINE_ROOT = Path(__file__).resolve().parents[2]
ENGINE_VERSION = "EVOL Engine 1.1 (LÖVE 11.5)"

TEMPLATES: list[dict[str, str]] = [
    {
        "id": "topdown",
        "title": "Aventura RPG (Top-Down)",
        "genre": "Action-RPG Cenital Elevado · 8 direcciones",
        "movement": "8way",
        "accent": "#F59E0B",
        "boot_flag": "--ruins",
    },
    {
        "id": "side",
        "title": "Plataformas 2D (Side-Scroller)",
        "genre": "Plataformas / Metroidvania con Parallax y Box2D",
        "movement": "platformer",
        "accent": "#4ADE80",
        "boot_flag": "--platformer",
    },
    {
        "id": "isometric",
        "title": "Táctico Isométrico (30°)",
        "genre": "Estrategia / RPG Isométrico 120°",
        "movement": "8way",
        "accent": "#C084FC",
        "boot_flag": "--profile=isometric",
    },
    {
        "id": "dimetric45",
        "title": "Aventura Dimétrica (45°)",
        "genre": "Exploración Dimétrica 45° / Z 1.15",
        "movement": "8way",
        "accent": "#FB7185",
        "boot_flag": "--profile=dimetric45",
    },
    {
        "id": "oblique",
        "title": "Beat 'em Up (Oblicua)",
        "genre": "Acción / Brawler Proyección Caballera",
        "movement": "beatEmUp",
        "accent": "#F97316",
        "boot_flag": "--profile=oblique",
    },
    {
        "id": "top",
        "title": "Arcade Cenital 2D (Top)",
        "genre": "Arcade / Shooter 2D plano · 4 direcciones",
        "movement": "4way",
        "accent": "#38BDF8",
        "boot_flag": "--profile=top",
    },
    {
        "id": "aerial",
        "title": "Combate Aéreo (Aérea)",
        "genre": "Shooter con Altitud Z y Sombra en Suelo",
        "movement": "aerial",
        "accent": "#60A5FA",
        "boot_flag": "--profile=aerial",
    },
    {
        "id": "ruins_pbr",
        "title": "Templo PBR HD-2D (Demo Base)",
        "genre": "Iluminación diferida PBR + Terreno 6 capas + GI",
        "movement": "8way",
        "accent": "#F27A30",
        "boot_flag": "--ruins",
    },
]

TEMPLATE_BY_ID = {t["id"]: t for t in TEMPLATES}


def now_iso() -> str:
    return dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def default_hub_store_path() -> Path:
    appdata = os.environ.get("APPDATA")
    if appdata:
        return Path(appdata) / "EVOL_Engine" / "hub_projects.json"
    return ENGINE_ROOT / "appdata" / "hub_projects.json"


def default_projects_dir() -> Path:
    docs = Path.home() / "Documents" / "EVOL Projects"
    return docs


def slugify(name: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9_\-]+", "_", name.strip()).strip("_").lower()
    return s or "mi_proyecto_evol"


def read_project_manifest(project_dir: Path) -> dict | None:
    manifest_path = project_dir / "evol.project.json"
    if not manifest_path.is_file():
        return None
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def create_evol_project(
    parent_dir: Path,
    name: str,
    template_id: str = "topdown",
    resolution: str = "1280x720",
) -> Path:
    """Crea un proyecto completo de EVOL Engine en disco listo para abrir en EVOL Studio."""
    tpl = TEMPLATE_BY_ID.get(template_id, TEMPLATES[0])
    clean_name = name.strip() or tpl["title"]
    folder = parent_dir / slugify(clean_name)
    folder.mkdir(parents=True, exist_ok=True)
    for sub in ("scenes", "scripts", "assets", "prefabs"):
        (folder / sub).mkdir(exist_ok=True)

    w_str, h_str = (resolution.split("x") + ["720"])[:2]
    res_w, res_h = int(w_str), int(h_str)

    manifest = {
        "format": "evol.project",
        "version": 1,
        "name": clean_name,
        "slug": slugify(clean_name),
        "profile": tpl["id"] if tpl["id"] != "ruins_pbr" else "topdown",
        "template": tpl["id"],
        "movement": tpl["movement"],
        "engineVersion": ENGINE_VERSION,
        "resolution": {"width": res_w, "height": res_h},
        "createdAt": now_iso(),
        "startScene": "scenes/main.evol.json",
        "buildScenes": [
            {"name": "main", "title": "Escena Principal", "path": "scenes/main.evol.json", "enabled": True}
        ],
    }
    (folder / "evol.project.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    main_scene = {
        "format": "evol.scene",
        "version": 1,
        "name": "main",
        "profile": manifest["profile"],
        "entities": [
            {"id": "main_camera", "kind": "camera", "name": "MainCamera", "x": 640, "y": 360, "zoom": 1.0},
            {"id": "player_1", "kind": "player", "name": "Player", "x": 640, "y": 360},
            {"id": "light_1", "kind": "light", "name": "Luz Principal", "x": 640, "y": 300, "radius": 280, "intensity": 1.1, "color": [1.0, 0.85, 0.55]},
        ],
    }
    (folder / "scenes" / "main.evol.json").write_text(
        json.dumps(main_scene, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    controller_lua = f"""-- {clean_name} — Controlador inicial generado por EVOL Hub
local evol = require("src.engine.evol")

local PlayerController = {{
  speed = 210,
  profile = "{manifest['profile']}",
  movement = "{tpl['movement']}",
}}

function PlayerController:update(dt, input, player)
  if not (input and player) then return end
  local mx, my = input:getMoveVector()
  player.x = (player.x or 0) + mx * self.speed * dt
  player.y = (player.y or 0) + my * self.speed * dt
end

return PlayerController
"""
    (folder / "scripts" / "PlayerController.lua").write_text(controller_lua, encoding="utf-8")

    readme = f"""# {clean_name}

Proyecto creado con **EVOL Hub** para **EVOL Engine**.

- **Plantilla:** {tpl['title']} (`{tpl['id']}`)
- **Movimiento:** `{tpl['movement']}`
- **Resolución base:** `{res_w}x{res_h}`
- **Escena inicial:** `scenes/main.evol.json`
"""
    (folder / "README.md").write_text(readme, encoding="utf-8")
    return folder


class HubStore:
    """Almacén persistente del historial de proyectos de EVOL Hub."""

    def __init__(self, store_path: Path | None = None, auto_discover: bool = True) -> None:
        self.path = store_path or default_hub_store_path()
        self.projects: list[dict] = []
        self.load()
        if auto_discover:
            self.discover_builtin_projects()

    def load(self) -> None:
        if not self.path.is_file():
            self.projects = []
            return
        try:
            raw = json.loads(self.path.read_text(encoding="utf-8"))
            self.projects = raw.get("projects", []) if isinstance(raw, dict) else []
        except Exception:
            self.projects = []

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        payload = {"format": "evol.hub", "version": 1, "projects": self.projects}
        self.path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    @staticmethod
    def _norm(p: Path | str) -> str:
        return str(Path(p).resolve()).lower()

    def discover_builtin_projects(self) -> None:
        builtin_dir = ENGINE_ROOT / "projects"
        if not builtin_dir.is_dir():
            return
        changed = False
        existing = {self._norm(it["path"]) for it in self.projects if "path" in it}
        for sub in sorted(builtin_dir.iterdir()):
            if sub.is_dir() and (sub / "evol.project.json").is_file():
                key = self._norm(sub)
                if key not in existing:
                    manifest = read_project_manifest(sub) or {}
                    self.projects.append({
                        "name": manifest.get("name") or sub.name,
                        "path": str(sub.resolve()),
                        "profile": manifest.get("profile") or "topdown",
                        "engineVersion": manifest.get("engineVersion") or ENGINE_VERSION,
                        "favorite": False,
                        "lastOpened": now_iso(),
                    })
                    existing.add(key)
                    changed = True
        if changed:
            self.save()

    def add_or_touch(self, project_dir: Path | str) -> dict:
        p = Path(project_dir).resolve()
        manifest = read_project_manifest(p) or {}
        key = self._norm(p)
        for it in self.projects:
            if self._norm(it["path"]) == key:
                it["name"] = manifest.get("name") or it.get("name") or p.name
                it["profile"] = manifest.get("profile") or it.get("profile") or "topdown"
                it["lastOpened"] = now_iso()
                self.save()
                return it
        entry = {
            "name": manifest.get("name") or p.name,
            "path": str(p),
            "profile": manifest.get("profile") or "topdown",
            "engineVersion": manifest.get("engineVersion") or ENGINE_VERSION,
            "favorite": False,
            "lastOpened": now_iso(),
        }
        self.projects.append(entry)
        self.save()
        return entry

    def toggle_favorite(self, project_dir: Path | str) -> bool:
        key = self._norm(project_dir)
        for it in self.projects:
            if self._norm(it["path"]) == key:
                it["favorite"] = not bool(it.get("favorite"))
                self.save()
                return bool(it["favorite"])
        return False

    def remove(self, project_dir: Path | str) -> bool:
        key = self._norm(project_dir)
        before = len(self.projects)
        self.projects = [it for it in self.projects if self._norm(it["path"]) != key]
        if len(self.projects) != before:
            self.save()
            return True
        return False

    def list(self, query: str = "") -> list[dict]:
        q = query.strip().lower()
        out = []
        for it in self.projects:
            hay = f"{it.get('name', '')} {it.get('path', '')} {it.get('profile', '')}".lower()
            if not q or q in hay:
                row = dict(it)
                row["exists"] = Path(it["path"]).is_dir()
                out.append(row)
        out.sort(key=lambda r: (0 if r.get("favorite") else 1, -(dt.datetime.strptime(r.get("lastOpened", "2000-01-01 00:00:00"), "%Y-%m-%d %H:%M:%S").timestamp())))
        return out


def resolve_engine_launcher() -> tuple[list[str], str]:
    """Devuelve el comando base para lanzar EVOL Studio (prioriza EVOL_Engine.exe, EVOL_Studio.exe o love.exe)."""
    for rel, label in (
        (("dist", "EVOL_Engine", "EVOL_Engine.exe"), "EVOL_Engine.exe"),
        (("dist", "EVOL_Studio", "EVOL_Studio.exe"), "EVOL_Studio.exe"),
    ):
        cand = ENGINE_ROOT.joinpath(*rel)
        if cand.is_file():
            return [str(cand)], label
    love_exe = ENGINE_ROOT / "tools" / "love-11.5" / "love-11.5-win64" / "love.exe"
    if love_exe.is_file():
        return [str(love_exe), str(ENGINE_ROOT)], "love.exe"
    return ["love", str(ENGINE_ROOT)], "love (PATH)"


def launch_project_in_studio(project_dir: Path | str) -> subprocess.Popen:
    base_cmd, _ = resolve_engine_launcher()
    cmd = base_cmd + ["--ruins", "--studio", f"--project={str(Path(project_dir).resolve())}"]
    return subprocess.Popen(cmd, cwd=str(ENGINE_ROOT))


def launch_engine_mode(extra_args: list[str]) -> subprocess.Popen:
    love_exe = ENGINE_ROOT / "tools" / "love-11.5" / "love-11.5-win64" / "love.exe"
    if love_exe.is_file():
        cmd = [str(love_exe), str(ENGINE_ROOT)] + extra_args
    else:
        base_cmd, _ = resolve_engine_launcher()
        cmd = base_cmd + extra_args
    return subprocess.Popen(cmd, cwd=str(ENGINE_ROOT))


# === Interfaz Gráfica Dark Pro (tkinter) ===

def run_gui() -> int:
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk

    BG = "#0E1016"
    PANEL = "#171A23"
    CARD = "#1E222E"
    HEADER = "#242938"
    ACCENT = "#F27A30"
    BLUE = "#52ADFF"
    GREEN = "#3DC770"
    TEXT = "#E4E8F0"
    MUTED = "#8F96A8"

    store = HubStore()
    root = tk.Tk()
    root.title("EVOL Hub — Gestor de Proyectos EVOL Engine")
    root.geometry("1040x660")
    root.minsize(880, 560)
    root.configure(bg=BG)

    icon_png = ENGINE_ROOT / "assets" / "branding" / "evol-engine-icon.png"
    if icon_png.is_file():
        try:
            img_icon = tk.PhotoImage(file=str(icon_png))
            root.iconphoto(True, img_icon)
        except Exception:
            pass

    style = ttk.Style(root)
    style.theme_use("clam")
    style.configure("Treeview", background=CARD, foreground=TEXT, fieldbackground=CARD, rowheight=34, borderwidth=0, font=("Segoe UI", 10))
    style.configure("Treeview.Heading", background=HEADER, foreground=MUTED, relief="flat", font=("Segoe UI", 9, "bold"))
    style.map("Treeview", background=[("selected", "#2E568E")], foreground=[("selected", "#FFFFFF")])

    # Sidebar izquierda estilo Unity Hub
    sidebar = tk.Frame(root, bg=PANEL, width=210)
    sidebar.pack(side="left", fill="y")
    sidebar.pack_propagate(False)

    brand = tk.Frame(sidebar, bg=PANEL)
    brand.pack(fill="x", padx=14, pady=(16, 18))
    tk.Label(brand, text="EVOL Hub", bg=PANEL, fg=ACCENT, font=("Segoe UI", 15, "bold")).pack(anchor="w")
    tk.Label(brand, text=ENGINE_VERSION, bg=PANEL, fg=MUTED, font=("Segoe UI", 8)).pack(anchor="w")

    content = tk.Frame(root, bg=BG)
    content.pack(side="right", fill="both", expand=True)

    status_var = tk.StringVar(value=f"Motor detectado: {resolve_engine_launcher()[1]} · Historial: {store.path}")
    status_bar = tk.Label(content, textvariable=status_var, bg="#0B0C11", fg=MUTED, anchor="w", padx=12, pady=5, font=("Segoe UI", 8))
    status_bar.pack(side="bottom", fill="x")

    pages: dict[str, tk.Frame] = {}
    nav_btns: dict[str, tk.Button] = {}

    def show_page(key: str) -> None:
        for k, fr in pages.items():
            fr.pack_forget()
            nav_btns[k].configure(bg=PANEL, fg=MUTED)
        pages[key].pack(fill="both", expand=True, padx=18, pady=16)
        nav_btns[key].configure(bg="#262C3D", fg="#FFFFFF")

    def add_nav(key: str, label: str) -> None:
        btn = tk.Button(
            sidebar, text="  " + label, anchor="w", bg=PANEL, fg=MUTED,
            activebackground="#2E364B", activeforeground="#FFFFFF",
            relief="flat", bd=0, padx=12, pady=10, font=("Segoe UI", 10, "bold"),
            cursor="hand2", command=lambda: show_page(key),
        )
        btn.pack(fill="x", padx=8, pady=2)
        nav_btns[key] = btn

    add_nav("projects", "Proyectos")
    add_nav("new", "+ Nuevo Proyecto")
    add_nav("demos", "Demos y Motor")

    # === PÁGINA 1: PROYECTOS (HISTORIAL) ===
    pg_proj = tk.Frame(content, bg=BG)
    pages["projects"] = pg_proj

    top_row = tk.Frame(pg_proj, bg=BG)
    top_row.pack(fill="x", pady=(0, 12))
    tk.Label(top_row, text="Proyectos Recientes", bg=BG, fg=TEXT, font=("Segoe UI", 16, "bold")).pack(side="left")

    search_var = tk.StringVar()
    search_entry = tk.Entry(top_row, textvariable=search_var, bg=CARD, fg=TEXT, insertbackground=TEXT, relief="flat", width=26, font=("Segoe UI", 10))
    search_entry.pack(side="left", padx=(24, 8), ipady=5)

    def make_btn(parent, text, cmd, bg_col=HEADER, fg_col=TEXT):
        return tk.Button(parent, text=text, command=cmd, bg=bg_col, fg=fg_col, activebackground=BLUE, activeforeground="#0B0C10", relief="flat", bd=0, padx=12, pady=6, font=("Segoe UI", 9, "bold"), cursor="hand2")

    make_btn(top_row, "+ Nuevo Proyecto", lambda: show_page("new"), ACCENT, "#0B0C10").pack(side="right", padx=(6, 0))

    def add_from_disk():
        chosen = filedialog.askdirectory(title="Seleccionar carpeta de proyecto EVOL")
        if chosen:
            entry = store.add_or_touch(chosen)
            refresh_projects()
            status_var.set(f"Proyecto añadido al historial: {entry['name']}")

    make_btn(top_row, "Añadir desde disco...", add_from_disk, HEADER, TEXT).pack(side="right")

    cols = ("fav", "name", "profile", "lastOpened", "path")
    tree = ttk.Treeview(pg_proj, columns=cols, show="headings", selectmode="browse")
    tree.heading("fav", text="★")
    tree.heading("name", text="Proyecto")
    tree.heading("profile", text="Perfil 2D")
    tree.heading("lastOpened", text="Última apertura")
    tree.heading("path", text="Ubicación")
    tree.column("fav", width=36, anchor="center", stretch=False)
    tree.column("name", width=210, anchor="w")
    tree.column("profile", width=110, anchor="center")
    tree.column("lastOpened", width=145, anchor="center")
    tree.column("path", width=320, anchor="w")
    tree.pack(fill="both", expand=True)

    row_paths: dict[str, str] = {}

    def refresh_projects(*_):
        for iid in tree.get_children():
            tree.delete(iid)
        row_paths.clear()
        for idx, it in enumerate(store.list(search_var.get())):
            iid = f"p_{idx}"
            star = "★" if it.get("favorite") else "☆"
            suffix = "" if it.get("exists") else " (no encontrado)"
            tree.insert("", "end", iid=iid, values=(star, it["name"] + suffix, it.get("profile", "topdown"), it.get("lastOpened", ""), it["path"]))
            row_paths[iid] = it["path"]

    search_var.trace_add("write", refresh_projects)

    def selected_project_path() -> str | None:
        sel = tree.selection()
        return row_paths.get(sel[0]) if sel else None

    def open_selected():
        p = selected_project_path()
        if not p:
            messagebox.showinfo("EVOL Hub", "Selecciona un proyecto de la lista.")
            return
        if not Path(p).is_dir():
            messagebox.showwarning("EVOL Hub", f"La carpeta ya no existe:\n{p}")
            return
        store.add_or_touch(p)
        refresh_projects()
        launch_project_in_studio(p)
        status_var.set(f"Abriendo en EVOL Studio: {p}")

    def toggle_fav_selected():
        p = selected_project_path()
        if p:
            store.toggle_favorite(p)
            refresh_projects()

    def reveal_selected():
        p = selected_project_path()
        if p and Path(p).is_dir():
            os.startfile(p)  # type: ignore[attr-defined]

    def remove_selected():
        p = selected_project_path()
        if p and store.remove(p):
            refresh_projects()
            status_var.set("Proyecto quitado del historial (archivos conservados en disco).")

    tree.bind("<Double-1>", lambda _e: open_selected())

    act_bar = tk.Frame(pg_proj, bg=BG)
    act_bar.pack(fill="x", pady=(10, 0))
    make_btn(act_bar, "▶ Abrir en EVOL Studio", open_selected, GREEN, "#08120B").pack(side="left", padx=(0, 8))
    make_btn(act_bar, "★ Favorito", toggle_fav_selected, HEADER, "#FFC257").pack(side="left", padx=(0, 8))
    make_btn(act_bar, "Abrir Carpeta", reveal_selected, HEADER, TEXT).pack(side="left", padx=(0, 8))
    make_btn(act_bar, "Quitar del historial", remove_selected, "#3A2024", "#FF8A80").pack(side="right")

    # === PÁGINA 2: NUEVO PROYECTO ===
    pg_new = tk.Frame(content, bg=BG)
    pages["new"] = pg_new

    tk.Label(pg_new, text="Crear Nuevo Proyecto EVOL", bg=BG, fg=TEXT, font=("Segoe UI", 16, "bold")).pack(anchor="w", pady=(0, 12))

    tpl_var = tk.StringVar(value="topdown")
    tpl_grid = tk.Frame(pg_new, bg=BG)
    tpl_grid.pack(fill="x", pady=(0, 14))
    tpl_cards: dict[str, tk.Frame] = {}

    def select_tpl(tid: str):
        tpl_var.set(tid)
        for k, fr in tpl_cards.items():
            fr.configure(highlightbackground=ACCENT if k == tid else "#2A3042", highlightthickness=2 if k == tid else 1)

    for idx, tpl in enumerate(TEMPLATES):
        r, c = divmod(idx, 2)
        card = tk.Frame(tpl_grid, bg=CARD, padx=12, pady=8, cursor="hand2", highlightbackground="#2A3042", highlightthickness=1)
        card.grid(row=r, column=c, sticky="ew", padx=5, pady=5)
        tpl_grid.columnconfigure(c, weight=1)
        l1 = tk.Label(card, text=tpl["title"], bg=CARD, fg=tpl["accent"], font=("Segoe UI", 10, "bold"), anchor="w")
        l1.pack(fill="x")
        l2 = tk.Label(card, text=tpl["genre"], bg=CARD, fg=MUTED, font=("Segoe UI", 8), anchor="w")
        l2.pack(fill="x")
        for wdg in (card, l1, l2):
            wdg.bind("<Button-1>", lambda _e, tid=tpl["id"]: select_tpl(tid))
        tpl_cards[tpl["id"]] = card
    select_tpl("topdown")

    form = tk.Frame(pg_new, bg=PANEL, padx=16, pady=14)
    form.pack(fill="x")

    tk.Label(form, text="Nombre del proyecto:", bg=PANEL, fg=TEXT, font=("Segoe UI", 9, "bold")).grid(row=0, column=0, sticky="w", pady=4)
    name_var = tk.StringVar(value="Mi_Juego_EVOL")
    tk.Entry(form, textvariable=name_var, bg=CARD, fg=TEXT, insertbackground=TEXT, relief="flat", width=36, font=("Segoe UI", 10)).grid(row=0, column=1, sticky="ew", padx=10, ipady=4)

    tk.Label(form, text="Ubicación en disco:", bg=PANEL, fg=TEXT, font=("Segoe UI", 9, "bold")).grid(row=1, column=0, sticky="w", pady=4)
    loc_var = tk.StringVar(value=str(default_projects_dir()))
    tk.Entry(form, textvariable=loc_var, bg=CARD, fg=TEXT, insertbackground=TEXT, relief="flat", width=36, font=("Segoe UI", 10)).grid(row=1, column=1, sticky="ew", padx=10, ipady=4)

    def browse_loc():
        d = filedialog.askdirectory(title="Elegir carpeta base para el nuevo proyecto")
        if d:
            loc_var.set(d)

    make_btn(form, "Examinar...", browse_loc).grid(row=1, column=2, padx=(4, 0))

    tk.Label(form, text="Resolución base:", bg=PANEL, fg=TEXT, font=("Segoe UI", 9, "bold")).grid(row=2, column=0, sticky="w", pady=4)
    res_var = tk.StringVar(value="1280x720")
    ttk.Combobox(form, textvariable=res_var, values=("1280x720", "1920x1080", "960x540", "640x360"), state="readonly", width=18).grid(row=2, column=1, sticky="w", padx=10)
    form.columnconfigure(1, weight=1)

    def do_create(open_now: bool):
        try:
            folder = create_evol_project(Path(loc_var.get()), name_var.get(), tpl_var.get(), res_var.get())
            entry = store.add_or_touch(folder)
            refresh_projects()
            status_var.set(f"Proyecto creado: {folder}")
            if open_now:
                launch_project_in_studio(folder)
            show_page("projects")
        except Exception as exc:
            messagebox.showerror("Error al crear proyecto", str(exc))

    btn_row = tk.Frame(pg_new, bg=BG)
    btn_row.pack(fill="x", pady=(12, 0))
    make_btn(btn_row, "Crear y Abrir en EVOL Studio", lambda: do_create(True), ACCENT, "#0B0C10").pack(side="right", padx=(8, 0))
    make_btn(btn_row, "Solo Crear", lambda: do_create(False), HEADER, TEXT).pack(side="right")

    # === PÁGINA 3: DEMOS Y MOTOR ===
    pg_demos = tk.Frame(content, bg=BG)
    pages["demos"] = pg_demos
    tk.Label(pg_demos, text="Demos Técnicas y Herramientas del Motor", bg=BG, fg=TEXT, font=("Segoe UI", 16, "bold")).pack(anchor="w", pady=(0, 12))

    demos_list = [
        ("EVOL Studio IDE (Templo PBR --ruins)", ["--ruins", "--studio"], ACCENT),
        ("Demo Plataformas 2D (--platformer)", ["--platformer"], GREEN),
        ("Demo Ruinas del Dosel (--canopy)", ["--canopy"], BLUE),
        ("Laboratorio de Física Box2D (--physics-lab)", ["--physics-lab"], BLUE),
        ("Laboratorio Radiance GI (--radiance-lab)", ["--radiance-lab"], "#C084FC"),
        ("Galería de Perfiles de Vista 2D (--profiles-ui)", ["--ruins", "--profiles-ui"], "#38BDF8"),
    ]
    for title, args, col in demos_list:
        row = tk.Frame(pg_demos, bg=CARD, padx=14, pady=10)
        row.pack(fill="x", pady=4)
        tk.Label(row, text=title, bg=CARD, fg=TEXT, font=("Segoe UI", 10, "bold")).pack(side="left")
        make_btn(row, "Lanzar", lambda a=args: launch_engine_mode(a), col, "#0B0C10").pack(side="right")

    refresh_projects()
    show_page("projects")
    root.mainloop()
    return 0


def run_selftest() -> int:
    with tempfile.TemporaryDirectory(prefix="evol_hub_test_") as tmp:
        tmp_path = Path(tmp)
        store_file = tmp_path / "hub_projects.json"
        store = HubStore(store_path=store_file, auto_discover=False)

        # 1. Crear proyecto externo en carpeta temporal
        proj = create_evol_project(tmp_path, "Mi RPG Prueba", "isometric", "1920x1080")
        assert (proj / "evol.project.json").is_file()
        assert (proj / "scenes" / "main.evol.json").is_file()
        assert (proj / "scripts" / "PlayerController.lua").is_file()
        manifest = read_project_manifest(proj)
        assert manifest and manifest["name"] == "Mi RPG Prueba" and manifest["profile"] == "isometric"
        assert manifest["resolution"]["width"] == 1920

        # 2. Historial, favoritos, búsqueda y persistencia
        store.add_or_touch(proj)
        proj2 = create_evol_project(tmp_path, "Aventura Side", "side", "1280x720")
        store.add_or_touch(proj2)
        store.toggle_favorite(proj)
        listed = store.list()
        assert len(listed) == 2 and listed[0]["name"] == "Mi RPG Prueba" and listed[0]["favorite"] is True
        assert len(store.list("isometric")) == 1

        # Recargar desde disco
        store2 = HubStore(store_path=store_file, auto_discover=False)
        assert len(store2.list()) == 2
        assert store2.remove(proj2) is True
        assert len(store2.list()) == 1

    print("EVOL_HUB_SELFTEST_OK")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="EVOL Hub — Gestor externo de proyectos EVOL Engine")
    ap.add_argument("--selftest", action="store_true", help="Ejecutar verificación automatizada del núcleo")
    args = ap.parse_args()
    if args.selftest:
        return run_selftest()
    return run_gui()


if __name__ == "__main__":
    raise SystemExit(main())
