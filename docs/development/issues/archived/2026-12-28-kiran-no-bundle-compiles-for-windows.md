# No bundle compiles for Windows, though most modules do — kiran needs the relay there — RESOLVED

**Status:** ✅ **RESOLVED in majra 2.13.2** (2026-12-29, pin 6.7.24). Was 🟡 **OPEN**.
**Resolution:** §2's option 1. `[lib.relay]` makes `dist/majra-relay.cyr` from `error`, `counter`, `envelope`, `namespace`, `metrics` and `relay`; no
source file changed. §4 holds: a program that depends on the bundle builds with `cyrius build --win` without a diagnostic and runs, and `distlib` warns of no
undefined name for it. `ratelimit`, `heartbeat`, `pubsub` and `transport` stayed out: they compile for Windows, but the relay uses none of them, and a module can
be added later without breaking anybody. The calls that receive messages were checked too. `tests/test_relay_bundle.tcyr` (106 assertions) prints the same on
x86_64, aarch64 under qemu and Windows under wine, and CI keeps it so. It has not run on Windows itself. **Adoption in kiran:** in its phase 9.1,
`modules = ["dist/majra-relay.cyr"]` under `[deps.majra]` at tag 2.13.2, for every target; `kiran_net_relay` and `kiran_net_broadcast_via_relay` then need no
Windows answer of their own.
**Option 2 is not done and nobody has asked for it.** Read from the code at 2.13.2, it would take: (1) two functions of majra's own, "wait while this cell has
this value" and "wake one / wake all", in place of the six futex calls, with `WaitOnAddress`, `WakeByAddressSingle` and `WakeByAddressAll` on Windows. All six
sites already re-check their condition in a loop, as their agnos branches show, so a wake-up too many is harmless. The wait has to compare 4 bytes, as the
futex does: `queue` keeps its count of waiters in the other half of the same word. (2) For `ipc`, a Windows branch that answers with an error, since the stdlib
has no Unix sockets there; `fleet` needs only `queue`. (3) The expanded suite on Windows without its IPC tests, and the core bundle in the wine job.
**Correction, 2026-12-29:** option 2 was done in 2.13.3 after all. The expanded suite has no IPC tests and passes whole. The tests that need Unix
sockets are in the backends suite, and the Redis, PostgreSQL and WebSocket code needed work this list left out. CHANGELOG [2.13.3] has the whole of it.
**Filed:** 2026-12-28, by kiran (its [port plan](https://github.com/MacCracken/kiran/blob/main/docs/development/kiran-port-plan.md), row L7). Measured at
majra **2.13.1** (latest tag, worktree clean) with cyrius **6.7.24**; Windows programs were run under Wine.
**Kind:** a request, not a regression. `docs/development/state.md` says "Windows is not a majra target".
**Severity:** P3. Nothing is broken on the targets majra has. kiran's port is built for Linux x86_64, Linux aarch64 and Windows, and its multiplayer
part can't be on Windows as long as majra isn't.
**Component:** `src/queue.cyr:236`, `:279`; `src/barrier.cyr:296`, `:438`; `src/dag.cyr:416`, `:537`; `src/ipc.cyr:201`, `:264`, `:294`

## 1. What was measured

A program that includes one bundle, with the leaves of its `.deps` file, and an empty `main`:

| Bundle | Linux x86_64 | Windows |
|---|---|---|
| `majra`, `majra-signed`, `majra-admin`, `majra-backends` | builds | refused: `undefined variable 'SYS_FUTEX'`, `'FUTEX_WAIT'`, `'FUTEX_WAKE'` |

The same with one module at a time, on top of `error`, `counter`, `envelope`, `namespace` and `metrics`:

| Module | Windows |
|---|---|
| `relay`, `pubsub`, `ratelimit`, `heartbeat`, `transport` | builds |
| `ipc` | builds, with a warning that `sys_lstat`, `sys_fchmod` and `sys_accept4` are undefined. A program that calls it would be refused |
| `queue`, `barrier`, `dag` | refused, each for its own two futex calls |
| `fleet` | not tried by itself: it needs `queue` |

**The relay works on Windows, not only compiles.** One program with a subscriber, a broadcast, and two threads that send 500 messages each prints the same
six lines on Linux x86_64, on aarch64 (qemu) and on Windows (three runs): all 1,000 messages arrive, and their numbers add up.

`signed_envelope`, `ws`, `admin` and the backends were not tried by themselves.

## 2. What is asked for

kiran calls three things: `relay_new`, `relay_node_id` and `relay_broadcast`. Either of these would do:

1. **A bundle without the futex modules** (smallest). For example `[lib.relay]` with `error`, `counter`, `envelope`, `namespace`, `metrics`, `relay`, and
   perhaps `pubsub`, `ratelimit` and `heartbeat`. By the table above it builds on Windows today, and no source file changes. It is also smaller for
   anybody who only wants the relay.
2. **Windows as a target of the core bundle.** The six futex calls go through two functions of majra's own, "wait while this cell has this value" and
   "wake", with a Windows side. The stdlib's `lib/sync_windows.cyr` finds `WaitOnAddress` and `WakeByAddressSingle` in kernelbase already, but only for its
   mutex. Three points to watch: a futex compares 4 bytes, where the mutex waits on 8; `barrier` and `dag` wake every waiter, which is
   `WakeByAddressAll`; and `ipc` has no Unix sockets there, so its functions would need an answer that says so.

The first is enough for kiran. The second is for majra to weigh, if others ask for Windows too.

## 3. Until then

Nobody is held up. kiran's port reaches multiplayer late (its phase 9.1). If there is no such bundle by then, kiran's messages, prediction,
interpolation and interest areas are on Windows, and its relay calls answer there with an error.

## 4. Done when

A program that includes the bundle and calls `relay_new` and `relay_broadcast` builds with `cyrius build --win` without an undefined name and runs, and
`distlib` no longer warns of undefined names on Windows for that bundle.
