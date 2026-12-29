[Русский](README.ru.md) | **English**

# strata-nix

[![CI](https://github.com/MaximRock/strata-nix/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MaximRock/strata-nix/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/MaximRock/strata-nix?label=release)](https://github.com/MaximRock/strata-nix/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Unofficial Nix flake, package and NixOS / Home Manager modules for
[Strata](https://github.com/Niko1221/Strata) — a local AI inference engine
supporting Qwen4-35B-A3B, Meta Muse-Glimmer 1.5 30B,
DeepSeek-V4.1-Flash-1214 and other Strata models.

## What is included

- **`strata`** — the official Strata Terminal (Control `0.1.96`, Strata
  `v0.2.44`), running on nixpkgs Python 3.12 with the same package set as
  upstream. The wrapper unsets `HSA_OVERRIDE_GFX_VERSION` so Strata uses its
  native GPU architecture.
- **Engine packages** — generated from the official `strata-feed.json`:
  54 Linux x86_64 packages for the main `strata-engine` and every shipped
  model shape (`q4_lite` for Qwen4-35B-A3B, `glimmer`, `dsv41` for
  DeepSeek-V4.1-Flash-1214, `hy4`, `inkling2`, `ling32`, `nemochonk`) across
  NVIDIA CUDA 12/13, AMD HIP (`rx6000`, `rx7900`, `rx9070`, `halo`, plus a
  generic HIP build for `ling32`) and Intel Arc SYCL.
- **Modules** — `nixosModules.default` and `homeModules.default` for linking
  selected engine packages into Strata's components directory.
- **Updater** — `scripts/update.sh`, CI checks and a weekly GitHub Action
  that updates the terminal and engine pins from the official feed.

Models are **not** included in the package. Download them with Strata into a
data directory (an SSD is strongly recommended); see
[Models and storage](#models-and-storage).

## Important NixOS notes

- Engine packages are patched for NixOS (`autoPatchelfHook`) and bundled with
  the ROCm / CUDA libraries from the official release. Because patching changes
  the files, the SHA-256 hashes in `engine-component.json` are recomputed and
  the upstream manifest signature is cleared (`signature: null`). Verification
  of the exact files is provided by the Nix store hash of the derivation.
  Strata loads these packages as unsigned.
- Do not run `strata update` from this package: it downloads raw upstream
  binaries built for a generic Linux distribution, which do not run on NixOS
  and are not managed by Nix. Update with `nix flake update strata-nix`
  instead. `strata launch` only downloads models and never runs an update.
- Model files and the large n-gram/PLE tables are kept outside the Nix store,
  in the `--data-dir` you choose.
- Linux x86_64 is supported now. Upstream has a separate `linux-aarch64`
  feed (NVIDIA DGX Spark); it can be added later.

## Quick start

Add the flake input:

```nix
{
  inputs.strata-nix.url = "github:MaximRock/strata-nix";
  inputs.strata-nix.inputs.nixpkgs.follows = "nixpkgs";
}
```

Try the package without installing:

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

The module installs `strata`, creates symlinks to the selected engines in
`$XDG_DATA_HOME/strata/components`, and sets `STRATA_COMPONENTS_DIR` in the
session environment.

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

For each user in `users`, the module creates symlinks in
`~/.local/share/strata/components` via `systemd.tmpfiles` and adds the user to
the `video` and `render` groups (`manageGroups = true` by default).

## Module options

### `programs.strata` (Home Manager)

| Option | Default | Description |
| --- | --- | --- |
| `enable` | `false` | Install Strata and manage engine links. |
| `package` | `pkgs.callPackage ./strata.nix { }` | Terminal package. |
| `engines` | `[]` | Engine packages from strata-nix to link. |
| `componentsDir` | `$XDG_DATA_HOME/strata/components` | Strata components directory. |

### `services.strata` (NixOS)

| Option | Default | Description |
| --- | --- | --- |
| `enable` | `false` | Install Strata system-wide and manage engine links for `users`. |
| `package` | `pkgs.callPackage ./strata.nix { }` | Terminal package. |
| `engines` | `[]` | Engine packages from strata-nix to link. |
| `users` | `[]` | Users who get `~/.local/share/strata/components` links. |
| `manageGroups` | `true` | Add `users` to `video` and `render` groups. |

## Choosing engine packages

Package names are `strata-<model|engine>-<backend>[-<variant>]`.

| GPU / platform | Backend and variant | Qwen4 engine | Glimmer engine |
| --- | --- | --- | --- |
| AMD RX 6000 (RDNA 2) | `hip-rx6000` | `strata-q4-lite-hip-rx6000` | `strata-glimmer-hip-rx6000` |
| AMD RX 7000 (RDNA 3) | `hip-rx7900` | `strata-q4-lite-hip-rx7900` | `strata-glimmer-hip-rx7900` |
| AMD RX 9000 / R9700 | `hip-rx9070` | `strata-q4-lite-hip-rx9070` | `strata-glimmer-hip-rx9070` |
| AMD Strix Halo | `hip-halo` | `strata-q4-lite-hip-halo` | `strata-glimmer-hip-halo` |
| NVIDIA (older / CUDA 12) | `cuda-cuda12` | `strata-q4-lite-cuda-cuda12` | `strata-glimmer-cuda-cuda12` |
| NVIDIA (CUDA 13) | `cuda-cuda13` | `strata-q4-lite-cuda-cuda13` | `strata-glimmer-cuda-cuda13` |
| Intel Arc | `sycl` | `strata-q4-lite-sycl` | `strata-glimmer-sycl` |

Other model shapes follow the same naming, for example
`strata-dsv41-hip-rx6000`, `strata-hy4-hip-rx6000`,
`strata-inkling-hip-rx6000`, `strata-nemochonk-hip-rx6000` and
`strata-engine-hip-rx6000`. Ling 3.2 Air ships a generic HIP build
(`strata-ling32-hip`); Qwen4 also has a `strata-q4-lite-sycl-port` variant.

See all packages:

```sh
nix flake show github:MaximRock/strata-nix
```

The `strata-engine-*` packages are the main engine for other Strata models.
Each engine package exposes `passthru.componentRelPath`,
`passthru.engineRelPath`, `passthru.componentId` and `passthru.shape`.

## Models and storage

Strata downloads models on first use when you run `strata launch`; put them on
an SSD with enough free space, for example:

```sh
strata launch --family qwen4-35b-a3b --model Compact \
  --data-dir ~/models/strata --context 16384 --vision off \
  --port 8081 --no-api-key --no-tui
```

- **Qwen4-35B-A3B Compact** needs about 31 GB of disk and ~22 GiB RAM on an
  8 GB GPU (experts spill to RAM/CPU). Use `--vision off` unless you need
  images.
- **Meta Muse-Glimmer 1.5 30B GSQ-RCO IQ2_XS** needs about 11 GB of disk.

The Terminal also supports `--model-path` and `--data-dir` for model files you
downloaded separately. Models are never added to the Nix store.

## Performance

Measured locally on an AMD RX 6600 8 GB (Qwen4-35B-A3B Compact, 64K context)
with Strata Terminal 0.2.38 and the HIP `rx6000` engine: fresh 4K/16K/32K
prompts at ~885–904 tok/s, agent decode median ~50 tok/s, plus a full 23-stage
run of the local coding agent [mico](https://github.com/MaximRock/mico) on a
demo site. See [BENCHMARKS.md](BENCHMARKS.md) (also
[in Russian](BENCHMARKS.ru.md)) for hardware, configuration, results and
reproduction commands.

## Updating

The pins in `strata.nix` and `engines.json` are updated from the official
Strata release feed:

```sh
scripts/update.sh
```

Run it from a git checkout; it updates `strata.nix`, regenerates `engines.json`
from `strata-feed.json`, and verifies `nix build .#strata`. In CI a weekly
workflow runs it and opens a pull request.

To update an existing flake input:

```sh
nix flake update strata-nix
```

## Development

```sh
nix flake check
bash -n scripts/update.sh
```

`checks.x86_64-linux.strata` builds the Terminal package;
`checks.x86_64-linux.strata-glimmer-hip-rx6000` builds one engine package and
verifies its patched manifest.

## Credits and license

Strata is developed by Niko1221 and contributors under the MIT License.
Engine packages include third-party runtime libraries (ROCm, CUDA, oneAPI,
etc.); their license files are preserved inside each engine directory under
`licenses/`. Model weights are distributed by their respective authors and are
not part of this repository.

The packaging code and modules in this repository are MIT licensed (see
`LICENSE`). This project is not affiliated with the Strata project.

---

If this flake saved you time, consider starring the repository.
