# SmolFlock

**Your old phones and computers, one AI team.**

SmolFlock splits a big pile of AI work across the devices you already own. Each
device runs a small open model. If one is slow, unplugged or wrong, the others
pick up its work. Your files stay on your own devices.

Example output:

```text
$ smolflock run classify reviews.txt --param labels="positive, negative, neutral"
Devices: laptop, desktop
[1/6] laptop finished reviews.txt:1
[2/6] desktop finished reviews.txt:2
...
positive
negative
...
6 passed, 0 flagged, 0 failed.
```

> **Status: early (0.1).** The core works on macOS and is built to run on Linux
> too. The phone app is the next milestone and does **not exist yet**. See
> [what works today](#what-works-today).

## Is it ChatGPT on phones?

No. Many small models do not add up to one big one, and SmolFlock does not
pretend they do. It is good at work that splits into independent pieces:

| Good fit | Poor fit |
|---|---|
| Summarise 200 documents | A long conversation |
| Label 5,000 reviews | One hard reasoning problem |
| Translate a book, paragraph by paragraph | Steps that each need the one before |
| Pull names and dates out of letters | Anything one device finishes in seconds |

## Try it in two minutes

You need [Dart](https://dart.dev/get-dart) 3.8 or newer. No model is needed for
the demo.

```bash
git clone https://github.com/zamansheikh/smolflock.git
cd smolflock
dart pub get
dart run smolflock demo
```

The demo starts four simulated phones, unplugs the fastest one in the middle of
the work, and finishes every job anyway. The phones and their answers are
simulated; the network, encryption and recovery are the real code.

## Use it for real

**1. Install the command**

```bash
dart pub global activate --source path .
```

**2. Start a flock** on one device. It prints a join code.

```bash
smolflock init
```

**3. Join** from each of your other devices.

```bash
smolflock join XXXXX-XXXXX-XXXXX-XXXXX-XXXXX
```

**4. Lend each device's model.** Any server with the OpenAI chat API works.

```bash
# llama.cpp, started with: llama-server -m your-model.gguf
smolflock serve --url http://localhost:8080/v1

# Ollama
smolflock serve --url http://localhost:11434/v1 --model your-model
```

On a Mac with Apple Intelligence you can use the built-in model, with nothing to
download:

```bash
swiftc -O -parse-as-library tools/apple-fm/main.swift -o tools/apple-fm/apple-fm
smolflock serve --cmd tools/apple-fm/apple-fm
```

**5. Give the flock some work.**

```bash
smolflock devices
smolflock run summarize letters/*.txt --out summaries.jsonl
smolflock run translate story.txt --param to=French
smolflock run extract contacts.txt --param fields="name, city, email"
```

Add `--url` or `--cmd` to `run` as well and the device you are sitting at helps
too.

## How it works

```text
 your files ──► split into jobs ──► hand out ──► check ──► join ──► result
                                     ▲    │         │
                                     │    ▼         │ bad answer, or
                                     │  devices     │ device went silent
                                     └──────────────┘
```

- **Devices pull work.** Each one gets its next job when it finishes the last,
  so fast devices do more and nobody has to guess speeds.
- **Every job has a lease.** A device that goes silent loses the job to another.
- **Every answer is checked** against the skill's rules. Bad answers are retried
  on another device. If none pass, the result is marked `flagged`, never hidden.
- **Skills travel with the job.** No device is "the translation phone", so losing
  a device never loses an ability.
- **Idle devices race the slowest job** at the end, so one slow phone does not
  hold everyone up.

More detail: [architecture](docs/architecture.md) ·
[protocol](docs/protocol.md) · [writing skills](docs/skills.md)

## Privacy and security

- Devices need your join code. Connections are encrypted end to end with X25519
  and ChaCha20-Poly1305.
- **A device that works on a job can read that job.** Encryption cannot change
  that, so only add devices you trust.
- A job is only text for a model. It is never run as code.
- The design has **not been audited**. Read [SECURITY.md](SECURITY.md) before
  using it for anything sensitive.

The checks cover the *form* of an answer: its length, valid JSON, an allowed
label. They cannot tell whether a fact is true.

## What works today

| | Status |
|---|---|
| Finding devices, joining by code, encryption | Works |
| Sharing work, recovery, checks, retries | Works |
| Skills: summarize, translate, classify, extract | Works |
| Apple's built-in model | Tested |
| llama.cpp, Ollama and other servers | Built for their API, not tried with a real model yet |
| macOS | Tested |
| Linux | Expected to work, not tested by hand yet |
| Windows | Not tested |
| Android and iPhone app | **Next** |
| Measured speed-up on real, separate devices | Not measured yet |

We will publish real measurements, including where a flock loses to a single
device. See the [roadmap](docs/roadmap.md).

## Contribute

The easiest way to help is to **add a skill**: it is one small text file, and you
do not need to know the rest of the code. Start with
[CONTRIBUTING.md](CONTRIBUTING.md).

We also need people with old phones, people who know on-device models, and people
who find ways to break this.

Thank you to everyone in [CONTRIBUTORS.md](CONTRIBUTORS.md).

## Licence

[Apache 2.0](LICENSE). SmolFlock is not connected to FLock.io.
