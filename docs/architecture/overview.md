# Architecture Overview

majra is a modular concurrency primitives library written in Cyrius. Each module
is a `.cyr` file included via `include` directives in dependency order.

## Module Map

```
majra (v2.14.0, ~11,263 lines across 23 modules; state.md's `src/` total of 12,145 lines / 24 files also counts the 882-line src/main.cyr self-test entry)
│
│ ── Core (always included) ────────────────────
├── error           Error codes (enum) + result helpers
├── counter         Lock-free atomic counter + majra's freelist vec / map helpers
│                   + parking on a word: futex or WaitOnAddress (2.13.3)
├── envelope        Universal message envelope (UUID, routing, payload)
├── namespace       Multi-tenant scoping (topic, key, node_id prefixing)
├── metrics         22-slot function pointer vtable for observability
│
│ ── Primitives ────────────────────────────────
├── queue           5-tier priority queue + ManagedQueue with lifecycle
├── pubsub          MQTT wildcard matching + DirectChannel + HashedChannel
│                   + unsubscribe and per-subscriber lag policy (2.7.0)
├── relay           Sequenced dedup relay with broadcast
├── barrier         N-way barrier (sync + concurrent, blocking)
├── heartbeat       FSM health tracker + GPU telemetry + fleet stats
├── ratelimit       Token bucket + sliding window (fixed-point math)
│                   TTL sweeps + an LRU key cap (evict_to, 2.12.0)
├── crew            Threads that share one short job after another (2.14.0);
│                   stands alone: [lib.crew] only, uses no other module
│
│ ── Networking (ipc_encrypted, ws: [lib.backends] only) ─
├── ipc             Unix domain socket framing (4-byte BE length prefix)
├── ipc_encrypted   AES-256-GCM framing; per-connection key from a session
│                   handshake + HKDF since 2.9.0 (sigil AES-GCM, HKDF)
├── transport       Transport vtable + circuit breaker + connection pool
├── ws              WebSocket (SHA-1 handshake, RFC 6455 framing)
│
│ ── Composition ───────────────────────────────
├── fleet           Distributed job queue with work-stealing
├── dag             DAG workflow engine (Kahn's sort, retry, error policies)
│                   tiers serial by default; opt-in parallel (2.7.0)
│
│ ── Trust ([lib.signed] / [lib.backends]) ─────
├── signed_envelope Ed25519 over a domain-prefixed canonical encoding
│                   (`majra/signed-envelope/v1`, 2.9.0; sigil Ed25519)
│
│ ── Operations ([lib.admin] / [lib.backends]) ─
├── admin           HTTP admin/metrics endpoint (/health, /fleet, /ratelimit)
│
│ ── Backends ([lib.backends] profile only) ────
├── redis_backend    RESP2 protocol (SET/GET, ZADD, PUBLISH, HSET, EVAL)
├── postgres_backend PostgreSQL v3 wire protocol (startup, SCRAM, TLS, query, CRUD)
│                   pg_connect_tls verifies the certificate (2.13.0);
│                   ⚠ pg_connect is plaintext, trusted paths only
└── patra_queue      Durable priority queue backed by patra (survives restart)
```

## Distribution profiles

Six bundles are produced by `cyrius distlib --all`. Consumers pick the smallest profile that covers their needs, and only one of the first five: they share modules. The crew shares nothing with them and can stand beside any.

| Bundle                    | Profile           | Modules            | Needs sigil? | Consumer use-case |
|---------------------------|-------------------|--------------------|--------------|-------------------|
| `dist/majra.cyr`          | `[lib]` (default) | 15 core modules    | no  | In-process concurrency primitives; no network surface |
| `dist/majra-signed.cyr`   | `[lib.signed]`    | 15 core + `signed_envelope` | **yes** | Cross-node integrity via Ed25519 signatures |
| `dist/majra-admin.cyr`    | `[lib.admin]`     | 15 core + `admin`  | no  | Operator-facing HTTP observability endpoint |
| `dist/majra-backends.cyr` | `[lib.backends]`  | 15 core + signed + admin + 4 network modules (ipc_encrypted, ws, redis_backend, postgres_backend) + patra_queue (durable, file-backed) | **yes** | Full cross-process distribution with durability |
| `dist/majra-relay.cyr`    | `[lib.relay]`     | 6 of the core's: error, counter, envelope, namespace, metrics, relay | no  | The relay alone |
| `dist/majra-crew.cyr`     | `[lib.crew]`      | crew | no  | Several threads for the many short jobs of a frame |

