#!/usr/bin/env bash
# Снимает настоящие скриншоты 1920×1080 из запущенной игры.
#
# Linux (без GPU — программный OpenGL через Mesa + Xvfb):
#     ./tools/make_screenshots.sh
# Windows (с видеокартой):
#     godot --path . --resolution 1920x1080 -- --capture="C:/shots"
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
GODOT="${GODOT:-godot}"
OUT="${OUT:-$ROOT/screenshots}"
mkdir -p "$OUT"

if command -v xvfb-run >/dev/null 2>&1; then
  set +e
  # Сначала пробуем полноценный Forward+ (на GPU или программном Vulkan).
  xvfb-run -a -s "-screen 0 1920x1080x24" \
    "$GODOT" --path . --rendering-method forward_plus --resolution 1920x1080 -- --capture="$OUT"
  if ! ls "$OUT"/*.png >/dev/null 2>&1; then
    echo "Forward+ не поднялся, переключаюсь на Compatibility/OpenGL"
    xvfb-run -a -s "-screen 0 1920x1080x24" \
      "$GODOT" --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
      --resolution 1920x1080 -- --capture="$OUT"
  fi
  set -e
else
  "$GODOT" --path . --rendering-method forward_plus --resolution 1920x1080 -- --capture="$OUT"
fi

ls -la "$OUT"
