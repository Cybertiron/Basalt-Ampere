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

## Results (2× RTX 3090, Windows, no P2P: peer through the host)

Same prompts, same model (Mistral-5-Nano-95B-A7B Unbound), 256K context:

| | Strata `nc` engine 0.1.93 | Basalt-Ampere 0.9 | **this branch (0.11)** |
|---|---|---|---|
| Decode: prose | ~78 t/s | ~85 t/s | **~107–110 t/s** |
| Decode: code | ~93 t/s | ~109 t/s | **~120 t/s** |
| Decode: JSON | ~107 t/s | ~132 t/s | **~144 t/s** |
| 27.5K-token prompt read | 1471 t/s | **1928 t/s** | 1671 t/s |
| Second question on the same 27.5K prefix | 2.0 s | 0.19 s | **0.2 s** |

Long-prompt answers checked in English and Lithuanian, and image input (`--vision dynamic`) works.

## What this branch changes

On top of Basalt-Ada v0.11.0-ada.1:

1. **Ampere kernel fallbacks** (from whiteh4cker-tr/Basalt-Ampere, rebased onto 0.11): the MXFP8 prompt GEMM
   (`gemm_kernel86`, FP16 MMA instead of FP8 block-scaled MMA) now follows 0.11's 96-token W4 blocks and its weighted
   scatter epilogue. Software E4M3 conversion is used where `cvt.*.e4m3x2` needs sm_89, and the sparse-down and sector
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

What is still slower than 0.9: the MoE `gemm_kernel86` itself takes ~9 s of a 27.5K read against ~7.6 s in 0.9.

## Download (Windows x64)

A prebuilt zip is on the [Releases page](https://github.com/Cybertiron/Basalt-Ampere/releases/latest):
extract it, run `uv sync`, then `.\bin\basalt.exe doctor`. It needs the NVIDIA driver and the CUDA 13 runtime (cuBLAS)
on `PATH`. The release notes have the full steps.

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
bin\basalt.exe serve Mistral-5-Nano-95B-A7B-Unbound-MXFP4.basalt --gpu 0,1 --gpu-mode peer ^
    --max-context 262144 --kv fp8 --spec 4 --stall-seconds 0 --vision dynamic --port 8080
```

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