**Targets.** Every bundle builds for Linux on x86_64, aarch64 and riscv64 (all run in CI, the last two under qemu; riscv64 since 2.14.0) and for agnos, where the core, the relay and the crew have run by hand (2.14.0). Every bundle also builds and runs on Windows 8 or later (2.13.3; the relay bundle since 2.13.2): CI runs the suites under wine, and a release runs them on a real machine. What differs by target is in three places. `src/counter.cyr` parks a thread on a futex, or on Windows's `WaitOnAddress`; on an agnos kernel older than 1.58.0, which has neither, it yields. `src/ipc.cyr` has Unix sockets on Linux and macOS only, and answers `MAJRA_ERR_IPC` elsewhere; its framing uses Winsock's calls on Windows. The Redis, PostgreSQL and WebSocket modules make every socket call through `lib/net.cyr`.

"Needs sigil?" means majra's own code calls into it. Since cyrius 6.6.18 each `.deps` sidecar is computed from what its bundle actually includes rather than mirroring `[deps].stdlib`, so only the signed sidecar names `sigil`; the admin and backends sidecars name `sandhi`, which reaches it (sandhi → tls), and the core sidecar does not name it at all. The per-profile leaf lists are in the README's *Using majra as a dependency*.

## Design Principles

1. **Zero core dependencies** — `dist/majra.cyr` pulls nothing beyond the Cyrius stdlib. Richer profiles (`signed`, `backends`) reach sigil — first-party, and since 2.6.8 a folded cyrius stdlib module rather than a git dep, no external crates.
2. **Thread-safe by default** — concurrent variants use the stdlib mutex, a
   futex (Windows: `WaitOnAddress`) where a caller blocks, and atomics for counters, job ids and relay
   refcounts.
3. **No per-call state in globals** — a file-scope global serialised only by a
   per-object mutex is clobbered by a second object using a different lock.
   `relay` and `barrier` dropped theirs at 2.6.0 and 2.6.9, and
   `postgres_backend` its connect-path globals and `_pg_connect_mtx` at 2.8.1;
   they were a workaround for cc3/cc5 local clobbering that cyrius 6.x has not
   shown in majra. Prefer locals and caller-provided out-buffers. `metrics`
   was the last holdout: its four hooks with a third or fourth argument passed
   it through `_metrics_arg3` / `_metrics_arg4` until 2.12.0, and now pass it as
   a parameter (the globals are still written, deprecated, until 3.0.0).
4. **Fixed-point math** — no floating point; token buckets use x1000 scaling.
5. **Eviction where it is asked for** — the keyed collections expose TTL
   eviction (`ratelimit_evict_stale`, `sliding_window_evict_stale`,
   `relay_evict_stale_dedup`), and the two limiters a count cap
   (`ratelimit_evict_to`, `sliding_window_evict_to`, least recently seen
   first, lossy — 2.12.0), but **the caller must schedule it**; only
   heartbeat evicts autonomously, via `eviction_cycles`. Pubsub releases
   subscribers on explicit `pubsub_unsubscribe`, or bounds them per-subscriber
   through a `PUBSUB_LAG_*` policy.
6. **Multi-tenant ready** — Namespace module provides topic/key/node-ID scoping.
7. **Vtable polymorphism** — traits replaced by function pointer structs.

## Concurrency Model

