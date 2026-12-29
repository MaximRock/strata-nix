[Русский](BENCHMARKS.ru.md) | **English**

# Benchmarks

Measurements of this flake on real hardware. Raw logs and agent sessions stay
local; this file is the human-readable summary and reproduction guide.

Measured on 2026-12-29. The host kept the installed Strata 0.2.38 while this
repository was updated to v0.2.44 separately.

## Tested hardware

- **CPU:** Intel Core i5-12600K, 10 cores / 16 threads
- **GPU:** AMD Radeon RX 6600, 8 GB VRAM (`gfx1032`), `amdgpu`, PCIe 4.0 x8
- **RAM:** 31.2 GiB
- **Storage:** SATA SSD Toshiba TR200 (models and home directory)
- **OS:** NixOS 26.11, Linux 6.18.70

## Strata configuration

- **Terminal:** Strata 0.2.38 (Control 0.1.90)
- **Engine:** `q4_lite` 0.1.89, `hip-rx6000`
- **Model:** Qwen4-35B-A3B Compact (`qwen4-35b-a3b-compact`), ~32 GB on disk
- **Context:** 65536 tokens, KV cache `q4_0`, prefill 4096, MTP enabled
- **Server:** `127.0.0.1:8080`, one request at a time, no API key
- **Effective engine arguments:** `--prefill 4096 --kv q4_0 --max-context
  65536 --spec 3` (from the running process command line; the saved launch
  config shows `--spec 2`)

## Synthetic speed suite

`tools/strata_bench.py` from the Strata package, HTTP API of the running
server, 3 runs per test, medians with ranges. Thinking is off for the suite.
Raw report: kept locally (`strata-bench-community.log` and results JSON).

| Test | Prompt tokens | Prompt tok/s (median, range) | Decode tok/s (median, range) | TTFT s (median, range) |
| --- | ---: | --- | --- | --- |
| Short chat (100 new tokens) | 57 | — | 35.5 (22.5–44.9) | 1.11 (0.98–1.15) |
| Fresh 4K prompt | 4020 | 903.9 (823.7–904.9) | — | 4.49 (4.49–4.92) |
| Fresh 16K prompt | 16058 | 890.8 (888.7–891.9) | — | 18.08 (18.05–18.12) |
| Fresh 32K prompt | 32049 | 885.0 (881.4–886.7) | — | 36.27 (36.20–36.42) |
| Agent session, 5 follow-up turns | up to 9015 | see report | 58.4 (32.2–60.8) | 2.20 (1.97–2.25) |

Agent-session cache: **70.7%** cache hit over the 5 follow-up turns; only
5 earlier-turn tokens per session had to be re-read. Total suite time: 283 s.
Not measured: correctness, concurrency, thinking on.

## Real agent workload: local coding agent mico + Qwen4-35B-A3B Compact

A full 23-stage coding task: `monument-works-test` (Astro 7 + Tailwind 4
demo site for a stone workshop). It was run with the small local coding agent
[mico](https://github.com/MaximRock/mico) 0.5.0 and profile `strata-qwen4`
(context 65536, input budget 40000, max tokens 4096, max steps 8). mico is a
separate experimental project and is not part of this flake; it is used here
only as a real local client. The session JSONL records every model call
(`purpose: agent` or `chronicle`) with server `usage` and `timings`.

| Metric | Value |
| --- | --- |
| Stages completed | 23 / 23 (final `npm run build` and `graft build` exit 0; 18 pages) |
| User messages | 33 for 23 stages: 6 stages needed follow-up messages (4, 7, 11, 12, 17, 22); 1 extra continuation for a long command |
| Model calls | 237: 228 `agent` + 9 `chronicle` |
| Output tokens | 107,346 total (99,134 agent + 8,212 chronicle) |
| Input tokens (with resend) | 5,532,082 total (5,449,352 agent + 82,730 chronicle) |
| Agent decode speed | median **49.9 tok/s** (min 31.9, max 62.9) |
| Agent prompt speed | median **479.4 tok/s** |
| Chronicle decode speed | median **57.7 tok/s**; 9 calls, 234 s total (25.6 s median) |
| Tool calls | 196: `read_file` 66, `write_file` 63, `bash` 58, `review_ui` 6, `list_files` 2, `graft_file_api` 1 |
| Model call time | 3,527 s (~59 min) out of 2 h 47 min wall time |
| Context compactions | 9 chronicles (covers 75 → 377 messages); 3 hit the 1024-token summary limit and used the deterministic fallback |

Notes on the agent run:

- Large stages sometimes needed more than the 8-step budget; the forced final
  call runs without tools, so `status.md` bookkeeping was often finished in a
  follow-up message. Stages 11 and 17 required three user messages each.
- Compaction ran synchronously at the start of a turn and took 23–26 s; in
  terminal use this appeared as a brief input redraw glitch.
- Payload was ~98% prompt tokens; conversation-prompt reuse and tool-result
  trimming kept the effective context manageable, but the 64000-token budget
  was filled repeatedly between compactions.

### Engine-log statistics over the agent run

- 235 logged request lines; prompt tokens sum 5,522,918; generated 107,247.
- Fresh prompt rate median 495.8 tok/s; decode rate median **50.1 tok/s**
  (min 31.9, max 62.9).
- Prompt tokens reused from cache: **77.0%** overall.
- MTP draft acceptance: **91.4%**; KV streaming VRAM hit median **98.8%**.
- Expert cache hit rate median **78.8%** (mean 76.6%).
- GPU pauses caused by host memory moves: 26 events, 26.7 s total, max 4.3 s.
- VRAM stayed near the card limit (~7.6 of 8.0 GiB used); system RAM grew
  from ~17.5 to ~20.4 of 31.2 GiB during the test.

## How to reproduce

Raw artifacts are kept locally in `docs/bench/2026-12-28-rx6600/` (ignored by
git): `stages.md`, snapshots, engine log copy, `mico-session.jsonl`,
`monument-status.md` and the `strata-bench-community/` report.

```sh
# With the model already serving at 127.0.0.1:8080:
python3 <strata-package>/libexec/strata/tools/strata_bench.py \
  --url http://127.0.0.1:8080 --long --out ./bench-results

# For the standard protocol on a profile (not run for this report):
strata bench run --profile <profile> --track custom \
  --track-notes "NixOS, RX 6600, 64K context, KV q4_0, MTP spec 3"
```
