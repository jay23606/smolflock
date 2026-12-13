# Changelog

## Not released yet

- **[Experts](docs/experts.md).** A device can say what its model is good at, and gets the
  jobs that fit. Anyone can add an expert with one small text file.
- **Teams in the chat.** If a question needs it, several experts answer together, and you
  see who does what. `smolflock team` does the same on the command line.
- **Experts in the app.** Choose one for math, code or translation, and lend it. The app
  shows who in your flock is the best at what, and what is missing.
- **About page** with the version, what is new, the licenses and a button that looks for
  updates at once.
- On phones, your chats are now in a drawer on the left.
- `smolflock run translate` uses a translation model if there is one in your flock.

## 0.3.0 (2026-12-13)

- **Updates itself.** The app tells you when there is a new version, and one tap installs
  it, on every system. You need to install this version by hand one last time.
- **Linux app**, as an AppImage for Intel, AMD and ARM.
- **Knows the date and time.**
- **Looks things up in Wikipedia** when a question needs fresh facts, if you allow it. The
  model decides when, and the app shows what it searched for and its sources. Works in the
  app and with `smolflock chat --web`, and needs a model of about 1 GB or more.

## 0.2.0 (2026-12-13)

- **Chat**, in the app and with `smolflock chat`. The strongest device answers, and
  another one takes over if it leaves.
- **Connect over the internet** through a relay that cannot read anything. Run your own
  with `smolflock relay`.
- The app has chat, work and devices, and starts without any other device.
- Recommends a model for your device.
- Tells you when a device nearby is in another flock.

## 0.1.0 (2026-12-12)

First version.

- Join devices with a code and find them on the local network.
- Encrypted connections.
- Share jobs between devices, with leases, checks, retries and backups.
- Skills: summarize, translate, classify, extract.
- App for Mac and Windows to give your flock work and lend the computer.
- Android app that lends a phone, with protection for battery and heat.
- Join by QR code: `smolflock code --qr`.
- Models: any OpenAI-compatible server, or any program.
