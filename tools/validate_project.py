#!/usr/bin/env python3
"""Статическая проверка проекта Godot без запуска движка.

Что проверяется:
  1. project.godot: main_scene, автозагрузки, input-действия, секции.
  2. Все res:// пути из preload/load/export_presets/.tscn существуют.
  3. GDScript: баланс скобок, отступы (только табы), запрет пробельных отступов,
     дубликаты func внутри файла, уникальность class_name.
  4. Контракты: вызовы методов/свойств автозагрузок и известных типов
     (world, security, director, brain, rig, nav, hud, cameras, menu ...)
     должны существовать в соответствующем скрипте.
  5. Сигналы: X.signal_name.connect(...) — сигнал объявлен в классе X.
  6. .tscn: корректные ext_resource и node-секции.

Код возврата: 0 — ошибок нет, 1 — есть ошибки.
"""
from __future__ import annotations

import json
import os
import re
import sys
from dataclasses import dataclass, field

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

BUILTIN_TYPES = {
    "Node", "Node2D", "Node3D", "Control", "CanvasLayer", "Resource", "RefCounted",
    "Object", "Reference", "Camera3D", "MeshInstance3D", "MultiMeshInstance3D",
    "Label3D", "SpotLight3D", "OmniLight3D", "DirectionalLight3D", "WorldEnvironment",
    "Environment", "StandardMaterial3D", "ShaderMaterial", "BoxMesh", "PlaneMesh",
    "CylinderMesh", "SphereMesh", "TorusMesh", "QuadMesh", "CapsuleMesh",
    "ArrayMesh", "MultiMesh", "Skeleton3D", "AnimationPlayer", "AnimationTree",
    "CharacterBody3D", "StaticBody3D", "Area3D", "RigidBody3D", "RayCast3D",
    "CPUParticles3D", "GPUParticles3D", "AudioStreamPlayer", "AudioStreamPlayer3D",
    "Timer", "Tween", "Theme", "StyleBoxFlat", "Label", "Button", "Panel",
    "PanelContainer", "VBoxContainer", "HBoxContainer", "GridContainer",
    "ColorRect", "TextureRect", "ProgressBar", "HSlider", "CheckButton",
    "OptionButton", "LineEdit", "RichTextLabel", "MarginContainer", "TextureButton",
    "AStar3D", "NoiseTexture2D", "FastNoiseLite", "Gradient", "GradientTexture2D",
    "AudioStreamWAV", "Image", "ImageTexture", "Viewport", "SubViewport",
    "Sprite3D", "AcceptDialog", "ConfirmationDialog", "FileDialog",
}

errors: list[str] = []
warnings: list[str] = []


def err(msg: str) -> None:
    errors.append(msg)


def warn(msg: str) -> None:
    warnings.append(msg)


# --------------------------------------------------------------- разбор файлов

@dataclass
class Script:
    path: str
    rel: str
    text: str
    extends: str = ""
    class_name: str = ""
    funcs: dict[str, int] = field(default_factory=dict)
    signals: set[str] = field(default_factory=set)
    vars: set[str] = field(default_factory=set)
    consts: set[str] = field(default_factory=set)
    calls: list[tuple[int, str, str]] = field(default_factory=list)  # (line, obj, method)
    preloads: list[tuple[int, str]] = field(default_factory=list)


