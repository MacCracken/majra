# Majra — Claude Code Instructions

> **Core rule**: this file is **preferences, process, and procedures** — durable rules that change rarely. Volatile state (current version, dep versions, binary sizes, test counts, consumers, in-flight work) lives in [`docs/development/state.md`](docs/development/state.md), refreshed every release. Do not inline state here — inlined state rots within a minor. See [first-party-documentation § CLAUDE.md](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/first-party-documentation.md#claudemd).

---

## Project Identity

**Majra** (Arabic / Persian: مجرا — channel, conduit, waterway) — Distributed queue and multiplex engine for the AGNOS ecosystem: pub/sub, queues, relay, IPC, heartbeat, rate limiting, encrypted transport, signed envelopes.

- **Type**: Cyrius shared library (single-file dist bundles, `include`-driven consumption)
- **License**: GPL-3.0-only
- **Language**: Cyrius (toolchain pinned in `cyrius.cyml [package].cyrius`)
- **Version**: `VERSION` at repo root is the source of truth — do not inline the number anywhere
- **Genesis repo**: [agnosticos](https://github.com/MacCracken/agnosticos)
- **Standards**: [First-Party Standards](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/first-party-standards.md) · [First-Party Documentation](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/first-party-documentation.md)
- **Shared crates**: [shared-crates.md](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/shared-crates.md)

## Goal

Own the messaging primitives so consumer projects (daimon, AgnosAI, hoosh, sutra, stiva, ifran, secureyeoman) don't each rebuild pub/sub, queues, relay, and heartbeat in subtly different ways. Zero external deps for the core profile; first-party sigil for the crypto profiles; nothing else. Every operation measurable, auditable, traceable. No magic.

## Current State

> Volatile state lives in [`docs/development/state.md`](docs/development/state.md) — current version, cyrius pin, resolved dep versions, test counts per suite, bundle sizes, consumer table, recent releases, in-flight blockers. Refreshed every release.
>
> Historical release narrative lives in [`CHANGELOG.md`](CHANGELOG.md).
>
> Doc-currency ledger lives in [`docs/doc-health.md`](docs/doc-health.md).

This file (`CLAUDE.md`) is durable rules.

## Quick Start

```bash
cyrius lib sync --full                                 # copy full version-pinned stdlib snapshot → ./lib/ (--full is load-bearing since 6.4.x — bare `lib sync` copies only the [deps].stdlib subset)
cyrius deps                                            # write cyrius.lock; run AFTER lib sync (majra declares no git deps — this resolves nothing, but it is what the lockfile gate verifies)
cyrius build --no-deps src/main.cyr build/majra && ./build/majra        # build + core tests
cyrius build --no-deps tests/test_backends.tcyr build/test_backends && ./build/test_backends
cyrius distlib && cyrius distlib signed && cyrius distlib admin && cyrius distlib backends && cyrius distlib relay  # regenerate 5 dist bundles
sh tests/relay-targets.sh                              # the relay bundle on x86_64, aarch64 (qemu) and Windows (wine)
sh tests/windows.sh [ssh-host]                         # every suite on Windows: under wine, or on a real machine
cyrius audit                                           # project sweep: fmt, lint, docs, tests, bench
cyrius deny src/main.cyr                               # syscall/network policy (separate from audit)
```

> **Cyrius 6.x build workflow (since 2.4.5).** Stdlib provisioning and
> git-dep resolution are separate steps: `cyrius lib sync --full` populates
> `./lib/` from the version-pinned snapshot (including the toolchain modules
> sigil/sandhi reach into — `slice`, `tls`, `ct`, `chrono`, `async`,
> `sakshi`, `dynlib`, `fdlopen`, `keccak`, `random`), then `cyrius deps`
> writes the lockfile. **`--full` is load-bearing since cyrius 6.4.x**:
> a bare `cyrius lib sync` copies only the declared `[deps].stdlib` subset
> and omits those toolchain modules. Build with `--no-deps` so the build's
> auto-`deps` doesn't re-resolve and perturb the synced lib's include order.
> A missing toolchain module compiles to a runtime-trapping `ud2`, so it
> surfaces as a **SIGILL at runtime, not a build error**.
>
> **Since 2.6.8 majra declares no git deps at all** — sigil was the last one,
> and it moved into `[deps].stdlib` because a git dep on a *folded* stdlib
> module makes `distlib` drop it from the published `.deps` sidecars. See
> [`dependency-watch.md`](docs/development/dependency-watch.md); do not re-add a `[deps.<folded-module>]`
> block to "pin" one.

Full test matrix + soak + fuzz + bench commands in [`docs/guides/testing.md`](docs/guides/testing.md).

## Key Principles

- **Own the stack.** Zero external deps for the core profile. Richer profiles pull sigil (first-party). Nothing from outside the AGNOS tree.
- **No magic.** Every operation measurable, auditable, traceable. If you can't measure it, you can't ship it.
- **Numbers don't lie.** Benchmark before claiming perf. Test before claiming correctness. `0 failed` or it didn't pass.
- **`fl_alloc` for structs, `alloc` for hashmaps.** Freelist supports individual free; bump allocator is for long-lived collections.
- **Reach for globals if the compiler clobbers a local on a deep call chain.** Last seen under cc5 5.10.x, not re-observed in majra on cyrius 6.x — the diagnosis recipe is in [`docs/development/cyrius-quirks.md`](docs/development/cyrius-quirks.md) §1.
- **The dist bundles ARE the distribution contract.** Five `cyrius distlib` profiles — every tagged release commits all five. CI's freshness gate fails on stale diff.

## Rules (Hard Constraints)

- **Read the genesis repo's CLAUDE.md first** — [agnosticos/CLAUDE.md](https://github.com/MacCracken/agnosticos/blob/main/CLAUDE.md)
- **Do not commit or push** — the user handles all git operations (commit, push, tag)
- **NEVER use `gh` CLI** — use `curl` against the GitHub API if needed
- **Do not hardcode the Cyrius version in CI YAML** — the `cyrius = "..."` field in `cyrius.cyml` is the single source of truth. CI reads it dynamically.
- **Do not forget to regenerate `dist/`** after any `src/` change — all five profile bundles must move together.
- **Do not add a module to `[lib.relay]` that the relay does not use.** It is the small bundle.
- **Every bundle runs on Windows.** Threads park through `_majra_wait` / `_majra_wake_one` / `_majra_wake_all` (`src/counter.cyr`), and TCP goes through `lib/net.cyr`: never `SYS_FUTEX` or a raw socket number elsewhere. `sh tests/windows.sh` checks it.
- **Do not add dependencies beyond the Cyrius toolchain.** Crypto goes through sigil, which is itself a folded stdlib module since the 6.5.x line — majra declares zero git deps. **Do not add a `[deps.<name>]` block for anything the snapshot already ships**: `distlib` reclassifies it out of the stdlib leaves and silently drops it from the `.deps` sidecars.
- **Do not commit `build/` or `lib/`** — both are gitignored, repopulated by `cyrius build` / `cyrius deps`.
- **Do not skip benchmarks before claiming performance improvements.**
- **Do not skip the soak set** if a change could plausibly affect queue lifecycle, relay dedup, pubsub fan-out, barrier cycles, or heartbeat eviction.

## Process

### P(-1): Hardening (before any minor cut, and at v3.0 cut)

Run this pass before tagging `X.Y.0` or `X.0.0` — ship the result as the last patch of the current minor (e.g. `2.4.5` before `2.5.0`).

1. **Cleanliness** — `cyrius build`, `cyrius lint`, `cyrius fmt --check`, `cyrius vet`; all five test suites + fuzz + benches clean.
2. **Benchmark baseline** — `cyrius bench`; archive the CSV row in `bench-history.csv` for comparison.
3. **Internal deep review** — module-by-module walk for gaps, missed guards, ABI leaks, silently-ignored errors, off-by-ones, dead code.
4. **External research** — domain completeness against current state-of-the-art (RFC drift, new CVE classes for the protocol surfaces we ship: RESP, PostgreSQL wire, WebSocket, HTTP, AES-GCM, Ed25519).
5. **Security audit** — input handling, syscall usage, buffer sizes, pointer validation. File findings in `docs/audit/YYYY-MM-DD-audit.md` (directory created when first earned).
6. **Additional tests / benchmarks** from review + audit findings.
7. **Post-review benchmarks** — prove the wins against the step-2 baseline.
8. **Doc audit** — refresh `docs/development/state.md`, run the [`docs/doc-health.md`](docs/doc-health.md) sweep, add an architecture note for any quirk surfaced, file an ADR for any decision the cycle earned.
9. **Bundle freshness** — regenerate all five dist bundles; CI gate stays green.
10. **Repeat if heavy** — keep drilling until the pass is genuinely clean, not just "no errors."

### Development Loop (continuous, between hardening passes)

1. Work phase — new features, roadmap items, bug fixes.
2. Compile + test: all suites must report `0 failed`.
3. Lint + format: `cyrius fmt --check`, `cyrius lint`.
4. Benchmark additions for new code; `cyrius bench` for regression check.
5. Policy: `cyrius deny src/main.cyr` if touching syscall / network / fs surfaces.
6. Regenerate all five dist bundles if `src/` changed.
7. Docs: `CHANGELOG.md` stanza, `docs/development/state.md` refresh, [`docs/doc-health.md`](docs/doc-health.md) row touch, and **delete** any [`roadmap.md`](docs/development/roadmap.md) item this work shipped.
8. Version sync: `VERSION` is the source of truth; `cyrius.cyml` reads it via `${file:VERSION}`.

### Closeout Pass (last patch of every minor, before tagging `X.Y+1.0`)

Subset of P(-1) — same shape, lighter touch:

1. Full test suite — `0 failed` across all 5 suites + fuzz.
2. Benchmark vs prior closeout — flag regressions > 10%.
3. Cleanup sweep — stale comments, dead `#ifdef` branches, unused includes.
4. Doc sync — CHANGELOG stanza, state.md refresh, doc-health.md sweep, and prune shipped items out of roadmap.md (it is forward-facing; shipped work belongs only in the CHANGELOG).
5. Bundle regen — all five `cyrius distlib` profiles.
6. Version verify — `VERSION`, `cyrius.cyml`, CHANGELOG header, intended git tag all match.
7. Clean build — `rm -rf build lib && cyrius lib sync --full && cyrius deps && cyrius build --no-deps src/main.cyr build/majra` passes from cold.

### Distribution Contract

majra is an **upstream Cyrius library**. Downstream projects wire it via `cyrius.cyml`:

```toml
[deps.majra]
git = "https://github.com/MacCracken/majra.git"
tag = "<majra version>"
modules = ["dist/majra.cyr"]           # core engine, no crypto
# or a richer profile:
# modules = ["dist/majra-signed.cyr"]    core + signed envelopes (pulls sigil)
# modules = ["dist/majra-admin.cyr"]     core + HTTP admin endpoint
# modules = ["dist/majra-backends.cyr"]  everything
# modules = ["dist/majra-relay.cyr"]     the relay alone
```

Every tagged release MUST ship all five bundles. A consumer pinning a profile that's missing or stale breaks at `cyrius deps` time. CI's distribution-freshness gate enforces this on every push.

### CI / Release shape

- **Toolchain pin** in `cyrius.cyml [package].cyrius`. CI extracts dynamically; never hardcoded in YAML.
- **Versioned toolchain layout** in CI: `~/.cyrius/versions/<V>/{bin,lib}` with `~/.cyrius/{bin,lib}` symlinking active. Required by cc5 5.10.9+ for arch-peer include resolution.
- **`cyrius deps` runs before any build/test step.** With `cyrius.lock` committed, `cyrius deps --verify` enforces hash match.
- **Manifest completeness gate**: every `include "src/<file>.cyr"` in `src/main.cyr` must appear under `[lib] modules` in `cyrius.cyml`.
- **Distribution freshness gate**: all five `cyrius distlib` invocations run; CI fails on `git diff dist/` non-empty.
- **Cross-arch lanes**: the five suites cross-build for aarch64 and agnos, and the aarch64 builds run under `qemu-user`, looped. agnos has no runner — its column proves linking only. The five suites, the fuzz harnesses and the examples run on Windows under wine, the suites looped; the relay bundle's must print what x86_64 prints. Before a release they run on a real Windows machine too, by hand (`sh tests/windows.sh <ssh-host>`).
- **Release tag pattern**: `v[0-9]+.[0-9]+.[0-9]+` or `[0-9]+.[0-9]+.[0-9]+` (semver shape enforced post-trigger).
- **Version gate**: release asserts `VERSION == git tag` before building.
- **Docs gate**: CI verifies `VERSION` appears as `[x.y.z]` heading in `CHANGELOG.md`.

## Cyrius Conventions

How we write majra code in cyrius. For *compiler gotchas* (clobbering, fixup cap, asm fragility, `var buf[N]` is static, `map_new` vs `map_new_str`), see [`docs/development/cyrius-quirks.md`](docs/development/cyrius-quirks.md).

- All struct fields are 8 bytes (`i64`), accessed via `load64` / `store64` with explicit offset.
- Heap allocation: `fl_alloc()` / `fl_free()` (freelist) for structs with explicit lifetimes; `alloc()` for long-lived collections (hashmaps, vec internals, anything that lives until process exit).
- Reserved words a name cannot use: `match`, plus the 6.7 line's `trait`, `const`, `true`, `false`, `do`, `dyn` (`loop` is contextual — a keyword only as `loop {` at a statement's start).
- Write `return 0;`, not a bare `return;` — a bare one compiles on cyrius 6.x (re-checked 6.6.0 → 6.7.24) but is refused in a `: bool` fn, and majra's functions return a value on every path (an older cyrius refused it outright).
- `var` is **block-scoped** (re-checked at 6.7.24): a `var` declared inside `{ }` is undefined after the block, so declare at function level whatever the code after it reads.

## Docs

- [`README.md`](README.md) — what / why / quick start / module table / consumer ecosystem. The reader-landing page.
- [`CHANGELOG.md`](CHANGELOG.md) — source of truth for shipped work.
- [`docs/architecture/overview.md`](docs/architecture/overview.md) — system-level module map + data flow.
- [`docs/architecture/`](docs/architecture/) — design notes about majra (numbered, never-renumbered). Empty beyond `overview.md` today; add an entry when a load-bearing majra invariant earns one. *Not* the place for "cyrius did X weird"-style notes — toolchain conventions live in this file's Cyrius Conventions section; toolchain-version-tied gotchas live in [`docs/development/dependency-watch.md`](docs/development/dependency-watch.md).
- [`docs/development/roadmap.md`](docs/development/roadmap.md) — **forward-facing only**: items scheduled against release targets (next MINOR / its PATCHes / later MINORs / 3.0.0), plus Waiting-on-upstream and Non-goals, each item naming the trigger that moves it. Shipped work belongs in `CHANGELOG.md` and current state in `state.md`; when a roadmap item ships, delete it rather than converting it into a shipped entry. (It had accumulated ~100 lines of per-release "Recently shipped" sections — a shadow changelog — which were removed at 2.6.9.)
- [`docs/development/state.md`](docs/development/state.md) — **live state, refreshed every release.**
- [`docs/development/dependency-watch.md`](docs/development/dependency-watch.md) — per-dep version tracking, upgrade rationale.
- [`docs/development/cyrius-quirks.md`](docs/development/cyrius-quirks.md) — toolchain gotchas affecting how majra is written. Strikethrough-and-archive resolved entries when the cyrius pin moves.
- [`docs/development/semver.md`](docs/development/semver.md) — semver promise for the 2.x line.
- [`docs/development/threat-model.md`](docs/development/threat-model.md) — trust boundaries, attack surface table.
- [`docs/guides/`](docs/guides/) — testing how-to, consumer migration recipes.
- [`docs/benchmarks/`](docs/benchmarks/) — point-in-time perf snapshots (v2.0.0 cutover headliner).
- [`docs/doc-health.md`](docs/doc-health.md) — whole-tree doc-currency ledger.
- [`tests/soak/README.md`](tests/soak/README.md) — soak-test conventions.

Full doc-tree convention: [first-party-documentation.md](https://github.com/MacCracken/agnosticos/blob/main/docs/development/planning/first-party-documentation.md).
