# Basalt-Ampere 0.11 · Mistral 5 Nano on two RTX 3090 (sm_86)

[![Buy Me A Coffee](https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&emoji=%E2%98%95&slug=cybertiron&button_colour=FFDD00&font_colour=000000&font_family=Cookie&outline_colour=000000&coffee_colour=ffffff)](https://buymeacoffee.com/cybertiron)

*Nobody has bought me a coffee yet. Be the first to change that!* ☕

> **Unofficial fork.** This is [KurrynDev13/Basalt-Ada](https://github.com/KurrynDev13/Basalt-Ada) **v0.11.0-ada.1**
> (the Ada fork of [jesdga95/basalt](https://github.com/jesdga95/basalt)) with the **Ampere (`sm_86`) main-card
> fallbacks** of [whiteh4cker-tr/Basalt-Ampere](https://github.com/whiteh4cker-tr/Basalt-Ampere) ported forward from
> Basalt 0.9 to 0.11, plus fixes of my own. The upstream README is kept in **[README.upstream.md](README.upstream.md)**.

Upstream Basalt 0.11 needs a Blackwell main card, Basalt-Ada needs an RTX 40. The existing Ampere fork stops at 0.9.
This branch runs **Basalt 0.11 with an RTX 3090 as the main card**. It was built and tested on Windows 10 with two
RTX 3090 cards and **Mistral 5 Nano 95B-A7B** (the nokeepai *Unbound* MXFP4 `.basalt` pack).

## Test rig

| | |
|---|---|
| Board | ASRock B550 Taichi |
| CPU | AMD Ryzen 9 5950X (16C/32T) |
| RAM | 4 × 32 GB DDR4-3600 CL18 (128 GB) |
| GPUs | 2 × RTX 3090 24 GB, 350 W, driver 616.92, CUDA 13.3 |
| GPU 1 (main) | top slot, **PCIe 4.0 x16** from the CPU, ~31 GB/s host→device |
| GPU 0 (second) | bottom slot, **PCIe 3.0 x4** through the B550 chipset, ~3.9 GB/s host→device |
| Model disk | Crucial T705 2 TB NVMe (PCIe 5.0 drive on a 4.0 slot) |
| OS | Windows 10 Enterprise, WDDM (no GeForce P2P: card-to-card goes through the host) |

The two slots are very unequal, and it matters: about 40 GB of the model's experts live in RAM and are copied to the
cards during a prompt read. **Put the card in the fastest slot first** (`--gpu 1,0` here): it raised the prompt read
from ~1650 to ~2350 t/s and decode by 5–15 %. A test with both cards at PCIe 4.0 x8 (x8/x8 split of the CPU lanes) is
planned.

## Results (2× RTX 3090, the x16 card as main)

Same prompts, same model (Mistral-5-Nano-95B-A7B Unbound), 256K context, `--kv fp8 --spec 4`, all runs with GPU 1
(x16) as the main card:

| | Strata `nc` engine 0.1.93 | Basalt-Ampere 0.9 | **this branch (0.11)** |
|---|---|---|---|
| Decode: prose (Lithuanian) | ~78 t/s | ~90–95 t/s | **~115–119 t/s** |
| Decode: code | ~93 t/s | ~101–112 t/s | **~140–148 t/s** |
| Decode: JSON | ~107 t/s | ~110–131 t/s | **~143–159 t/s** |
| 27.5K-token prompt read | 1471 t/s | 2266 t/s | **2347–2394 t/s** |
| Second question on the same 27.5K prefix | 2.0 s | 0.19 s | **0.1–0.2 s** |

The same two builds with the x4 card as main: 0.9 reads 1966 t/s, 0.11 1696 t/s (decode ~5–15 % lower).
Long-prompt answers checked in English and Lithuanian, and image input (`--vision dynamic`) works.

## What this branch changes

On top of Basalt-Ada v0.11.0-ada.1:

1. **Ampere kernel fallbacks** (from whiteh4cker-tr/Basalt-Ampere, rebased onto 0.11): the MXFP8 prompt GEMM
   (`gemm_kernel86`, FP16 MMA instead of FP8 block-scaled MMA) now follows 0.11's W4 block plan and its weighted
   scatter epilogue. Software E4M3 conversion is used where `cvt.*.e4m3x2` needs sm_89 (only to unpack stored FP8 values; the
   matrix math itself runs on the 3090's FP16 tensor cores, nothing is emulated there), and the sparse-down and sector
   layouts that only sm_89+ can read are guarded.
2. **cuBLAS BF16 prompt products** for the dense MLP and planes on sm_86 (Ampere 6382bd70 / edf06a61).
3. **Mistral prompt peer compute** (Ampere f0a27ae4, upstream PRs #3542 / #3668). During a prompt read the second card
   computes the pairs of the experts it holds, plus part of each layer's RAM experts that it stages over its own PCIe
   link. It sends back one weighted row per token. Both cards' links carry the prompt's expert copies.
4. **FP8-KV prompt attention through the plain rows kernel on sm_86.** 0.11's `attend_rows_tc_kernel` is written for
   SM120 E4M3 MMA, and on a 3090 it is emulated: **13.7 s instead of 0.6 s** of one 27.5K-token read (found with
   Nsight Systems). Switching it back raised the prompt read from ~915 to ~1640 t/s.

5. **64-token MXFP4 blocks on sm_86**: 0.11 plans W4 blocks of 96 tokens, which split into one full and one half-empty
   64-token `gemm_kernel86` CTA. On sm_86 each block is now exactly one CTA (1638 → 1671 t/s).

6. **RAM-expert share from the measured links.** The second card used to stage half of each layer's page-locked RAM
   experts over its own link. When its link is under 30 % of the main card's (x4 chipset slot next to x16) it now
   takes none; in between it takes a proportional share, and on equal links half as before. The engine logs
   `prompt peer: links 31.5 / 3.9 GB/s, the second card takes 0% of RAM experts`. `BASALT_PEER_RAM_SHARE=0..100`
   overrides it. On this rig: 2253 → 2394 t/s.

7. **Checkpoints inside long prompts for Mistral 5.** `--prompt-cache-every N` was Qwen4-only; Mistral 5 now takes it
   too (N rounded up to whole 16K chunks of the prompt path), and a chain keeps its deepest 8 such checkpoints instead
   of 4, so a 16K stride reaches 128K back. An agent that edits or compresses the middle of a long history no longer
   reads everything after the system prompt again. On this rig, a 100K-token message changed at 40 %: 32768 tokens
   reused, first token after 45 s instead of 58 s; a 30K one changed at 70 %: 16384 reused, 6.6 s instead of 13.2 s.
   The first read costs ~1-2 % more. Each checkpoint is ~30 MB of page-locked RAM; give the pool room with
   `--prompt-cache 16`.

The MoE `gemm_kernel86` (FP16 MMA) is now the largest single cost of a prompt read, ~3.2 s on the main card and ~4 s on
the second card of a 27.5K read.

## Download (Windows x64)

A prebuilt zip is on the [Releases page](https://github.com/Cybertiron/Basalt-Ampere/releases/latest):
extract it, run `uv sync`, then `.\bin\basalt.exe doctor`. It needs the NVIDIA driver and the CUDA 13 runtime (cuBLAS)
on `PATH`. The release notes have the full steps.

### GGUF → `.basalt` converter (`basalt-convert.exe`)

The release also has `basalt-convert.exe`: `tools/convert/convert.py` frozen with PyInstaller, so no Python is needed.
Same arguments as the script (`basalt-convert --help`). A Mistral 5 GGUF (for example a fine-tune or an uncensored
variant) becomes a pack with the official release beside it, which gives `params.json`, `tekken.json` and the MTP and
vision weights the GGUF lacks:

```bat
basalt-convert.exe --gguf MODEL-MXFP4_MOE-00001-of-00002.gguf --hf-dir NemoChonk-Nano-95B-A7B-Preview ^
    --out MODEL-MXFP4.basalt --workers 16
```

`NemoChonk-Nano-95B-A7B-Preview` is `mistralai/NemoChonk-Nano-95B-A7B-Preview` from Hugging Face (the four
`consolidated-*.safetensors`, `params.json`, `tekken.json`, ~63 GB). It checks the GGUF's vocabulary against `tekken.json`.
Here a 53 GB GGUF took ~4 min to convert from NVMe. Build it yourself with `tools\convert\exe\build.bat` (needs uv).

## Build (Windows)

Needs Visual Studio 2022+ with *Desktop development with C++*, CUDA 13.x, CMake and Ninja.

```bat
tools\build-basalt-ampere-windows.bat
```

It runs `cmake -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=86 -DBASALT_MODELS=mistral5` and puts
`basalt.exe` in `bin\`. Then create the Python environment the server needs with `uv sync --python 3.12`.
CUDA 13.3 keeps its runtime DLLs in `bin\x64`, so put both `%CUDA_PATH%\bin` and `%CUDA_PATH%\bin\x64` on `PATH`.

## Run

```bat
bin\basalt.exe serve Mistral-5-Nano-95B-A7B-Unbound-MXFP4.basalt --gpu 1,0 --gpu-mode peer ^
    --max-context 262144 --kv fp8 --spec 4 --stall-seconds 0 --vision dynamic ^
    --prompt-cache-every 16384 --prompt-cache 16 --port 8080
```

List the card with the fastest PCIe link first in `--gpu` (check with
`nvidia-smi --query-gpu=index,pcie.link.gen.max,pcie.link.width.current --format=csv`); with equal links `0,1` is fine.
OpenAI and Anthropic APIs on the port, stats page at `/`. Keep the `.basalt` pack on an NVMe drive: it loads in ~16 s
from NVMe, against ~290 s from a spinning disk.

## Limits

- Only **Mistral 5 Nano** (`-DBASALT_MODELS=mistral5`) was built and tested. Other families are untested on sm_86.
- `--gpu-mode tensor` does not run on sm_86: its column-major / sector weights need sm_89+ (the engine says so and stops).
- GeForce cards on Windows have no P2P ("cards 0 and 1 cannot reach each other"), so peer traffic goes through
  the host. Windows (WDDM) also pins only part of system RAM for the GPUs.
- One request slot: other requests queue.

## Credits and license

- [jesdga95/basalt](https://github.com/jesdga95/basalt): Basalt (MIT, © Jesús Gulfo).
- [KurrynDev13/Basalt-Ada](https://github.com/KurrynDev13/Basalt-Ada): the Ada fork this branch is based on.
- [whiteh4cker-tr/Basalt-Ampere](https://github.com/whiteh4cker-tr/Basalt-Ampere): the sm_86 fallbacks and the Mistral
  prompt peer port.
- Pack: nokeepai Mistral-5-Nano-95B-A7B-Unbound (`.basalt`).

MIT, see [LICENSE](LICENSE).

## ☕ Support

If this saved you time, consider [**buying me a coffee**](https://buymeacoffee.com/cybertiron). It fuels more
open-source fixes and tooling. Thank you!
