# Threat Model

## Trust Boundaries

majra is a library compiled into the consumer's binary. It does not listen on ports
autonomously unless the consumer explicitly starts `majra_admin_serve()`. Outbound
network connections (Redis, PostgreSQL, WebSocket, IPC) are initiated by the
consumer's code.

**Crypto trust boundary**: when using the `signed` or `backends` profiles, sigil
(first-party) is the sole crypto implementation. AES-256-GCM, Ed25519,
HMAC-SHA256, HKDF all live there. sigil's own `docs/audit/` directory documents
its crypto audit surface. Since **2.6.8** sigil is a *folded cyrius stdlib
module*, provisioned into `lib/sigil.cyr` by `cyrius lib sync --full` and
version-tied to the toolchain pin (3.16.5 under cyrius 6.8.9; 3.14.9 under 6.7.24; 3.13.15 under
6.7.18; 3.13.11 under 6.7.9) rather than to a `[deps.sigil]` git tag — so the supply-chain surface
is the toolchain snapshot, covered by `cyrius.lock`'s 124 hashes and CI's
`cyrius deps --verify`. See
[`dependency-watch.md`](dependency-watch.md) for why the git dep was retired.

> **Consumer-side note.** Bundles published at **2.6.7 and earlier** carry
> `.deps` sidecars that omit `sigil` for the `signed` / `backends` profiles. A
> consumer that provisions strictly from the sidecar builds with undefined
> `ed25519_*` — reported as a warning, lowered to a trapping `ud2`, and
> surfacing as a SIGILL on first use rather than a failed build. Fixed at 2.6.8;
> consumers pinned earlier should add `sigil` to their own include set.

## Audit history

| Date | Scope | Result |
|---|---|---|
| 2026-08-22 | First P(-1) pass — all 23 `src/` modules, six review lenses, adversarial verification | 115 confirmed / 2 refuted; 2 critical, 30 high (shipped as 2.6.9). [`../audit/2026-08-22-audit.md`](../audit/2026-08-22-audit.md) |
| 2026-08-22 | Second P(-1) pass — adversarial re-review of the ~7,000 lines 2.6.9 rewrote | 68 confirmed / 10 refuted; 1 critical, 15 high. **50 of the 68 are 2.6.9's own regressions** (shipped as 2.6.10). [`../audit/2026-08-22-audit-pass2.md`](../audit/2026-08-22-audit-pass2.md) |
| 2026-09-15 | Third P(-1) pass — all modules, plus test-suite, perf, concurrency/memory and external protocol/crypto research | 130 confirmed; 3 critical, 17 high (shipped as 2.8.1, with the API/wire items in 2.9.0). [`../audit/2026-09-15-audit.md`](../audit/2026-09-15-audit.md) |
| 2026-10-15 | Fourth P(-1) pass — after the cyrius 6.6.20 and 6.7.9 language bumps; inline, one reviewer | 12 confirmed; 1 high, 5 medium, 6 low (shipped as 2.10.1; the release functions it called for shipped as 2.11.0). [`../audit/2026-10-15-audit.md`](../audit/2026-10-15-audit.md) |
| 2026-10-31 | Fifth P(-1) pass — before the 2.13.0 cut; inline, one reviewer, the 2.10.1 → 2.12.3 delta line by line and the tree by defect class | 4 confirmed; 1 high (one `patra_queue` handle shared across threads lost committed jobs), 1 medium, 2 low (shipped as 2.12.4; the namespace release function shipped in 2.13.0). [`../audit/2026-10-31-audit.md`](../audit/2026-10-31-audit.md) |

