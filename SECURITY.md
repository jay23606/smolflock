# Security

## Report a problem

Please do not open a public issue. Use **Report a vulnerability** under the
Security tab of the GitHub repository.

## What SmolFlock protects against

- Someone on your network reading, changing or replaying your jobs.
- A device without your join code using your devices.

## What it does not protect against

- **A device in your flock.** It can read the jobs it works on, and it can return
  wrong answers that pass the checks.
- **Someone who has the join code.** To shut them out, run
  `smolflock init --replace` and join your own devices again.
- **Instructions hidden in your documents.** Text can trick a model into a wrong
  answer. It cannot do more than that, because a model in SmolFlock has no access
  to files, programs or the network.
- **Being noticed.** Others on the network can see that a flock exists and how
  much data it sends. If you connect over the internet, the relay sees this too, and
  the internet addresses of your devices.
- **Someone who uses your unlocked device.** Chats are stored as plain files that only
  the app can read.

The relay we run, `smolflock.zamansheikh.com`, is the one in this repository. It writes
down no addresses and no content. It sits behind Cloudflare, which can see the same as
a relay: who connects, when, and how much.

The join code is stored as plain text in `~/.smolflock/flock.key`, readable only
by your user.

The encryption uses standard parts in a design of our own, described in
[docs/protocol.md](docs/protocol.md). It has not been audited.
