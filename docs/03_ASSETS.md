# Ресурсы: что нужно положить и что произойдёт

## Честно о текущем состоянии

Архив с исходными FBX/GLB, текстурами и звуками **не был доступен** при сборке этого
проекта: ссылка на Google Drive из этой среды не читается (см. `00_ENVIRONMENT_AUDIT.md`,
журнал `curl -> HTTP 000`). Поэтому сейчас в игре:

* шесть маскотов собраны **процедурными куклами** (`MascotRig`): разные силуэты, высота,
  цвет, материалы, шарнирная иерархия (hips/spine/chest/neck/head/jaw/arms/legs),
  раздельные анимации, свои звуки и ИИ. Это не «примитивы вместо персонажей», но и
  **не** ваши модели — замену нельзя считать выполненной;
* театр, реквизит, свет и интерфейс — оригинальная процедурная геометрия;
* звук синтезируется процедурно (`AudioDirector`), семплы не используются.

Как только файлы появятся, игра начнёт подхватывать их автоматически там, где это
уже реализовано (`AssetResolver.scan()` для моделей и `.ogg/.wav` в `assets/audio/`).

## Куда класть файлы

```
assets/
  characters/
    owl_new/      owl_new.glb|gltf|fbx  + текстуры
    owl_damaged/  owl_damaged.glb|gltf|fbx
    strongman/    strongman.glb|gltf|fbx
    prompter/     prompter.glb|gltf|fbx
    curtain/      curtain.glb|gltf|fbx
    prima/        prima.glb|gltf|fbx
  audio/
    <имя>.ogg|wav|mp3      # имена см. ниже — совпадают с ключами банка
  stage/                     # опционально: модели зала/сцены
  refs/                      # концепты, палитра (в игре не используются)
```

Имена каталогов и файлов совпадают с `AssetResolver.CHARACTER_IDS`; проверка идёт
в порядке `.glb → .gltf → .fbx → .tscn`.

## Требования к моделям

* **Формат:** предпочтительно GLB/GLTF (FBX Godot импортирует, но материалы часто
  требуют ручной правки).
* **Масштаб:** 1 unit = 1 метр; высота маскотов 2.2–2.6 м.
* **Ориентация:** лицом в **−Z**, начало координат — по центру стоп.
* **Скелет:** любой, но с осмысленными именами костей; для автоматической привязки
  позже потребуется адаптер (см. ниже).
* **Анимации:** клипы `idle`, `walk`, `peek`, `attack`, `down` (или `jumpscare`).
  Движение должно быть «на месте», перемещение задаёт `MascotBrain`.
* **Текстуры PBR:** base color, normal, roughness/metallic. Если roughness и metallic
  упакованы в один файл — сообщите, добавим распаковку в импорте.

## Звук

Ключи банка (положите файл с таким именем — он заменит синтез):

```
ambience: hall_drone, hum, static, heartbeat, vent_crawl
сигналы:  step_heavy, step_soft, metal_scrape, curtain_rustle, whisper, owl_hoot,
          screech_far, music_box, chime_hour, bell
двери:    door_open, door_close
инт.:     flash_on, flash_off, monitor_click, click, hover, deny
джампскейры: jump_owl, jump_owl_damaged, jump_strong, jump_prompter,
             jump_curtain, jump_prima
музыка:   music_menu, music_tension, applause, applause_loop
```

`AudioDirector` при старте сканирует `res://assets/audio/` и подменяет процедурный
звук на файл с тем же именем, сохраняя шины, 3D-позиционирование и громкости.

## Что ещё не реализовано в подключении моделей

`MascotBrain` сейчас работает с `MascotRig` напрямую. Для авторских скелетов нужен
адаптер «модель + `AnimationTree` → тот же интерфейс» (`set_state`, `set_gait`,
`set_look_at_world`, `play_jumpscare`, `set_eye_intensity`). Он **не написан**, потому что
без реальных файлов его нельзя ни отладить, ни проверить: неизвестны имена костей,
набор клипов и ориентация. Это первая задача после получения архива.
