# Сборка, запуск, производительность

## Требования

* **Windows 10/11 x64**, видеокарта уровня **RTX 4060** или слабее (проект масштабируется).
* **Godot 4.4** (обычная сборка, без .NET) + **Export Templates 4.4**
  (`Editor → Manage Export Templates → Download and Install`).
* Для кросс-экспорта из Linux/macOS: Godot 4.4 и шаблоны в
  `~/.local/share/godot/export_templates/4.4.stable/`.

## Сборка

Windows (PowerShell, из корня проекта):

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_windows.ps1
# результат: build\windows\TheMidnightShow.exe и TheMidnightShow-windows.zip
```

Linux/macOS:

```bash
./tools/build_windows.sh
```

Вручную:

```bash
godot --headless --path . --import
godot --headless --path . --export-release "Windows Desktop" build/windows/TheMidnightShow.exe
```

CI (`.github/workflows/build.yml`) делает то же самое и дополнительно прогоняет автотесты
и снимает скриншоты.

## Скриншоты Full HD

```bash
./tools/make_screenshots.sh                 # Linux + Xvfb + программный OpenGL
godot --path . --resolution 1920x1080 -- --capture="C:/shots"   # Windows с GPU
```

Режим `--capture` сам проходит по состояниям игры (меню, офис, терминал, коридор,
труппа на сцене, джампскейр, настройки, экран победы и поражения) и сохраняет PNG
1920×1080. Это настоящие кадры из игры, а не рендеры «в стороне».

## Автотесты

```bash
godot --headless --path . -- --selftest
python3 tools/validate_project.py
```

## Пресеты качества

| Уровень | SSAO | Объёмный туман | SDFGI/SSR | Пыль |
|---|---|---|---|---|
| Низкое | — | — | — | 50 % |
| Среднее | да | — | — | да |
| Высокое (по умолчанию) | да | да | — | да |
| Кинематографичное | да | да | да | да |

Переключается в настройках, применяется мгновенно (`TheatreWorld.apply_quality`),
выбор сохраняется.

## Бюджет производительности под RTX 4060

Заложено на этапе проектирования:

* **Один вьюпорт.** 12 камер — это 12 `Camera3D` в одной сцене, активна всегда одна.
  Никаких 12 `SubViewport` (это была бы 12-кратная цена кадра).
* **Кресла и балкон — `MultiMeshInstance3D`**: ~130 кресел = 2 draw call вместо 260.
* **Материалы общие, текстуры процедурные** (256×256 сидла/noise, triplanar UV) — без
  тяжёлых текстурных наборов и без импорта.
* **Тени** включены только у ключевых источников: офисная лампа, люстра, 3 прожектора,
  фонарь. Бра и дежурные лампы — без теней.
* **Туман** — `volumetric_fog` только на «Высоком» и выше; `fog` (дешёвый) — всегда.
* **Частицы** — `CPUParticles3D`, 35–90 частиц на систему, 4 системы.
* **Логика ИИ** — 6 узлов с `tick` на кадр, путь по 32 узлам, никакой навигационной сетки
  в рантайме.

Ожидаемый порядок: 1080p / «Высокое» — 120+ FPS на RTX 4060, «Кинематографичное» — 60–90 FPS.
Цифры расчётные: измерение выполняется на вашей машине (`Editor → Debugger → Profiler`,
либо `--print-fps`).

Если FPS ниже цели: сначала понизить качество, затем уменьшить `msaa_3d` в
`project.godot` (`rendering/anti_aliasing/quality/msaa_3d`) и число частиц в
`TheatreWorld._add_dust`.

## Что делать, если сборка не запускается

1. Убедитесь, что установлены **Export Templates именно 4.4** — самая частая причина
   «Export failed».
2. Проверьте `godot --headless --path . -- --selftest`: он печатает, что именно не собралось.
3. Пришлите вывод `--selftest` и `tools/validate_project.py` — по ним видно, на каком
   шаге ломается.
