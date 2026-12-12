# Protocol, version 1

This may still change in any 0.x release.

## Join code

15 random bytes, written as 24 characters of
[Crockford base32](https://www.crockford.com/base32.html) and one check
character. From these bytes, HMAC-SHA256 with a fixed label derives:

| Label | Use |
|---|---|
| `smolflock/1 psk` | Pre-shared key for connections |
| `smolflock/1 beacon` | First 8 bytes: the public tag of the flock |
| `smolflock/1 check` | Low 5 bits of the first byte: the check character |

## Discovery

Every 2 seconds a worker sends this JSON by UDP to port 47474, to the multicast
group 239.255.77.77 and to the broadcast address:

```json
{"smolflock": 1, "tag": "9f2c...", "id": "a81b...", "port": 47475}
```

The id is random and new each time the worker starts. The tag stays the same, so
someone on the same network can see that a flock is there, but not its name or
join code. Announcements are not signed: a fake one only leads to a connection
that fails.

## Connection

TCP. Every frame is a 4-byte big-endian length followed by that many bytes.

1. Each side sends `0x01` and a fresh 32-byte X25519 public key. Until the keys
   are agreed, a frame may be at most 64 bytes.
2. Both compute

   ```text
   transcript = SHA-256("smolflock/1" || dialer key || accepter key)
   keys       = HKDF-SHA256(secret = X25519 result,
                            salt   = pre-shared key,
                            info   = transcript,
                            length = 64)
   ```

   The first 32 bytes encrypt what the dialer sends, the rest what the accepter
   sends.
3. Every later frame is ChaCha20-Poly1305: the ciphertext, then the 16-byte tag.
   The nonce is 4 zero bytes and a 64-bit big-endian counter that starts at 0 in
   each direction. Plaintext is at most 4 MiB.

A frame that does not decrypt ends the connection. This covers a wrong join code
as well as changed, repeated, missing and reordered frames.

## Messages

JSON objects. Unknown types are ignored.

| Message | From | Fields |
|---|---|---|
| `hello` | asker, then worker | worker adds `id`, `name`, `engine`, `slots` |
| `job` | asker | `id`, `system`, `prompt`, `max_tokens`, `temperature`, `seed`, `lease_ms` |
| `alive` | worker | `id`; sent three times per lease |
| `answer` | worker | `id`, `text`, `tokens` (0 if unknown), `ms` |
| `failed` | worker | `id`, `reason` |
| `busy` | worker | `id`; not now, ask again later |
| `cancel` | asker | `id` |

A worker does nothing for a connection before it has read a valid `hello`. Job
ids are plain counters, so file names never leave the asker.
