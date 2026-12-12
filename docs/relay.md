# Running your own relay

A relay needs very little: one small program, no database, a few megabytes of memory.

```bash
dart compile exe bin/smolflock.dart -o smolflock-relay
./smolflock-relay relay --port 47480
```

From a Mac or Windows PC you can build it for a Linux server with
`--target-os=linux --target-arch=x64`.

Put a web server with HTTPS in front, because the app only accepts `wss://` addresses.
The files we use ourselves are in [`deploy/`](../deploy):

- `smolflock-relay.service` runs it as a service that may do nothing but relay.
- `nginx-smolflock.conf` is the web server. It does not log who connects.

`--behind-proxy` is for exactly this setup: it trusts the `X-Forwarded-For` header, so
never use it when devices can reach the relay directly.

## Limits

| | Default |
|---|---|
| All devices together | 1000, change with `--max-devices` |
| Devices of one flock | 32 |
| Connections from one address | 64 |
| Data from one device | 2 MB per second on average |

## Use it

In the app's source, build with
`--dart-define=SMOLFLOCK_RELAY=wss://relay.example.com`. On the command line, use
`--relay wss://relay.example.com` or set `SMOLFLOCK_RELAY`.
