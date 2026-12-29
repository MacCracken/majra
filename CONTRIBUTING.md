# Contributing to majra

Thank you for your interest in contributing to majra. This document covers the
development workflow, code standards, and project conventions.

## Development Workflow

1. **Fork** the repository on GitHub.
2. **Create a branch** from `main` for your work.
3. **Make your changes**, ensuring all checks pass.
4. **Open a pull request** against `main`.

## Prerequisites

- Cyrius compiler (`cyrius`) — [cyrius](https://github.com/MacCracken/cyrius)
- Redis (for live integration tests)
- PostgreSQL (for live integration tests)

## Building & Testing

```bash
# One-time per checkout, and after any toolchain bump.
# --full is load-bearing: a bare `lib sync` copies only the declared
# [deps].stdlib subset and omits the toolchain modules sigil/sandhi reach into.
cyrius lib sync --full && cyrius deps

# Compile. --no-deps stops the build re-resolving and perturbing ./lib/'s
# include order; every CI build passes it.
cyrius build --no-deps src/main.cyr build/majra && ./build/majra

# All offline suites, the relay bundle on every target, benches (each suite is also buildable on its own;
# see docs/guides/testing.md for the matrix, soak, fuzz and qemu runs)
sh tests/test.sh

# Run benchmarks (with history)
cyrius bench

# Project sweep: fmt, lint, docs, tests, bench
cyrius audit

# Syscall / network policy — not part of `cyrius audit`
cyrius deny src/main.cyr

# Live integration tests. Requires Redis on :6379 and PostgreSQL on :5432 with
# scram-sha-256 logins and ssl on, as CI's live job configures it. See
# docs/guides/testing.md for the docker recipe.
cyrius build --no-deps tests/test_live.tcyr build/test_live && ./build/test_live
```

Before opening a PR, run `cyrius audit` and `cyrius deny src/main.cyr`; both must pass.

## Adding a New Module

1. Create `src/module.cyr` with your implementation.
2. Add `include "src/module.cyr"` to `src/main.cyr` in dependency order.
3. Add unit tests to the appropriate test file (`tests/test_core.tcyr` or a new file).
4. If the module adds significant code, it may need its own test compilation unit
   (the compiler's fixup table starts at 1,048,576 forward references at the current pin and grows on demand since cyrius 6.2.0, see `docs/development/cyrius-quirks.md` §2; `tests/test_patra_queue.tcyr` got its own entry point when the cc5-era cap was 16384, and the split is kept as documented architecture).
5. Add the file to `[lib] modules` in `cyrius.cyml`, in the **same order** as
   the `include` in `src/main.cyr` — single-pass forward-reference resolution
   depends on it. Add it to `[lib.signed]` / `[lib.admin]` / `[lib.backends]`
   too if those profiles should carry it. CI's manifest-completeness gate
   fails otherwise. `[lib.relay]` is the bundle for Windows: a module joins it
   only if it runs there, with its tests in `tests/test_relay_bundle.tcyr`
   (`sh tests/relay-targets.sh` checks both).
6. Regenerate all five bundles and commit `dist/`:
   `cyrius distlib && cyrius distlib signed && cyrius distlib admin && cyrius distlib backends && cyrius distlib relay`
   CI's distribution-freshness gate fails on a non-empty `git diff dist/`.
7. Update `README.md` with the new module's entry.

## Code Style

- Functions: `snake_case` — `fn pubsub_new()`, `fn mq_enqueue()`
- Structs: document layout as comments — offsets, field sizes
- Internal functions: prefix with `_` — `fn _set_contains()`
- Globals for cross-call state: prefix with `_` — `var _err_msg_len = 0;` (`src/error.cyr`)
- Constants via enums: `enum Priority { PRIORITY_HIGH = 1; }`
- `\r` / `\n` escapes in string literals work — use them (`memcpy(frame + p, "\r\n", 2)` in `src/redis_backend.cyr`). Do **not** hand-emit byte 13 with `store8`
- Use `fl_alloc` for structs that will be freed; `alloc` for long-lived collections

## Testing

- Unit tests go in `src/main.cyr` (core suite) or `tests/test_core.tcyr` (expanded suite)
- Backend protocol tests go in `tests/test_backends.tcyr`
- Durable / patra-backed queue tests go in `tests/test_patra_queue.tcyr` — a
  separate entry point on purpose; it was split out of `test_backends.tcyr`
  to stay under the cc5-era 16384 fixup cap (patra pulls sakshi + io + fs
  transitively), and the split is kept as documented architecture
- Live integration tests go in `tests/test_live.tcyr`
- All new features require tests before merge
- Concurrent types should have multi-thread tests where feasible

## Known Compiler Limitations

- **Local variable clobbering**: on the cc5 5.10.x line a call deep in a chain could
  overwrite a caller's local; the fix was to hold the value in a global across the call.
  Not re-observed in majra on cyrius 6.x — see `docs/development/cyrius-quirks.md` §1
  for the diagnosis recipe if it ever recurs.
- **Fixup table cap**: on cc5 5.x (16384) and cc3 (8192) a program with more forward references than the table held failed with `fixup table full`; at the current 6.x pin the table starts at 1,048,576 and doubles on demand (64M ceiling), so the failure is `fixup table exceeds 64M entries` and no real program reaches it. If it ever does, split the entry point — reordering will not help. See `docs/development/cyrius-quirks.md` §2.

## License

majra is licensed under **GPL-3.0-only**. All contributions must be compatible
with this license. By submitting a pull request, you agree that your
contribution is licensed under the same terms.
