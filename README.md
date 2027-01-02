# Majra

> مجرا (Arabic/Persian: conduit, channel) — Distributed queue & multiplex engine

Majra provides shared messaging primitives for the [AGNOS](https://github.com/MacCracken) ecosystem, eliminating duplicate pub/sub, queue, relay, and heartbeat implementations across [AgnosAI](https://github.com/MacCracken/agnosai), [ifran](https://github.com/MacCracken/ifran), [SecureYeoman](https://github.com/MacCracken/secureyeoman), and [daimon](https://github.com/MacCracken/daimon).

**Written in [Cyrius](https://github.com/MacCracken/cyrius)** — compiles to a statically linked binary via `cyrius build`, for x86_64-Linux natively, and for aarch64-Linux and riscv64-Linux via `cyrius build --aarch64` and `--riscv64` (CI runs the non-live suites under qemu — see docs/development/state.md). Every bundle also builds and runs on Windows (`cyrius build --win`; CI runs the suites under wine), where only the Unix-socket IPC is missing. Optional crypto surface (signed envelopes, encrypted IPC) pulls [sigil](https://github.com/MacCracken/sigil), a folded cyrius stdlib module — since majra 2.6.8 it is declared under `[deps].stdlib` and arrives with the toolchain snapshot rather than as a separate git dep. The core profile has no crypto surface at all, and majra declares **zero git dependencies**.

## Modules

| Module | Description |
|--------|-------------|
| **pubsub** | Three-tier pub/sub: DirectChannel, HashedChannel, PubSub with MQTT wildcard matching. Unsubscribe + per-subscriber lag policy (`PUBSUB_LAG_BLOCK` is the default — a stalled subscriber blocks publishes to its own topic) |
| **queue** | Multi-tier priority queue + ManagedQueue with job lifecycle management |
| **relay** | Sequenced, deduplicated relay — unicast (`relay_send`) and broadcast (`relay_broadcast`); `relay_free` gives one back |
| **transport** | Transport vtable + connection pool with circuit breaker |
| **ipc** | Length-prefixed framing over Unix domain sockets |
| **ipc_encrypted** | AES-256-GCM encrypted IPC with key rotation and nonce tracking |
| **heartbeat** | TTL-based node health: Online / Suspect / Offline with GPU telemetry and fleet stats |
| **ratelimit** | Token bucket + sliding window rate limiters (fixed-point math); lossless TTL sweeps, plus a hard key cap that holds under key-spraying (`ratelimit_evict_to` / `sliding_window_evict_to`, least recently seen first, 2.12.0) |
| **barrier** | N-way barrier synchronisation with deadlock recovery |
| **crew** | Several threads that share one short job after another, as within the frame of a game: an empty job costs some 0.2 to 0.5 µs, and the result has the same bits for any number of threads (2.14.0). In a bundle of its own, `dist/majra-crew.cyr` |
| **dag** | DAG workflow engine — tier-based scheduling, retry, error policies. Tiers run **serially by default**; `workflow_def_set_parallel` opts in (break-even is a ~89µs step, and your executor must be thread-safe) |
| **fleet** | Distributed job queue with work-stealing across nodes |
| **namespace** | Multi-tenant scoping for topics, keys, and node IDs |
| **metrics** | Pluggable metrics vtable with 22 hook points |
| **redis_backend** | Cross-process pub/sub, sorted-set queues, hash-based rate limiter, heartbeat via RESP protocol |
| **postgres_backend** | PostgreSQL workflow + queue storage via wire protocol v3 — SCRAM-SHA-256 auth, and TLS with a verified certificate via `pg_connect_tls` (2.13.0) |
| **ws** | WebSocket framing primitives (RFC 6455) — SHA-1 upgrade handshake, frame read/write, ping/pong/close, optional Origin policy (`ws_set_origin_check`, 2.9.0). **No pub/sub bridge**: drive `majra_ws_recv_frame` / `majra_ws_send_text` from your own accept loop |
| **signed_envelope** | Ed25519 signatures over a canonical envelope encoding (via sigil) |
| **admin** | Read-only HTTP admin/metrics endpoint (`/health`, `/fleet`, `/ratelimit`) |
| **patra_queue** | Durable job queue backed by patra — survives process restart |

## Quick Start

```cyrius
# Built from src/ directly, so the entry point supplies every stdlib module
# the code reaches into — this is the minimum set for pubsub. (The dist/
# bundles carry their own `include` block; see "Using majra as a dependency".)
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/alloc.cyr"
include "lib/freelist.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/hashmap.cyr"
include "lib/syscalls.cyr"
include "lib/tagged.cyr"
include "lib/thread.cyr"

include "src/error.cyr"
include "src/counter.cyr"
include "src/pubsub.cyr"

fn main() {
    alloc_init();
    fl_init();

    # Create a pub/sub hub
    var ps = pubsub_new();

    # Subscribe to a topic
    var ch = pubsub_subscribe(ps, "events/created");

    # Publish a message
    pubsub_publish(ps, "events/created", 42);

    # Receive
    var msg = chan_recv(ch);
    return 0;
}
```

### Managed Queue with Priority

```cyrius
var mq = mq_new("training-jobs", 4);

# Enqueue with priority
mq_enqueue(mq, PRIORITY_CRITICAL, job_data_1);
mq_enqueue(mq, PRIORITY_NORMAL, job_data_2);

# Dequeue (highest priority first)
var job = mq_dequeue(mq);
# ... process job ...
mq_complete(mq, job);
```

### Multi-Tenant Isolation

```cyrius
var ns = namespace_new("tenant-42");
    if (ns == 0) { return 1; }   # refused: prefix held / : # + or a control byte

# Scoped topics
var topic = namespace_topic(ns, "events/created");
pubsub_publish(ps, str_data(topic), payload);

# Scoped rate limiting
ratelimit_check(rl, str_data(namespace_key(ns, "api")));
```

### Redis Backend

```cyrius
var rc = redis_connect_default();
redis_set_prefix(rc, "majra:");

redis_set(rc, "key", "value");
var v = redis_get(rc, "key");

# Sorted-set queue
redis_zadd(rc, "queue:jobs", "job-data", -priority);
var popped = redis_zpopmin(rc, "queue:jobs");
```

### PostgreSQL Workflow Storage

```cyrius
# TLS, the certificate verified against a CA file and bound to the server's name.
# pg_connect(host, port, user, db, password) is the plaintext form: loopback only.
var conn = pg_connect_tls("10.0.0.5", 5432, "postgres", "majra", "password",
  "db.internal.example", "/etc/majra/pg-ca.pem");
pg_init_workflow_tables(conn);
pg_save_workflow_def(conn, "wf-1", "my workflow", "[]");
```

### A crew of threads for short jobs

```cyrius
# dist/majra-crew.cyr. A job is a function and a number of tasks that have nothing
# to do with each other: smooth(world, k) for every k below `tasks`.
var crew = majra_crew_new(8);            # the caller's own thread among them; 0 is a crew too
majra_crew_up(crew);                     # awake for the jobs of a frame
majra_crew_do(crew, &smooth, world, tasks);
majra_crew_do(crew, &shade, world, tasks);
majra_crew_down(crew);                   # asleep until the next
majra_crew_drop(crew);
```

## Architecture

```
majra (v2.14.0, ~11,263 lines across 23 modules; 12,145 across 24 files counting the src/main.cyr self-test entry — see docs/development/state.md)
│
│ ── Core ──────────────────────────────────────
├── error           Error codes + result helpers
├── counter         Lock-free atomic counter + majra's freelist vec / map helpers
├── envelope        Universal message envelope (UUID, routing, payload)
├── namespace       Multi-tenant scoping (topic, key, node_id prefixing)
├── metrics         22-slot function pointer vtable for observability
│
│ ── Primitives ────────────────────────────────
├── queue           5-tier priority queue + managed lifecycle
├── pubsub          MQTT wildcard matching + DirectChannel + HashedChannel
├── relay           Sequenced dedup relay with broadcast
├── barrier         N-way barrier (sync + concurrent, blocking)
├── crew            Threads that share short jobs (a bundle of its own)
├── heartbeat       FSM health tracker + GPU telemetry + fleet stats
├── ratelimit       Token bucket + sliding window (fixed-point)
│
│ ── Networking ────────────────────────────────
├── ipc             Unix domain socket framing (4-byte BE length prefix)
├── ipc_encrypted   AES-256-GCM framing with nonce management (via sigil)
├── transport       Transport vtable + circuit breaker + connection pool
├── ws              WebSocket (SHA-1 handshake, RFC 6455 framing)
│
│ ── Composition ───────────────────────────────
├── fleet           Distributed job queue with work-stealing
├── dag             DAG workflow engine (Kahn's sort, retry, error policies)
│
│ ── Backends ──────────────────────────────────
├── redis_backend    RESP2 protocol (SET/GET, ZADD/ZPOPMIN, PUBLISH, HSET, EVAL)
├── postgres_backend PostgreSQL v3 wire protocol (startup, SCRAM, TLS, query, CRUD)
└── patra_queue      Durable priority queue backed by patra (survives restart)
│
│ ── Trust ─────────────────────────────────────
├── signed_envelope Ed25519 signatures over canonical envelope encoding (via sigil)
│
│ ── Operations ────────────────────────────────
└── admin           HTTP admin/metrics endpoint (/health, /fleet, /ratelimit)
```

## Building

```bash
# One-time setup (cyrius 6.x): stdlib snapshot, then the lockfile.
# majra declares ZERO git deps — `cyrius deps` resolves nothing, but it is what
# writes and verifies cyrius.lock.
# `--full` is load-bearing since 6.4.x — the bare form copies only the
# declared [deps].stdlib subset and omits the toolchain modules sigil and
# sandhi reach into.
cyrius lib sync --full && cyrius deps

# Compile (core engine) — --no-deps keeps the lib-synced ./lib/ intact
cyrius build --no-deps src/main.cyr build/majra

# Run core tests
./build/majra

# Full test matrix — 1,979 assertions at 2.14.0.
# Counts move every release; docs/development/state.md carries the current ones.
cyrius build --no-deps tests/test_core.tcyr        build/test_core        && ./build/test_core
cyrius build --no-deps tests/test_backends.tcyr    build/test_backends    && ./build/test_backends
cyrius build --no-deps tests/test_patra_queue.tcyr build/test_patra_queue && ./build/test_patra_queue
sh tests/relay-targets.sh   # the relay and crew bundles on x86_64, aarch64 and riscv64 (qemu) and Windows (wine)
sh tests/windows.sh         # every suite, fuzz harness and example on Windows (wine, or a real host over ssh)

# aarch64-Linux and riscv64-Linux: cross-build any entry point the same way and
# run it under qemu (full recipe in docs/guides/testing.md; CI runs every suite
# this way, 25x each)
cyrius build --aarch64 --no-deps src/main.cyr build/majra_aarch64 && qemu-aarch64 ./build/majra_aarch64

# Benchmarks
cyrius build --no-deps benches/bench_all.bcyr build/bench_all && ./build/bench_all

# Soak tests (on-demand, not in CI)
cyrius build --no-deps tests/soak/soak_queue.cyr build/soak_queue && ./build/soak_queue

# Project sweep: fmt, lint, docs, tests, bench
# (the syscall/network policy check is separate: cyrius deny src/main.cyr)
cyrius audit

# Regenerate all six distribution bundles (commit alongside src/ changes)
cyrius distlib --all    # or one at a time:
cyrius distlib          # → dist/majra.cyr           (core engine, 15 modules)
cyrius distlib signed   # → dist/majra-signed.cyr    (+ signed_envelope)
cyrius distlib admin    # → dist/majra-admin.cyr     (+ admin endpoint)
cyrius distlib backends # → dist/majra-backends.cyr  (everything: signed + admin + redis/pg/ws/encrypted IPC + patra_queue)
cyrius distlib relay    # → dist/majra-relay.cyr    (the relay alone, 6 modules)
cyrius distlib crew     # → dist/majra-crew.cyr     (the crew alone, 1 module)
```

## Using majra as a dependency

Downstream Cyrius projects wire majra into their `cyrius.cyml`:

```toml
[deps.majra]
git = "https://github.com/MacCracken/majra.git"
tag = "<majra version>"
modules = ["dist/majra.cyr"]             # core engine only — lean, no crypto
# or pick exactly ONE richer profile instead:
# modules = ["dist/majra-signed.cyr"]    # core + Ed25519-signed envelopes (pulls sigil)
# modules = ["dist/majra-admin.cyr"]     # core + HTTP admin/metrics endpoint
# modules = ["dist/majra-backends.cyr"]  # everything: signed + admin + redis/pg/ws/encrypted IPC/patra_queue
# or the smaller one:
# modules = ["dist/majra-relay.cyr"]     # relay + what it stands on (error, counter, envelope, namespace, metrics)
# the crew of threads is in none of them, so it can stand beside any:
# modules = ["dist/majra-relay.cyr", "dist/majra-crew.cyr"]
```

`cyrius deps` resolves the tag and copies the chosen bundle into `lib/` under its own name — `lib/majra.cyr`, `lib/majra-signed.cyr`, `lib/majra-admin.cyr`, `lib/majra-backends.cyr`, `lib/majra-relay.cyr` or `lib/majra-crew.cyr`. A plain `cyrius build` prepends it (and the sidecar leaves) to your entry point automatically; an entry point built with `--no-deps` `include`s it by hand.

Take one of the first five, never two: they share modules, so two in one program declare the same functions twice. `majra-crew` shares no name with any of them. The core bundle and the three richer ones hold everything the relay bundle does, so a program that outgrows it changes that one line.

**On Windows** (since 2.13.3; Windows 8 or later) every function works as on Linux, with one exception: `ipc_bind`, `ipc_accept` and `ipc_connect` answer `Err(MAJRA_ERR_IPC)`, because there are no Unix sockets to give. The framing and the encrypted IPC above them run over any connected socket, so take one from `lib/net.cyr`.

Each bundle opens with a compile-verified `# Requires` block — one `include "lib/<leaf>.cyr"` per leaf of its `.deps` sidecar — so it is raw-includable: hand-included under `--no-deps`, it needs those leaves in your `lib/` (a `cyrius lib sync --full` provides them) and nothing else. Since cyrius 6.6.18 a sidecar names only the leaves nothing else in the bundle includes; the folded modules (sigil, sandhi, patra) pull their own. At 2.13.1 (cyrius 6.7.24) the first four were built by a clean consumer that includes nothing but the bundle — 0 undefined on x86_64, aarch64 and agnos; at 2.13.2 so was the relay bundle, on those three and on Windows. At 2.14.0 (cyrius 6.8.9) all six build so with no message for x86_64, aarch64, riscv64, Windows and agnos:

| Profile | `.deps` sidecar at 2.14.0 |
|---|---|
| `majra` (core) | 13 leaves — `syscalls`, `str`, `result`, `freelist`, `sync`, `atomic`, `hashmap`, `fnptr`, `vec`, `chrono`, `string`, `fmt`, `thread` (`freelist` brings `alloc` itself) |
| `majra-signed` | 15 — core's 13 + `ct`, `sigil` |
| `majra-admin` | 1 — `sandhi`, which brings `net`, `tls`, `sigil`, … itself |
| `majra-backends` | 3 — `sandhi`, `patra`, `sha1` |
| `majra-relay` | 12 — core's 13 without `fmt` |
| `majra-crew` | 7 — `thread`, `syscalls`, `atomic`, `fnptr`, `freelist`, `string`, `chrono` |

> **Toolchain floor (measured at 2.14.0): cyrius 6.8.9 for every bundle but the crew's.** They use the standard library's `map_free_a`, which that release added; on an older one the build stops at `undefined function 'map_free_a'`. `dist/majra-crew.cyr` builds on 6.7.24 too. 2.13.1 to 2.13.5 need 6.7.21 (`fl_allocator`).
>
> ⚠ **majra 2.9.0 through 2.13.0 must not be built on cyrius 6.7.21 or newer.** Those releases free the outgrown buffer themselves, so it is freed twice and two later allocations share one block. Take 2.13.1 together with the pin.

> **Sidecar history.** Through 2.6.7 the `majra-signed` and `majra-backends` sidecars omitted `sigil` (a `[deps.sigil]` git dep made `distlib` classify it out of the stdlib leaves), so a sidecar-only consumer built `OK` and SIGILLed on its first `ed25519_*` call. Fixed at 2.6.8; if you pin 2.6.7 or earlier, add `sigil` yourself.

There is no separate sigil profile to pull for a `signed`-only consumer: sigil rides the stdlib snapshot (`lib/sigil.cyr` — named by the signed sidecar, reached through sandhi by admin and backends), and adding a `[deps.sigil]` git dep to slim it reintroduces the through-2.6.7 problem — `distlib` reclassifies the module out of the stdlib leaves and drops it from the `.deps` sidecars.

## Ecosystem

| Consumer | Modules used |
|----------|-------------|
| **daimon** | pubsub, relay, ipc |
| **AgnosAI** | pubsub, queue, relay, barrier |
| **hoosh** | queue, heartbeat, fleet |
| **sutra** | heartbeat, fleet, dag |
| **stiva** | dag, heartbeat, ipc |
| **ifran** | queue, pubsub, heartbeat, fleet |
| **nomi** | crew (it asked for it, and drops its own copy) |
| **kiran** | relay (its multiplayer, in the port under way; the relay bundle, for Linux and Windows) |
| **secureyeoman** | pubsub, ratelimit, heartbeat, queue, dag, namespace, relay, ipc_encrypted (per docs/guides/migration-secureyeoman.md) |

## Ported from Rust

Majra was originally a Rust library (v1.0.4, ~13,000 lines). It was ported to Cyrius via `cyrius port`, re-implementing all modules from scratch.

| Metric | Rust v1.0.4 | Cyrius v2.14.0 |
|--------|-------------|---------------|
| Source lines | 12,969 | 12,145 (all of `src/`, incl. the 882-line `src/main.cyr` test entry; 11,263 in the 23 modules — much of the growth since the port is rationale comments from six hardening passes) |
| Modules | 22 | 23 (QUIC transport not ported yet — pinned to 2.16.0; see roadmap § 2.16.0) |
| Dependencies | 25 crates | 0 — sigil is a folded stdlib module |
| Toolchain | cargo + rustc + LLVM | cyrius 6.8.9 |

## License

GPL-3.0-only
