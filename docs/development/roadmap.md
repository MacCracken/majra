# Majra Roadmap

**This file is forward-facing only.** What shipped lives in
[`CHANGELOG.md`](../../CHANGELOG.md); what is true *right now* — versions, pins,
test counts, bundle sizes — lives in [`state.md`](state.md). When an item here
ships, **delete it**; do not convert it into a changelog entry.

Every item below was re-checked against the 2.14.0 tree on 2027-01-02: still
open in the code. None waits on cyrius 6.8.9 or on the sigil it folds (3.16.5).

## The road to 3.0.0

Every open item is pinned to the release that ships it, ending at 3.0.0. The
order is the expected-value order the trigger-gated list already had. Each item
keeps the trigger it used to wait on, as the reason it exists; the schedule no
longer waits for one to fire.

| Release | Ships | Kind |
|---|---|---|
| 2.14.x | The backends suite on agnos | PATCH |
| last 2.14.x | P(-1) hardening pass | PATCH |
| **2.15.0** | WebSocket pub/sub bridge | MINOR |
| last 2.15.x | P(-1) hardening pass | PATCH |
| **2.16.0** | QUIC transport | MINOR |
| last 2.16.x | P(-1) hardening pass | PATCH |
| **2.17.0** | Shared-memory IPC transport, if its benchmark gate passes | MINOR |
| last 2.17.x | P(-1) hardening pass at the v3.0 cut | PATCH |
| **3.0.0** | The removals: bare `ERR_*`, `_metrics_arg3` / `_metrics_arg4` | MAJOR |

- **The three capabilities moved back by one MINOR** when the crew of threads
  took 2.14.0. Their order and their scope are as they were.
- **One capability per MINOR.** [`semver.md`](semver.md) reserves PATCH for
  fixes, performance and documentation with no API change. Each item that adds
  public API therefore takes a MINOR of its own. A release function for
  something majra already hands out is hygiene, not a capability: it rides the
  next MINOR, as 2.11.0's did, unless the maintainer wants it sooner, as with
  2.13.5's `relay_free`.
- **A P(-1) patch closes every line.** CLAUDE.md § Process runs the hardening
  pass before any MINOR cut and at the v3.0 cut, and ships it as the line's last
  PATCH. 2.12's shipped as 2.12.4; the later ones get their numbers when their
  line's patches are known.
- **Other patches do not move the sequence.** Pin bumps, fixes and CI work take
  the next free 2.N.x on whatever line is current. So does a new target for
  functions that exist, as 2.13.2 and 2.13.3 were: it adds no public API.

---

## 2.14.x — The backends suite on agnos

At 2.14.0 the core, expanded, relay and crew suites ran on an agnos kernel for the
first time (by hand, 1.59.2 in QEMU, [`testing.md`](../guides/testing.md) § agnos)
and are clean. `tests/test_backends.tcyr` only builds there: its socket pairs come
from `sys_socketpair`, which agnos does not have, and it stops at the first. So
nobody has seen the encrypted IPC, the Redis, PostgreSQL and WebSocket clients or
the admin endpoint run on agnos.

**Scope**: the suite's helpers take a loopback TCP connection there, as they do on
Windows (`_tb_socketpair`, `_tb_close_hard`, `_tb_read_now`), and what then fails in
`src/` is repaired. First to look at: `_ipc_write_full` and `_ipc_read_full` call
`write` and `read` on a descriptor that is a socket on agnos.
**With it**: the patra-queue suite, which is right there about every file but misses
three time limits, for a synced write takes 33 ms. That one is agnos's, and filed.

---

## 2.15.0 — WebSocket pub/sub bridge

`src/ws.cyr` ships the RFC 6455 handshake and framing; there is no serve loop.
`ws_bridge_new` stores a hub and a connection cap that nothing reads, and a
consumer wanting fan-out drives `majra_ws_recv_frame` / `majra_ws_send_text`
from its own accept loop.

**Scope**: an accept / serve loop that subscribes each connection to the hub
and forwards matching messages as text frames, honouring `max_connections`,
with an idle timeout on the handshake read (today's byte-at-a-time read has
none) and UTF-8 validation on inbound text frames. The validator exists since
cyrius 6.7.23: `unicode_utf8_valid(src, len)` in `lib/unicode/utf8.cyr`.
**Pinned**: 2.15.0. It had waited for a consumer that wants browser fan-out from
majra rather than its own loop.

---

## 2.16.0 — QUIC transport

Unblocked on the sigil side — `x25519` is there.

**Scope**: written first, as a note under [`../architecture/`](../architecture/)
and before any parser lands. The note settles which RFC 9000 / 9001 surface majra
carries and what it takes from sigil. It is a large surface, and the audits are a
standing reminder that new wire parsers are where the bugs are, so every parser
it adds ships with a fuzz harness.
**Pinned**: 2.16.0. It had waited for a consumer needing multiplexed streams or
connection migration that Unix-socket IPC and TCP do not cover.

---

## 2.17.0 — Shared-memory IPC transport (mmap-based)

Unix-socket IPC costs a syscall per message.

**Gate: benchmark first.** Bench Unix-socket IPC at the consumers' message sizes
against an mmap-ring prototype. If the syscall is not the bottleneck, the item
moves to Non-goals with the numbers, and the road goes from 2.16 straight to
3.0.0. Nobody has demonstrated that ceiling since the roadmap's first draft
(2026-03).
**Pinned**: 2.17.0, last, because it is the only item whose case is still
unmeasured.

---

## 3.0.0

### Remove the deprecated bare `ERR_*` codes

2.8.0 prefixed the error codes `MAJRA_ERR_*` and kept every bare spelling (20 of
them at 2.11.0) as a same-value alias so existing code kept compiling. The
aliases go at 3.0.0 — or one of them sooner, if a stdlib module starts declaring
that exact name, which [`semver.md`](semver.md) § Documented exceptions already
permits. `src/main.cyr`'s `test_error` pins every alias to its replacement until
then, and `cyrius lint` notes them while they live.

### Remove `_metrics_arg3` / `_metrics_arg4`

Since 2.12.0 the four wider metrics hooks receive their third and fourth
arguments as parameters; the globals are still written only for callbacks that
read them, and are deprecated in [`semver.md`](semver.md). They go at 3.0.0.

**Gate**: the P(-1) pass at the v3.0 cut (the last 2.17.x). Nothing else in 2.x
is scheduled to break.

---

## Waiting on upstream

Nothing. Re-checked at 2.14.0 against cyrius 6.8.9 and the folds it ships. One
number is left that the standard library could name, `shutdown(2)`'s in
`src/ipc.cyr`: it is right as it is, and filed.

---

## Non-goals

- **Application-level business logic** — majra provides primitives; consumers
  define semantics.
- **Message broker replacement** — in-process library first; `redis_backend`
  covers cross-process.
- **LLVM / Cargo dependency** — Cyrius compiles directly to machine code.
- **Reimplementing crypto primitives** — crypto goes through sigil. That
  includes Ed25519 verification strictness (RFC 8032 §5.1.7's `S < L` check,
  small-order point rejection): majra delegates, and records the delegation in
  [`threat-model.md`](threat-model.md) rather than duplicating it.
