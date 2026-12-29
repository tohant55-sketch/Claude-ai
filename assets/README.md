# Папка ресурсов

Сюда кладутся исходные модели, текстуры и звуки. Сейчас она пуста — архив с ресурсами
не был доступен при сборке (подробности в `docs/00_ENVIRONMENT_AUDIT.md` и `docs/03_ASSETS.md`).

```
assets/
  characters/
    owl_new/owl_new.glb          Новый Филин
    owl_damaged/owl_damaged.glb  Повреждённый Филин
    strongman/strongman.glb      Силач
    prompter/prompter.glb        Суфлёр
    curtain/curtain.glb          Кулиса
    prima/prima.glb              Прима
  audio/<имя>.ogg                подменяет процедурный звук с тем же именем
  stage/                         опционально: модели зала и сцены
```

Требования: 1 unit = 1 м, лицом в −Z, начало координат у стоп, клипы
`idle / walk / peek / attack / down`, PBR-текстуры (base color, normal, roughness/metallic).

`AssetResolver` проверяет `.glb → .gltf → .fbx → .tscn` и сообщает в консоли, чего не хватает.
Полный список имён звуков и детали интеграции — в `docs/03_ASSETS.md`.