FUNC_RE = re.compile(r"^\s*(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
SIGNAL_RE = re.compile(r"^\s*signal\s+([A-Za-z_][A-Za-z0-9_]*)")
CLASS_RE = re.compile(r"^\s*class_name\s+([A-Za-z_][A-Za-z0-9_]*)")
EXTENDS_RE = re.compile(r"^\s*extends\s+([A-Za-z_][A-Za-z0-9_]*)")
VAR_RE = re.compile(r"^\s*(?:@onready\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)")
CONST_RE = re.compile(r"^\s*const\s+([A-Za-z_][A-Za-z0-9_]*)")
PATH_RE = re.compile(r'(?:preload|load)\(\s*"(res://[^"]+)"')
CALL_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)\s*\(")
CONNECT_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*connect\s*\(")


def strip_strings_and_comments(line: str) -> str:
    out = []
    i = 0
    quote = ""
    while i < len(line):
        ch = line[i]
        if quote:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = ""
            i += 1
            continue
        if ch in "\"'":
            quote = ch
            i += 1
            continue
        if ch == "#":
            break
        out.append(ch)
        i += 1
    return "".join(out)


def check_balance(script: Script) -> None:
    stack: list[tuple[str, int]] = []
    pairs = {")": "(", "]": "[", "}": "{"}
    for lineno, raw in enumerate(script.text.splitlines(), 1):
        line = strip_strings_and_comments(raw)
        for ch in line:
            if ch in "([{":
                stack.append((ch, lineno))
            elif ch in ")]}":
                if not stack:
                    err(f"{script.rel}:{lineno}: лишняя закрывающая скобка '{ch}'")
                else:
                    opener, oline = stack.pop()
                    if pairs[ch] != opener:
                        err(f"{script.rel}:{lineno}: '{ch}' закрывает '{opener}' из строки {oline}")
    for opener, oline in stack:
        err(f"{script.rel}:{oline}: незакрытая скобка '{opener}'")


def check_indentation(script: Script) -> None:
    for lineno, raw in enumerate(script.text.splitlines(), 1):
        if not raw.strip():
            continue
        stripped = raw.lstrip(" \t")
        indent = raw[: len(raw) - len(stripped)]
        if " " in indent and "\t" in indent:
            err(f"{script.rel}:{lineno}: смешаны табы и пробелы в отступе")
        elif indent.startswith(" ") and stripped and not raw.startswith(" "):
            pass
        elif indent.startswith("      "):
            err(f"{script.rel}:{lineno}: пробельный отступ (в проекте только табы)")


def parse_script(path: str) -> Script:
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    rel = os.path.relpath(path, ROOT)
    script = Script(path=path, rel=rel, text=text)
    for lineno, raw in enumerate(text.splitlines(), 1):
        code = strip_strings_and_comments(raw)
        if not code.strip():
            continue
        m = CLASS_RE.match(code)
        if m:
            script.class_name = m.group(1)
        m = EXTENDS_RE.match(code)
        if m:
            script.extends = m.group(1)
        m = FUNC_RE.match(code)
        if m:
            name = m.group(1)
            if name in script.funcs:
                err(f"{rel}:{lineno}: функция '{name}' уже объявлена в строке {script.funcs[name]}")
            script.funcs[name] = lineno
        m = SIGNAL_RE.match(code)
        if m:
            script.signals.add(m.group(1))
        m = VAR_RE.match(code)
        if m:
            script.vars.add(m.group(1))
        m = CONST_RE.match(code)
        if m:
            script.consts.add(m.group(1))
        for pm in PATH_RE.finditer(code):
            script.preloads.append((lineno, pm.group(1)))
        for cm in CALL_RE.finditer(code):
            obj, method = cm.group(1), cm.group(2)
            if obj in {"res", "preload", "load", "self"}:
                continue
            script.calls.append((lineno, obj, method))
    return script


def find_scripts() -> list[Script]:
    scripts = []
    for dirpath, _dirnames, filenames in os.walk(ROOT):
        if any(part in dirpath for part in (".git", ".godot", "build", "node_modules")):
            continue
        for fn in filenames:
            if fn.endswith(".gd"):
                scripts.append(parse_script(os.path.join(dirpath, fn)))
    return scripts


# --------------------------------------------------------------- проверки проекта

def check_project_godot() -> dict:
    path = os.path.join(ROOT, "project.godot")
    if not os.path.exists(path):
        err("project.godot отсутствует")
        return {}
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    info = {"autoloads": {}, "main_scene": "", "input": []}
    section = ""
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if section == "autoload":
            info["autoloads"][key] = value.strip('"').lstrip("*")
        elif section == "application" and key == "run/main_scene":
            info["main_scene"] = value.strip('"')
        elif section == "input":
            info["input"].append(key)
    if not info["main_scene"]:
        err("project.godot: не задан run/main_scene")
    elif not os.path.exists(os.path.join(ROOT, info["main_scene"].replace("res://", ""))):
        err(f"project.godot: main_scene не существует: {info['main_scene']}")
    for name, rel in info["autoloads"].items():
        if not os.path.exists(os.path.join(ROOT, rel.replace("res://", ""))):
            err(f"project.godot: автозагрузка {name} указывает на отсутствующий {rel}")
    # Баланс секций: каждое Object(...) в input должно закрываться.
    depth = 0
    for ch in text:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth < 0:
                err("project.godot: лишняя ')' в описании input")
                depth = 0
    if depth != 0:
        err("project.godot: несбалансированные скобки в описании input")
    return info


def check_tscn() -> None:
    for dirpath, _dirnames, filenames in os.walk(ROOT):
        if any(part in dirpath for part in (".git", ".godot", "build")):
            continue
        for fn in filenames:
            if not fn.endswith(".tscn"):
                continue
            path = os.path.join(dirpath, fn)
            rel = os.path.relpath(path, ROOT)
            with open(path, encoding="utf-8") as fh:
                text = fh.read()
            if 'format=3' not in text:
                warn(f"{rel}: не указан format=3 (Godot 4)")
            if "[gd_scene" not in text:
                err(f"{rel}: нет заголовка [gd_scene]")
            for m in re.finditer(r'path="(res://[^"]+)"', text):
                if not os.path.exists(os.path.join(ROOT, m.group(1).replace("res://", ""))):
                    err(f"{rel}: ext_resource не существует: {m.group(1)}")
            for m in re.finditer(r'\[ext_resource[^\]]*id="([^"]+)"', text):
                if f'ExtResource("{m.group(1)}")' not in text:
                    warn(f"{rel}: ext_resource id={m.group(1)} не используется")
            if "script = ExtResource" not in text and "type=\"Node\"" in text:
                warn(f"{rel}: сцена без скрипта — проверьте, что это задумано")


def check_paths(scripts: list[Script]) -> None:
    for s in scripts:
        for lineno, res in s.preloads:
            target = res.replace("res://", "")
            if not os.path.exists(os.path.join(ROOT, target)):
                err(f"{s.rel}:{lineno}: путь не существует: {res}")
    export_path = os.path.join(ROOT, "export_presets.cfg")
    if os.path.exists(export_path):
        with open(export_path, encoding="utf-8") as fh:
            text = fh.read()
        for m in re.finditer(r'^res://[^"]+$', text, re.MULTILINE):
            pass
        for m in re.finditer(r'"(res://[^"]+)"', text):
            target = m.group(1).replace("res://", "")
            if target and not os.path.exists(os.path.join(ROOT, target)) and "*" not in target:
                warn(f"export_presets.cfg: путь не существует: {m.group(1)}")


OBJECT_CLASSES = {
    "world": "TheatreWorld",
    "security": "SecuritySystem",
    "director": "NightDirector",
    "controller": "OfficeController",
    "brain": "MascotBrain",
    "rig": "MascotRig",
    "nav": "TheatreNav",
    "hud": "GameHud",
    "cameras": "CamerasUi",
    "menu": "MainMenu",
    "settings_menu": "SettingsMenu",
    "pause_menu": "PauseMenu",
    "night_end": "NightEndScreen",
    "map": "CameraMap",
    "_map": "CameraMap",
    "_feed_material": "ShaderMaterial",
}

KNOWN_OBJECT_METHODS = {
    "ShaderMaterial": {"set_shader_parameter", "get_shader_parameter", "set_shader", "duplicate"},
}

NODE_VARS = {"brain", "rig", "world", "security", "director", "controller", "hud",
             "cameras", "menu", "settings_menu", "pause_menu", "night_end", "nav",
             "map", "_map"}

NODE_METHODS = {
    "set_process", "set_physics_process", "set_process_input", "set_process_unhandled_input",
    "is_inside_tree", "is_queued_for_deletion", "is_node_ready",
    "set_process_mode", "is_inside_tree", "get_tree", "add_child", "remove_child",
    "queue_free", "get_node", "get_parent", "duplicate", "connect", "emit", "emit_signal",
    "is_connected", "disconnect", "get_children", "find_child", "has_node", "set_meta",
    "get_meta", "has_meta", "to_local", "to_global", "look_at", "rotate_y", "translate",
    "is_instance_valid", "call_deferred", "call", "notify_property_list_changed",
    "set_deferred", "get_class", "is_class", "print_tree", "print_tree_pretty",
    "create_tween", "create_timer", "propagate_call", "get_viewport",
}

AUTOLOAD_METHODS_EXTRA = {
    "GameState": {"new"},
}


def build_class_index(scripts: list[Script], autoloads: dict) -> dict[str, Script]:
    index: dict[str, Script] = {}
    for s in scripts:
        if s.class_name:
            index[s.class_name] = s
        index[os.path.basename(s.path)[:-3]] = s
    for name, rel in autoloads.items():
        clean = rel.replace("res://", "")
        for s in scripts:
            if os.path.abspath(os.path.join(ROOT, clean)) == os.path.abspath(s.path):
                index[name] = s
    return index


def check_contracts(scripts: list[Script], index: dict[str, Script]) -> None:
    for s in scripts:
        for lineno, obj, method in s.calls:
            target = OBJECT_CLASSES.get(obj)
            if target is None:
                continue
            cls = index.get(target)
            if cls is None:
                if target in BUILTIN_TYPES:
                    continue
                err(f"{s.rel}:{lineno}: неизвестный класс '{target}' для объекта '{obj}'")
                continue
            if method in cls.funcs or method in cls.vars or method in cls.signals or method in cls.consts:
                continue
            if method in KNOWN_OBJECT_METHODS.get(target, set()):
                continue
            if obj in NODE_VARS and method in NODE_METHODS:
                continue
            if target == "ShaderMaterial" and method.startswith(("set_", "get_", "duplicate")):
                continue
            err(f"{s.rel}:{lineno}: {obj}.{method}() — нет такого метода/свойства в {cls.rel}")
        # Сигналы.
        for lineno, obj, sig in [
            (ln, m.group(1), m.group(2))
            for ln, raw in enumerate(s.text.splitlines(), 1)
            for m in [CONNECT_RE.search(strip_strings_and_comments(raw))]
            if m
        ]:
            target = OBJECT_CLASSES.get(obj)
            if target is None:
                continue
            cls = index.get(target)
            if cls is None:
                continue
            if sig in cls.signals or sig in cls.vars or sig in cls.funcs:
                continue
            err(f"{s.rel}:{lineno}: {obj}.{sig}.connect — нет сигнала/свойства '{sig}' в {cls.rel}")


def check_autoloads(scripts: list[Script], index: dict[str, Script], autoloads: dict) -> None:
    for s in scripts:
        for lineno, obj, method in s.calls:
            if obj not in autoloads:
                continue
            cls = index.get(obj)
            if cls is None:
                err(f"{s.rel}:{lineno}: автозагрузка '{obj}' не найдена")
                continue
            if method in cls.funcs or method in cls.vars or method in cls.consts or method in cls.signals:
                continue
            if method in AUTOLOAD_METHODS_EXTRA.get(obj, set()):
                continue
            err(f"{s.rel}:{lineno}: {obj}.{method}() не объявлен в {cls.rel}")


def check_class_names(scripts: list[Script]) -> None:
    seen: dict[str, str] = {}
    for s in scripts:
        if not s.class_name:
            continue
        if s.class_name in seen:
            err(f"class_name '{s.class_name}' объявлен дважды: {seen[s.class_name]} и {s.rel}")
        seen[s.class_name] = s.rel
        if not s.extends:
            warn(f"{s.rel}: class_name без extends")


def check_scene_paths_in_code(scripts: list[Script]) -> None:
    # Пути вида "res://..." в строках (например, shader) тоже должны существовать.
    pattern = re.compile(r'"(res://[^"]+\.(?:gdshader|gd|tscn|tres|json))"')
    for s in scripts:
        for lineno, raw in enumerate(s.text.splitlines(), 1):
            for m in pattern.finditer(raw):
                target = m.group(1).replace("res://", "")
                if not os.path.exists(os.path.join(ROOT, target)):
                    err(f"{s.rel}:{lineno}: файл не найден: {m.group(1)}")


def check_godot4_apis(scripts: list[Script]) -> None:
    """Ловушки Godot 3 -> 4 и типичные опечатки."""
    banned = {
        r"\.instance\(": "instance() -> instantiate()",
        r"\.get_node\(\s*\"": "(проверьте путь узла вручную)",
        r"\bOS\.window": "OS.window_* -> DisplayServer.window_*",
        r"\.set_as_toplevel\(": "set_as_toplevel -> top_level",
        r"\byield\(": "yield -> await",
        r"\bprint_debug\b(?!\()": "",
        r"KinematicBody": "KinematicBody -> CharacterBody3D",
        r"Spatial\b": "Spatial -> Node3D",
        r"\bPoolStringArray\b": "PoolStringArray -> PackedStringArray",
        r"\bPoolVector3Array\b": "PoolVector3Array -> PackedVector3Array",
        r"\bSpatialMaterial\b": "SpatialMaterial -> StandardMaterial3D",
    }
    for s in scripts:
        for lineno, raw in enumerate(s.text.splitlines(), 1):
            code = strip_strings_and_comments(raw)
            for pattern, hint in banned.items():
                if re.search(pattern, code):
                    if hint:
                        warn(f"{s.rel}:{lineno}: возможно устаревший API: {hint}")




BUILTIN_FUNCS = {
    # язык и математика
    "print", "printt", "prints", "printerr", "print_rich", "push_warning", "push_error",
    "clamp", "clampf", "clampi", "lerp", "lerpf", "lerp_angle", "angle_difference",
    "abs", "absf", "absi", "min", "minf", "mini", "max", "maxf", "maxi", "sign", "signf",
    "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sqrt", "pow", "exp", "log",
    "fmod", "fposmod", "posmod", "wrap", "wrapf", "wrapi", "snapped", "snappedf",
    "deg_to_rad", "rad_to_deg", "round", "roundi", "floor", "floori", "ceil", "ceili",
    "int", "float", "str", "bool", "len", "range", "hash", "typeof", "is_nan", "is_inf",
    "is_instance_valid", "is_equal_approx", "is_zero_approx", "weakref", "load", "preload",
    "is_inside_tree", "is_queued_for_deletion", "is_node_ready", "is_visible_in_tree",
    "randf", "randi", "randf_range", "randi_range", "randomize", "seed_value",
    "linear_to_db", "db_to_linear", "smoothstep", "stepify", "ease", "move_toward",
    "Assert", "assert", "breakpoint", "char", "ord", "var_to_str", "str_to_var",
    # Node / Node3D / CanvasItem
    "set_process", "set_physics_process", "set_process_input", "set_process_unhandled_input",
    "set_process_mode", "is_processing", "get_tree", "add_child", "remove_child",
    "queue_free", "get_node", "get_node_or_null", "has_node", "get_parent", "get_children",
    "get_child", "get_child_count", "find_child", "find_children", "duplicate", "connect",
    "disconnect", "is_connected", "emit_signal", "call_deferred", "callv", "call",
    "set_deferred", "get", "set", "free", "instantiate", "create_tween", "create_timer",
    "get_viewport", "get_window", "look_at", "to_local", "to_global", "rotate_y",
    "translate", "translate_object_local", "apply_scale", "get_path", "get_index",
    "propagate_call", "notify_property_list_changed", "queue_redraw", "update_configuration_warnings",
    "draw_rect", "draw_line", "draw_circle", "draw_arc", "draw_string", "draw_texture_rect",
    "get_theme_default_font", "get_theme_font", "get_theme_stylebox", "get_theme_color",
    "add_theme_font_size_override", "add_theme_color_override", "add_theme_stylebox_override",
    "add_theme_constant_override", "add_theme_font_override", "has_theme_stylebox_override",
    "get_theme_stylebox_override", "set_anchors_preset", "set_anchors_and_offsets_preset",
    "set_offsets_preset", "grab_focus", "release_focus", "has_focus", "accept_event",
    "set_input_as_handled", "is_action_pressed", "is_action_just_pressed",
    "is_action_just_released", "get_rect", "grow", "size_flags", "minimum_size_changed",
    "add_item", "clear", "select", "get_selected", "get_item_text", "add_separator",
    "set_item_metadata", "get_item_metadata", "set_meta", "get_meta", "has_meta", "remove_meta",
    "set_shader_parameter", "get_shader_parameter", "surface_set_material", "set_surface_override_material",
    "play", "stop", "seek", "paused_state", "is_playing", "get_stream_playback",
    # коллекции / строки / утилиты
    "size", "keys", "values", "has", "append", "append_array", "push_back", "push_front",
    "pop_back", "pop_front", "remove_at", "insert", "erase", "find", "rfind", "find_last",
    "sort", "sort_custom", "invert", "slice", "merge", "is_empty", "back", "front",
    "path_join", "get_basename", "get_extension", "to_lower", "to_upper", "strip_edges",
    "split", "split_floats", "format", "replace", "begins_with", "ends_with", "contains",
    "substr", "repeat", "lpad", "rpad", "get_slice", "get_slice_count", "to_int", "to_float",
    "count", "reduce", "map", "filter", "any", "all", "max_value", "min_value",
    # наши классы-утилиты (статический доступ идёт через точку, здесь — конструкторы)
    "new", "get_class", "is_class", "get_property_list", "property_can_revert",
}

NOT_CALLS = {
    "if", "for", "while", "match", "return", "func", "and", "or", "not", "in", "is",
    "await", "else", "elif", "pass", "break", "continue", "var", "const", "signal",
    "class_name", "extends", "static", "super", "self", "when", "as", "true", "false",
    "null", "void", "int", "float", "bool", "String", "Array", "Dictionary", "Vector2",
    "Vector3", "Color", "Rect2", "AABB", "Basis", "Transform3D", "Quaternion",
}


BLOCK_KEYWORDS = ("if ", "elif ", "else", "for ", "while ", "match ", "func ", "class ",
                  "static func ", "try ", "when ")


def check_blocks(scripts: list[Script]) -> None:
    """Структура блоков: после строки с ':' идёт строка с большим отступом,
    односрочные блоки не используются, отступ кратен одному табу."""
    for s in scripts:
        lines = s.text.splitlines()
        for idx, raw in enumerate(lines):
            code = strip_strings_and_comments(raw).rstrip()
            if not code.strip():
                continue
            indent = len(raw) - len(raw.lstrip("\t"))
            stripped = code.strip()
            # Однострочные блоки вида «if x: do()» запрещены (ненадёжны при чтении).
            for kw in BLOCK_KEYWORDS:
                if stripped.startswith(kw.strip()) and stripped.endswith(":") is False:
                    body = stripped.split(": ", 1)
                    if len(body) > 1 and kw.strip() in ("if", "elif", "else", "for", "while", "match", "func"):
                        err(f"{s.rel}:{idx + 1}: блок '{kw.strip()}' записан одной строкой")
            if not stripped.endswith(":"):
                continue
            if not (stripped == "else:" or stripped.startswith(BLOCK_KEYWORDS)):
                continue
            # ищем следующую значимую строку
            j = idx + 1
            while j < len(lines) and not strip_strings_and_comments(lines[j]).strip():
                j += 1
            if j >= len(lines):
                err(f"{s.rel}:{idx + 1}: блок не имеет тела (конец файла)")
                continue
            next_indent = len(lines[j]) - len(lines[j].lstrip("\t"))
            if next_indent <= indent:
                err(f"{s.rel}:{idx + 1}: у блока нет тела с отступом (следующая строка на уровне {next_indent})")


def check_canvaslayer_modulate(scripts: list[Script]) -> None:
    """CanvasLayer не имеет modulate — типичная ошибка при анимации меню."""
    for s in scripts:
        if s.extends != "CanvasLayer":
            continue
        for lineno, raw in enumerate(s.text.splitlines(), 1):
            code = strip_strings_and_comments(raw)
            if re.search(r"(?<![.\w])modulate\.", code) or re.match(r"\s*modulate\s*=", code):
                err(f"{s.rel}:{lineno}: CanvasLayer не имеет свойства modulate — используйте корневой Control")


def check_signal_emit(scripts: list[Script]) -> None:
    for s in scripts:
        for lineno, raw in enumerate(s.text.splitlines(), 1):
            code = strip_strings_and_comments(raw)
            for m in re.finditer(r"(?<![.\w])([a-z_][a-z0-9_]*)\.emit\(", code):
                name = m.group(1)
                if name in s.signals:
                    continue
                if name in s.vars or name in s.consts:
                    continue
                err(f"{s.rel}:{lineno}: '{name}.emit()' — сигнал не объявлен в этом файле")


def check_undefined_calls(scripts: list[Script], index: dict[str, Script]) -> None:
    """Ищет вызовы вида foo(...) без точки, которых нет ни в файле, ни в базовых типах."""
    call_re = re.compile(r"(?<![.\w])([a-z_][a-z0-9_]*)\s*\(")
    for s in scripts:
        known = set(s.funcs) | BUILTIN_FUNCS
        # методы базового класса
        base = index.get(s.extends)
        if base is not None:
            known |= set(base.funcs)
        for lineno, raw in enumerate(s.text.splitlines(), 1):
            code = strip_strings_and_comments(raw)
            if not code.strip() or code.strip().startswith("#"):
                continue
            for m in call_re.finditer(code):
                name = m.group(1)
                if name in known or name in NOT_CALLS:
                    continue
                # объявления: var x: Callable = func..., signal(...) и т.п.
                before = code[: m.start()]
                if before.rstrip().endswith(("func", "signal", "class_name", "extends")):
                    continue
                warn(f"{s.rel}:{lineno}: вызов '{name}()' не объявлен в файле и не является встроенным")


def main() -> int:
    info = check_project_godot()
    scripts = find_scripts()
    if not scripts:
        err("не найдено ни одного .gd файла")
    for s in scripts:
        check_balance(s)
        check_indentation(s)
    check_class_names(scripts)
    check_tscn()
    check_paths(scripts)
    check_scene_paths_in_code(scripts)
    check_godot4_apis(scripts)
    index = build_class_index(scripts, info.get("autoloads", {}))
    check_autoloads(scripts, index, info.get("autoloads", {}))
    check_contracts(scripts, index)
    check_undefined_calls(scripts, index)
    check_blocks(scripts)
    check_canvaslayer_modulate(scripts)
    check_signal_emit(scripts)
    # Ввод: используемые действия должны быть объявлены.
    declared = set(info.get("input", []))
    used: dict[str, str] = {}
    for s in scripts:
        for m in re.finditer(r'is_action_(?:pressed|just_pressed|released)\("([^"]+)"\)', s.text):
            used.setdefault(m.group(1), s.rel)
        for m in re.finditer(r'\.is_action_pressed\("([^"]+)"\)', s.text):
            used.setdefault(m.group(1), s.rel)
    builtin_actions = {"ui_accept", "ui_cancel", "ui_left", "ui_right", "ui_up", "ui_down"}
    for action, rel in sorted(used.items()):
        if action not in declared and action not in builtin_actions:
            err(f"{rel}: действие ввода '{action}' не объявлено в project.godot")

    print(f"Проверено скриптов: {len(scripts)}")
    print(f"Ошибок: {len(errors)}   Предупреждений: {len(warnings)}")
    if warnings:
        print("\n--- Предупреждения ---")
        for w in warnings:
            print("  ~", w)
    if errors:
        print("\n--- Ошибки ---")
        for e in errors:
            print("  ✗", e)
        return 1
    print("\nВСЁ ЧИСТО: статические проверки пройдены.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
