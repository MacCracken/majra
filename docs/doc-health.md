---
name: Majra Documentation Health
description: Living ledger of doc currency in the majra repo — fresh / evergreen / frozen, refreshed as docs are touched
type: state
---

# Documentation Health — majra

> **Last refresh**: 2027-01-02 (2.14.0) — the crew of threads, riscv64, cyrius 6.8.9 and the sixth
> P(-1) pass: a new audit report (`docs/audit/2027-01-02-audit.md`), CHANGELOG, state, roadmap (the three
> capabilities one MINOR further on, the backends suite on agnos new), semver (the crew, `pg_row_free`, what
> now answers), quirks (#16 new, #9 rewritten), dependency-watch, threat-model, testing (the suites built
> three other ways, riscv64, an agnos section that has results), README, overview, CONTRIBUTING and SECURITY;
> nomi's issue is resolved and archived. CLAUDE counts six bundles and six suites. 2.13.5 before it — `relay_free`: CHANGELOG, state, semver (two functions in a
> PATCH), roadmap (the rule they are an exception to), testing, README and overview counts, a threat-model
> row; kiran's issue is resolved and archived. 2.13.4 before it — the close-while-sending fix: CHANGELOG, state,
> roadmap (item deleted), testing, README and overview counts, a threat-model row. 2.13.3
> before it — Windows for every bundle: CHANGELOG, state,
> testing (the Windows section rewritten), README, overview, CLAUDE, CONTRIBUTING, quirks
> (#15 new), dependency-watch, threat-model (a queue file's access on Windows) and roadmap
> (2.13.3 deleted, 2.13.4 added). 2.13.2 before it — the relay bundle: CHANGELOG, state, testing (a
> Windows section), README, overview, CLAUDE, CONTRIBUTING, dependency-watch and
> threat-model count five bundles and say which one runs on Windows; kiran's issue is
> resolved and archived. 2.13.1 before it — the cyrius 6.7.24 pin move and the double
> free it would have made: CHANGELOG, state (pin, folds, lock, footprint, counts, the
> patra in-flight row dropped), roadmap (the map compaction, the patra item and the
> `chan_new` note deleted), quirks (#14 new), dependency-watch, testing, README (the
> toolchain floor rewritten), overview, threat-model, CLAUDE and CONTRIBUTING. The
> PostgreSQL client's cleartext-only claim, false since 2.13.0, is gone from SECURITY,
> CONTRIBUTING, overview and the two consumer guides' ⚠ notes. 2.13.0 before it — PostgreSQL SCRAM + TLS and the namespace
> release: CHANGELOG, state (counts, footprint, the PG in-flight row dropped),
> roadmap (2.13.0 deleted), testing (counts, the SCRAM + TLS live setup), README
> (module row, example, footprint), semver (new API), threat-model (the PG rows,
> the stale quote-doubling claim, the fifth audit) and the new
> `tests/fixtures/README.md`. 2.12.4 before it — the P(-1) pass: a new audit report
> (`docs/audit/2026-10-31-audit.md`), CHANGELOG, state, roadmap (2.12.4 deleted,
> the namespace item added to 2.13.0), testing guide, README count and
> dependency-watch's patra bullet touched. 2.12.3 before it: the aarch64 lane's patra-queue
> failure traced to a qemu 8.2.2 `EFAULT` race and the lane pinned to qemu
> 11.1.3: CHANGELOG, state, roadmap (item deleted, schedule pinned to 3.0.0), testing
> guide and README (count stamp, QUIC row) touched. 2.12.2 before it: CI gained the aarch64 run lane and
> the agnos column for every suite: the docs that described either lane as
> unwired or the two suites as non-building were rewritten, and the two shipped
> roadmap items deleted. The 2.12.1 refresh before it (the 6.7.18 pin move)
> re-measured every doc that carries the pin.
> **Scope**: this repo only — root files, the whole `docs/` tree and
> `tests/soak/README.md` and `tests/fixtures/README.md`. Cross-repo pin drift lives in
> [`development/dependency-watch.md`](development/dependency-watch.md).

A **ledger**, not a one-time audit: rewrite rows in place as docs change. Stale
module, SQL or crypto docs here propagate downstream as consumer
mis-integrations, so currency carries weight. Pattern from the
[agnosys ledger](https://github.com/MacCracken/agnosys/blob/main/docs/doc-health.md),
majra-shaped.

---

## At a glance — 2027-01-02

**35 tracked markdown files**: 6 at the root, 27 under `docs/`, 2 under
`tests/` (`fixtures/` and `soak/`).

| Bucket | Count | What it means |
|---|---|---|
| ✅ **Fresh** — checked on 2026-10-15 (2.11.0 sweep, 2.12.0 touch-ups); the CI-lane ones at 2.12.2, the PostgreSQL ones and the new fixtures README at 2.13.0, the pin-carrying ones on 2026-12-24 (2.13.1), the ones that name the bundles or a target on 2026-12-29 (2.13.3 and 2.13.4), the ones 2.13.5 names on 2026-12-30, all but the two test READMEs on 2027-01-02 (2.14.0) | 16 | Living docs; refreshed every release |
| 🔵 **Evergreen** — no version-tied claims | 1 | `CODE_OF_CONDUCT.md` (plus `LICENSE`, not markdown). Re-read annually |
| 📦 **Frozen by design** — point-in-time records, never refreshed in place | 18 | 6 audit reports, 2 benchmark snapshots, 4 migration guides, 6 archived issues |
| 🟡 **Stale** | 0 | |

---

## Tier 1 — Root files

| File | Last touched | Status | Notes |
|---|---|---|---|
| `README.md` | 2027-01-02 | ✅ Fresh | The crew, riscv64 and the 6.8.9 floor (2.14.0). `relay_free` in the relay row (2.13.5). What Windows has and lacks (2.13.3); the relay bundle, the one-bundle rule and kiran's row (2.13.2). Module table, architecture header and Rust comparison (v2.14.0: 11,263 lines across 23 modules; 12,145 across 24 files with `src/main.cyr`), the postgres row and example (2.13.0), the sidecar table (`alloc` left core and signed at 2.13.1), the toolchain floor (6.7.21 since 2.13.1, measured on both sides), test count 1,839, toolchain row 6.7.24. Names the version in six places — re-measure each on every release |
| `CHANGELOG.md` | 2027-01-02 | ✅ Fresh | Source of truth for shipped work. `[2.14.0]` is the crew, riscv64, cyrius 6.8.9 and the sixth P(-1) pass; `[2.13.5]` is `relay_free`; `[2.13.4]` is the close-while-sending fix; `[2.13.3]` is Windows for every bundle; `[2.13.2]` is the relay bundle and its three-target suite; `[2.13.1]` is the 6.7.24 pin move, the double free and the patra read-fault test; `[2.13.0]` is PostgreSQL SCRAM + TLS and the namespace release; `[2.12.4]` is the P(-1) pass (the shared-handle data loss, the corrupt-job queue block, the per-open leak) and the pinned roadmap; `[2.12.3]` is the qemu `EFAULT` root cause and the pinned qemu; `[2.12.2]` is the CI lanes (aarch64 run, agnos suites); `[2.12.1]` is the 6.7.18 pin move; `[2.12.0]` folds in the post-2.11.0 roadmap / doc sweep; the stray empty `[Unreleased]` heading between 2.1.1 and 2.1.0 (compare link to v1.0.4) is gone |
| `CLAUDE.md` | 2027-01-02 | ✅ Fresh | Six bundles, six suites and the riscv64 lane (2.14.0). Durable rules only — no inlined state. How majra code parks a thread and opens a socket so that it runs on Windows (2.13.3); five bundles and five suites (2.13.2). Language conventions re-checked at 6.7.24 (bare `return;` refused in a `: bool` fn, block-scoped `var`; reserved words at 6.7.9); the roadmap description matches its release-target shape; CI / Release shape names the cross-arch lanes (2.12.2) |
| `CONTRIBUTING.md` | 2027-01-02 | ✅ Fresh | Six bundles, `cyrius distlib --all` (2.14.0). Every module is checked on Windows too (2.13.3). The live-test note describes scram-sha-256 + ssl, as CI runs it (2.13.1); points at `sh tests/test.sh`; `cyrius audit` vs `cyrius deny` split stated; style examples name code that exists. One toolchain-tied figure (the fixup table) tracks `cyrius-quirks.md` §2 |
| `SECURITY.md` | 2027-01-02 | ✅ Fresh | The sixth audit, and what a call does without memory (2.14.0). The PostgreSQL row describes `pg_connect_tls`, SCRAM and what plaintext `pg_connect` leaves exposed (2.13.1); all audits listed; the other attack-surface rows re-checked against the code at 2.11.0; supported-versions table reads `current: see VERSION`, so it does not drift per release |
| `CODE_OF_CONDUCT.md` | 2026-08-22 | 🔵 Evergreen | Standard text |
| `VERSION` (not markdown) | 2027-01-02 | ✅ Fresh | `2.14.0`, pending tag |

## Tier 2 — Architecture (`docs/architecture/`)

| File | Last touched | Status | Notes |
|---|---|---|---|
| `overview.md` | 2027-01-02 | ✅ Fresh | Six profiles, and what differs by target (2.14.0). Module map labelled v2.14.0, its PostgreSQL entry naming SCRAM and TLS; principle 3 records `metrics` as the last global holdout, gone at 2.12.0; principle 5 names the key cap; latencies quote the 2.11.0 bench row |

`docs/architecture/` holds majra design notes, not toolchain gotchas (those live
in [`development/cyrius-quirks.md`](development/cyrius-quirks.md)). No numbered
notes earned yet.

## Tier 3 — Development (`docs/development/`)

| File | Last touched | Status | Notes |
|---|---|---|---|
| `state.md` | 2027-01-02 | ✅ Fresh | Refreshed every release (2.14.0: pin 6.8.9 and floor, folds, lock, footprint, counts, the riscv64 row, agnos by hand, nomi. 2.13.5: counts and footprint. 2.13.4: counts, footprint, the close-while-sending row dropped from In-flight. 2.13.3: the Windows row covers every bundle. 2.13.2: the Windows row, the fifth bundle and suite, CI total 1,783, kiran as a consumer. 2.13.1: pin 6.7.24, the 6.7.21 floor, fold versions, lock, footprint, counts, the patra in-flight row dropped. 2.13.0: counts, footprint re-measured, the PostgreSQL in-flight row dropped. 2.12.4: patra-queue 88 → 101, CI total 1,590, the 2.12.3 bench row listed. 2.12.3: the aarch64 row names the pinned qemu, the qemu-8.2.2 row dropped from In-flight. 2.12.2: the aarch64 and agnos rows say what CI covers; both lane rows dropped from In-flight, the qemu-8.2.2 row added. 2.12.1: pin 6.7.18, fold versions, lock, footprint, counts). In-flight table holds open items only, each pointing at its roadmap target; footprint and lockfile history condensed |
| `roadmap.md` | 2027-01-02 | ✅ Fresh | 2.14.0: the WebSocket bridge is 2.15.0, QUIC 2.16.0, shared memory 2.17.0; the backends suite on agnos is 2.14.x. The rule for release functions names 2.13.5's exception. Forward-facing only, **pinned** release by release to 3.0.0: 2.14.0 WebSocket bridge, 2.15.0 QUIC, 2.16.0 shared-memory IPC (benchmark-gated), 3.0.0 removals, a P(-1) patch closing each line. 2.13.1 deleted three items it shipped or found fixed upstream: the map compaction at the ratelimit and heartbeat sites, patra's zeroed before-image, `chan_new`'s unchecked size. Nothing waits on upstream |
| `dependency-watch.md` | 2027-01-02 | ✅ Fresh | The folds at 6.8.9, and what changed for majra in them (2.14.0). `net.cyr` carries every TCP call (2.13.3); the relay profile in the matrix (2.13.2). The folds at the 6.7.24 pin (sigil 3.14.9, patra 1.17.3, sandhi 1.14.10, sakshi 2.7.1, bayan 1.11.7, which no majra bundle reaches any more); the module table's profiles re-derived from each bundle's includes; the nine sigil functions `src/` calls and sigil 3.14.9's own leaves; patra's `0600` files and its fixed before-image read; `ESYSXLAT` re-derived (83). Also: a lib/tls + sigil bullet for PostgreSQL (2.13.0), patra's locking contract (2.12.4) and what CI's run lane covers (2.12.2) |
| `cyrius-quirks.md` | 2027-01-02 | ✅ Fresh | #16 new, #9 says that one number is left (2.14.0). #15 new at 2.13.3 (Windows); #9 says where raw socket numbers remain. Header stamped 6.7.24 (#2, #7, #9, #10 re-measured, #13 re-read); #14 new at 2.13.1 (vec and map growth frees the outgrown buffer); #1 re-tensed (not seen on 6.x); #3 names the current job-key shape; #9's verify bullet names the CI run lane (2.12.2) |
| `semver.md` | 2027-01-02 | ✅ Fresh | What 2.14.0 answers that it did not; the crew; `pg_row_free`. `relay_free` and `counter_free`, new in a PATCH (2.13.5). 2.13.0's additive API in the stability table; Promise, documented exceptions (four renames, three 2.6.9 signature changes, two 2.9.0 wire breaks), deprecations (bare `ERR_*`; `_metrics_arg3` / `_metrics_arg4` since 2.12.0); MAJOR line points at roadmap § 3.0.0 |
| `threat-model.md` | 2027-01-02 | ✅ Fresh | Rows for memory that runs out, `secret var` and the crew (2.14.0). A row for a relay per session (2.13.5). A row for a peer that stops reading an encrypted connection (2.13.4); a queue file on Windows takes its directory's access list (2.13.3); the freshness gate covers five bundles (2.13.2). A row for the queue file's mode, `0600` since 2.13.1. The PostgreSQL rows rewritten for SCRAM + TLS and the iteration cap (2.13.0), its injection row corrected (dollar-quoting since 2.8.1, not quote doubling); sigil version under the 6.7.24 pin. Audit history lists all five passes in order; nonce row carries the volume limits; the ratelimit row names the key cap and its ⚠ |
| `issues/archived/2027-01-01-nomi-a-crew-of-threads-for-everybody.md` | 2027-01-02 | 📦 Frozen | Resolved at 2.14.0 (`src/crew.cyr`); the resolution says what nomi adopts |
| `issues/archived/2026-12-30-kiran-a-relay-can-t-be-given-back.md` | 2026-12-30 | 📦 Frozen | Resolved at 2.13.5 (`relay_free`); the resolution says what kiran adopts |
| `issues/archived/2026-12-28-kiran-no-bundle-compiles-for-windows.md` | 2026-12-29 | 📦 Frozen | Resolved at 2.13.2 (`dist/majra-relay.cyr`); the resolution says what kiran adopts and what Windows for the whole core would take |
| `issues/archived/2026-09-26-agnosai-ratelimit-no-way-to-enforce-a-key-cap.md` | 2026-10-15 | 📦 Frozen | Resolved at 2.12.0 (`ratelimit_evict_to`); the resolution paragraph carries the §4 numbers and agnosai's one-line adoption |
| `issues/archived/2026-08-10-pq-dequeue-…md` | 2026-08-11 | 📦 Frozen | Resolved at 2.6.2 |
| `issues/archived/2026-09-14-raw-x86-syscall-numbers-aarch64.md` | 2026-09-15 | 📦 Frozen | Resolved at 2.7.3; its body is the measurement record |

Issue convention: an archived file keeps its body and gains
`**Status:** ✅ **RESOLVED in majra <version>** (<date>)` plus a
`**Resolution:**` paragraph. Issues majra files *upstream* live in the upstream
repo.

## Tier 4 — Guides (`docs/guides/`)

| File | Last touched | Status | Notes |
|---|---|---|---|
| `testing.md` | 2027-01-02 | ✅ Fresh | Counts at 2.14.0 (1,979 CI + 48 live); riscv64, the three other builds, and what ran on agnos; Windows, under wine and on a real machine (2.13.3); the live setup configures scram-sha-256 + ssl like CI (2.13.0); pin stamps 6.8.9; the qemu-aarch64 recipe and its qemu floor (11.1.0 / 11.0.4: the 8.2.2 `EFAULT` race, 2.12.3), what CI's run lane covers and what its 25 loops can catch, and a new agnos cross-build section (2.12.2); `tests/test.sh` |
| `migration-2.9.0.md` | 2026-09-15 | 📦 Frozen | The 2.9.0 consumer guide (two wire breaks, fail-closed `verify(se, 0)`); about that release |
| `migration-2.6.9.md` | 2026-08-22 | 📦 Frozen | The 2.6.9 / 2.6.10 hardening guide |
| `migration-ifran.md` | 2026-12-24 | 📦 Frozen | Consumer recipe at ifran's adoption point; ⚠ banner — not safe to copy against today's API. Its PostgreSQL ⚠ note, untrue since 2.13.0, names `pg_connect_tls` (2.13.1) |
| `migration-secureyeoman.md` | 2026-12-24 | 📦 Frozen | Same posture as `migration-ifran.md` |

## Tier 5 — Benchmarks and audits

| File | Pinned at | Status | Notes |
|---|---|---|---|
| `docs/benchmarks/results-v2.0.0.md` | v2.0.0 | 📦 Frozen | The Cyrius-port cutover snapshot. Live history is `bench-history.csv` (tracked) |
| `docs/benchmarks/rust-vs-cyrius-v2.0.0.md` | v2.0.0 | 📦 Frozen — headliner | The Rust → Cyrius comparison |
| `docs/audit/2026-08-22-audit.md` | 2.6.9 | 📦 Frozen | First P(-1) pass, 115 findings |
| `docs/audit/2026-08-22-audit-pass2.md` | 2.6.10 | 📦 Frozen | Second pass, 68 findings (50 were 2.6.9 regressions). Its one never-scheduled LOW — the metrics globals — was fixed at 2.12.0 |
| `docs/audit/2026-09-15-audit.md` | 2.8.1 | 📦 Frozen | Third pass, 130 findings |
| `docs/audit/2026-10-15-audit.md` | 2.10.1 | 📦 Frozen | Fourth pass, 12 findings, after the 6.6.20 and 6.7.9 language bumps |
| `docs/audit/2026-10-31-audit.md` | 2.12.4 | 📦 Frozen | Fifth pass, 4 findings, before the 2.13.0 cut; the high one is one `patra_queue` handle shared across threads |
| `docs/audit/2027-01-02-audit.md` | 2.14.0 | 📦 Frozen | Sixth pass, 12 findings, with the move to cyrius 6.8.9 |

## Tier 6 — Test READMEs

| File | Last touched | Status | Notes |
|---|---|---|---|
| `tests/fixtures/README.md` | 2026-10-31 | ✅ Fresh | What each test-only TLS fixture is and how to regenerate it (2.13.0) |
| `tests/soak/README.md` | 2026-10-15 | ✅ Fresh | Load figures match the soak sources (queue 500k ops); both former "known limitations" re-stated as resolved |

---

## What this repo deliberately does not have

- **No ADRs.** Rationale rides CHANGELOG entries and design comments; no decision
  has needed a referenceable record yet. Re-evaluate at the 3.0.0 cut.
- **`docs/audit/` is point-in-time, not a cadence** — one frozen report per P(-1)
  pass. No `reviews/` directory without an equivalent forcing function.

## Forward commitments

| # | Commitment | Trigger |
|---|---|---|
| 1 | Keep `docs/benchmarks/` snapshots verbatim through 3.0.0; decide then whether `bench-history.csv` supersedes date-pinned files | 3.0.0 cut |
| 2 | Per-consumer migration recipes stay frozen; a second round gets a second file (`migration-<consumer>-v2.md`) | Next consumer migration |
| 3 | When an audit finding is deferred, it goes on the roadmap in the same cut — the pass-2 metrics finding sat unscheduled for seven weeks | Every P(-1) pass |

## Refresh procedure

When a doc is touched: update its row (date, status, a one-line note on where
it stands — not what changed; that is the CHANGELOG's job), and re-anchor the
header date. Refresh the at-a-glance counts when a file is added, archived or
frozen. This file is touched on every release's doc-sync step (`CLAUDE.md`
dev-loop step 7, closeout step 4, P(-1) step 8) and whenever another doc is.

## What this file is NOT

- Not dependency tracking — [`development/dependency-watch.md`](development/dependency-watch.md).
- Not a changelog — rows say where a doc stands, not its history.
- Not a roadmap — forward work lives in [`development/roadmap.md`](development/roadmap.md).
