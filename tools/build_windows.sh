#!/usr/bin/env bash
# The Midnight Show — сборка Windows-версии из Linux/macOS (кросс-экспорт).
# Требуется Godot 4.4 + Export Templates 4.4 в ~/.local/share/godot/export_templates/4.4.stable/
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-godot}"
if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
  echo "Godot не найден. Задайте GODOT=/путь/к/godot или добавьте в PATH." >&2
  exit 1
fi

mkdir -p build/windows

echo "1/4 Импорт ресурсов"
"$GODOT" --headless --path . --import || true

echo "2/4 Автотесты (--selftest)"
"$GODOT" --headless --path . -- --selftest || echo "ВНИМАНИЕ: автотесты вернули ошибку, см. вывод выше"

echo "3/4 Экспорт Windows x86_64"
"$GODOT" --headless --path . --export-release "Windows Desktop" "build/windows/TheMidnightShow.exe"

echo "4/4 Упаковка"
( cd build/windows && rm -f ../../TheMidnightShow-windows.zip && zip -r ../../TheMidnightShow-windows.zip . >/dev/null )

echo "Готово: build/windows/TheMidnightShow.exe и TheMidnightShow-windows.zip"