| Type | Backing | Use case |
|------|---------|----------|
| PriorityQueue | 5 vecs (one per tier) | Single-owner enqueue/dequeue |
| ConcurrentPQ | PQ + mutex + futex | Shared, blocking dequeue_wait |
| ManagedQueue | CPQ + hashmap + mutex | Full lifecycle management |
| ConcurrentHeartbeatTracker | hashmap + mutex | Shared fleet tracking |
| ConcurrentBarrierSet | hashmap + mutex + futex | Blocking arrive_and_wait |
| RateLimiter | hashmap + mutex | Token bucket per key |
| SlidingWindowLimiter | hashmap + mutex | Window counter per key |
| Relay | hashmap + mutex + counter | Dedup + broadcast |
| DirectChannel | MPSC channel | Raw point-to-point |
| HashedChannel | hashmap of channels | Topic-routed |
| PubSub | 2 hashmaps (exact + pattern) | Full pub/sub with wildcards |
| Crew | atomics, one 64-byte line for each writer, a channel to wake each thread | Hundreds of jobs of a few microseconds; the same bits for any number of threads |
| ConnectionPool | hashmap + mutex | Per-endpoint reuse + circuit breaker |
| FleetQueue | hashmap + mutex | Distributed work-stealing |

## Data Flow

```
Producer ──► DirectChannel ──────────────────────► chan_recv     (send only ~82 ns/op, 2.11.0)
Producer ──► HashedChannel ──► topic hash lookup ► chan_recv
Producer ──► PubSub ──► exact O(1) + pattern ───► chan_recv     (publish + recv ~350 ns/op, 2.11.0)
                                                └──► consumer accept loop ──► majra_ws_send_text ──► WebSocket clients

Producer ──► ManagedQueue ──► priority dequeue ──► Consumer
                           └──► job state lifecycle (queued → running → completed)

Node A ──► relay_send() ──────────────────────────► subscribers via channels
Node B ──► relay_receive() ──► dedup filter ──────► subscribers

FleetQueue ──► select_node (least loaded) ──► ManagedQueue on target node
            ──► rebalance() ──► steal from overloaded ──► redistribute
```

The two latencies are 9-trial medians from the 2.11.0 `cyrius bench` run (the `bench-history.csv` row): `direct_channel_send` (send only, no receive) and `pubsub_1sub_publish` (publish plus one `chan_recv`), so they are not a like-for-like comparison (see `benches/bench_all.bcyr`); point-in-time perf snapshots live in `docs/benchmarks/`.

The WebSocket leg is consumer-owned: `ws` ships framing primitives only — there is no pub/sub → WebSocket loop in majra, and `ws_bridge_new` is a configuration holder with accessors (see the `src/ws.cyr` header).

## Distributed Architecture

```
Process A                          Redis                          Process B
┌─────────────┐                  ┌─────────┐                  ┌─────────────┐
│ redis_pub   │ ◄──── PUBLISH ──►│  Redis  │◄──── PUBLISH ──►│ redis_pub   │
│ redis_zadd  │ ◄──── ZADD ────►│  Server │◄──── ZPOPMIN ──►│ redis_zpop  │
│ redis_hset  │ ◄──── HSET ────►│         │◄──── HGET ────►│ redis_hget  │
│ redis_setex │ ◄──── SETEX ───►│         │◄──── EXISTS ──►│ redis_exist │
└─────────────┘                  └─────────┘                  └─────────────┘

Process A                        PostgreSQL                    Process B
┌──────────────────┐           ┌───────────┐              ┌──────────────────┐
│ pg_query         │ ◄── SQL ──►│  Postgres │◄── SQL ────►│ pg_query         │
│ pg_exec          │           │  Server   │              │ pg_exec          │
└──────────────────┘           └───────────┘              └──────────────────┘
```

Box labels are abbreviated to fit: `redis_pub` / `redis_zpop` / `redis_exist` are `redis_publish` / `redis_zpopmin` / `redis_exists`; the other labels are the exact function names.

## Consumers

The consumer table (who pins which modules and profile) is live state and lives in [`docs/development/state.md` § Consumers](../development/state.md#consumers), refreshed every release. Profiles are indicative — consumers pin whatever they need, and a consumer wanting only the core can always pin `majra` regardless of what modules they reference.
