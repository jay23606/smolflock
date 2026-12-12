# Architecture

The core is one Dart package. The same code runs inside the
[Android app](../app) and in the command-line tool.

| File in `lib/src` | What it does |
|---|---|
| `flock_key.dart` | The join code and the keys derived from it |
| `discovery.dart` | Finding devices on the local network |
| `secure_channel.dart` | Encrypted messages between two devices |
| `worker_server.dart` | Lending a device: accepts jobs and runs them |
| `flock.dart` | The devices we can ask, and reconnecting to them |
| `scheduler.dart` | Handing out jobs, leases, checks, retries, backups |
| `skill.dart` | Reading skills, splitting input, checking answers |
| `engine.dart` | Connecting to a model |
| `chat.dart` | Conversations, and choosing who answers |
| `relay.dart` | Connections over the internet, and the relay itself |
| `qr.dart` | Join codes as QR codes |

## Two roles

Any device can have either role, or both at the same time.

- **Worker** (`smolflock serve`): listens, announces itself, runs jobs.
- **Asker** (`smolflock run`): finds workers, hands out jobs, collects answers.

There is no permanent coordinator. Whoever asks coordinates their own work, so
nothing has to be elected and there is no central point to lose. If the asker
stops, its work stops.

## Decisions

**The same abilities everywhere.** We do not give each device its own
speciality. If a device can run a model that translates, so can the next one, and
a specialist that goes offline takes its ability with it. A job carries its full
prompt, so workers need a model but no skills.

**We do not split one model across devices.** Each generated token would have to
visit every device in turn, so four hops of 100 ms would cap the speed at 2.5
tokens per second before any computing. [prima.cpp](https://arxiv.org/abs/2504.08791),
which does split models over Wi-Fi, also runs small models on the single best
device.

**Trusted devices only.** A worker reads the jobs it runs. Working with strangers
would need protection against reading, cheating and fake identities, and none of
those is solved well for phones.

**Checks instead of votes.** Small models often make the same mistake, so
agreement proves little. A rule such as "valid JSON with these keys" is cheap and
certain about what it covers.

**Pull, not push.** Self-reported speeds are wrong as soon as a phone gets warm.
Giving a device its next job when it finishes the last one needs no estimate.

**One device writes a whole chat answer.** Splitting an answer would make it slower and
not better. The device with the biggest model is asked first, and the next one only if
it is busy or leaves.

**A relay instead of direct connections over the internet.** Phones are rarely
reachable from outside. A relay always works, and encryption between the devices means
nobody has to trust it. It stays off until the user wants it.

## How a job can end

| Outcome | Meaning |
|---|---|
| `passed` | An answer passed every check |
| `flagged` | Answers came back, but none passed; the last one is kept |
| `failed` | No device gave an answer |
