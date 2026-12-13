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

## Looking things up

**December 2026.** Chat with the web allowed. The models ran in `llama-server` on a Mac
with M5, Q4_K_M.

**Does the model know when to search?** 50 questions in five languages that we did not
look at while writing the instructions: 20 that need fresh facts, 20 that do not, and 10
follow-up questions such as "And how old is he?".

| Model | Right |
|---|---|
| Gemma 4 E2B | 47 of 50 |
| Qwen3.5 2B | 44 of 50 |

Qwen3.5 0.8B decided no better than a coin in an earlier test, so SmolFlock does not let
it search.

**Is the answer right?** 20 questions about the news, sports, politicians, products and
the date. We used many of them while building this, so expect somewhat worse results with
yours.

| Model | Right | Wrong | Found nothing useful |
|---|---|---|---|
| Gemma 4 E2B, with the text a computer gets | 18 | 0 | 2 |
| Qwen3.5 2B, with the shorter text a phone gets | 12 | 2 | 6 |

The small model mixed up facts that were next to each other: it named a version of
Android that was still being tested, and the final of another year. With 800 tokens of
text instead of 500 it made 4 such mistakes instead of 2. It sounds just as sure as when
it is right, so look at the sources.

**What it costs.** Reading the question and deciding took 0.1 to 0.2 seconds on the Mac,
and 6 to 8 seconds with Qwen3.5 2B on a Pixel 6, for every message. Searching took 1 to 3
seconds.

**A complete answer on a Pixel 6**, with Qwen3.5 2B, one run each, measured with 800
tokens of text. We have shortened it to 500 since then and not measured again.

| Question | First word | Finished |
|---|---|---|
| Needs the web | 44 s | 45 s |
| Does not need it, web allowed | 16 s | 19 s |
| Web turned off | 6 s | 20 s, a longer answer |

The first question after a while takes about 25 seconds more, because the phone loads the
model first. If a computer is in your flock, it answers instead, in a few seconds.

```bash
llama-server -m Qwen3.5-2B-Q4_K_M.gguf --port 8099 -c 4096 --reasoning off
dart run tools/search_decisions.dart http://localhost:8099/v1
```
