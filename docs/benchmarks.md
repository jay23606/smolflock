# Measurements

Real runs on real devices, including the results that do not flatter us. Please
add yours: [CONTRIBUTING.md](../CONTRIBUTING.md#report-numbers) says what to
include.

## One phone and one Mac, December 2026

**Work:** 40 jobs. Each summarizes one paragraph of 40 to 220 words in at most two
sentences. There were 14 different paragraphs, used in turn.

**Model:** Qwen3.5 0.8B, Q4_K_M, on both devices.

| | Phone | Computer |
|---|---|---|
| Device | Pixel 6 (2021), Android 17, charging | Mac with M5, 24 GB |
| Runtime | SmolFlock app, llama.cpp on the CPU | `llama-server`, on the GPU |

| Setup | Time for 40 jobs | Runs |
|---|---|---|
| Phone alone | 162 s | 122, 162, 180 |
| Mac alone | 11.9 s | 11.9, 12.6, 11.5 |
| Mac and phone | 10.5 s | 10.2, 10.5, 17.2 |

The table shows the middle run. Every one of these jobs passed its checks.

### What this tells us

- **An old phone can do useful work alone**: about one summary every three to four
  seconds, with nothing sent to a cloud.
- **Next to a fast computer, one old phone adds little.** It did 3 to 5 of the 40
  jobs. One of the three shared runs was slower than the Mac alone; we do not know
  why yet.
- **Phones slow down when they get warm.** The same work took 122 s at 31 °C and
  180 s at 37 °C.
- **Passing the checks is not the same as being right.** In a separate test with
  six short reviews, the 0.8B model on the phone labeled two neutral ones as
  positive. The checks accept any allowed label.

We expect a flock to pay off with several similar devices and no fast computer. We
have not measured that yet.

### Losing the phone

In a run of 40 jobs, the phone was taken back after 9 were finished. Its job moved
to the Mac and all 40 finished.

### Repeat it

```bash
llama-server -m Qwen3.5-0.8B-Q4_K_M.gguf --port 8099 -c 4096 --reasoning off
smolflock run summarize texts/*.txt --param sentences=2 --out results.jsonl
smolflock run summarize texts/*.txt --param sentences=2 --out results.jsonl \
  --url http://localhost:8099/v1
```

The first `run` uses only the phone. The second uses the Mac as well.
