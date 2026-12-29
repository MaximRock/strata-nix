**Русский** | [English](README.md)

# strata-nix

[![CI](https://github.com/MaximRock/strata-nix/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MaximRock/strata-nix/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/MaximRock/strata-nix?label=release)](https://github.com/MaximRock/strata-nix/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Неофициальный Nix flake, пакет и модули NixOS / Home Manager для
[Strata](https://github.com/Niko1221/Strata) — локального движка ИИ-вывода,
поддерживающего Qwen4-35B-A3B, Meta Muse-Glimmer 1.5 30B,
DeepSeek-V4.1-Flash-1214 и другие модели Strata.

## Что входит

- **`strata`** — официальный Strata Terminal (Control `0.1.96`, Strata
  `v0.2.44`), запущенный на Python 3.12 из nixpkgs с тем же набором пакетов,
  что и на upstream. Wrapper сбрасывает `HSA_OVERRIDE_GFX_VERSION`, чтобы
  Strata использовала нативную архитектуру GPU.
- **Пакеты движков** — генерируются из официального `strata-feed.json`:
  54 Linux x86_64 пакета для основного `strata-engine` и всех форм моделей
  (`q4_lite` для Qwen4-35B-A3B, `glimmer`, `dsv41` для
  DeepSeek-V4.1-Flash-1214, `hy4`, `inkling2`, `ling32`, `nemochonk`) для
  NVIDIA CUDA 12/13, AMD HIP (`rx6000`, `rx7900`, `rx9070`, `halo`, плюс
  общая HIP-сборка для `ling32`) и Intel Arc SYCL.
- **Модули** — `nixosModules.default` и `homeModules.default` для привязки
  выбранных движков в каталог компонентов Strata.
- **Обновлятор** — `scripts/update.sh`, проверки CI и еженедельный
  GitHub Action, который обновляет пины Terminal и движков из официального
  фида.

Модели **не** входят в пакет. Скачай их через Strata в каталог данных
(SSD настоятельно рекомендуется); см.
[Модели и хранение](#модели-и-хранение).

## Важные заметки для NixOS

- Пакеты движков патчатся для NixOS (`autoPatchelfHook`) и включают
  библиотеки ROCm / CUDA из официального релиза. Патч меняет файлы, поэтому
  SHA-256 в `engine-component.json` пересчитываются, а подпись манифеста
  upstream очищается (`signature: null`). Целостность конкретных файлов
  обеспечивает хеш Nix store у derivation. Strata загружает такие пакеты как
  неподписанные.
- Не запускай `strata update` из этого пакета: он скачивает сырые бинарники
  upstream, собранные для обычного Linux-дистрибутива; на NixOS они не
  работают и не управляются через Nix. Обновляйся через
  `nix flake update strata-nix`. `strata launch` скачивает только модели и
  никогда не запускает обновление.
- Файлы моделей и большие таблицы n-gram/PLE хранятся вне Nix store, в
  выбранном тобой `--data-dir`.
- Сейчас поддерживается Linux x86_64. У upstream есть отдельный
  `linux-aarch64` фид (NVIDIA DGX Spark); его можно добавить позже.

## Быстрый старт

Добавь input во flake:

```nix
{
  inputs.strata-nix.url = "github:MaximRock/strata-nix";
  inputs.strata-nix.inputs.nixpkgs.follows = "nixpkgs";
}
```

Попробовать пакет без установки:

```sh
nix run github:MaximRock/strata-nix -- --version
nix build github:MaximRock/strata-nix#strata-q4-lite-hip-rx6000
```

### Home Manager

```nix
{ inputs, pkgs, ... }:
{
  imports = [ inputs.strata-nix.homeModules.default ];

  programs.strata = {
    enable = true;
    engines = with inputs.strata-nix.packages.${pkgs.system}; [
      strata-q4-lite-hip-rx6000
      strata-glimmer-hip-rx6000
    ];
  };
}
```

Модуль устанавливает `strata`, создаёт симлинки на выбранные движки в
`$XDG_DATA_HOME/strata/components` и задаёт `STRATA_COMPONENTS_DIR` в
окружении сессии.

### NixOS

```nix
{ inputs, pkgs, ... }:
{
  imports = [ inputs.strata-nix.nixosModules.default ];

  services.strata = {
    enable = true;
    users = [ "alice" ];
    engines = with inputs.strata-nix.packages.${pkgs.system}; [
      strata-q4-lite-hip-rx6000
      strata-glimmer-hip-rx6000
    ];
  };
}
```

Для каждого пользователя из `users` модуль создаёт симлинки в
`~/.local/share/strata/components` через `systemd.tmpfiles` и добавляет
пользователя в группы `video` и `render` (`manageGroups = true` по
умолчанию).

## Опции модулей

### `programs.strata` (Home Manager)

| Опция | По умолчанию | Описание |
| --- | --- | --- |
| `enable` | `false` | Установить Strata и управлять ссылками движков. |
| `package` | `pkgs.callPackage ./strata.nix { }` | Пакет Terminal. |
| `engines` | `[]` | Пакеты движков из strata-nix для привязки. |
| `componentsDir` | `$XDG_DATA_HOME/strata/components` | Каталог компонентов Strata. |

### `services.strata` (NixOS)

| Опция | По умолчанию | Описание |
| --- | --- | --- |
| `enable` | `false` | Установить Strata в систему и управлять ссылками движков для `users`. |
| `package` | `pkgs.callPackage ./strata.nix { }` | Пакет Terminal. |
| `engines` | `[]` | Пакеты движков из strata-nix для привязки. |
| `users` | `[]` | Пользователи, которым создаются ссылки в `~/.local/share/strata/components`. |
| `manageGroups` | `true` | Добавить `users` в группы `video` и `render`. |

## Выбор пакетов движков

Имена пакетов: `strata-<model|engine>-<backend>[-<variant>]`.

| GPU / платформа | Backend и вариант | Движок Qwen4 | Движок Glimmer |
| --- | --- | --- | --- |
| AMD RX 6000 (RDNA 2) | `hip-rx6000` | `strata-q4-lite-hip-rx6000` | `strata-glimmer-hip-rx6000` |
| AMD RX 7000 (RDNA 3) | `hip-rx7900` | `strata-q4-lite-hip-rx7900` | `strata-glimmer-hip-rx7900` |
| AMD RX 9000 / R9700 | `hip-rx9070` | `strata-q4-lite-hip-rx9070` | `strata-glimmer-hip-rx9070` |
| AMD Strix Halo | `hip-halo` | `strata-q4-lite-hip-halo` | `strata-glimmer-hip-halo` |
| NVIDIA (старые / CUDA 12) | `cuda-cuda12` | `strata-q4-lite-cuda-cuda12` | `strata-glimmer-cuda-cuda12` |
| NVIDIA (CUDA 13) | `cuda-cuda13` | `strata-q4-lite-cuda-cuda13` | `strata-glimmer-cuda-cuda13` |
| Intel Arc | `sycl` | `strata-q4-lite-sycl` | `strata-glimmer-sycl` |

Остальные формы моделей называются по той же схеме, например
`strata-dsv41-hip-rx6000`, `strata-hy4-hip-rx6000`,
`strata-inkling-hip-rx6000`, `strata-nemochonk-hip-rx6000` и
`strata-engine-hip-rx6000`. У Ling 3.2 Air общая HIP-сборка
(`strata-ling32-hip`); у Qwen4 есть ещё вариант `strata-q4-lite-sycl-port`.

Посмотреть все пакеты:

```sh
nix flake show github:MaximRock/strata-nix
```

Пакеты `strata-engine-*` — основной движок для других моделей Strata.
Каждый пакет движка предоставляет `passthru.componentRelPath`,
`passthru.engineRelPath`, `passthru.componentId` и `passthru.shape`.

## Модели и хранение

Strata скачивает модели при первом запуске `strata launch`; клади их на SSD
с достаточным свободным местом, например:

```sh
strata launch --family qwen4-35b-a3b --model Compact \
  --data-dir ~/models/strata --context 16384 --vision off \
  --port 8081 --no-api-key --no-tui
```

- **Qwen4-35B-A3B Compact** — около 31 ГБ на диске и ~22 ГиБ RAM на видеокарте
  8 ГБ (эксперты уходят в RAM/CPU). Используй `--vision off`, если картинки не
  нужны.
- **Meta Muse-Glimmer 1.5 30B GSQ-RCO IQ2_XS** — около 11 ГБ на диске.

Terminal также поддерживает `--model-path` и `--data-dir` для отдельно
скачанных файлов модели. Модели никогда не попадают в Nix store.

## Производительность

Замерено локально на AMD RX 6600 8 ГБ (Qwen4-35B-A3B Compact, контекст 64K)
со Strata Terminal 0.2.38 и HIP-движком `rx6000`: свежие промпты 4K/16K/32K
— ~885–904 ток/с, генерация агента — медиана ~50 ток/с, плюс полный прогон
локального кодового агента [mico](https://github.com/MaximRock/mico) из
23 этапов на демо-сайте. Подробности, железо, конфигурация и команды — в
[BENCHMARKS.ru.md](BENCHMARKS.ru.md).

## Обновление

Пины в `strata.nix` и `engines.json` обновляются из официального фида
релизов Strata:

```sh
scripts/update.sh
```

Запускай из git-клона: скрипт обновляет `strata.nix`, перегенерирует
`engines.json` из `strata-feed.json` и проверяет `nix build .#strata`.
В CI еженедельный workflow запускает его и открывает pull request.

Обновить уже подключённый flake input:

```sh
nix flake update strata-nix
```

## Разработка

```sh
nix flake check
bash -n scripts/update.sh
```

`checks.x86_64-linux.strata` собирает пакет Terminal;
`checks.x86_64-linux.strata-glimmer-hip-rx6000` собирает один пакет движка и
проверяет его пропатченный манифест.

## Благодарности и лицензия

Strata разрабатывает Niko1221 и контрибьюторы под лицензией MIT. Пакеты
движков включают сторонние runtime-библиотеки (ROCm, CUDA, oneAPI и т.д.);
их файлы лицензий сохранены внутри каталога каждого движка в `licenses/`.
Веса моделей распространяются их авторами и не входят в этот репозиторий.

Код упаковки и модули в этом репозитории лицензированы MIT (см. `LICENSE`).
Проект не связан с проектом Strata.

---

Если этот flake сэкономил тебе время, поставь звезду репозиторию.