> **IPC access control changed at 2.6.9 and became effective at 2.6.10.**
> `ipc_bind` now chmods the socket to 0600 *before* `bind(2)` — 2.6.9 issued
> the fchmod after bind, which touches only the sockfs inode and leaves the
> path at the umask mode (0755 under 022), so its header promised owner-only
> access the code did not deliver (see CHANGELOG.md § [2.6.10]). Before either,
> the socket inherited the ambient umask — world-connectable on a typical 022
> process — and majra performs no peer-credential check, so connecting to the
> endpoint *is* authenticating to it. A deployment needing group access must
> widen the mode itself, deliberately. ⚠ On aarch64-Linux
> that chmod never ran from 2.6.9 through **2.7.2** — it was issued as the raw
> x86_64 number 91, which is `capset(2)` there, so every `ipc_bind` failed
> closed (`-EFAULT`) rather than leaving a wider socket behind — and **2.7.3**
> routes it through the per-target `sys_fchmod`.
>
> **Encrypted IPC gained direction separation and replay protection at 2.6.9.**
> Before that, both directions of a channel derived nonces from independent
> counters starting at 0 under a shared key, so every message pair at the same
> counter reused `(key, nonce)` — see the audit. `encrypted_ipc_new` now
> requires a role. Replay defence is a strictly-increasing peer counter: a stale
> or reflected nonce is rejected before decryption, and the window is advanced
> only *after* the tag authenticates, so a forged nonce cannot burn counters
> and lock out the real peer. That window is **per handle**, which through 2.8.2
> left a frame captured on one connection replayable into a later one under the
> same PSK. **2.9.0 closes that with a session handshake** (a 32-byte hello per
> connection; the key is HKDF over the PSK and both salts), which is a WIRE
> BREAK — 2.9.0 and 2.8.x peers cannot talk. A frame carrying the receiver's own
> role kills the handle (2.8.1), and since 2.9.0 the role clash is caught in the
> handshake, before any frame, as `MAJRA_ERR_IPC_ROLE`.

> **Ed25519 verification strictness is sigil's property, not majra's.**
> `signed_envelope_verify` delegates to `ed25519_verify`. RFC 8032 5.1.7's
> `S < L` check is what makes Ed25519 non-malleable, and implementations
> genuinely diverge on it (CVE-2026-33895 is a forgery from its absence) and on
> whether small-order public keys and R values are rejected. majra does not
> reimplement any of it and must not be read as guaranteeing it — that
> guarantee belongs to sigil's own audit surface.

## Attack Surface

| Module | Surface | Risk | Mitigation |
|--------|---------|------|------------|
| pubsub | Pattern matching with untrusted topics | Deep nesting DoS | Character-by-character scan, no recursion |
| queue | Unbounded enqueue | Memory exhaustion | Consumer responsibility (apply max queue size) |
| ratelimit | Per-key bucket allocation | Unbounded key growth | `ratelimit_evict_stale()` for periodic, lossless cleanup — but it keeps any bucket not yet refilled, so a client minting a key per request outgrows any cap through it (agnosai: 72,447 keys against 4,096 at 1 req/s). Since **2.12.0** `ratelimit_evict_to(rl, max_keys)` / `sliding_window_evict_to` hold a hard cap, evicting least recently seen first so a key being hammered survives. ⚠ Lossy: an evicted drained key's next check gets a fresh burst — call it under memory pressure, not on the idle timer |
| relay | Sequence dedup map | Unbounded sender tracking | `relay_set_max_dedup()` + `relay_evict_stale_dedup()` |
| relay | Shared RelayMessage across subscriber threads | Use-after-free / double free | Since **2.10.1** the 2.9.0 refcount is atomic and the fan-out retains before it publishes the pointer; through 2.10.0 a consumer releasing in that window could free a message still being offered |
| relay | A relay per session | Memory kept for each one, until **2.13.5** for good | `relay_free` returns all of it. ⚠ It cannot check that no thread still uses the relay: a call after it, or during it, is a use after free |
| heartbeat | Node registration | Unbounded node tracking | Eviction policy auto-removes stale nodes |
| ipc | Frame parsing | Oversized frames | 1 MB max frame size check |
| ipc_encrypted | Nonce reuse / exhaustion | Key+nonce reuse | Role byte separates the two directions; since **2.9.0** the key itself is per connection (handshake + HKDF), so two connections under one PSK never share a keystream. `encrypted_ipc_needs_rekey()` warns at 2^31 frames or 256 GiB, and the send hard-fails at 2^32 frames or 1 TiB |
| ipc_encrypted | Captured frames | Replay | **Closed at 2.9.0.** Each connection derives its key by HKDF over the PSK and both sides' handshake salts, so a frame captured on one connection authenticates on no other. Within a connection the strictly-increasing peer counter still rejects a stale or reflected frame |
| ipc_encrypted | A peer that stops reading, or never says hello | A thread of ours parked in a send; until **2.13.4** `encrypted_ipc_close` then waited for it forever | `close` shuts the socket down before it waits for anything: it returns within 250 ms plus the encryption of one frame, and the parked thread gets `Err`. A send that nobody closes still waits: there is no timeout on it |
| redis_backend | RESP protocol | Injection | Commands built via structured builder, not string concat |
| redis_backend | RESP replies from the server | Desync / resource exhaustion | Depth (8), array (1M) and bulk (64 MiB) caps; since **2.10.1** length, count and integer fields are strict (digits only, i64-bounded, `-1` the only nil), and any violation poisons the connection rather than reading as nil and parsing the server's next bytes as the next reply |
| postgres_backend | Built-in workflow API (`pg_save`/`get`/`delete_workflow_def`) | Injection | Values **dollar-quoted** by `_pg_add_literal` since **2.8.1** (`$m_…$`, the tag one underscore longer than any run in the value), so no server setting can turn a value back into SQL. The 2.6.10 quote doubling it replaced relied on `standard_conforming_strings=on`. Simple query protocol only — no prepared statements, so quoting is the sole defence |
| postgres_backend | Raw `pg_query` / `pg_exec` | Injection | Caller-composed SQL — **the caller must escape.** `_pg_add_literal` is available for that |
| postgres_backend | Wire transport + auth | Credential and data disclosure; a server impersonated | Since **2.13.0**: `pg_connect_tls` runs SSLRequest + TLS (lib/tls.cyr's native stack) with the certificate **always verified** — against `ca_file` or the system roots, bound to `server_name` — and refuses a server that declines TLS rather than falling back. Both connects authenticate with **SCRAM-SHA-256** when asked: no password on the wire, and the server's signature is verified, so a server without the verifier cannot finish the login. Residual: `pg_connect` is plaintext (queries and rows in the clear), and there is no channel binding, so on that path an active attacker can answer with a cleartext-password request and read the password. Use `pg_connect` only over loopback or an already-confidential channel. MD5 is refused |
| postgres_backend | SCRAM server-first | Client CPU exhaustion | The iteration count is the server's to choose; `PG_SCRAM_MAX_ITERATIONS` (1,000,000, ~1.6 s of PBKDF2) caps what a hostile server can demand per connect |
| ws | HTTP upgrade | Malformed headers | Fixed header parsing with length limits (4 KB) |
| ws | Cross-site handshake (CSWSH) | Hijacking | A browser sends Origin and the same-origin policy does not stop the connection. Since **2.9.0** `ws_set_origin_check(fn)` refuses a handshake with 403 before the 101. ⚠ Default is unchanged — with no policy installed every Origin upgrades |
| ws | SHA-1 | Collision attacks | SHA-1 used only for WebSocket handshake (RFC 6455 requirement, not security-critical) |
| signed_envelope | Ed25519 verify on untrusted input | Forgery | sigil's `ed25519_verify` rejects non-canonical S; the signing input is domain-separated with `majra/signed-envelope/v1` since **2.9.0**, so a signature cannot be confused with another message under the same key. ⚠ `signed_envelope_verify(se, 0)` returns 4 (self-consistent, NOT authentic) since 2.9.0 — use `signed_envelope_verify_anchored(se, pk)`, or check `signed_envelope_signer_pk` against a trust store |
| signed_envelope | Key storage | Key leakage | `expected_pk` comparison via `ct_eq_bytes_lens` (stdlib `lib/ct.cyr`, constant-time); caller owns key lifetime |
| admin | HTTP endpoint | Unauthorized access | **No auth of any kind, and no default bind.** `majra_admin_serve` takes a caller-supplied dotted-quad string and returns `-1` if it will not parse, so it fails rather than binding somewhere unintended — but nothing enforces loopback. Pass `"127.0.0.1"` unless fronted by a proxy that authenticates. ⚠ Before **2.6.9** `addr` was forwarded raw to `sockaddr_in`, which wants a packed integer, so the documented `"127.0.0.1"` call bound to the low 32 bits of a `char*` |
| admin | HTTP endpoint | DNS rebinding | A loopback bind does not stop a browser page from reaching the port through a rebound name. Since **2.8.1** the handler answers 400 unless `Host` is absent, an IP literal, or `localhost` (optional port), so a reverse proxy must forward an IP-literal or `localhost` Host |
| admin | HTTP endpoint | Mutation | Read-only — no PUT/POST/DELETE routes exist |
| admin | HTTP endpoint | Memory exhaustion by request flood | Through 2.10.0 every request — 400 / 404 included — took bump memory that is never reclaimed (~525 B), so anything that could reach the unauthenticated port could grow the process without bound. Since **2.10.1** each request allocates from a per-handle arena reset after it, which settles at its high-water mark |
| pubsub | Slow or stalled subscriber | Publisher stall / fan-out DoS | **`PUBSUB_LAG_BLOCK` is the default** — a subscriber that stops draining parks `pubsub_publish` for its topic. Since **2.7.0** a subscription can opt into `PUBSUB_LAG_DROP_NEWEST` / `_DROP_OLDEST` / `_UNSUBSCRIBE`, and `pubsub_dropped_count` reports what was lost. `pubsub_unsubscribe` stops future publishes from parking; a publisher already parked is released only by draining the channel or `chan_close` |
| patra_queue | SQL injection via payload | Injection (closed) | Prepared statement with a bound parameter since **2.6.9** — `patra_prepare("INSERT INTO jobs VALUES (?, ?, ?, 0, ?)")` + `patra_bind_text`. The payload never enters the SQL text; no consumer sanitization required |
| patra_queue | Queue file readable by other users | Job payload disclosure | A new queue file and its WAL are created `0600` since **2.13.1** (patra 1.17.0; `0644` before, readable by every user on the host). An existing file keeps the mode it has, so `chmod 600` one made by an earlier release. A deployment that shares the file with another user widens the mode itself. ⚠ Windows has no modes: there the file takes the access list of its directory, so put it in one only the service can read |
| every module | Memory runs out, or a peer makes it run out | A write to address 0, which ends the process | Since **2.14.0** a call that is refused memory says so and keeps nothing: a rate limiter **refuses** the key it cannot remember, verifying a signature answers 3 and never a pass, a Redis or PostgreSQL connection that loses its place is closed. ⚠ A `map` or `vec` on the bump heap that has to grow and cannot still ends the process, with a message: that is the standard library's |
| postgres_backend | Password-derived keys on the stack | Key leakage | `secret var`s since **2.14.0**: the compiler clears them on every way out of the function, where `memset` stood at its end |
| crew | A task that writes what another reads | Wrong results, no crash | The caller's to keep apart: nothing here can check it |
| patra_queue | Unbounded disk growth | Disk exhaustion | Consumer responsibility — periodically sweep `completed`/`failed` rows |

## Memory Safety

Cyrius provides no memory safety guarantees at the language level. All memory management
is manual via `fl_alloc`/`fl_free` (freelist) and `alloc` (bump allocator).

Mitigations:
- Struct layouts are documented with offsets — all code follows documented layouts
- No pointer arithmetic beyond documented struct boundaries
- Freelist allocator provides size-class isolation (16-4096 byte classes)
- Large allocations (>4096) go directly to mmap/munmap

## Supply Chain

- **Zero external dependencies, in every profile** — `dist/majra.cyr` and the five other bundles all draw solely on the Cyrius stdlib snapshot (provisioned into `lib/` by `cyrius lib sync --full` from the version pinned in `cyrius.cyml` and hashed into `cyrius.lock` by `cyrius deps`; `lib/` itself is gitignored, repopulated on every CI run + every developer build)
- **No git dependencies at all** — `sigil` (the crypto boundary) and `sakshi` (structured logging, reached only transitively through patra, sandhi and sigil) are both *folded stdlib modules*: declared in `[deps].stdlib`, provisioned into `lib/sigil.cyr` / `lib/sakshi.cyr` by `cyrius lib sync --full`, and version-tied to the toolchain pin — sigil since 2.6.8, sakshi since 2.6.1 (its `[deps.sakshi]` block, added at 2.5.2 to counter a silent downgrade from sigil's own manifest, was retired once sigil dropped that dep). `cyrius.lock` is one SHA-256 per synced file plus the `cyrius<TAB><pin>` trailer — no commit-pin, because there is no git dep to pin — and CI's `cyrius deps --verify` enforces hash match. Both are in the same organization, bootstrapped from the same compiler; sigil is audited as part of the AGNOS crypto boundary. **Version-pinning note**: the toolchain pin is what pins the resolved bytes. Do not re-add a `[deps.<name>]` block for a folded module to "pin" it — `distlib` reclassifies it out of the stdlib leaves and silently drops it from the `.deps` sidecars (see [`dependency-watch.md`](dependency-watch.md))
- **No package manager** — no supply chain attack vector via crate registries
- **Compiler is self-hosting** — Cyrius bootstraps from a 29 KB seed binary
- **Byte-identical verification** — compiler self-compilation produces identical output
- **Distribution freshness gate** — CI runs all six `cyrius distlib` profiles and fails if any file under `dist/` differs from the committed copy, the `.deps` sidecars included (since 2.14.0), preventing stale bundles from shipping out-of-sync with the committed `src/` (`cyrius deps` writes the lockfile and regenerates nothing)
