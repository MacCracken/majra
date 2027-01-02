# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.14.0] - 2027-01-02

**A crew of threads for short jobs, riscv64 for every bundle, and a call that runs out of memory answers
instead of crashing.** Built with cyrius 6.8.9, which every bundle but the new one needs.
**1,979 assertions** (core 205 · expanded 849 · backends 657 · patra-queue 113 · relay bundle 111 · crew 44),
plus 48 live.

### Added

- **`majra_crew_new`, `_many`, `_up`, `_do`, `_down` and `_drop`** (`src/crew.cyr`): several threads that
  share one short job after another, as within the frame of a game. Asked for by nomi, whose copy it
  replaces; the code is tawami's, in use since its 0.2.0.
  - **What it is for.** A job is a function and a number of tasks that have nothing to do with each other.
    An empty job takes 0.18 µs with two threads and 0.49 µs with eight. A parallel DAG step pays about 50 µs
    for its thread.
  - **Its own bundle.** `dist/majra-crew.cyr` has the crew and nothing else, and no other bundle has it. So
    a program can take it beside any of the five others.
  - **New against nomi's copy.** A task may hand a job to its own crew, and two threads may use one crew at
    once: who comes second does its job alone. Before, that was a deadlock. A job of more than 65,535
    tasks goes in several rounds, where the caller did all of it alone. And it runs on riscv64.
- **riscv64 Linux.** Every bundle builds for it (`cyrius build --riscv64`), and CI runs the suites, the fuzz
  harnesses and the examples under `qemu-riscv64`. Until now only the relay bundle built: `src/ipc.cyr` knew
  the number of `sendto` for two processors.
- **`pg_row_free(row)`** releases the row that `pg_get_workflow_def` returns.

### Fixed

- **[medium] A received message could be lost when memory was short.** `relay_receive` recorded the message,
  handed it to the subscribers, and then answered 0, *skipped*, when the block for its answer was refused.
  That block comes first now: nothing is recorded, and the same message is accepted when it comes again.
- **[medium] PostgreSQL dates counted from the last boot.** `pg_save_workflow_def` wrote `created_at` and
  `updated_at` from the monotonic clock, so two rows could not be compared. They are milliseconds since 1970.
  Rows that are there keep what they have. `created_ns` in a `patra_queue` file had the same fault.
- **[medium] `pg_init_workflow_tables` said nothing when the server refused a table.** It answers -1 now. It
  was 0 whatever happened.
- **[low] `pg_get_workflow_def` kept the result around its row for good**, with each call.
- **[low] Out of memory was a crash in some 80 places.** Each call that makes something, in the core, the
  signed envelopes, the encrypted IPC, the Redis, PostgreSQL and WebSocket clients and the admin endpoint,
  answers 0 (or -1, or `Err`) and keeps nothing.
  - A rate limiter refuses a new key that it cannot remember, and counts it as rejected.
  - A heartbeat sweep that cannot report a transition leaves the node as it was, and the next sweep has it.
  - `workflow_execute` is `RUN_FAILED`, and never says that it completed with a step left out.
  - `barrier_create`, `cbarrier_create`, `hb_register`, `chb_register`, `fleet_register_node` and
    `conn_pool_with_circuit_breaker` answer -1.
  - What is left is the standard library's own: a `map` or `vec` on the bump heap that cannot grow ends
    the process with a message.
- **[low] `patra_queue_new` went on when patra could not be initialised.** It answers 0.
- **[low] A key was left behind.** `encrypted_ipc_new` had copied the pre-shared key before it asked for random
  bytes, and gave the block back as it was when there were none.
- **[low] A job that changes its key on the way to another node lost the old one**, 40 bytes.

### Changed

- **cyrius 6.7.24 → 6.8.9.** The snapshot has 131 files where it had 124. sigil 3.16.5, patra 1.17.10, sandhi
  1.15.0, sakshi 2.7.5.
- **Every function that ended without a `return` has one.** Since cyrius 6.8.7 such a function answers 0, where
  it used to hand on whatever had been worked out last. 46 of majra's did that. The metrics helpers, `step_add_dep` and
  the like answer what they answered before.
- **On agnos a waiting thread sleeps.** queue, barrier and dag park on its futex, which the kernel has since
  1.58.0. They asked again and again before, and still do on an older kernel.
- **What the standard library has now is no longer majra's own.** Gone: a SHA-1, a compaction for the relay's
  table of senders, six raw system call numbers, and a lock that was made on first use. The password's
  derived keys are `secret var`s, which the compiler clears on every way out.
- **The two heartbeat trackers share one sweep and one list**, where each had a copy.
- **A DAG tier takes one block for its jobs**, where it took one for each step and two more.

### Tests

- **`tests/test_crew.tcyr`, new, 44 assertions**, on the shipped bundle: 3,200 jobs by crews of 1 to 64 threads
  with every task done once, 2,000 jobs that each read what the one before wrote, jobs within tasks, two
  threads with one crew, and a crew refused each of its blocks in turn.
- **`tests/test_core.tcyr`: 778 → 849.** 40 calls refused each of their blocks in turn: 0, and nothing kept.
- **`tests/test_backends.tcyr`: 632 → 657.** The PostgreSQL repairs above, and no memory in the crypto, the
  clients and the admin endpoint.
- **21 mutants**, one for each repair that a test can reach, all found.
- **The rate limiter's contention test is a ledger now**: what eight threads were granted and what is left is the
  burst and what came in, to the thousandth of a token. It asked for half of a second's tokens before, which a
  busy machine missed with a limiter that was right, and a limiter with the defect of 2.8.0 passed 3 times
  in 4. Now it fails each time.
- **CI builds every suite three other ways**: with freed blocks held back (`CYRIUS_POISON=1`), with checked
  subscripts, and optimized. All were clean at the first run but for 19 rows that wait for a freed block's
  address to come back, which now say so.

### Performance

Medians of 50 interleaved runs, in ns.

- **Against 2.13.5 on cyrius 6.7.24**, its own compiler, all 20 benchmarks are faster, 15 of them by more than
  10 %: `pubsub_1sub_publish` 230 → 113, `direct_channel_send` 62 → 18, `mq_lifecycle` 1,092 → 830,
  `fleet_stats_100` 1,419 → 960. The compiler and the standard library did that.
- **Against the same source on 6.8.9** 18 are within 8 %, `circuit_state` is 11 % faster and `pubsub_1sub_publish`
  14 % slower (99 → 113). No line on its path changed. The old source slows down as well when its program
  calls `chan_free` somewhere else (88 → 95 on a longer loop, where the new one takes 99), and in an
  optimized build the two are within 3 %. It is where the code comes to lie.

### Verified

- **Under `qemu-aarch64` and `qemu-riscv64` 11.2.0**: every suite 8 times, the two small bundles 5 times, all clean.
- **Under wine 11.23**: every suite, fuzz harness and example, the suites 3 times. Not run on a real Windows
  machine, nor on a real aarch64 or riscv64 one.
- **On agnos for the first time**, by hand: 1.59.2 in QEMU with four processors. Core, expanded, relay and crew
  suites are clean. The patra-queue suite is right about every file and misses three time limits, as a write
  takes 33 ms there. The backends suite has not been made to run there.
- **The four soaks**, natively.
- **A program from each bundle alone** builds with no message for x86_64, aarch64, riscv64, Windows and agnos.

## [2.13.5] - 2026-12-30

**A relay can be given back.** Two new functions, `relay_free` and `counter_free`. They come in a patch
by the maintainer's decision: see [semver.md](docs/development/semver.md), Documented exceptions.
**1,839 assertions** (core 205 · expanded 778 · backends 632 · patra-queue 113 · relay bundle 111), plus
47 live.

### Added

- **`relay_free(r)`** releases a relay: the senders it remembers, its counters and itself.
  - **When.** When nobody uses the relay any more, as with `chan_free`. majra cannot check that.
  - **What stays the caller's.** The channels that `relay_subscribe` returned, and the messages in them:
    drain, close and free them before or after. Also the node id, which is kept and not copied, and
    which a message holds as its sender; and a `relay_stats` block, which `relay_stats_free` releases.
- **`counter_free(c)`** releases a counter from `counter_new`.

### Fixed

- **[low] Every relay kept its memory for good.** Filed by kiran, a game that makes a relay for each world.
  - **Before.** A thousand relays with one broadcast each left 6,000 freelist blocks and 1,048,000 bytes of
    the bump heap behind, and every remembered sender two more blocks.
  - **Now.** The relay's two maps, its list of subscribers and its locks are on the freelist as well, and
    `relay_free` returns all of it. A thousand relays with 40 senders and two subscribers each, made,
    used and freed, leave nothing: 0 blocks, 0 bytes, and no thread, file or socket.

### Changed

- **The relay's block is 112 bytes, not 104, and a counter's 24, not 16.** Each holds its lock at its
  end. No existing offset moves.
- **A relay that runs out of memory says so.** `relay_new` and `relay_with_capacity` answer 0 and keep
  nothing. `relay_subscribe` answers 0 when its list of subscribers cannot grow. `relay_receive` skips a
  message from a new sender that it cannot remember, and accepts the same message later. Until now the
  process crashed or ended in these cases.

### Tests

- **`tests/test_core.tcyr`: 757 → 778.** The thousand relays above, counted in poison mode, which also
  refuses a block that is freed twice. A relay refused each of its blocks in turn, and a subscriber and
  a sender with no memory left. With 2.13.4's relay the first test finds 84,000 blocks and 3,368,000
  bytes left.
- **`tests/test_relay_bundle.tcyr`: 106 → 111.** The same for the shipped bundle, on x86_64, aarch64 and
  Windows.

### Verified

- **Under `qemu-aarch64`**: the expanded suite 25 times, the relay bundle 25, the other three 5 times each,
  all clean. The four soaks and three fuzz harnesses too, there and natively.
- **Under wine 11.23**: the relay bundle 25 times, the other suites 5 times each, all clean. Not run on a
  real Windows machine.
- **The relay bundle on cyrius 6.7.21**, the oldest it supports: it builds, and a relay leaves nothing.

## [2.13.4] - 2026-12-29

**`encrypted_ipc_close` no longer hangs while another thread is sending.** One fix, no API change.
**1,813 assertions** (core 205 · expanded 757 · backends 632 · patra-queue 113 · relay bundle 106),
plus 47 live.

### Fixed

- **[high] A peer that stopped reading could make `encrypted_ipc_close` wait forever**, on every target.
  - **Why.** A thread in `encrypted_ipc_send` holds the send mutex across its write. `close` waited for
    that mutex before it shut the socket down, and the shutdown is what would have ended the write. The
    receiving side had the same defect until 2.8.1.
  - **Where else.** A first send to a peer that never says hello parks with the same mutex held. So does
    an `encrypted_ipc_rekey` while another thread waits for that hello. Closing hung on those too.
  - **How it showed.** On Linux at 2.13.2, a sender of 1 MB frames to a peer that never read, and a close
    that had not returned after 3 seconds.
  - **The fix.** `close` shuts the socket down first. Every thread parked on it gets `Err`, lets go, and
    `close` goes on to wipe the key and release the descriptor.

### Changed

- **A send in progress still gets to finish.** `close` waits up to 250 ms for it, then ends it. A frame
  of 1 MB takes about 20 ms to encrypt here, so a peer that is reading gets its frame, as before.
- **Two threads may close one connection at once.** The shutdown now runs with neither mutex held, so a
  small lock guards the descriptor: a second closer cannot shut down a number that the first has
  released and the process has reused. The handle grows from 72 to 80 bytes, at its end.

### Tests

- **`tests/test_backends.tcyr`: 616 → 632** (610 and 2 skipped on Windows). A close with a sender parked in
  its write and one parked in the handshake; a frame that is on its way when `close` is called, which
  arrives whole; two closers, 150 times over, beside a thread that keeps reusing the descriptor number;
  and a closer that has to wait while the test holds the descriptor lock.
- The two-connection RESP test runs 20 rounds on Windows, not 60. Wine passes every socket call through
  one process, and on a machine with a load above 50 the test ran into its 15-second limit.

### Verified

- **The tests fail without the fix.** Four broken versions are each caught, three runs out of three: the
  old order, no descriptor lock, no wait for a send in progress, and a number kept after its release.
- **CI's steps, run here from a clean copy of the tree**, all pass, the live suite's 47 included. Under
  `qemu-aarch64` 11.1.3 each of the five suites is clean 25 times out of 25.
- **The backends suite** another 60 times natively and 18 under wine 11.23, all clean.
- **On a real Windows machine** (10.0.26300): four rounds of every suite, fuzz harness and example, all
  clean.
- `cyrius audit` still exits 1 for its docs stage alone: 351 functions without a comment, one fewer than
  before.

## [2.13.3] - 2026-12-29

**Every bundle builds and runs on Windows.** 2.13.2 brought the relay there; the core, signed, admin
and backends bundles follow. No function is added, removed or changed for a caller on Linux.
**1,797 assertions** (core 205 · expanded 757 · backends 616 · patra-queue 113 · relay bundle 106),
plus 47 live.

### Added

- **Windows 8 or later for all five bundles** (`cyrius build --win`). `distlib` finds nothing
  undefined in any of them on any target.
  - **What works as on Linux**: everything but the one below, including blocking dequeues, barriers,
    parallel workflows, Redis, PostgreSQL with SCRAM and TLS, WebSocket framing, encrypted IPC over a
    TCP connection, the durable queue and the admin endpoint.
  - **What does not**: `ipc_bind`, `ipc_accept` and `ipc_connect` answer `Err(MAJRA_ERR_IPC)`, as on
    agnos, because there are no Unix sockets to give.
  - ⚠ **A durable queue's file is not private by itself there.** Windows has no `0600`: the file takes
    the access list of its directory.

### Fixed

- **`redis_connect` and `pg_connect` kept 16 bytes for good on every call**, one socket address each.
  100 connects to a local server left 1,600 bytes on the heap that never frees, and leave 0 now.
- **The Redis, PostgreSQL and WebSocket modules sent raw Linux call numbers.** On Windows they built
  without a warning and could not connect. On agnos the same two numbers are other calls altogether.
  Every socket call is one of `lib/net.cyr`'s now.
- **WebSocket, Redis and PostgreSQL writes no longer risk SIGPIPE on macOS.** They were a plain
  `write` there, and the stdlib's send sets `SO_NOSIGPIPE`. Not run on a Mac.

### Changed

- **`queue`, `barrier` and `dag` park through three private functions** in `src/counter.cyr`:
  `_majra_wait`, `_majra_wake_one` and `_majra_wake_all`, over a futex, Windows's `WaitOnAddress`, or
  a yield on agnos. They replace six futex calls, each with its own agnos branch.
- **Three hand-written send loops are gone.** `sock_send_all` does what each of them did.
- **The admin and backends sidecars no longer list `syscalls`**: `sandhi` brings it.
- **`_ipc_shutdown` also cancels a socket's pending calls on Windows.** There `shutdown` alone wakes no
  thread parked in a receive or a send, so `encrypted_ipc_close` would have waited forever for its own
  reader. Measured on Windows and under wine.

### Performance

- **Interleaved A/B against 2.13.2**, minimum of 12 runs each, on a loaded machine: `barrier_cycle`
  1,203 → 1,198 ns, `mq_enqueue_4producers` 745 → 747 ns, `mq_lifecycle` 1,138 → 1,111 ns. The targets
  whose code did not change moved by up to 10 % either way, so read these as level.
- **A Redis bulk reply costs 0.36 µs more to read**, 5.19 → 5.54 µs over a socket pair (minimum of 10
  runs): the line reader takes one byte per call, and each call goes through the stdlib now.

### Tests

- **`tests/test_backends.tcyr`: 605 → 616.** It opens every socket through helpers that work on every
  target. New: a shutdown wakes a parked reader and a parked writer and keeps the descriptor taken; the
  admin endpoint answers `/health` over TCP, where only its handler was tested. On Windows 594 run and
  2 are skipped by name: the pipe rows, and the Unix-socket tests give way to the error they answer.
- **`tests/test_core.tcyr`: 754 → 757.** A wait compares 4 bytes, not 8. With 8, every result is right
  and a waiter spins a core.
- **`tests/windows.sh`** builds the five suites, the fuzz harnesses and the examples for Windows and
  runs them under wine, or on a real machine named on the command line.
- **CI's wine job runs all of it**, the suites 10 times.

### Verified

- **On a real Windows machine** (10.0.26300): four rounds of the five suites, the three fuzz harnesses
  and the two examples, all clean.
- **Under wine**: 11.23, the expanded suite 10 times, backends 12 and patra-queue 8, all clean; and
  Ubuntu 24.04's 9.0, with the CI job's own steps in a container.
- **The live suite's Windows build**, under wine, against `redis:7-alpine` and `postgres:16-alpine` with
  SCRAM and TLS: 47 / 47, as on Linux.
- **The new code can fail its tests.** Five broken versions of the Windows side are each caught: a wait
  that compares 8 bytes, a wake-all that wakes one, a wake that does nothing, a shutdown that cancels
  nothing, and Unix sockets left switched on.
- **CI's steps, run here from a clean copy of the tree**, all pass. Under `qemu-aarch64` 11.1.3 each of
  the five suites is clean 25 times out of 25. The four soaks pass on x86_64, aarch64 and Windows.
- `cyrius audit` still exits 1 for its docs stage alone: 352 functions without a comment, as before.
- ⚠ **Found, and not fixed here**: `encrypted_ipc_close` waits forever while another thread is parked in
  `encrypted_ipc_send`. It does so on every target, in 2.13.2 as well. Roadmap, 2.13.4.
## [2.13.2] - 2026-12-29

A fifth bundle, **`dist/majra-relay.cyr`**: the relay alone, and the first majra bundle that builds
and runs on **Windows**. No `src/` file changes, no function is added, and the other four bundles
differ only in the version stamp. **1,783 assertions** (core 205 · expanded 754 · backends 605 ·
patra-queue 113 · relay bundle 106), plus 47 live.

### Added

- **`[lib.relay]` → `dist/majra-relay.cyr`**, asked for by kiran, whose multiplayer needs
  `relay_new`, `relay_node_id` and `relay_broadcast` on Windows. It holds `error`, `counter`,
  `envelope`, `namespace`, `metrics` and `relay`: 1,577 lines, a quarter of the core bundle.
  - **Why the core bundle can't.** `queue`, `barrier` and `dag` call Linux's futex directly, so
    every other bundle is refused on Windows (`undefined variable 'SYS_FUTEX'`).
  - **What was left out.** `ratelimit`, `heartbeat`, `pubsub` and `transport` compile for Windows
    too, but the relay uses none of them. With all four, a program that only broadcasts grows from
    206,848 to 236,544 bytes on Windows. Adding a module later breaks nobody; taking one out would.
  - **To use it**, name it in `modules`. Take one bundle per program: they share modules, and the
    other four hold everything this one does.
  - It needs cyrius 6.7.21 or newer, as the others do.

### Tests

- **`tests/test_relay_bundle.tcyr`, 106 assertions, on x86_64, aarch64 and Windows.** It includes
  the shipped bundle rather than `src/`. It covers sending, every rule of `relay_receive`, eviction,
  two nodes, two sending threads with a waiting reader, two receiving threads, and the clocks, ids,
  topics and hooks underneath. 4,900 rounds of steady traffic leave the bump heap as it was.
- **`tests/relay-targets.sh`** holds the bundle to its promise: it is what `src/` makes, no name is
  undefined on any target, the suite builds without a warning, and each target prints what x86_64
  prints, byte for byte. `tests/test.sh` runs it on the targets the machine can run.
- **CI has a new job, "Relay bundle on Windows (wine)"**, which runs the suite 25 times. The aarch64
  job does the same under qemu, the agnos and aarch64 cross-build gate covers the suite, and the
  freshness gate and the release carry five bundles.

### Verified

- **The suite can fail.** Ten broken copies of the bundle, among them a send that waits for room, a
  fan-out outside the lock, a borrowed sender name and an accepted replay, each fail it or hang it.
  So does the gate: with `queue` in the profile, with a stale bundle, and without wine.
- **Loops**, each run compared with the first: 200 native, 50 under qemu 11.2.0, 50 under wine 11.23,
  and 25 under Ubuntu 24.04's wine 9.0, with the CI job's own steps in a container. None differed.
- **As a dependency.** A program that names the bundle in `[deps.majra]` builds with no diagnostic for
  the three targets and prints the same on each.
- **CI's steps, run here from a clean copy of the tree**, all pass, the live suite's 47 included. Under
  qemu, 25 runs of each suite are clean. On a machine with a load of 30 or so, the expanded and backends
  suites failed 6 more runs on assertions about wall time, such as a limiter's checks within 100 ms.
  Both suites compile to the same bytes as at 2.13.1, so that is not new.
- `cyrius audit` reports fmt, lint, every suite and the benchmarks clean, and still exits 1 for its docs
  stage: 352 functions without a comment, as at 2.13.1.
- ⚠ **Wine is not Windows.** Nothing here has run on Windows itself.

## [2.13.1] - 2026-12-24

The toolchain moves from cyrius 6.7.18 to **6.7.24**, and with it goes a **double free** that the
move alone would have made. No function is added or removed. **1,677 assertions** (core 205 ·
expanded 754 · backends 605 · patra-queue 113), plus 47 live.

⚠ **Every bundle now needs cyrius 6.7.21 or newer, and majra 2.9.0 through 2.13.0 must not be
built on one.** Move the pin and the majra tag together.

### Fixed

- **[high] On cyrius 6.7.21 or newer, majra freed the buffers of its growing lists and maps
  twice.** Two later allocations then got the same block.
  - **Why.** The stdlib's vec and map used to abandon the buffer a grow left behind, so
    `_majra_vec_push` (2.9.0) and `_majra_map_set` (2.10.1) freed it. Since 6.7.21 the stdlib
    frees it itself.
  - **Where it was reached.** A heartbeat sweep or listing, a barrier set, a workflow, a Redis
    array reply and a PostgreSQL result, once a list passes 16 entries or a map 12.
  - **How it showed.** The 2.13.0 source passes on 6.7.20. On 6.7.21 and 6.7.24, one listing of 40
    nodes leaves two size classes that each hand out one block twice, and the expanded suite dies
    with SIGSEGV.
  - **The fix.** Both frees are gone. majra's own freelist `Allocator` is gone too: the helpers use
    the stdlib's `fl_allocator()`, which 6.7.21 added. A bundle built on an older cyrius therefore
    stops at `undefined function 'fl_allocator'` instead of leaking those buffers in silence.
- **A failed disk read during an enqueue could destroy the queue file.** patra logged the page it
  could not read as zeros, and the rollback wrote them over the live page. When the page was the
  header, every job was lost. majra filed it on 2026-10-31. patra 1.17.0 refuses the write
  instead, and the 6.7.24 stdlib carries it (1.17.3). `patra_queue_enqueue` returns 0 and the
  file keeps its content.

### Changed

- **A new `patra_queue` file is created `0600`** (it was `0644`), and so is its WAL, from patra
  1.17.0. An existing file keeps its mode. A queue file shared with another user needs its mode
  widened by the program that makes it.
- **The rate limiter and heartbeat sweeps no longer rebuild their maps.** `lib/hashmap.cyr` does
  that itself since cyrius 6.6.20, so the calls in `ratelimit_evict_stale`,
  `ratelimit_evict_to`, both `sliding_window` twins and both heartbeat status sweeps never fired.
  They stayed for consumers on an older stdlib, which is now below the floor. Relay's dedup
  table keeps the rebuild: it tombstones slots in a way the stdlib does not count.
- **`patra_queue_new` leaves 8 bytes on the bump heap per open**, down from 48 for the test's path:
  patra now frees its WAL path on close. The mutex cell is what remains.
- **The admin endpoint takes the path from the request line only**, from sandhi 1.14.10. A request
  such as `GET` followed by a header line holding ` /health ` was served as `/health`; it is now 404.
- **A closed channel can be released.** cyrius 6.7.22 added `chan_free`. The comments on
  `relay_unsubscribe` and `pubsub_unsubscribe` now say when that is safe, and when it is not.
- **Every fold moves with the pin**: sigil 3.14.9, patra 1.17.3, sandhi 1.14.10, sakshi 2.7.1,
  bayan 1.11.7. The snapshot grows from 113 to 124 files; 92 of the 113 changed. `alloc` leaves the
  core and signed sidecars, because `lib/freelist.cyr` includes it.
- **Docs.** The roadmap drops three items: the map rebuild above, patra's zeroed page, and
  `chan_new`'s unchecked `cap * 8`, which 6.7.22 bounds. `cyrius-quirks.md` gains #14.
- **Docs: the PostgreSQL client has had SCRAM and TLS since 2.13.0, and five files still denied it.**
  `SECURITY.md`, `CONTRIBUTING.md`, the architecture overview and the ifran and secureyeoman guides
  said cleartext authentication only; all but `CONTRIBUTING.md` also said there is no TLS. They now
  describe `pg_connect_tls`, and keep the warning that `pg_connect` is plaintext and belongs on a
  trusted path.
- **Docs: `dependency-watch.md` and `state.md` name all nine sigil functions majra calls.** They said
  six: `hkdf` (2.9.0), `hmac_sha256` and `sha256` (2.13.0) were missing. sigil's list of leaves is the
  one in 3.14.9, where bayan is gone and sakshi is new. `SECURITY.md` lists the fifth audit.

### Tests

- **`tests/test_core.tcyr`: 736 → 754.**
  - Freelist vecs and maps are grown to 200 entries: contents intact, no block on a free
    list twice, no two allocations at one address, every block back at the end. With the 2.13.0
    helpers 7 of its 17 checks fail; with either free alone restored, 6 or 7 do.
  - The key-churn test held the sweeps' own rebuild, reached by writing tombstones by hand. It now
    holds what matters to a caller: 800 passing keys through a table with 9 live ones, which keeps
    every live key and its counters and never lets the empty slots fall below a quarter.
- **`tests/test_patra_queue.tcyr`: 101 → 113.** Eight of the eleven page reads of an enqueue are
  made to fail in turn, alone and with one of its first three page writes set to fail too. (The other
  three read the header again, where patra has no way to inject a fault.) Every enqueue that meets a
  failed read returns 0 and leaves the committed bytes as they were; the next one commits, and the
  file opens again with every job. With patra 1.16's behaviour put back, 5 checks fail and the file
  is refused as "invalid magic".

- **Two tests no longer depend on the machine keeping up.** The 20,000-key spray test ran a limiter
  that refills one token a second and assumed the keys went in within that second. On a loaded
  machine they did not, the sweep evicted the refilled buckets as it should, and the test failed
  (once in some 190 runs under qemu). It now refills one token per 1,000 seconds. The displaced
  barrier waiter test polls until its thread has arrived, where it slept 50 ms and hoped.

### Verified

- **CI's steps, natively and under `qemu-aarch64`**: every suite reports 0 failed, with the
  counts above (751 for the expanded suite under qemu, where three x86-only checks do not run).
  The expanded suite ran 100 times each way with no failure. The soaks and the benchmark binary
  pass both ways too.
- **The live suite** against `redis:7-alpine` and `postgres:16-alpine`, configured by CI's own
  step: 47 / 47.
- **Poison mode.** The four suites, the live suite and the fuzz harnesses also pass when built with
  the stdlib's poisoning allocator, which reports overruns and uses after a free.
- **Clean room.** A program that includes only the core or the backends bundle builds with nothing
  undefined on 6.7.21 through 6.7.24, for x86_64, aarch64 and agnos, and runs.
- **Benchmarks**, interleaved A/B against 2.13.0 on 6.7.18, minimum of 15 runs each, on a loaded
  machine: no target is slower. `barrier_cycle` 4.89 → 2.50 µs, `ratelimit_evict_to`
  593 → 317 µs, `pubsub_1sub_publish` 615 → 407 ns.

## [2.13.0] - 2026-10-31

The PostgreSQL client speaks **SCRAM-SHA-256** and **TLS**. This was the largest capability gap
majra shipped, and the roadmap's first pinned MINOR. A modern server no longer has to be weakened
to `password` in `pg_hba.conf` to be reached, and CI's live job no longer does that. Also, the
namespace builders' strings can be released. Additive: three new public functions and two tunables.
Existing calls compile unchanged. **1,647 assertions** (core 205 · expanded 736 · backends 605 ·
patra-queue 101), plus 47 live.

### Added

- **SCRAM-SHA-256 authentication** (RFC 5802 / RFC 7677) in `pg_connect` and `pg_connect_tls`.
  It is used whenever the server asks for it, which every PostgreSQL ≥ 14 does by default.
  - The password never crosses the wire.
  - The server's final signature is checked in constant time. A server that skips SASLFinal and
    sends AuthenticationOk is refused, as is a signature that does not match, so a server that
    does not hold the verifier cannot complete the login.
  - `Hi()` is PBKDF2-HMAC-SHA-256, built over sigil's `hmac_sha256`; sigil has no PBKDF2.
  - The client nonce is 18 bytes from the OS CSPRNG. Every password-derived key is zeroed after
    use.
  - Refused: a server-first message with a mandatory extension (`m=`), a nonce that does not
    extend ours, an iteration count of zero or with a leading zero, or a malformed salt.
  - New tunable `PG_SCRAM_MAX_ITERATIONS` (default 1,000,000, about 1.6 s of PBKDF2 here) bounds
    the work a hostile server can demand.
  - **Limits, documented in the module:**
    - No channel binding: a server offering only SCRAM-SHA-256-PLUS is refused.
    - The password is used as its bytes. That is exact for ASCII; a non-ASCII password the server
      SASLprep-normalised will not authenticate.
    - MD5 and every other method still fail closed.
- **`pg_connect_tls(host, port, user, database, password, server_name, ca_file)`** sends an
  SSLRequest and runs TLS through `lib/tls.cyr`'s native stack. No system library is involved.
  - **The certificate is always verified.** It is checked against `ca_file` (a PEM file, e.g. a
    private CA), or the system roots when that is 0, and bound to `server_name` (a DNS name or an
    IP literal; 0 means `host`). There is no unverified mode.
  - A server that answers `N` is refused, never fallen back from.
  - Exactly one byte is read before the handshake, so bytes injected after the `S` reach the TLS
    stack, never the protocol parser (the CVE-2021-23222 class).
  - The handshake is bounded by `PG_TLS_HANDSHAKE_NS` (30 s); queries are untimed, as over
    plaintext.
  - **Memory:** `lib/tls.cyr` draws a connection's handshake and record buffers (~175 KB for
    TLS 1.3) from its allocator, and without one from the never-freeing bump heap. Closed
    connections' arenas are reset and pooled, so reconnecting allocates nothing once warm.
- **`pg_conn_is_tls(conn)`** — 1 for an open TLS connection.
- **`namespace_str_free(s)`** releases any `Str` a `namespace_*` function returned, the namespace
  itself included (the 2.12.4 audit's low API finding). Every result is now one freelist block
  (the `Str` header, then the bytes and a NUL). They were bump allocations with no release, so a
  caller namespacing every publish leaked about 664 bytes per round of builders.
  ⚠ `namespace_new` and the two `namespace_strip_*` now return their own **copy**. They used to
  borrow the caller's buffer or Str, so a reused prefix buffer changed every topic built from it.
- **`tests/fixtures/`** — a test-only CA and two server leaves: P-256 for the in-process fake
  server, RSA-2048 for the real PostgreSQL. The CA key was discarded (see its README).

### Changed

- **`PgConn` is 32 bytes** (was 16): the TLS ctx and its arena are appended at +16 / +24. `fd` and
  `ready` keep their offsets.
- **Every byte a connection sends or receives goes through one transport layer**
  (`_pg_send_full` / `_pg_recv_full`), which uses the TLS ctx when there is one. `pg_close` sends
  Terminate and then `close_notify` over TLS.
- **Authentication is one state machine** (`_pg_authenticate`): a SCRAM step out of order, an
  MD5 request, or any non-Authentication message before AuthenticationOk fails the connect.
- **CI's live job** configures `scram-sha-256` for every TCP rule and `ssl = on` with the fixture
  RSA leaf. It then asserts all three: ssl is on, the role has a SCRAM verifier, and no
  non-SCRAM TCP rule remains. It had rewritten `pg_hba.conf` to `password`.
- **`docs/development/roadmap.md`** — 2.13.0 shipped and is deleted. The PBKDF2 note leaves Waiting
  on upstream, since `Hi()` is built here.

### Tests

- **`tests/test_backends.tcyr`: 557 → 605.**
  - RFC 7677's worked example, byte for byte: the proof and the server signature.
  - Twelve server-first refusals, and the mechanism-list parser.
  - A fake server that runs the server side of SCRAM, over plaintext and over TLS with the fixture
    P-256 leaf. Cases: a right and a wrong password, a wrong server signature, a skipped
    SASLFinal, `-PLUS` only, MD5, a verified DNS name and IP SAN, a wrong name, the system roots,
    a server that declines TLS, and reconnects that leave no handshake on the bump heap.
  - Mutation-checked: accepting AuthenticationOk before a verified SASLFinal, a signature check
    that always passes, falling back to plaintext after `N`, and an unpooled arena each fail the
    suite.
- **`tests/test_core.tcyr`: 727 → 736** — every namespace builder's output, and 1,000 rounds that
  take no bump memory and carve no freelist memory. The 2.12.4 module fails 5 of them.
- **`tests/test_live.tcyr`: 36 → 47.**
  - SCRAM over plaintext, and a wrong password refused.
  - `pg_connect_tls` against PostgreSQL 16's RSA leaf. The server's own `pg_stat_ssl` confirms TLS
    (1.3 here) for the TLS connection and not for the plaintext one; a wrong name and the system
    roots are refused.

### Verified

- **The live suite against a real `postgres:16-alpine`** configured by CI's new step, extracted
  from `ci.yml` and run here: 47 / 47. The 2.12.4 client fails against the same server (it refuses
  SASL), so the new tests are not passing vacuously.
- **The suites under the CI lane's pinned `qemu-aarch64` 11.1.3**, 25 runs each: backends 605 and
  expanded 733 (its three x86-only assertions do not run there), all clean.
  - The new TLS handshakes are P-256 work under emulation: the backends suite takes about 21 s per
    run there, against 2.3 s for 2.12.4's.
  - Trimming the reconnect check from 10 connects to 3 took it from 32 s. CI's aarch64 lane grows
    by about 8 minutes.
- **Gates.** `cyrius fmt --check` and `cyrius lint` are clean. The raw-syscall and manifest gates
  pass. The cross-build gate builds all eight, and the live suite builds for aarch64 and agnos too.
- **Native.** All four suites report `0 failed`.
- **Benchmarks.** `bench-history.csv` gains the 2.13.0 row (50 trials). Interleaved A/B against the 2.12.4 build, 25 trials each: every target within
  −1.8 % to +3.7 % by median. The bench compiles the namespace module in but calls none of it.
- **Bundles.** All four regenerated. The sidecars are unchanged (`majra-backends.deps` still
  `sandhi` / `patra` / `syscalls`, compile-verified), because TLS, sigil, the CSPRNG and the
  constant-time compare all arrive through sandhi.

## [2.12.4] - 2026-10-31

The P(-1) hardening pass for the 2.12 line, before the 2.13.0 cut. Report:
[`docs/audit/2026-10-31-audit.md`](docs/audit/2026-10-31-audit.md). **4 findings: 1 high, 1
medium, 2 low.** Three are fixed in `src/patra_queue.cyr`, each with a test that fails on the
2.12.3 source; the fourth needs a new public function and is roadmapped for 2.13.0. No API, wire
or struct-size change. **1,590 assertions** (core 205 · expanded 727 · backends 557 ·
patra-queue 101).

### Fixed

- **[high] One `patra_queue` handle used from two threads lost committed jobs.** Enqueue and
  dequeue took the handle's mutex; `patra_queue_complete`, `patra_queue_fail` and the three
  counts did not.
  - **Why that broke.** An enqueue holds a patra transaction open on the handle. patra runs any
    statement on a handle with an open transaction without its statement mutex, and the file
    lock is the same fd's. So a `complete`, or even a count, from another thread ran inside that
    transaction. It re-read the on-disk header into the handle over the uncommitted one, and the
    commit wrote the stale table directory back.
  - **What it did.** Measured on 2.12.3, a producer and a consumer on one handle: 93 of 300
    committed jobs gone in one run; a job `enqueue` had returned an id for, missing in another;
    a completion reported as done, back to running in a third. Every call returned success.
  - **The fix.** Both take the handle mutex, in the same order as enqueue and dequeue.
- **[medium] One unreadable job blocked the whole durable queue.** 2.12.1 left a job whose TEXT
  payload cannot be read queued and undelivered. Dequeue selects the head row, so every later
  dequeue picked it again and returned 0, and no job behind it was ever delivered. Dequeue now
  moves such a job to FAILED (status 3) and keeps searching. The row stays in the file, and is
  never delivered. ⚠ This reverses 2.12.1's "the job stays queued".
- **[low] Every `patra_queue_new` leaked its CREATE TABLE text on the bump heap**: 448 bytes per
  open + close, now 40. The 40 left are patra's WAL path, filed in patra's repo by sit, and the
  handle's mutex cell, which `mutex_new` cannot release.
- **`dist/`** — `majra-backends.cyr` carries the `patra_queue` changes; the other three bundles
  differ only in the version stamp. Sidecars unchanged.

### Added

- **`tests/test_patra_queue.tcyr`: 88 → 101.**
  - `test_patra_queue_shared_handle` (7): a producer, a dequeue + complete consumer and a count
    poller on one handle, with a 30 s watchdog. 2.12.3 fails it 10 of 10, with 203 of 300
    enqueues refused. Without only the count lock it fails 10 of 10; without only the `complete`
    lock the handle deadlocks and the watchdog reports it, 5 of 5.
  - The corrupt-ref test (3 → 7): a good job enqueued behind the corrupt one is delivered, and
    the corrupt one is counted as failed. The 2.12.3 behaviour fails 4 of them.
  - `test_patra_queue_open_close_bump` (2): 100 opens grow the bump heap by at most 64 bytes
    each. The 2.12.3 builder fails it.
- **`bench-history.csv`** — the 2.12.3 baseline row, 50 trials, taken before any change.
- **`docs/audit/2026-10-31-audit.md`** — the pass's report.

### Changed

- **`docs/development/roadmap.md` pins the road to 3.0.0.** Every open item now names the release
  that ships it, in the order the trigger-gated list already had:
  - 2.12.4: the P(-1) hardening pass;
  - 2.13.0: PostgreSQL SCRAM + TLS;
  - 2.14.0: the WebSocket bridge;
  - 2.15.0: QUIC;
  - 2.16.0: shared-memory IPC, behind a benchmark gate;
  - 3.0.0: the removals, `_majra_map_compact` among them, with a pull-forward if its consumer-pin
    trigger fires.

  A P(-1) patch closes each line. The patra defect found while root-causing 2.12.3 (a failed
  before-image read logged as zeros) is filed in patra's repo and tracked under Waiting on
  upstream. 2.12.4's own section has since shipped and is deleted. The namespace release function
  (the low API finding) is added to 2.13.0.

### Verified

- **Gates.** `cyrius fmt --check` and `cyrius lint` are clean across `src/` and `tests/`.
  `cyrius vet` reports 28 deps, 0 untrusted; `cyrius deny` 0 violations; the manifest and
  raw-syscall gates pass; the cross-build gate builds all eight (aarch64 and agnos × 4).
- **Suites.** All four suites report `0 failed` natively. The three fuzz harnesses are clean at
  5,000 iterations.
- **Loops.** The patra-queue suite ran 100× natively and 50× under the CI lane's pinned
  `qemu-aarch64` 11.1.3, clean.
- **Benchmarks.** `bench_all` links no patra code, and its binary from this tree is byte-identical
  to 2.12.3's, so nothing it measures changed. Interleaved runs of the two identical binaries
  still differed by up to 9.8 % by median, which is this box's noise floor under load.
- **The qemu pin.** Both of `ci.yml`'s URLs for the qemu 11.1.3 deb still resolve.

### Upstream

- **patra's fix for the zeroed before-image has not shipped** (filed 2026-10-31), so no pin bump
  rides this patch. It stays under roadmap § Waiting on upstream.

## [2.12.3] - 2026-10-31

CI patch: the aarch64 run lane's patra-queue failure (2.12.2's Known issue) is a **qemu bug**, now
identified at the syscall. The lane now runs on a qemu that has the upstream fix. No `src/` change
and no API change; the four bundles differ from 2.12.2 only in their version stamp. **1,577
assertions**, unchanged.

### Fixed

- **The aarch64 run lane failed on an emulator race, not on majra or patra.** Under Ubuntu 24.04's
  `qemu-user` 8.2.2, the patra-queue stall test came up one INSERT short about once in 400 runs.
  It failed CI again on the 2.12.2 push: run 17 of 25, "every enqueue on C returned an id".
  - **The failing syscall.** A failing run under `qemu-aarch64 -strace` shows one worker's
    `munmap` of a 4,128-byte block racing another worker's `write(6, 0x11737010, 4112)` of a WAL
    record. The write returned `-1 errno=14 (Bad address)`. The buffer is valid: it sits inside
    the live block mapped at `0x11737000`, directly above the block being unmapped. qemu refused
    the call before the kernel saw it. The WAL write fails, `page_write` returns `PATRA_ERR_IO`,
    and the INSERT is refused. 2.12.2 had localised the failure to that step.
  - **The qemu bug.** qemu-user checks every syscall buffer with `page_check_range()`, which reads
    its page-flags interval tree without the lock. An `munmap` on another thread shrank a tree
    node in place. A reader that had already found that node then stepped into the hole and
    reported the range invalid, which is `EFAULT`. qemu fixed this in commit `e03b7dac65`
    ("accel/tcg: Make PageFlagsNodes' start and last immutable", 2026-07-06).
    - Fixed in 11.1.0 and in the 11.0.4 stable release.
    - Not fixed in Ubuntu 24.04's 8.2.2.
    - Fixed in the 11.1.3 this machine runs, which is why 2.12.2's 3,000 runs here were clean.
  - **Why only this test.** patra's WAL record is 4,112 bytes. That is over `fl_alloc`'s
    4,096-byte size-class cap, so every logged page is a fresh `mmap` and `munmap`, and the record
    is written from that block. One run of the suite makes about 4,100 `mmap` and 4,400 `munmap`
    calls, three writer threads at a time; the other tests are single-threaded. A native run
    cannot hit it, because the check that fails is qemu's, not the kernel's.
  - **Why 2.12.2's diagnostics hid it.** The window is a few instructions inside qemu, so any
    change to the guest's timing moves the odds. That explains 2.12.2's ~20,000 clean runs with
    diagnostics added.
- **`aarch64-qemu` installs a pinned qemu 11.1.3** instead of the runner's `qemu-user`. It is
  Debian's static `qemu-user_11.1.3+ds-1_amd64.deb`, fetched from snapshot.debian.org with
  deb.debian.org as fallback and checked against its sha256. `qemu-aarch64` goes to
  `/usr/local/bin`. The step fails on a hash mismatch, if `PATH` finds another `qemu-aarch64`, or
  if the version is not 11.1.3.
- **`dist/`** — the version stamp only; sidecars unchanged.

### Verified

- **Reproduced under the runner's qemu** (Ubuntu's `qemu-user-static 8.2.2+ds-0ubuntu1.19`), each
  run with its own `/tmp` on tmpfs:
  - plain: 2 of 3,000 runs failed, both with 2.12.2's signature;
  - with `-strace`: 1 of 360 failed, which produced the `EFAULT` above.
- **Under the pinned 11.1.3 binary** (byte-identical to the one the step installs): 9,000 runs of
  the patra-queue suite, all clean. 8.2.2's rate predicts about 6 failures.
- **The `aarch64-qemu` job**, with its steps extracted from `ci.yml` and run under the workflow
  `env`, using that binary as `qemu-aarch64`. Run twice, both clean:
  - each suite 25 / 25 (205 · 724 · 557 · 88);
  - fuzz and both examples ok.
- **The install step, replayed locally** (`dpkg-deb` shimmed, a non-root install target): it
  fetches, verifies and installs the binary and reports 11.1.3. A wrong hash fails it.
- **Native:** `tests/test.sh` passes all four suites (205 · 727 · 557 · 88), and
  `cyrius deps --verify` passes 113 / 0.

## [2.12.2] - 2026-10-30

CI patch — the two 2.12.x roadmap items whose triggers had fired: CI now **runs** the aarch64 builds
under `qemu-aarch64`, and every suite cross-builds for agnos. No `src/` change and no API change;
the four bundles differ from 2.12.1 only in their version stamp. **1,577 assertions** (core 205 ·
expanded 727 · backends 557 · patra-queue 88), natively and under `qemu-aarch64`.

The new lane's first run on GitHub failed once in 25 runs of the patra-queue suite: the concurrent
stall test counted 899 of its 900 jobs. Reproduced under the runner's qemu, it is one refused INSERT
that only Ubuntu 24.04's qemu 8.2.2 produces; no job is lost (see Known issues).

### Added

- **aarch64 run lane** — new `aarch64-qemu` job. It installs `qemu-user`, cross-builds the four
  suites and runs each 25× in turn under `qemu-aarch64`, failing on any non-zero exit and printing
  the log tail of each failed run. It then runs the three fuzz harnesses (500 iterations each) and
  both examples once. CI has cross-built for aarch64 since 2.7.3, but two of that release's three
  raw-syscall defects built without a warning on any toolchain. A stray x86_64 number is a
  different, valid syscall there, and only a run sees it. The trigger had been met since daimon
  started shipping `daimon-aarch64`. Soaks and the benchmark binary stay manual.
  - The 25 runs are a per-push check, not a substitute for the 100× loop by hand: they catch a
    7 % crash (2.7.3's) 84 % of the time and a 1-in-100 one 22 % of the time.
- **agnos column in the cross-build gate** — the step, renamed "Cross-build gate (aarch64, agnos)",
  builds the four entry points with `--agnos` as well as `--aarch64`. agnos has no runner, so the
  column proves linking, not behaviour.

### Changed

- **`tests/test_backends.tcyr` and `tests/test_patra_queue.tcyr` build for agnos.** At 2.12.1 they
  stopped on 27 and 6 errors. They used the Linux arities of `sys_unlink`, `sys_stat` and
  `sys_lstat`, where agnos paths carry their length. They also made raw
  `syscall(SYS_SOCKETPAIR | SYS_FCNTL | SYS_RECVFROM | SYS_GETSOCKNAME | SYS_EXIT_GROUP, …)` calls,
  which the agnos peer does not declare. They now call:
  - `lib/io.cyr`'s `xunlink` and `xstat`;
  - a local `_tb_lstat` with an agnos arm and a non-agnos arm;
  - the peers' `sys_socketpair`, `sys_fcntl`, `sys_recvfrom`, `sys_getsockname` and
    `sys_exit_group`.

  Each wrapper issues the same syscall on both Linux peers, so the Linux runs are unchanged: 557
  and 82 assertions before the stall-test change below, natively and under qemu. On agnos the IPC and socketpair tests would fail by
  design, since `ipc_bind` fails closed and the peer's `sys_socketpair` returns -38.
- **`.github/workflows/release.yml`** — a comment still said the aarch64 cross-build was skipped
  over an old cyrius bug. It now says `needs: [ci]` makes a release wait for both lanes.
- **The patra-queue stall test now says which failure it saw** (82 → 88 assertions). Its workers
  ignored `patra_queue_enqueue`'s return, so a short total could not tell two different defects
  apart. Each worker now counts the enqueues that returned 0, and after the join each queue gets
  two checks: every enqueue returned an id, and every id returned is in the file. The first
  failing means patra refused a write and the queue reported it. The second means a committed job
  was lost. Both are mutation-checked:
  - a null payload on one of B's enqueues fails only "every enqueue on B returned an id";
  - a row deleted behind the queue's back fails only "every id returned on A is durable".
- **The 2.12.1 corrupt-ref test could patch the wrong word.**
  - **What it did:** it corrupts the row's TEXT length on disk by scanning the file byte by byte
    for the first 8-byte window equal to 3333. Across 200 runs the only bytes that vary before the
    row are the header's random database id. An id whose top two bytes are `05 0D`, followed by the
    zeroed bytes after it, also reads as 3333. Such a run patched the id instead of the row, and
    four of the test's assertions failed.
  - **Where it showed:** once in about 1,100 runs under qemu while the stall failure was being
    reproduced. The odds are 1 in 65,536 per run on a random id alone, so that one sighting is
    unexplained; the fix stands either way.
  - **The fix:** the test now tries each match in turn. It patches it, reopens the file, and keeps
    it only when patra reports the cell's length as -1; a wrong match is put back. The 11
    assertions are unchanged.
  - **Mutation-checked:** with that id planted in the header, the 2.12.1 test fails with exactly
    those four assertions and the new one passes. With the 2.12.1 `src/` fix reverted, it still
    fails 3.
- **`dist/`** — the version stamp only; sidecars unchanged.

### Known issues

- **The patra-queue stall test came up one job short on CI's qemu lane** (`aarch64-qemu`, run 7 of
  25, on the first GitHub run): "stall: 900 jobs durable across A..C (got 899, expected 900)". Three
  workers each enqueue 300 jobs to their own file while the main thread opens and closes a fourth.
  All three finished all 300, and nothing else in the run failed.
  - **It is a refused enqueue, not a lost job.** Run under the runner's own qemu (Ubuntu 24.04's
    `qemu-user-static` 8.2.2, hash-checked against the archive index), the suite fails about once
    in 400 runs. Every failure trips "every enqueue on … returned an id", never "is durable". A
    diagnostic that records the failing step on the failure branch only places it at the INSERT:
    `patra_exec_prepared` returns `PATRA_ERR_IO` inside the transaction. The queue rolls back and
    returns 0, as documented.
  - **It is specific to qemu 8.2.2.** The same binaries ran 3,000 times under qemu 11.1.3 in the same
    four-loop setup with no failure, where 8.2.2's rate predicts about 6. More than 15,000 other
    runs here, under 11.1.3 and natively, loaded and not, were also clean. The test has never
    failed in native CI.
  - **It hides when the code moves.** Diagnostics that add locals on the hot path — first in
    `patra_queue_enqueue`, then in patra's page and WAL I/O functions — ran about 20,000 times
    under 8.2.2 with no failure. That points at qemu's emulation rather than at patra's logic. It
    is not a refused large-block `mmap`: a counter on that branch stayed at 0 through a failure.
  - The CI lane still runs on 8.2.2; moving it off is roadmap § 2.12.x.

- **Retiring `_majra_map_compact`** at the ratelimit and heartbeat sites stays on the roadmap. Its
  trigger is every consumer pinning cyrius ≥ 6.6.20, and the local checkouts pin 6.6.2 to 6.6.14:
  daimon and hoosh 6.6.6, agnosai 6.6.14, stiva 6.6.10, ifran 6.6.2.

### Verified

- **The new CI steps, run locally.** Each was extracted from `ci.yml` and run with `bash` under the
  workflow's own `env` (`CYRIUS_DCE=1`). The job's two qemu steps take about 5 minutes on this
  machine. On GitHub the lane failed once, which is the Known issue above.
  - Cross-build gate: 8 builds, 0 diagnostics. It fails on the 2.12.1 suites, which stop on 27 and
    6 agnos errors.
  - qemu loop: 25 / 25 clean for every suite (205 · 724 · 557 · 82), with and without
    `CYRIUS_DCE=1`.
  - Fuzz and examples: three harnesses and two examples, all clean.
  - A stub `qemu-aarch64` that exits 139 for one suite makes the loop step report each crashed run
    with its log and exit 1.
- **Native:** `tests/test.sh` passes all four suites, and the two edited suites ran 10× each with
  no failure. After the stall-test change, the patra-queue suite (88) ran 25× natively and 25×
  under qemu with no failure. The raw-syscall gate is clean, `cyrius fmt --check` and `cyrius lint` report 0
  warnings on both suites, and `cyrius deps --verify` passes 113 / 0.

## [2.12.1] - 2026-10-30

Toolchain patch — **cyrius 6.7.9 → 6.7.18**, and with it the stdlib snapshot majra consumes, every
first-party fold now at its latest tag (sigil 3.13.11 → 3.13.15, patra 1.16.0 → 1.16.6, sandhi
1.10.9 → 1.13.7, sakshi 2.5.8 → 2.5.10, bayan 1.5.13 → 1.11.1). No public API change. One `src/`
fix the new patra made necessary: `patra_queue_dequeue` handed out a corrupt TEXT cell as an empty
payload and marked the job running. **1,571 assertions** (core 205 · expanded 727 · backends 557 ·
patra-queue 82), natively and cross-built under `qemu-aarch64` (724 expanded there — the x86-only
test); three fuzz harnesses, four soaks and both examples clean on both arches; the expanded suite
looped 100× natively and 50× under qemu, the patra-queue suite 30× natively, with no failure.
Benchmarks, interleaved A/B against a 6.7.9 build of the same tree (25 + 50 trials): every target
within ±3 % by median in both batches — the largest, `pubsub_1sub_publish`, +2.3 % / +2.7 %, is
−1.9 % by minimum on the larger one. `build/majra` 256,952 → 261,072 B from the same source.

### Fixed

- **`patra_queue_dequeue` delivered a corrupt TEXT payload as an empty string and marked the job
  running.** patra 1.16.5 (cyrius 6.7.15) answers -1 from `patra_result_get_text_len` for a TEXT
  cell whose ref names more bytes than the file holds, and 1.16.6 does the same for a negative
  stored length; `patra_result_read_text` answers `PATRA_ERR_PAGE` for both. Since 2.6.9 a -1 there
  was the queue's signal for a pre-2.6.9 file whose payload column is STR, so the corrupt cell took
  the STR fallback: `strlen` over the cell's reference (0 bytes — patra snapshots no payload it
  cannot read), then the claim, and the caller got a job with an empty payload that
  `patra_queue_running_count` counted. Under 6.7.9 the same cell was delivered empty too, by the
  TEXT path, because patra 1.16.0 read it as length 0 — 6.7.18 is the first pin at which the queue
  can tell. The column's type (`patra_result_col_type`, in every patra back to the 6.6.0 snapshot)
  now picks the STR fallback, and a TEXT cell with no valid length fails the dequeue the way a
  malformed chain already did: it returns 0 and the job stays queued.
  - New `test_patra_queue_corrupt_text_ref`: enqueues a 3,333-byte job, rewrites the row's length
    word on disk to 2^40, asserts the precondition (the getter answers -1), then that nothing is
    delivered, the job stays queued and nothing is running. With the fix reverted it fails 3 of its
    11 asserts and delivers the job; the pre-2.6.9 STR test still passes.
  - As with a malformed chain since 2.6.9, a dequeue that meets such a row at the head of the
    queue returns 0 each time it is the head: the job is kept, not skipped.

### Changed

- **Pin 6.7.9 → 6.7.18.** Snapshot holds at 113 files; 66 changed, every first-party fold among
  them, none added or removed. `cyrius.lock` is 113 sorted hashes plus a `cyrius\t6.7.18` trailer;
  `--verify` 113/0, and `cyrius deps --locked` agrees. A bare `lib sync` is still 54 files, and the
  fixup table still starts at 1,048,576.
- **`tests/test_backends.tcyr`** — a bare `rethi();` statement after `_resp_parse` (discarding the
  parser's second value) is refused since 6.7.17 ("the value of 'rethi(..)' is discarded"); the
  line is gone, which changes nothing the test checks. It was the only build break the pin brought.
- **sigil's over-budget `var buf[262144]` warning is gone** (sigil 3.13.12): `test_backends`' static
  data falls 456,736 → 137,056 B. The roadmap item that waited for it is deleted.
- **`dist/`** — the four bundles regenerate identically apart from the version stamp and, in
  `majra-backends.cyr`, the dequeue fix; sidecars unchanged (core 14 · signed 16 · admin 2 ·
  backends 3). Each builds clean-room against only its sidecar's leaves with 0 undefined for
  x86_64, aarch64 and agnos, and runs natively and under qemu. The backends bundle also builds from
  its sidecar alone and round-trips a durable-queue job on 6.6.20, 6.7.0 and 6.7.9, the pins the
  README's toolchain floor names.

### Verified (no change needed)

cyrius's `ecosystem-migration.md` § 6.7.10–6.7.18 was checked against every majra source (`src/`,
`tests/`, `fuzz/`, `benches/`, `examples/`, the soaks), and searched for each of the 161 stdlib and
fold function names majra calls:

- **The language lanes** (6.7.10–6.7.17: struct and `Str` values, multi-value returns, receives and
  closures, vector values, generics, narrow scalars, the declaration zone) change what *typed* code
  means. majra has no `struct`, `: Str`, narrow type, generic, closure or `async fn` in any source,
  so the one that reached it is the discarded-`rethi()` refusal above; its `ret2` functions return
  on every path, so 6.7.13's off-the-end-is-0 rule does not apply. 6.7.18 changed no language rule.
- **sigil 3.13.14's crypto lanes** (CYRIUS-2026-0040): `cbank()` now answers the lane a thread holds,
  or 0. `ed25519_sign` / `ed25519_verify` index it into function-scope arrays — per-call stack
  storage, so nothing is shared — and the paths that refuse or exit 70 without a free lane are ECDSA
  P-256 / P-384, which majra never calls. 3.13.15's X.509 nameConstraints reach no majra call.
- **sandhi 1.10.9 → 1.13.7** — no API change for a server caller (the movement is HTTP/2 client flow
  control and HPACK limits); `src/admin.cyr`'s `sandhi_server_*` calls and `HTTP_*` constants are
  untouched. sandhi 1.13.7 and bayan 1.11.1 need `lib/slice.cyr` (bayan also `lib/hashseed.cyr`) in
  a hand-written include list, and both folds now include them themselves, so majra's lists need
  nothing.
- **patra 1.16.2–1.16.6**, beyond the getter above: a commit it cannot make durable rolls back and
  fails — `patra_queue_enqueue` already treats any non-OK commit as failure; `patra_open` without
  `patra_init` returns 0 — `patra_queue_new` initialises patra when nothing has; a negative TEXT
  length is refused at the write — the queue binds `strlen(payload)`.
- **6.7.18's network hardening** (`http_get*` deadlines, `ws_server_*`, `ws_connect`,
  `async_resolve`) reaches no majra call; majra's WebSocket code is its own (`majra_ws_*`).
- **aarch64 `ESYSXLAT`**: re-derived at 6.7.18 — 82 rows, the same set as 6.7.9; majra's six spelled
  numbers are routed.
- `cyrius fmt --check` clean and `cyrius lint` 0 warnings on 38 files; `cyrius vet src/main.cyr` OK;
  `cyrius deny src/main.cyr` 28 deps, 0 violations. Re-checked and unchanged at 6.7.18: `chan_new`'s
  unchecked `cap * 8`, no PBKDF2 in sigil, and the backends / patra-queue suites stopping at 27 / 6
  errors under `--agnos`.

### Known issues

- `cyrius distlib` still warns six names undefined for x86_64-windows only; Windows is not a majra
  target.
- `tests/test_backends.tcyr` and `tests/test_patra_queue.tcyr` still do not build for agnos — the
  roadmap item, unchanged.

## [2.12.0] - 2026-10-15

**A rate-limiter key cap that holds under key-spraying, and metrics hooks that pass their
arguments.** The two 2.12.0 roadmap items. Additive: two new public functions, no signature,
wire or bundle-profile change, and existing code compiles unchanged. **1,560 assertions**
(core 205 · expanded 727 · backends 557 · patra-queue 71), natively and cross-built under
`qemu-aarch64`; the expanded suite looped 100× natively and 50× under qemu with 0 failures,
and again 50× / 25× after the eviction pass was restructured; fuzz and the four soaks clean.
Sidecars unchanged.

### Added

- **`ratelimit_evict_to(rl, max_keys)`** — evicts the least-recently-seen buckets until at most
  `max_keys` remain, regardless of fill; returns the count, which also lands in
  `ratelimit_stats`' `total_evicted`. Closes agnosai's
  [issue](docs/development/issues/archived/2026-09-26-agnosai-ratelimit-no-way-to-enforce-a-key-cap.md):
  since 2.8.1 `ratelimit_evict_stale` evicts only buckets that have refilled to burst, so a
  key that spent one token is unevictable for `1/rate` seconds and a client minting a key per
  request outgrew agnosai's 4,096-key cap to 72,447 at 1 req/s. On the issue's repro (20,000
  one-request keys) `ratelimit_evict_stale(rl, 0)` still evicts 0, `ratelimit_evict_to(rl,
  4096)` evicts 15,904 and keeps exactly the 4,096 most recently seen, and
  `ratelimit_evict_to(rl, 0)` takes the rest.
  - **Option 2 of the issue, not option 1.** A count is the invariant a pressure sweep holds,
    and oldest-first keeps the keys being metered: a key hammered right now is the most
    recently seen and survives, where a force variant of `evict_stale(rl, 0)` would have
    handed it a fresh burst on every sweep.
  - ⚠ **Lossy by design**, and documented on the call: a partly drained bucket evicted here
    gets a fresh full burst at its next check. Call it from a key-count check under memory
    pressure; keep `ratelimit_evict_stale`, which is unchanged and lossless, on the idle timer.
  - Ranked by a new per-bucket **last-seen clock** stamped on every check (TokenBucket grows
    32 → 40 bytes; the layout is internal). `last_access_ns` would not do: it lags the last
    request by any fractional credit, and on a rate-0 limiter a drained bucket's never moves,
    so the key being rejected right now would rank oldest.
  - Cost: one walk of the slot array (recording each live entry's clock and slot), a
    quickselect over the clocks, and an eviction pass over the recorded slots only — the
    stdlib grows the slot array to several times the live count under churn (16,384 slots
    for 4,352 keys in the bench). Scratch is one `fl_alloc` of 16 bytes per key, released
    before return; if it cannot be allocated the sweep evicts in slot order, which still
    holds the cap. The pivot is pseudo-random, so a caller-chosen key set cannot make a sweep
    quadratic; ties at the cutoff never over-evict. Measured at 275 µs per sweep trimming
    4,352 keys to 4,096 (the new `ratelimit_evict_to` bench, 9-trial median) — about 1.1 µs
    per evicted key, below the ~1.5 µs `ratelimit_check` that created it. A first cut that walked the full slot
    array twice measured ~320 µs. An intrusive LRU list would make a sweep O(excess), but at
    the price of a list update on every check and 16 more bytes per key; not taken while the
    sweep stays cheaper than the traffic it trims.
- **`sliding_window_evict_to(sw, max_keys)`** — the same call for the sliding-window limiter,
  whose `sliding_window_evict_stale` two-window floor has the identical gap (a one-request
  key stays for two windows). Same ranking (a last-seen clock; WindowCounter 24 → 32 bytes),
  same ⚠: an evicted key's next check starts a fresh window with its full quota. Not asked
  for by the issue; shipped with it so the twin does not keep the gap.
- `_ratelimit_select` / `_ratelimit_evict_lru` / `_ratelimit_evict_slot_order` (internal) —
  the selection, the eviction pass and its no-scratch fallback, shared by both limiters.

### Changed

- **Metrics: the four wider hooks pass every argument.** `metrics_queue_state_changed`,
  `metrics_heartbeat_transition`, `metrics_barrier_arrived` and
  `metrics_workflow_step_finished` dispatched through `fncall2` and parked their third and
  fourth arguments in `_metrics_arg3` / `_metrics_arg4` — unsynchronised file-scope globals
  that two threads dispatching at once overwrote between the store and the callback's read.
  A LOW finding of the [2026-08-22 pass-2 audit](docs/audit/2026-08-22-audit-pass2.md) that
  was never fixed or scheduled until the 2.11.0 doc sweep found it. They now dispatch through
  `fncall3` / `fncall4`, so a callback takes the values as parameters. A callback may still
  declare fewer parameters than its slot passes (the default no-op takes two), and the
  globals are still written before each call, so an existing callback that reads them keeps
  working single-threaded.

### Deprecated

- `_metrics_arg3` / `_metrics_arg4` — take the value as a callback parameter instead.
  Removal at 3.0.0 ([`semver.md`](docs/development/semver.md) § Deprecations,
  [`roadmap.md`](docs/development/roadmap.md) § 3.0.0).

### Tests

- Expanded suite 668 → 727: the issue's 20,000-key repro and the cap it holds; LRU order,
  including the rate-0 hot key that ranking by `last_access_ns` would evict; the fresh burst
  after a forced eviction; ties at the cutoff (a 100-entry case, since the hashmap's seeded
  slot order made a six-key case catch an over-evicting walk only some of the time); the
  no-scratch fallback; `_ratelimit_select` against a sort on duplicate-heavy, ascending,
  descending and all-equal input; the sliding-window twin; the wider hooks' parameters, the legacy global readers, and
  80,000 dispatches from four threads with every callback seeing its own arguments. The
  bucket-reuse probe in `test_ratelimit_evict_reclaims` follows the bucket to 40 bytes. Core
  203 → 205 (null-handle `*_evict_to`).
- Every new test was mutation-checked: ranking by `last_access_ns` or by `window_start_ns`,
  dropping the last-seen stamp, over-evicting ties, an off-by-one in the select, and
  reverting the hooks to `fncall2` each turn at least one assertion red.

### Benchmarks

- Interleaved A/B against the 2.11.0 tree, 9 trials each, medians: every shared target
  within noise — `ratelimit_check` 1,535 → 1,533 ns, so the last-seen store on every check
  does not show. New target `ratelimit_evict_to`, 275 µs per sweep. `bench-history.csv` gains
  the 2.12.0 row and the new column (empty for earlier rows).

### Docs

- The agnosai issue is archived with its resolution; both roadmap items are deleted, and the
  roadmap's next MINOR is now trigger-gated (nothing has fired). `semver.md` gains the
  metrics deprecation; `threat-model.md`, `SECURITY.md` and `overview.md` describe the key
  cap; `state.md`, `testing.md`, `README.md` and `doc-health.md` re-measured.

### Roadmap and doc sweep (on `main` after the 2.11.0 tag)

**Roadmap re-organised and a repo-wide doc sweep.** No code change: `src/queue.cyr`
re-points one comment, so each bundle moves by three comment lines; sidecars unchanged.
All four suites pass (203 · 668 · 557 · 71).

#### Roadmap

- Re-checked every open item against the 2.11.0 tree and, for upstream items, the latest
  **tagged** cyrius (6.7.11) and sigil (3.13.12), then scheduled them by release target:
  **2.12.0** (rate-limiter force-evict for agnosai's key cap; metrics hook arguments — both
  shipped above), **2.12.x** (aarch64 run lane, agnos-portable suites, pin move past 6.7.9, retiring
  `_majra_map_compact`), **later MINORs** (PostgreSQL SCRAM + `SSLRequest`, WebSocket
  pub/sub bridge, QUIC, shared-memory IPC) and **3.0.0** (the bare `ERR_*` aliases, the
  metrics globals).
- *Waiting on upstream* is empty: sigil's over-budget `var buf[262144]` — the STATIC-storage
  warning every signed / admin / backends build prints — is gone from sigil 3.13.12,
  folded from cyrius 6.7.10, and clears with the pin move.
- **New item, found by the sweep:** `src/metrics.cyr` still passes the third / fourth
  argument of four hooks through the unsynchronised globals `_metrics_arg3` /
  `_metrics_arg4` — a LOW finding from the 2026-08-22 pass-2 audit that was never fixed
  or scheduled. Scheduled for 2.12.0 with the globals' removal at 3.0.0, and fixed in this
  release — see Changed above.

#### Docs

- `README.md`, `docs/architecture/overview.md`: line counts and module notes re-measured
  at 2.11.0; the sidecar description matches the computed sidecars (only `signed` names
  sigil); the overview's postgres "connect-path globals" paragraph described code removed
  at 2.8.1; its two latencies now quote the 2.11.0 bench row.
- `SECURITY.md`: the attack-surface rows re-checked against the code (atomics, admin
  arena, dollar-quoting, per-connection IPC keys, nonce and volume limits); a
  "WebSocket bridge" row described a loop majra does not ship.
- `CONTRIBUTING.md`: named two helpers that no longer exist; `cyrius audit` does not run
  `deny`; the local-clobbering note is re-tensed (not seen on cyrius 6.x).
- `docs/development/state.md`: the in-flight table keeps open items only, each pointing at
  its roadmap target; per-release footprint and lockfile history condensed into the
  CHANGELOG pointer it duplicated.
- `threat-model.md` gains the 2026-10-15 audit row; `dependency-watch.md`, `semver.md`,
  `cyrius-quirks.md` §3, `testing.md`, `tests/soak/README.md` and `doc-health.md`
  re-anchored. The soak README's two "known limitations" were both resolved (job keys on
  a freelist since 2.8.1; the Str-key hash collision fixed upstream).

#### Tests

- `tests/test.sh` builds with `--no-deps`, runs the patra-queue suite it had skipped, and
  fails if any of the four suites fails (it ignored the backends result).

## [2.11.0] - 2026-10-15

**Release functions for every block the API still handed out unpaired** — the 2.11.0 roadmap
item the 2.10.1 P(-1) pass filed. Additive only: five new public functions, no signature or wire
change, and existing code compiles unchanged. **1,499 assertions** (core 203 · expanded 668 ·
backends 557 · patra-queue 71), natively and cross-built under `qemu-aarch64`; the expanded suite
looped 50× natively and 25× under qemu clean. Benchmarks vs 2.10.1 (interleaved, 9 trials): every
median within ±3 % — the bench calls none of the changed list paths.

### Added

| Release | for what |
|---|---|
| `majra_list_free(v)` | a list from `hb_list_by_status`, `chb_list_by_status`, `hb_online`, `chb_online` or `storage_list_defs` — the list, not its elements (node ids / definitions stay majra's) |
| `barrier_result_free(r)` | the result of `barrier_arrive` / `barrier_force` / `cbarrier_arrive` / `cbarrier_force` |
| `relay_stats_free(s)` | a `relay_stats` block |
| `fleet_stats_free(s)` | a `fleet_stats` block |
| `chb_fleet_stats_free(s)` | a `chb_fleet_stats` block (the same class; the audit's list missed it) |

### Changed

- **The five list calls return freelist vecs.** They were built on the bump allocator, which
  never frees, so a caller polling `chb_online` leaked a vec per call with no way to stop it.
  Contents and order are unchanged; `storage_list_defs` walks the slots itself instead of
  `map_values`, in the same order. ⚠ Do not grow a returned list with `vec_push` before
  releasing it — that moves its storage onto the bump heap; copy it to append.
- The four stats / result blocks were already freelist blocks (`fl_free` worked, undocumented);
  the new functions are what to call, and each constructor's comment names its pair. The admin
  handler and the heartbeat fuzz harness use them.
- Tested by `test_release_functions`: after a warm round, 200 rounds of every list call and every
  stats / result call with its release take no bump memory and carve no freelist memory. Both
  mutants fail it — no-op releases (freelist growth) and the 2.10.1 bump lists (408,000 bytes).

## [2.10.1] - 2026-10-15

**P(-1) hardening pass** after two toolchain language bumps in a row (cyrius 6.6.9 → 6.6.20 →
6.7.9). 12 findings — 1 high, 5 medium, 6 low — of which nine are fixed in code, two are comment
fixes, and one (new release functions) is queued for 2.11.0. Full report:
[`docs/audit/2026-10-15-audit.md`](docs/audit/2026-10-15-audit.md). No wire or public-API change;
three structs grew by appended fields. **1,495 assertions** (core 203 · expanded 664 · backends
557 · patra-queue 71), natively and cross-built under `qemu-aarch64`; every code fix but two has a
regression test that fails on the 2.10.0 source. Benchmarks (interleaved A/B vs 2.10.0, 15 trials):
within noise except `barrier_cycle` **+13.6 %** — the barrier fix's freelist vectors and owned name,
flagged and accepted (the bench never completes a barrier, so it pays the allocation and never
the release) — and `relay_send` +2 % (the atomic refcount).

### Fixed

- **High — the RelayMessage refcount raced across threads** (`src/relay.cyr`, since 2.9.0).
  Subscribers release on their own threads and the sender after unlocking, but retain / release
  were a plain load and store, and the fan-out retained only *after* `chan_try_send` had
  published the pointer. Lost decrements leaked; a consumer releasing in that window freed the
  message while the fan-out still offered it to the next subscriber. Now `atomic_fetch_add`,
  retain-before-send with an undo, and an over-release is refused instead of freeing twice.
- **`sliding_window_check` failed OPEN for windows past 2^62 ns** — `window_ns * 2` wrapped
  negative and every check reset the window, so an "N ever" limiter (`INT64_MAX`) admitted
  everything. Clamped, as `sliding_window_evict_stale` already was; the weight divides first
  for huge windows.
- **`signed_envelope_new` shipped an all-zero signature** when sigil refused to sign (an sk
  whose public half does not derive from its seed passes majra's `pk == sk[32..64]` check).
  It returns 0 now.
- **`workflow_execute` leaked ~2.9 KB per run** — its context and map, the tier vecs and
  in-degree map (bump), and every StepResult majra builds; the context is never returned, so no
  caller could free them. All torn down on every exit now; executor-returned results stay the
  executor's. `workflow_context_free` frees the context's map too. ⚠ An executor must not keep
  the `ctx` pointer past the run — it is freed when `workflow_execute` returns.
- **Barrier sets keyed their maps on the caller's name pointer** (both kinds), and
  `barrier_complete` leaked each state. The set owns its names now; single-threaded states are
  released on complete / re-create (concurrent ones stay allocated for parked waiters, as
  before). Participant names are still the caller's.
- **Every admin request leaked bump memory** — sandhi's default-allocator helpers and the JSON
  builder, on every route including 400 / 404, on an unauthenticated endpoint. Each admin handle
  now carries a per-request arena (reset after each request) and a mutex; the handle grew 32 → 48
  bytes, appended.
- **`conn_pool_with_circuit_breaker` keyed on the caller's endpoint pointer** and leaked a
  breaker per re-registration. The pool owns the key; re-registering reconfigures and resets the
  breaker in place.
- **RESP integer fields are strict** — `_resp_int` skipped non-digits and never caught overflow,
  so a wrapped length or count read as nil without poisoning and desynced the stream (the 2026
  `redis-parser` multi-bulk-length class). Malformed, overflowing, or negative-other-than-`-1`
  fields poison the connection; a failed array frees its own storage.
- **PostgreSQL**: `_pg_parse_row`'s allocation-failure path freed the cells but not the row, and
  `pg_init_workflow_tables` dropped two collected rows vecs.
- **Comments**: `pubsub_publish`'s unlocked pattern walk now states the invariant it depends on
  since cyrius 6.6.20 (pubsub never deletes a map key, so no in-place rebuild can move an entry
  under it); `workflow_context_free` no longer claims a roadmap item that did not exist.

### Changed

- `src/counter.cyr` gains `_majra_map_new` / `_majra_map_set` / `_majra_map_free`, freelist-backed
  cstr maps that free the slot array a rehash supersedes (internal).
- `bench-history.csv` gains the two `mq_*` columns (added to the bench at 2.8.2) and rows for
  2.10.0 and 2.10.1. It is a tracked file; `state.md` and `doc-health.md` had called it gitignored.

## [2.10.0] - 2026-10-15

Toolchain minor — **cyrius 6.6.20 → 6.7.9**, the 6.7 language line (traits, generics, `const`,
`bool`, if-expressions, `loop` / `do`, tuples, default and named arguments, checked `dyn`, an
opt-in bounds-checked mode), and with it the stdlib snapshot (sigil 3.13.10 → 3.13.11, patra
1.15.2 → 1.16.0, sandhi 1.10.8 → 1.10.9, sakshi 2.5.7 → 2.5.8, bayan 1.5.12 → 1.5.13). No public API
change and no `src/` code change — one comment in `src/admin.cyr`. **1,468 assertions** pass
(core 203 · expanded 647 · backends 547 · patra-queue 71) on the first build under the new pin,
natively and cross-built under `qemu-aarch64` (644 expanded there — the x86-only test); three fuzz
harnesses, four soaks and both examples are clean on both arches; the expanded suite looped 100×
natively and 50× under qemu with no failure. Benchmarks, interleaved A/B against a 6.6.20 build of the
same tree (2 × 15 trials): within ±2 % except the three `pattern_*` matchers, slower in both
batches — 3–4 % by minimum (+8.5 % worst median) on the quieter one, 5–12 % by minimum on a
noisier one. Below the 10 % line on the clean batch; recorded, not chased. `build/majra` 249,224 → 248,728 B.

### Changed

- **Pin 6.6.20 → 6.7.9.** Snapshot holds at 113 files; 67 changed, every first-party fold among
  them. `cyrius.lock` is 113 sorted hashes plus a `cyrius\t6.7.9` trailer; `--verify` 113/0, and
  6.7.6's `cyrius deps --locked` agrees.
- **`dist/`** — all four bundles and sidecars regenerate identically apart from the version stamp
  and `src/admin.cyr`'s comment: sidecars stay core 14 · signed 16 · admin 2 · backends 3. Each
  bundle builds clean-room against only its sidecar's leaves with 0 undefined for x86_64, aarch64
  and agnos, and runs natively and under qemu.

### Verified (no change needed)

The 6.7 line changes what some existing code *means*, not only what compiles, so each item cyrius's
`ecosystem-migration.md` § 6.7.x lists was checked against every majra source (`src/`, `tests/`,
`fuzz/`, `benches/`, `examples/`, the soaks):

- **`!` is a real operator since 6.7.3** — before it the lexer silently DROPPED a lone `!`, so
  `if (!ok)` meant `if (ok)`. majra has no lone `!` in code (every hit is inside a string).
- **New reserved words** — `trait` (6.7.0), `const` (6.7.2), `true` / `false` (6.7.3), `do`
  (6.7.5), `dyn` (6.7.8): none is a majra identifier.
- **Unary `-` / `~` on a constant before a literal operator** now binds as written (6.7.9; `-K + 10`
  was computed as `K + 10`): majra spells no such expression and no `~` at all.
- **Typed-pointer, `self`, struct-copy, tuple and generic rules** (6.7.0–6.7.9) reach only typed
  `*T` / `impl` / generic code; majra's structs are untyped `i64` offsets through `load64` /
  `store64`. Forward-call arity checks (6.7.7), the `for`-step and module-scope `}` refusals
  (6.7.9) and the `#bounds` directive (6.7.8) all pass — the tree builds with no new diagnostic.
- **New stdlib names** (`sys_ppoll`, `sock_set_nodelay`, `f64_parse_n`, 6.7.9) collide with no
  majra definition.
- **patra 1.16.0** refuses five silent wrong answers (LIMIT 0, SUM / MIN / MAX on a non-INT column,
  identifiers over 31 bytes, ORDER BY an unknown or TEXT / BYTES column). `src/patra_queue.cyr`'s
  queries — `MAX(id)`, `ORDER BY priority ASC, id ASC LIMIT 1`, all INT columns — meet none.
- **aarch64 `ESYSXLAT`**: re-derived at 6.7.9 — 82 rows, the same set as 6.6.20; majra's six spelled
  numbers are routed.
- **`distlib`'s listing-order dependence (the 2.9.3 CI failure) is fixed upstream in 6.7.7** — the
  snapshot index is sorted. Re-checked under alphabetical and reverse listings: identical output.
  `src/admin.cyr` keeps its `include "lib/sandhi.cyr"`: without it the now-deterministic rule
  credits `HTTP_OK` / `HTTP_NOT_FOUND` to `lib/http.cyr` and the admin sidecar grows to 16 leaves
  including `http`. Its comment says so now.
- `cyrius fmt --check`, `cyrius vet`, `cyrius deny src/main.cyr` (28 deps, 0 violations) clean;
  `cyrius lint` 0 warnings on 38 files — it notes the bare `ERR_*` aliases, deprecated until 3.0.0.

### Known issues

- sigil's over-budget `var buf[262144]` warning still prints (`lib/sigil.cyr:28103`).
- `cyrius distlib` still warns six names undefined for x86_64-windows only; Windows is not a majra
  target.
- `tests/test_backends.tcyr` and `tests/test_patra_queue.tcyr` still do not build for agnos (Linux
  arities, `SYS_SOCKETPAIR`) — the roadmap item, unchanged.

## [2.9.3] - 2026-10-15

Toolchain patch — **cyrius 6.6.9 → 6.6.20**, and with it the stdlib snapshot majra consumes
(sigil 3.13.3 → 3.13.10, patra 1.15.0 → 1.15.2, sandhi 1.10.1 → 1.10.8, sakshi 2.5.5 → 2.5.7,
bayan 1.5.7 → 1.5.12). No `src/` behaviour change: comment blocks the new hashmap made untrue, and
one `include` in `src/admin.cyr` that makes `distlib`'s output the same on every host.
**1,468 assertions** pass (core 203 · expanded 647 · backends 547 · patra-queue 71), natively and
cross-built under `qemu-aarch64` (644 expanded there — the x86-only test); three fuzz harnesses,
four soaks and both examples are clean on both arches. Benchmarks, interleaved A/B against a
6.6.9 build of the same tree (7 + 15 trials, on a box at load 9–14): `direct_channel_send`
**−81 % / −83 %** and `pubsub_1sub_publish` **−69 % / −68 %** (median; −84 % / −68 % by
minimum) — 6.6.16's channel no longer makes a syscall on an uncontended send or receive. The
rest sit within the load's noise; the largest median regression, `mq_enqueue_4producers` (+17 %
then +8 %), is +1.5 % by minimum. `build/majra` 219,952 → 249,224 B (+13 %, compiler growth).

### Changed

- **Pin 6.6.9 → 6.6.20.** Snapshot 111 → 113 files (`poison.cyr` and `tls_hostid.cyr` are new,
  neither reached by majra's code; 85 others changed, every first-party fold among them).
  `cyrius.lock` is 113 sorted hashes plus a `cyrius\t6.6.20` trailer; `--verify` 113/0.
- **The `.deps` sidecars are now computed, and they shrank** (cyrius 6.6.18 makes the
  compile-verify the only source of a sidecar, and a sidecar names only the leaves nothing else in
  the unit includes). Core 27 → 14 leaves, signed 17 → 16, admin 20 → 2 (`sandhi`, `syscalls`),
  backends 20 → 3 (`sandhi`, `patra`, `syscalls`). The core sidecar no longer mirrors
  `[deps].stdlib`, so it stops naming `sigil`, `patra`, `tls`, `assert`, `bench` and the rest the
  core engine never calls, and gains `result`, `sync` and `atomic`, which majra's code calls
  directly. The folds include their own leaves, so signed drops `sys`, `random`, `keccak`,
  `bayan` and `thread_local` (sigil brings them), and admin / backends shrink to `sandhi` (which
  brings `net`, `tls`, `sigil`, `str`, `hashmap`, …) plus what nothing else includes. ⚠ A consumer that compiled its *own* code against a leaf
  only majra's old sidecar provisioned must now declare it in its own `[deps].stdlib` (cyrius
  `docs/development/ecosystem-migration-6.6.18.md`).
- **Every bundle opens with a compile-verified `# Requires` block** (6.6.18): one
  `include "lib/<leaf>.cyr"` per sidecar leaf, so a bundle is raw-includable — a consumer
  hand-including it under `--no-deps` no longer has to add `lib/chrono.cyr` / `lib/sys.cyr` itself.
  Include-once is keyed on the literal path, so a `cyrius deps` consumer sees no change. A
  clean-room build of each bundle against only its sidecar's leaves has 0 undefined functions for
  x86_64, aarch64 (each probe also runs under qemu) and agnos.

### Fixed

- **CI's dist-freshness gate failed: `distlib` derived different admin / backends sidecars on
  CI than locally** (an extra `http` leaf). Same toolchain (the 6.6.20 release tarball is
  byte-identical to the local install), same tree; the difference is the order the host lists
  the stdlib snapshot directory. 6.6.20's sidecar verify walks its snapshot index in directory
  order, and `src/admin.cyr`'s `HTTP_OK` / `HTTP_NOT_FOUND` are declared by both `lib/sandhi.cyr`
  and `lib/http.cyr`: when the first round reaches them before any sandhi-only name, it credits
  them to `http` (reproduced locally by copying the snapshot in alphabetical vs reverse order —
  16 leaves vs 15). `src/admin.cyr` now includes `lib/sandhi.cyr` itself, which seeds the verify
  with sandhi, so those names resolve before any attribution runs. All four profiles now come out
  byte-identical under three listing orders; a no-op for every `--no-deps` entry point (each
  already includes sandhi first; `test_backends` builds byte-identical). The ordering is an
  upstream defect — the snapshot index wants sorting — noted under Known issues.
- **Four expanded-suite failures under 6.6.20, all in tests that assumed a stdlib defect.**
  6.6.20's `lib/hashmap.cyr` counts `map_delete`'s tombstones and rebuilds on a new-key insert,
  so delete+insert churn no longer starves a map of empty slots — and
  `test_ratelimit_churn_reclaims_tombstones` used churn to reach the starved state it then
  asked `ratelimit_evict_stale` to repair. It now builds that state by hand (`_t8_starve`:
  uncounted tombstones, the shape relay's drops leave). Its heartbeat twin still passed, but
  vacuously — deleting `_majra_map_compact` from `src/heartbeat.cyr` no longer failed it — so
  it is starved by hand too, with a precondition assert. Mutation-checked: removing the
  compaction at the ratelimit, heartbeat or relay sites each fails the suite.
- **`test_cbarrier_release_wakes_over_1000` flaked on a loaded box — pre-existing.** It slept a
  fixed 500 ms before the release, assuming all 1010 waiters had arrived; at load 10–38 some had
  not, the barrier could not release, and the 2 s wait saw 0. Measured with the old test: 2/100
  failures under 6.6.20 and 1/100 under 6.6.9, interleaved on the same box. It now waits for
  every arrival (bounded at 30 s, asserted), and the completion wait is 30 s, left early once
  all are done. 100/100 afterwards; still fails a wake-only-1000 mutant.
- **The rate limiter's fail-open regression test had a 1 ms window — pre-existing.** At 1000
  tokens/s, "the limiter closes again immediately" required the very next check to refuse, so a
  preemption of more than 1 ms between two checks refilled a token: 1 failure in 100
  `qemu-aarch64` runs at load ~23 (a deliberate 2 ms gap fails it every time). It now asks for one
  refusal among five back-to-back checks — a fail-open limiter allows every call — and a mutant
  that re-opens the 2.6.10 bypass still fails it. Same assertion count.
- **Five new compiler warnings in `tests/test_backends.tcyr`** (6.6.20 warns when a Str's data
  pointer reaches `streq` / `strlen`). Those asserts deliberately check that the RESP reader and
  the PG builder NUL-terminate their output; `_tb_cstr_is` now says that — contents equal *and*
  a 0 byte at `str_len` — and the warnings are gone.
- **Comments the new hashmap made untrue**: `src/counter.cyr` (`map_evict`,
  `_majra_map_compact`), `src/ratelimit.cyr` and `src/relay.cyr` said the stdlib never reclaims
  tombstones and that `_relay_dedup_drop_slot` does "exactly what `map_delete` does". Corrected:
  `map_delete` now also counts the tombstone, in a word private to the stdlib, so relay's
  hand-written tombstones go uncounted and `_majra_map_compact` stays the thing that reclaims
  them.

### Verified (no change needed)

- **The hashmap change itself.** A new-key `map_set` can now move entries (an in-place
  rebuild). No majra slot walk inserts into the map it walks, and relay's dedup insert happens
  before its eviction scan, so no slot pointer outlives a `map_set`. `_majra_map_compact` stays
  at all six call sites: under 6.6.20 it never fires for the ratelimit / heartbeat maps, but a bundle
  compiles against the *consumer's* stdlib — the roadmap carries the trigger for retiring it.
- **Channels** (6.6.16): the Linux channel is now an eventcount — the old one woke ONE thread on a
  shared futex word, which could be a waiter of the wrong kind, so several producers and consumers
  could deadlock, and a receiver could sleep through `chan_close`. majra's relay and pubsub fan-out
  use `chan_try_send` and per-subscriber channels; nothing majra-side changes, and consumers that
  park several receivers on one subscriber channel inherit the fix.
- **SIGPIPE** (CYRIUS-2026-0025, 6.6.16 — `sock_send*` no longer `write(2)`s): majra's own
  writers already send with `MSG_NOSIGNAL`; the admin endpoint's sandhi writes are now covered
  upstream too.
- **aarch64 `ESYSXLAT`**, re-derived per tag with the gate's own pipeline: 60 rows at 6.6.6, 68 at
  6.6.9 (eight x86_64 rows 2.9.2 did not record: 125, 126, 155, 161, 259, 272, 310, 311), 82 at
  6.6.20 (only cyrius-private aliases added). 6.6.18 folds a literal number's chain at compile
  time and routes a variable through a shared stub — same translation. majra's six spelled
  numbers are rows at every tag; CI's literal gate and the aarch64 cross-build gate are clean.
- **`duplicate fn 'uname_release'` is gone** — sigil 3.13.x takes it from `lib/sys.cyr` (already
  true at 6.6.9; 2.9.2 did not record it).
- `cyrius lint` 0 warnings on all 37 files (the `src/main.cyr` false positive is gone);
  `cyrius fmt --check`, `cyrius vet`, `cyrius deny src/main.cyr` (28 deps, 0 violations) clean.

### Known issues

- sigil's over-budget `var buf[262144]` warning still prints (`lib/sigil.cyr:28046`) on every
  unit that links sigil. Same static storage as before; upstream's to move.
- cyrius 6.6.20's `distlib` sidecar verify is **host-dependent** where two stdlib leaves declare
  the same name: it walks the snapshot index in directory-listing order. majra's case is fixed
  above; any profile that later references such a name outside an included leaf can flip again.
  Upstream's to fix (sort the index).
- `cyrius distlib` warns six names undefined for **x86_64-windows only** (`SYS_FUTEX`,
  `FUTEX_WAIT` / `_WAKE`, `sys_lstat`, `sys_fchmod`, `sys_accept4`). Windows is not a majra target.

## [2.9.2] - 2026-09-28

Toolchain patch — **cyrius 6.6.6 → 6.6.9**, from cyrius 6.6.10 bite 14. No `src/` change.
**1,466 assertions** pass (core 203 · expanded 645 · backends 547 · patra-queue 71); benchmarks
run; `cyrius fmt --check` clean; the four `dist/` bundles regenerate reproducibly. Three `.deps`
sidecars shrink under 6.6.9's distlib (admin drops `sys` / `random` / `fdlopen` / `dynlib` / `io`,
backends drops `sys` / `random` / `fdlopen` / `dynlib` / `net`, signed drops `sys` / `io` — modules
that now pull those themselves); a clean-room build of each bundle against ONLY its sidecar's leaves
compiles with zero undefined functions for all four.

### Verified (no change needed)

- **The WebSocket frame reader.** cyrius 6.6.10 fixes CVE-53 in its `lib/ws.cyr` `ws_recv_frame`
  (unchecked short reads of the extended length, mask and payload; a peer-chosen allocation
  length). majra's own `majra_ws_recv_frame` was checked for the same shapes and has none: every
  part goes through `_ws_read_full` (EINTR retried, EOF/error fails), a 64-bit length with any top
  32 bit set is rejected, the length is bounded by `WS_MAX_PAYLOAD`, and the allocation is checked —
  the 2.6.9 repair.

### Fixed

- **`tests/test.sh`'s benchmark step built `benches/bench_all.cyr`, which no longer exists** (it is
  `bench_all.bcyr`), so every run ended with `error: no such file` and `FAILED` — non-fatal, since
  the exit status sums only core + expanded, which is why it went unnoticed. It now runs
  `cyrius bench benches/bench_all.bcyr`.
- **`docs/development/cyrius-quirks.md` #6** now says the inverted `(call site may be unreachable)`
  suffix — printed for the REACHABLE case — is corrected in cyrius 6.6.10, and that the bare
  `warning: undefined function` prefix (what to grep for) is unchanged.

## [2.9.1] - 2026-09-21

Toolchain patch — **cyrius 6.6.4 → 6.6.6**, and with it the whole stdlib
snapshot majra consumes (majra declares zero git deps; the pin is the one knob).
No source change beyond four comment blocks the new pin made untrue. **1,466
assertions** pass (core 203 · expanded 645 · backends 547 · patra-queue 71),
natively and cross-built under `qemu-aarch64` (643 there — the documented
x86-only pair); three fuzz harnesses, four soaks and both examples are clean on
both arches; the expanded suite looped **100× native and 100× under qemu** with
zero failures and zero crashes, the other three suites 40× / 25×. `cyrius vet`
28 deps / 0 untrusted; `cyrius deny` 28 deps / 0 violations; `cyrius fmt
--check` clean across `src/`, `tests/`, `fuzz/`, `benches/`, `examples/`.
Benchmarks head-to-head against a 6.6.4 build of the same tree (five-trial
medians, quiet box): **no regression** — every target within noise or slightly
faster, the largest move `pattern_exact` −11.8 % (the `pattern_*` trio sits at
−9…−12 % with non-overlapping trial ranges; `matches_pattern` is a `load8` loop
over stdlib code that did not change, so this is the 6.6.5/6.6.6 emitter work,
recorded rather than claimed).

### Changed — cyrius pin 6.6.4 → 6.6.6

- **What moved in the snapshot: 110 → 111 files, 27 of them changed, none of
  them a first-party fold.** `lib/sigil.cyr` (3.12.18), `lib/patra.cyr`
  (1.14.3), `lib/sandhi.cyr` (1.9.17), `lib/sakshi.cyr` (2.5.2) and
  `lib/bayan.cyr` (1.5.6) are byte-identical to 6.6.4's and each is its repo's
  latest tag as of this bump — cyrius 6.6.5's own note says the nine folds
  "already sit at their latest tags", and the three it refolded (sankoch, mabda,
  ganita) are not in majra's graph. The 27 that changed are core stdlib —
  `alloc`, `vec`, `string`, `fmt`, `io`, `sys`, `sync`, `chrono`, `assert`,
  `bench`, `fnptr` and every syscall peer among them. The one new file is
  `alloc_cx.cyr`, the allocator peer for cyrius's cx bytecode target, which
  nothing in majra reaches (a bare `cyrius lib sync` now copies 53 files, was
  52). `cyrius.lock`: **111 sorted hashes + a `cyrius<TAB>6.6.6` trailer**,
  written by a plain `cyrius deps` after `lib sync --full` in one step;
  `--verify` 111 / 0. All four bundle bodies are byte-identical apart from the
  banner and the comment blocks below; all four `.deps` sidecars are unchanged.
- **What 6.6.5 / 6.6.6 fix that reaches majra** (from their CHANGELOGs, each
  checked against this tree): `switch` / `match` / `for … in` used to park
  their subject in a *global* slot, so eight threads through one `switch`
  shared a word — majra uses none of the three constructs, so nothing here was
  exposed; a `var` declared in a top-level `{ }` block used to leak out of it
  and could overwrite an outer global of the same name — majra has no
  top-level blocks; a declaration-zone redeclaration that changes a global's
  type or size is now a compile error — `_IPC_SYS_SENDTO` is declared twice in
  `src/ipc.cyr`, but under mutually exclusive `#ifdef CYRIUS_ARCH_*` arms, so
  only one ever compiles and the rule does not fire (measured: the build's
  diagnostic set is unchanged); the pair-return shape (`ret2` / `rethi`, used
  across `src/queue.cyr`, both network backends and `src/admin.cyr`) is now a
  compile error when a branch returns a single value — every majra path returns
  a pair on all branches, so the four suites build exactly as before; on
  Windows `O_APPEND` did not append and `O_TRUNC` did not truncate — majra's
  IPC declines on PE by design and spells neither flag; `lib/string.cyr` and
  `lib/fmt.cyr` are self-sufficient now (they include what they call), which
  changes nothing for entry points that already include `alloc` first.
- **The aarch64 `ESYSXLAT` routed set grew 44 → 60 rows** (decoded at each tag
  with the same awk pipeline cyrius's `raw_syscall_literals_routed` gate uses;
  58 at 6.6.5). Among the sixteen new sources are the two numbers 2.7.3's
  story turns on: **`nanosleep` 35→101** (the raw literal that ran as
  `unlinkat` and never slept — 2.7.3 already removed it, so nothing changes)
  and **`sendto` 44→206**. majra spells sendto per arch at four sites
  (`_IPC_SYS_SENDTO` in `src/ipc.cyr` and the `_*_sendto_nr()` helpers in
  `src/ws.cyr`, `src/redis_backend.cyr`, `src/postgres_backend.cyr`), and each
  carried a comment saying it had to be that way because 44 was not a row.
  That was true through 6.6.4 and is false since 6.6.5; the **code is
  unchanged and correct under both toolchains** — the aarch64 arm emits native
  206, which is no row's source number, so nothing re-translates it — and it
  stays per-arch because a consumer builds the bundle under *its* pin, not
  majra's. The four comments now say so. CI's raw-literal gate: no literals,
  no stray `SYS_` declarations. Also newly routed: 33 dup2, 45–47 recvfrom /
  sendmsg / recvmsg, 76/77 truncate / ftruncate, 83/84 mkdir / rmdir, 87
  unlink, 89 readlink, 263 unlinkat, 319 memfd_create (6.6.5), 137/138 statfs
  / fstatfs (6.6.6) — none spelled anywhere in majra.
- **A blocker closed upstream.** The agnos build of the `backends` profile had
  one thing left at 2.7.3: `undefined function '_agnos_getenv'` (`lib/io.cyr`'s
  agnos `getenv` reached `lib/args_agnos.cyr`, which no sidecar names — a
  trapping `ud2` if reached), and an open question of whether majra should
  declare the module or io.cyr should include it. 6.6.6 made `lib/io.cyr`
  self-sufficient — it includes `lib/args_agnos.cyr` itself — and a clean-room
  probe of every profile (sidecar leaves in order, then the bundle, then
  `envelope_new` + `pubsub_new` + `_majra_sleep_ns`) builds with **zero**
  undefined functions on x86_64, and the core and backends probes do the same
  under `--agnos`. The roadmap's "Waiting on upstream" section is empty; the
  majra-side half (the backends and patra-queue *suites* still use Linux
  arities and socket names the agnos peer lacks — re-measured, they fail at
  those sites while core and expanded build `OK`) moves to the 2.9 line as a
  PATCH-shaped item with its trigger written down.
- **Build footprint moved with the compiler, not the source**: `build/majra`
  215,536 → 219,792 B, `test_core` 294,488 → 298,744, `test_backends`
  2,222,128 → 2,234,576, `test_patra_queue` 394,400 → 402,744, `bench_all`
  233,888 → 242,696 (cyrius 6.6.6's own note attributes its growth to new
  refusals, the checked write path and the PE flag decoder). Bundle line
  counts +6 / +6 / +6 / +15 — the re-tensed comments only.

### Known issues (carried, re-checked at 6.6.6)

- `duplicate fn 'uname_release'` — `lib/sigil.cyr:746` vs `lib/sys.cyr:203`,
  upstream (sigil), harmless, unchanged: sigil 3.12.18 is byte-identical to the
  6.6.4 fold. Still warns on every unit that links both (`test_backends`,
  `cyrius audit`, every sidecar-provisioned consumer of the three named
  profiles).
- **New warning line, same behaviour** — `lib/sigil.cyr:25118:12: array local
  over the per-fn frame budget gets STATIC storage: one buffer shared by all
  calls and all threads`. sigil's crypto-bank init declares `var buf[262144]`,
  which has always fallen back to static storage; 6.6.5 promoted the compiler's
  `note:` for that fallback to a `warning:` and stopped registering the static
  under a program-wide global name (so it can no longer collide with a
  consumer's own `buf`). Same storage, same code, one more line on the same
  units as the duplicate above. Upstream (sigil); tracked in
  [`docs/development/dependency-watch.md`](docs/development/dependency-watch.md).
- Pre-existing, unchanged, out of this patch's scope: `cyrius lint
  src/main.cyr` reports one "untracked deferral" — the regex matches the test
  string `"XXXX-XXXXX"` at `src/main.cyr:302` (a buffer-overwrite pattern in the
  heartbeat owned-key test), not a deferral; identical under 6.6.4. And
  `tests/test_live.tcyr` (CI-only) exits with SIGSEGV rather than a verdict
  when no Redis is listening — also identical under 6.6.4, and CI provisions
  Redis + PostgreSQL before running it.

### Docs

- `docs/development/roadmap.md` — its "Moving the cyrius pin to 6.6.6"
  section shipped and was deleted (the roadmap is forward-facing; its measured
  claims — pair returns, the `#ifdef`-split `_IPC_SYS_SENDTO`, no PE flags —
  are re-checked and recorded above), and the agnos item left "Waiting on
  upstream" (now empty, with a note saying why) for the 2.9 line. `state.md`
  rebuilt from measurement
  (111-file snapshot, 111-hash lock with the `6.6.6` trailer, bundle and
  sidecar rows re-measured — the signed / backends sidecar counts had read 19 /
  23 since 2.8.1 while the files hold 20 / 25). `dependency-watch.md` answers
  the question its own `ESYSXLAT` bullet asked ("check whether the row count
  moved"), banks 6.6.6's `cyrius deps --lock` refusal of unhashable files, and
  gains the frame-budget warning as a second watched-upstream sigil item.
  `cyrius-quirks.md` §9 re-derived (60 rows; 35 and 44 re-tensed), §2
  restated — the fixup table is an *initial* capacity of 1,048,576, growable
  since 6.2.0, not a cap — §7 re-measured (53 / 111). `testing.md`'s suite
  table had drifted through 2.8.x–2.9.0 (still 637); re-anchored to 1,466 CI
  + 36 live and 19 bench targets. `README.md`, `threat-model.md` re-anchored.

## [2.9.0] - 2026-09-15

The six items the 2.8.1 P(-1) sweep confirmed but could not take in a PATCH.
**1,466 assertions** pass (core 203, expanded 645, backends 547, patra-queue
71), natively and cross-built under `qemu-aarch64`.

> ⛔ **TWO WIRE BREAKS. Both ends of a deployment upgrade together.** A 2.9.0
> encrypted-IPC peer cannot talk to a 2.8.x one, and 2.8.x envelope signatures
> do not verify on 2.9.0. Both are security fixes that have no compatible form;
> [`semver.md`](docs/development/semver.md) gains the exception that permits
> them in a MINOR, with the conditions that gate it. Migration:
> [`docs/guides/migration-2.9.0.md`](docs/guides/migration-2.9.0.md).

### Security — encrypted IPC replay across connections (wire break)

Every connection under one PSK derived the same key, so a frame captured on one
replayed into any later one. 2.8.1's per-handle nonce salt stopped the keystream
reuse; the replay needed a handshake.

- Each handle writes a **32-byte hello** at construction (`MJEIPCv1`, role,
  16-byte CSPRNG salt) and reads the peer's before its first frame. The AES key
  is `HKDF(PSK, initiator_salt || responder_salt, "majra-eipc-session-v1")`,
  so it is unique per connection and a captured frame authenticates nowhere
  else. Pinned by a test that replays a real captured frame into a second
  connection under the same PSK and requires it to fail.
- `encrypted_ipc_new` keeps its signature. Construction still does no blocking
  I/O — the hello write is 32 bytes and the peer hello is read on first use —
  so both ends of a socketpair can still be built in one thread.
- **A role clash is caught at the handshake**, before any frame is encrypted,
  and reports the new `MAJRA_ERR_IPC_ROLE` (104) rather than a generic
  `MAJRA_ERR_IPC`.
- `encrypted_ipc_rekey` installs the new PSK and **re-derives over the salts
  already exchanged** — no second handshake, so a reader parked in `recv` is
  never disturbed. It compares the new key against the PSK, not the derived
  session key.

### Security — signed envelopes (wire break + a fail-closed return)

- **Domain separation.** The signing input now begins with the 24 bytes
  `majra/signed-envelope/v1`, so an envelope signature cannot be confused with
  another Ed25519 message under the same key. Canonical length grows by 24, and
  the golden byte vectors move with it.
- **`signed_envelope_verify(se, 0)` returns 4 (`SIGNED_ENV_SELF_CONSISTENT`),
  not 0.** Unanchored, a 0 return had been indistinguishable from an anchored
  pass, so `if (verify(se, 0) == 0)` trusted an envelope an attacker could
  re-sign under their own key. The new code is non-zero on purpose: unchanged
  callers now **fail closed**.
- New `signed_envelope_verify_anchored(se, pk)` — a 0 key is a pk mismatch (2),
  never a pass, so the unanchored mode cannot be reached by accident.

### Security — WebSocket Origin policy

`_ws_accept_upgrade` discarded the request, so no consumer could refuse a
cross-site handshake (the CSWSH class). `ws_set_origin_check(fn)` installs a
policy called with the Origin value (0 when the header is absent) **before** the
101; refusing answers `403 Forbidden` and leaks no accept key.
`ws_origin_check()` reads it back. The default is unchanged: with no policy
installed, every Origin upgrades exactly as through 2.8.2.

### Added — results you can release

Values majra returned came off the bump allocator, which never reclaims, so a
long-lived client grew without bound. They are freelist-backed now:

- `pg_rows_free(rows)` — the `pg_query` / `pg_exec` rows and every cell.
- `redis_array_free(arr)` for array replies of strings, and
  `redis_array_free_shallow(arr)` for arrays of integers or nested arrays,
  whose elements are values rather than pointers.
- `hb_transitions_free(tr)` — the status-sweep transitions and their pairs. The
  id pointers inside belong to the caller and are untouched.
- Internally these use `_majra_vec_new` / `_majra_vec_push` / `_majra_vec_free`
  in `src/counter.cyr`: the same `lib/vec.cyr` layout on the freelist, with a
  push that frees the buffer a grow abandons (`vec_push` leaks it).

### Added — relay unsubscribe and message ownership

- `relay_unsubscribe(r, ch)` takes a channel out of the fan-out;
  `relay_subscriber_count(r)` reports what is left. Until now the only exit was
  to close the channel and wait for the next fan-out to notice.
- A delivered `RelayMessage` is shared by every subscriber that accepted it and
  nothing could free one. It carries a **refcount** now (appended at offset 64;
  offsets 0-56 unchanged, struct 64 → 72 bytes): the fan-out takes one per
  delivery, `relay_msg_release` drops one, and the last release frees it.
  `relay_msg_retain` / `relay_msg_refcount` complete the set. A message no
  subscriber accepted is freed by the relay, as before.

### Notes

- No public symbol was removed or changed in arity. The additions are
  `MAJRA_ERR_IPC_ROLE`, `SIGNED_ENV_SELF_CONSISTENT`,
  `signed_envelope_verify_anchored`, `ws_set_origin_check`, `ws_origin_check`,
  `pg_rows_free`, `redis_array_free`, `redis_array_free_shallow`,
  `hb_transitions_free`, `relay_unsubscribe`, `relay_subscriber_count`,
  `relay_msg_retain`, `relay_msg_release`, `relay_msg_refcount`.
- Every fix carries a test that fails without it: the replay test passes a
  captured frame on a mutated build that skips HKDF, and the role, Origin,
  ownership and release paths are each pinned.

## [2.8.2] - 2026-09-15

The three PATCH-safe items the 2.8.1 sweep left for the next patch. **1,419
assertions** pass (core 203, expanded 626, backends 519, patra-queue 71). No
public symbol changed.

### Fixed

- **Heartbeat trackers keyed their node map on the caller's id pointer.**
  `map_set` stores keys by reference, so a caller that registered an id from a
  per-request or reused buffer left the map probing freed or rewritten bytes.
  The tracker now owns a copy of each key and frees it on deregister and on
  eviction.
  - Transition pairs and `hb_list_by_status` / `chb_list_by_status` still
    return the caller's own id pointer. That is exactly what they returned
    before, and a node evicted in the same sweep that reports it never hands
    out a freed key.
  - Re-registering an id refreshes the node in place, so a pointer from
    `hb_get` stays valid. The node state grew from 40 to 56 bytes by appending
    fields; offsets 0-32 and `chb_get`'s 40-byte copy are unchanged.
- **Relay dedup eviction left hashmap tombstones that were never reclaimed.**
  Under sender churn, a bounded table ran out of empty slots, and every new
  sender's lookup probed the whole map under the relay mutex. Both eviction
  paths now compact.
  - The compaction helper moved to `src/counter.cyr` as `_majra_map_compact`,
    shared by ratelimit, heartbeat and relay. Heartbeat's duplicate copy is
    gone.

### Changed — fuzz, bench, soak

- **The fuzz harnesses now check results.**
  - They read CI's iteration argument (`build/<harness> [iterations] [seed]`)
    and print their seed, and an oracle violation exits 1 with the seed and
    step.
  - `fuzz_queue` models the priority queue: highest tier first, FIFO within a
    tier, exact lengths.
  - `fuzz_pubsub` checks `matches_pattern` against the frozen 2.8.0 matcher,
    over random strings on `[a b / + #]` as well as a topic pool.
  - `fuzz_heartbeat` models membership. One phase checks that every id pointer
    a sweep or list returns is the one registered; the other registers from
    buffers that are overwritten and freed at once.
  - Each oracle was mutation-checked: a broken tier order, a broken `+`
    match, and borrowed heartbeat keys each fail within 100 steps.
- `benches/bench_all.bcyr` gains `mq_lifecycle` (enqueue, dequeue, complete,
  release) and `mq_enqueue_4producers`.
- `soak_queue` runs 100,000 rounds (500k operations, was 1,000) and releases
  completed jobs.

## [2.8.1] - 2026-09-15

The P(-1) hardening sweep, run against 2.8.0. It confirmed **130 findings: 3
critical, 17 high, 48 medium, 62 low**. 95 are fixed (17 of them in part), 27
were test coverage gaps and got tests, and 5 need an API or wire change, so they
are queued for 2.9.0. Full report:
[`docs/audit/2026-09-15-audit.md`](docs/audit/2026-09-15-audit.md).

**1,412 assertions** pass: core 199, expanded 623, backends 519, patra-queue 71.
All suites also pass cross-built under `qemu-aarch64`, where the expanded suite
reports 621 because one 47-second concurrency test runs on x86 only. The
three fuzz harnesses, four soaks and both examples are clean on both arches.
No public symbol was added or removed. **The wire format is unchanged**: a
2.8.0 ↔ 2.8.1 encrypted-IPC interop probe (separate processes, both roles, both
directions) passes all four pairings.

### Security

- **Encrypted IPC reused `(key, nonce)` across connections** *(critical)*. Every
  connection under one PSK restarted its nonce at `(role, 0)`, so a reconnect
  or a second client repeated the keystream. Each handle, and each rekey, now
  draws a CSPRNG salt into nonce bytes 1-7. Receivers never read those bytes,
  which is why the change is wire-compatible. `encrypted_ipc_new` returns 0 if
  no entropy is available.
  - ⚠ **Still open**: a frame captured on one connection can replay into a
    later connection. The fix needs a handshake, which is a wire change, so it
    is queued for 2.9.0.
  - A frame carrying the receiver's own role now kills the handle.
- **Admin endpoint: every route returned 404** *(critical)*. Routes were
  compared with `str_eq` (Str) against the cstr from `sandhi_server_path_only`,
  and a crafted path dereferenced request bytes. Routes are now matched with
  `streq`.
  - ⚠ **Behaviour change**: the handler answers **400** unless `Host` is absent,
    an IP literal, or `localhost` (optional port). This blocks DNS rebinding
    against a loopback bind. A reverse proxy must forward an IP-literal or
    `localhost` Host.
- **SIGPIPE killed the process** when a peer disconnected. The writes in
  `ipc_send_frame`, WebSocket frames and handshakes, and the Redis/PostgreSQL
  clients now use `MSG_NOSIGNAL`. A failed PostgreSQL connection is marked dead.
- **`ratelimit_check` read the clock before taking its mutex**, so under
  contention `elapsed_ns` went negative and drained buckets into a lasting
  deficit.
- **The limiters' eviction handed out fresh quota.** The token-bucket sweep
  evicted buckets that had not refilled, and the sliding-window sweep evicted
  keys that were being actively rejected.
- **Relay dedup keyed on the caller's borrowed `from` pointer**, so a reused
  buffer let replays through. Its eviction freed entries without checking
  `map_delete`, a use-after-free and double free. Keys are owned now.
- `signed_envelope_verify(se, 0)` is documented as proving only
  self-consistency. Pass `expected_pk` whenever the result gates an action.

### Fixed

- **Pubsub topic/pattern keys were borrowed**, and compaction could re-point a
  live topic at an unsubscribe caller's temporary buffer.
- **`patra_queue_new` called `patra_init()` on every open**, swapping patra's
  process-wide mutexes under concurrent users.
- patra_queue ids from two handles on one file collided. Completing or failing
  a job also completed its undelivered duplicate-id sibling; status updates now
  require `status = 1`.
- **Serial `workflow_execute` kept running tier-mates after a `POLICY_FAIL`
  step failed** (fail-fast had regressed at 2.7.0).
- `fleet_submit` could lose a job to a concurrent `fleet_deregister_node`, and
  rebalance/deregister freed the `QueueItem` handle already handed to the
  caller.
- `encrypted_ipc_close` / `_rekey` wedged behind a reader parked in `read(2)`.
- Memory:
  - Redis commands and PostgreSQL queries no longer bump-allocate per call;
    3,000 Redis commands now grow nothing.
  - Ratelimit maps compact their tombstones.
  - `chb_fleet_stats` and the list-by-status calls no longer leak a key vec per
    call, including per `GET /fleet`.
  - Re-registering a heartbeat node no longer abandons the old state.
- `ManagedQueue` job ids came from one global shared by every queue but guarded
  per queue, so duplicate keys lost jobs.
- `counter_inc` / `counter_add` are one atomic add instead of a mutex round
  trip. The struct layout is unchanged.
- The remaining findings are in the audit report's table.

### Changed — tests and CI

- **A failing test binary could exit 0.** Every entry point ended with
  `syscall(SYS_EXIT, r)`, which ends only the main thread. With detached threads
  still alive, the process reported another thread's status, and CI checks exit
  codes. All suites, fuzz harnesses, soaks, examples and the bench binary now
  end with `sys_exit_group(r)`.
- 108 new regression assertions from the sweep plus the patra-queue sibling
  check. Most fail when their fix is reverted.
- CI's syscall gate now matches any `*SYS_` var and allows exactly `src/ipc.cyr`'s
  routed rows (41/42/43/48/49/50) plus its per-arch sendto (44/206).
- Docs: threat-model rows for nonce salting, cross-connection replay, admin DNS
  rebinding, anchored envelope verification and parked pubsub publishers. The
  roadmap gains **2.9.0** (the API/wire deferrals) and **Next patch** (heartbeat
  key ownership, relay tombstones, fuzz oracles).

### Performance

5-trial medians against a 2.8.0 baseline taken on the same machine the same day. No benchmark regressed by more than 1 %. The largest wins come from the atomic counter, the slot-walk `chb_fleet_stats`, and the pattern matcher and dequeue fast paths.

| Benchmark | 2.8.0 | 2.8.1 | Δ |
|---|---|---|---|
| `envelope_new` | 2057 ns | 2062 ns | +0 % |
| `pq_enqueue` | 608 ns | 616 ns | +1 % |
| `pq_dequeue` | 32 ns | 13 ns | -59 % |
| `pattern_exact` | 113 ns | 63 ns | -44 % |
| `pattern_wildcard_+` | 109 ns | 67 ns | -39 % |
| `pattern_wildcard_#` | 68 ns | 28 ns | -59 % |
| `pattern_no_match` | 53 ns | 5 ns | -91 % |
| `pubsub_publish_nosub` | 197 ns | 99 ns | -50 % |
| `pubsub_1sub_publish` | 1108 ns | 1034 ns | -7 % |
| `direct_channel_send` | 409 ns | 410 ns | +0 % |
| `heartbeat_100nodes` | 1422 ns | 1440 ns | +1 % |
| `fleet_stats_100` | 10942 ns | 2229 ns | -80 % |
| `ratelimit_check` | 1699 ns | 1563 ns | -8 % |
| `relay_send` | 1533 ns | 1426 ns | -7 % |
| `barrier_cycle` | 2240 ns | 1703 ns | -24 % |
| `circuit_state` | 3 ns | 3 ns | timer floor |
| `counter_inc` | 48 ns | 4 ns | -92 % |

## [2.8.0] - 2026-09-15

Namespace minor: majra's error codes gain a `MAJRA_` prefix, and the two
WebSocket functions that collided with `lib/ws.cyr` are renamed. **638
assertions** pass (core 154 · expanded 304 · backends 152 · patra-queue 28),
natively and cross-built under `qemu-aarch64`, along with three fuzz harnesses,
four soaks and both examples. `cyrius fmt --check` and `cyrius lint` (0
warnings) are clean, `cyrius deny` reports 0 violations, and all four bundles
are regenerated. No behaviour changed.

### Changed — error codes are `MAJRA_ERR_*`; bare `ERR_*` is deprecated

`src/error.cyr` declared its 20 codes bare (`ERR_NONE` … `ERR_WORKFLOW_STORAGE`,
`ERR_IPC_FRAME_TOO_LARGE` … `ERR_IPC_JSON`). Enum constants share one flat
namespace across every library a consumer links, and under cyrius 6.6.4 `cyrius
lint` notes each bare name: `ERR_*` is reserved for the sakshi base logger. None
collided with anything in the snapshot.

- **New `MAJRA_ERR_*`** for all 20 codes, same values. Every in-tree use moved:
  `src/error.cyr` (`err_name`), `src/barrier.cyr`, `src/ipc.cyr`,
  `src/ipc_encrypted.cyr`, `src/main.cyr`, `tests/test_core.tcyr`.
- **The bare names stay** as same-value aliases in the same enums, so existing
  code compiles unchanged. A MINOR may add constants but not rename them
  ([`semver.md`](docs/development/semver.md)). They are removed at 3.0.0, or
  sooner for any single name that a stdlib module starts declaring.
  `semver.md` gains a **Deprecations** section recording this.
- `test_error` asserts that all 20 aliases still equal their replacements
  (core 153 → 154).
- ⚠ `cyrius lint` still notes the 20 aliases. The notes go away only when the
  aliases do.

### Changed — `ws_send_text` / `ws_recv_frame` → `majra_ws_send_text` / `majra_ws_recv_frame`

**Breaking for `dist/majra-backends.cyr` callers**, the only profile carrying
`src/ws.cyr`. It is taken under `semver.md`'s collision exception, and both
conditions were probed under 6.6.4:

| name | majra | `lib/ws.cyr` |
|---|---|---|
| `ws_send_text` | `(fd, data, len)` → 0 / -1 | `(ws, msg)` → bytes written |
| `ws_recv_frame` | `(fd)` → frame struct | `(ws, opcode_out, len_out)` → payload pointer |

- The old names were not merely order-fragile. A clean-room unit with the
  backends sidecar leaves, `lib/ws.cyr` and the **2.7.3** bundle **fails to
  build** under 6.6.4: `duplicate fn 'ws_send_text' disagrees about arity: this
  one takes 3, the one in lib/ws.cyr takes 2`, and the same for `ws_recv_frame`.
  The 2.8.0 bundle builds and runs in the same unit.
- **Migration**: rename the two call sites. Arguments and return values are
  unchanged. A missed site is a compile error (`expects 2 arguments, got 3`
  against `lib/ws.cyr`, or an undefined function without it), never a silent
  rebind. No aliases: keeping the old name *is* the collision.
- Updated in-tree: `tests/test_backends.tcyr`, the `src/ws.cyr` header comments,
  `README.md` and the `docs/architecture/overview.md` data-flow diagram. Both
  rows are in `semver.md`'s renames table.

### Removed — the hoosh `ratelimit_*` collision issue

`docs/development/issues/2026-06-23-ratelimit-fn-collision-namespace.md` asked
majra to rename `ratelimit_*` / `sliding_window_*` because hoosh defined its own
`ratelimit_new` / `ratelimit_check`. That collision was the consumer's to
resolve, and hoosh already has: its limiter has been `hoosh_ratelimit_new` /
`hoosh_ratelimit_check` since 2026-07-23. The issue is deleted, and majra's
limiter names stay as they are.

### Roadmap

The P(-1) hardening sweep, proposed for a 2.7.4, is now the 2.8.1 item.

## [2.7.3] - 2026-09-14

Toolchain patch — **cyrius 6.6.2 → 6.6.4** — plus an aarch64 filing in the
class 6.6.4 swept from its own stdlib, and a barrier defect the aarch64 run
surfaced that turns out to be arch-independent and as old as `src/barrier.cyr`.
**637 assertions** pass (core 153 · expanded 304 · backends 152 · patra-queue
28), three fuzz harnesses, four soak runs and both examples are clean, and —
new for this release — **every suite, fuzz harness, soak and example also passes
cross-built for aarch64 under `qemu-aarch64`** (the expanded suite looped 100×
there and 200× natively with zero crashes; the other three suites 25× each). Benchmarks are within noise of
a 6.6.2 head-to-head (five-trial medians; largest move `pattern_exact` −7 %,
`circuit_state` 3 ns → 2 ns is timer-floor quantisation).

### Fixed — raw x86_64 syscall numbers ran as DIFFERENT syscalls on aarch64-Linux

⛔ **P1 for any aarch64-Linux consumer; three independent failures in shipped
code.** Filed 2026-09-14 by daimon from a `cyrius build --aarch64` of the
vendored `dist/majra.cyr`
([`docs/development/issues/archived/2026-09-14-raw-x86-syscall-numbers-aarch64.md`](docs/development/issues/archived/2026-09-14-raw-x86-syscall-numbers-aarch64.md));
this is the class cyrius 6.6.4 swept from its own stdlib (its new
`raw_syscall_literals_routed` gate scans `lib/` + `cbt/` only, and its
consumer pin-sweep list does not name majra — nothing had cross-built majra
until daimon did). cyrius's aarch64 backend renumbers 38 x86_64 syscall
numbers at runtime (`ESYSXLAT`; 44 rows counting its six ≥1000 private
aliases) and passes every other number through **verbatim** — so a stray
x86_64 number is not an error, it is a different, valid syscall. Every claim in the filing was re-derived here
against the 6.6.4 emitter before anything was changed.

| site | was | on aarch64-Linux it issued | now |
|---|---|---|---|
| `src/ipc.cyr` `ipc_bind` | `syscall(91, fd, 0600)` — fchmod | **capset(2)** with `fd` as the header pointer → `-EFAULT` → **every `ipc_bind` failed** | `sys_fchmod(fd, 384)` |
| `src/envelope.cyr` `uuid_generate` | `syscall(318, …)` — getrandom | `-ENOSYS` × 8 attempts → **every envelope id was 0/0** (fail-closed, but total) | `sys_getrandom(…)` on every target; the agnos/non-agnos split is gone |
| `src/dag.cyr` retry backoff | `syscall(35, &ts, &rem)` — nanosleep | **unlinkat(2)** handed a stack address as `dirfd` → error at once, never `-EINTR` → **the backoff never slept**; a file-removal call with a pointer-derived path | `_majra_sleep_ns(attempt * 10 ms)` |

Confirmed before the fix by running majra's own core suite cross-built under
`qemu-aarch64` at 2.7.2: `envelope id_hi non-zero` and `evicted after cycle 2`
both failed. **Only the 318 line ever produced a build-time warning**, and only
because the name collided with the aarch64 peer's `SYS_GETRANDOM` (278) — as a
dep bundle prepended after the stdlib leaves, majra's 318 also overrode the
peer's for the consumer's whole translation unit. The same override hit the
**agnos** peer (`SYS_GETRANDOM` = 45 there): the `#ifdef CYRIUS_TARGET_AGNOS`
arm called `sys_getrandom`, which spells the enum name — so it issued 318,
the kernel fell through to -1, and 2.7.2's envelope ids were 0/0 on agnos too,
along with every other `sys_getrandom` caller in a unit that included the
bundle. The other two sites were silent on every toolchain.

**What changed.** majra no longer spells a syscall number in arch-neutral code:

- `var SYS_CLOCK_GETTIME`, `var SYS_GETRANDOM` and `var _SYS_FCHMOD` are gone.
  `time_now_ns` / `time_epoch_ns` delegate to `lib/chrono.cyr`'s `clock_now_ns`
  / `clock_epoch_ns`; `uuid_generate` calls `sys_getrandom`; `ipc_bind` calls
  `sys_fchmod`. On Linux chrono issues the same routed 228 — the difference is
  that cyrius's `raw_syscall_literals_routed` gate scans stdlib code, so a
  trimmed row would now be caught upstream instead of here.
- **New `_majra_sleep_ns(total_ns)`** (`src/envelope.cyr`) — majra's one sleep
  primitive, internal (leading underscore, no public listing) so that this
  stays a PATCH under [`semver.md`](docs/development/semver.md). `sleep_ms` is `poll(NULL, 0, ms)` on Linux/macOS (7 is a routed
  row), kernel32 `Sleep` on PE and #41 on agnos; it discards poll's return, so
  the function sleeps to a **monotonic deadline** instead, which carries the
  EINTR-with-remainder intent of the nanosleep loop it replaced. Each request
  is clamped to 1 ms ≤ `ms` ≤ 1 s (`poll(…, 0)` returns immediately; x86_64
  `poll` takes a C `int`, so ≥ 2^31 ms would truncate negative into an
  infinite wait; the loop re-sleeps the remainder), and **termination does
  not depend on the clock advancing**: a reading that has not moved past the
  pre-sleep one (agnos #95 returns -1 for the whole uptime when the kernel
  refused its TSC calibration) charges the request just made instead. The
  review's first cut recomputed `left` from the deadline alone, which on a
  dead clock never returned — worse than the bounded `sys_sleep_ms` it
  replaced on that target. Probed with a stub clock: 10 ms → one sleep,
  2.5 s → three, both return. The DAG backoff, `test_heartbeat_eviction`,
  the parallel-tier and circuit-breaker tests and `soak_heartbeat` all use it.
- The five networking numbers (`_SYS_SOCKET` 41 … `_SYS_LISTEN` 50) **stay as
  target-neutral `var`s** — all five are routed rows, and the peers' `SYS_SOCKET`
  spelling does not exist on agnos or Windows. `src/redis_backend.cyr` and
  `src/postgres_backend.cyr` now reuse `_SYS_SOCKET` / `_SYS_CONNECT` from
  `src/ipc.cyr` (earlier in every include order) instead of their own raw 41/42.
- Test code: raw `socketpair` 53 → `SYS_SOCKETPAIR` (declared on both Linux
  peers; 53 is `fchmodat` on aarch64), and the `ipc_bind` mode check reads
  `st_mode` through `sys_stat` + the peer's `STAT_MODE` (16 on aarch64, 24 on
  x86_64 — a hardcoded 24 reads `st_uid` there).
- **Every entry point that reaches `src/envelope.cyr` includes
  `lib/chrono.cyr`** — thirteen gained it at 2.7.3, right after
  `lib/syscalls.cyr`; `tests/test_backends.tcyr` already had it. The header
  of `src/envelope.cyr` records the requirement. The four `dist/*.deps`
  sidecars have listed `chrono` since 2.7.1, so a consumer provisioning from
  a sidecar — daimon's shape — needs nothing; a consumer hand-including the
  bundle under `--no-deps` must add the include. Verified with a clean-room probe per profile (sidecar leaves in
  order, then the bundle, then `envelope_new` + `_majra_sleep_ns` + `ipc_bind`):
  zero undefined functions, all four run.

⚠ **agnos behaviour change, stated rather than hidden**: chrono's
`clock_now_ns` reads #95 (`sys_uptime_us`, rdtsc) since cyrius 6.6.1, where
`time_now_ns` read #40 (`sys_uptime_ms`, timer ticks). #40 is frozen for a
foreground `run` program (IF is cleared, the 100 Hz ISR never fires), so every
majra timestamp on that path measured zero; #95 is the only correct monotonic
source there, and the resolution improves from the 10 ms tick to µs.

**Tests that would have caught it, added:** `test_dag_retry` now brackets the
run with `time_now_ns()` and asserts ≥ 10 ms for one retry (it asserted only
the outcome and the attempt count, which a never-sleeping backoff satisfies);
`test_envelope` asserts two envelopes get **distinct** ids (a dead getrandom
was caught by `id_hi != 0`; one returning the same bytes twice was not) and
that `_majra_sleep_ns(5 ms)` sleeps ≥ 5 ms. All three are mutation-verified: a
no-op `_majra_sleep_ns` fails six assertions across two suites; constant
entropy fails the id check. ⚠ On the lane CI runs (x86 only) these detect a
reintroduced raw number only when run on aarch64, so CI also gained a grep
gate — no `syscall(<number>` in code, no `var SYS_*` outside `src/ipc.cyr`'s
five routed rows — and an aarch64 **cross-build** gate that fails on any
`duplicate symbol 'SYS_` / raw-syscall diagnostic. Both mutation-verified
against a reintroduced 35 and a reintroduced `var SYS_GETRANDOM`.

### Fixed — `cbarrier_arrive_and_wait` never arrived, and crashed one run in sixteen

⛔ **Arch-independent, and as old as the file (2026-04-08).** Found because the
aarch64 run of the expanded suite SIGSEGV'd intermittently after
`cbarrier_force: ok`; bisected, then caught under qemu's gdbstub with a
`CYRIUS_SYMS` map: `_map_find+0xf8`, reading through a pointer that was a
hashmap *entry*, not a map.

`cbarrier_arrive_and_wait` passed `load64(cbs)` — the map — to
`_cbarrier_do_arrive`, whose first line is `load64(cbs_ptr)` again. So
`map_get` received the map's **entries array** as a header. With slot 0
empty the fake header has `cap = 0`, the probe loop never runs, and the call
returned `ERR_BARRIER` immediately **without arriving** — every time, on every
arch, since the 2.0.0 cutover the file arrived in. With slot 0 occupied (whichever hash seed put the name
there: one run in sixteen), `cap` is that entry's value pointer, the probe
index is masked against it, and `_map_find` reads through a wild pointer.
**Measured at 2.7.2 on native x86: 14 SIGSEGVs in 200 runs of
`tests/test_core.tcyr`** — the CI "Expanded tests" step has had a ~7 % chance
of failing on every push, and two hardening passes walked past it because the
threaded test asserted only that three workers incremented a counter, which an
instant error return satisfies.

The fix is the one argument. The test now proves the *blocking*: two of three
workers arrive, 50 ms pass, and the done-count must still be **0** before the
third is spawned; every return code must be 0; a single-participant barrier
releases at once with 0; an unknown name is `ERR_BARRIER`, not a hang.
Mutation-verified by restoring the 2.7.2 argument: three assertions fail, and
one of three runs died mid-test. After the fix: **0 crashes in 200 native runs and
100 `qemu-aarch64` runs.**

### Fixed — the core ratelimit tests were sensitive to a 1 ms window

`test_ratelimit` (and two expanded-suite siblings) built their burst-then-reject
buckets at 1000 tokens/sec, so the fourth check had to land within 1 ms of the
first or a token had already refilled. Natively four checks take ~14 µs;
under `qemu-aarch64` the **first** call alone costs ~1.2 ms (TCG translating
the map and allocator paths cold) and `rl reject after burst` failed for a
reason unrelated to the limiter. Those buckets are 1 token/sec now — same
assertions, a one-second window.

### Changed — cyrius 6.6.2 → 6.6.4, and the lock grows a pin trailer

- **Pin `6.6.2` → `6.6.4`.** `lib/` resynced from the 6.6.4 snapshot (110
  files, `lib/unicode/` included); folded modules move **sigil 3.12.16 →
  3.12.18, patra 1.14.1 → 1.14.3, sandhi 1.9.16 → 1.9.17, sakshi 2.5.1 →
  2.5.2**. No `src/` symbol changed meaning under the new pin; the bundle
  bodies moved only where this release's own fixes moved them.
- **`cyrius.lock` is 110 hashes + a `cyrius<TAB>6.6.4` trailer, sorted.** Two
  6.6.x resolver fixes land at once: 6.6.3 sorts the lock (it was written in
  readdir order, so a lock committed from one filesystem could not verify on
  another), and 6.6.4 stamps the pin as a trailer and **refuses** a stdlib leaf
  whose snapshot hash moved under an unchanged pin (`cyrius deps --relock` is
  the explicit accept). 2.7.2's 66-entry lock was the residue of a bare
  `cyrius deps` into an empty `lib/`; this one is the full `lib sync --full`
  snapshot, which is what CI provisions and verifies. `cyrius deps --verify`:
  110 verified, 0 failed.
- **sigil 3.12.18 depends on `lib/sys.cyr`** (its `agnosys_uname` routes
  through `sys_uname` instead of a raw x86_64 `syscall(63, …)`, which is
  `read(2)` on aarch64). `tests/test_backends.tcyr` includes `lib/sys.cyr`
  before `lib/sigil.cyr` — without it the build still reported `OK` but warned
  `undefined function 'sys_uname'` and lowered it to a trapping `ud2` — and
  `"sys"` joins `[deps].stdlib`. Presence is what matters, not order: a unit
  that includes sigil first and sys later builds and runs (forward references
  resolve through the fixup table), which is the order the three named
  sidecars use. `distlib`'s compile-verify infers `sys` into all four sidecars
  on its own (measured: with the declaration removed, `dist/majra.deps` still
  gains it as a "re-added leaf"); the declaration is what keeps `cyrius audit`
  / `cyrius bench` — which prepend the declared list — building clean.
- Formatter drift in five files (`src/dag.cyr`, `src/ipc_encrypted.cyr`,
  `src/ws.cyr`, both `.tcyr` suites — continuation indent only, present under
  6.6.2 as well) and eight pre-existing lint warnings (blank lines, three
  >120-byte lines) cleared, so `cyrius fmt --check` and `cyrius lint` are
  clean across `src/`, `tests/`, `fuzz/`, `benches/`, `examples/`.

### Known issues

- **`duplicate fn 'uname_release'` between `lib/sigil.cyr:746` and
  `lib/sys.cyr:203`** — sigil 3.12.18 still defines a byte-identical copy of
  the accessor it now depends on `lib/sys.cyr` for. Upstream (sigil), harmless
  (last definition wins, same body), and visible to any consumer that links
  both under the 6.6.4 snapshot — all four majra sidecars name both. The
  warning names whichever file came second (`lib/sys.cyr:203:1 … first
  defined in lib/sigil.cyr` when sigil precedes sys, as the three named
  sidecars order them).
- **aarch64 CI lane still build-only.** Everything this release fixes was
  verified locally under `qemu-aarch64` (recipe in
  [`docs/guides/testing.md`](docs/guides/testing.md)); CI now cross-builds
  the four suites for aarch64 and fails on syscall diagnostics, but does not
  run them. The filing's step 7 — a build-only lane proves little here, since
  two of the three sites emitted no warning — stands as the roadmap item.
- `ws_recv_frame` / `ws_send_text` still collide with `lib/ws.cyr` (unchanged
  from 2.7.1). Queued for 2.8.0 as `majra_ws_send_text` /
  `majra_ws_recv_frame` under `semver.md`'s collision exception — see
  [`roadmap.md`](docs/development/roadmap.md) § 2.8.0.

## [2.7.2] - 2026-09-10

Toolchain patch: **cyrius 6.5.36 → 6.6.2**, the `Result` / `Option` / `Either`
*value form*. All **479 assertions** pass (core 299 · backends 152 · patra-queue
28), three fuzz harnesses and the 15-benchmark suite are clean, and both
examples build and run.

### Fixed — `encrypted_ipc_send` returned a tag with a garbage payload

⛔ **Silent, and the reason this is a Fixed rather than a Changed.** Since
cyrius 6.6.0 a `Result` is a two-register `(tag, payload)` value. `src/ipc_encrypted.cyr`
ended `encrypted_ipc_send` with:

```
var rc = ipc_send_frame(load64(e), frame, frame_len);
fl_free(frame);
mutex_unlock(mtx);
return rc;
```

The single-value bind kept only the **tag**, so `return rc;` handed the caller a
Result whose payload was whatever happened to be in `rdx`. On the `Ok` path that
is a bogus byte count; on the `Err` path `err_code_of` reads a garbage error
code. The frame must be freed and the mutex released before returning, so the
Result cannot simply be forwarded — it is now rebuilt explicitly from both
halves.

`encrypted_ipc_recv` had the matching shape: `err_code_of(frame_result)` passed
one argument to the stdlib's two-argument accessor, and `payload(frame_result)`
called an accessor cyrius 6.6.0 deleted. Both now bind the pair.

### Fixed — `./lib/` had 37 undeclared files shadowing the pinned stdlib

`cyrius build` warned that seven bundled libs differed from the version-pinned
snapshot (ganita, niyama, yukti, vani, mabda, sankoch, yantra — all *older* than
the pin). The resolved `lib/` held **103** files against a manifest that declares
**66**: the residue of a `cyrius lib sync --full`, which dumps the entire stdlib
snapshot rather than the declared module set. Re-resolved from empty
(`rm -rf lib && cyrius deps`); the built binary is byte-identical, so nothing
was reaching the stale copies — but the lock *was* recording them:
`cyrius.lock` had **108** entries and had not been rewritten since 2026-08-30,
because majra declares no `[deps.NAME]` git entries and plain `cyrius deps`
returns before the lock write. Regenerated with the explicit `cyrius deps --lock`;
now 66 locked, 66 verified, 0 failed.

### Changed — value-form migration

`tests/test_backends.tcyr` binds both halves at six call sites
(`encrypted_ipc_rekey` ×2, `ipc_send_frame`, `ipc_recv_frame` ×2, `ipc_bind`)
and drops four `payload()` reads. `src/main.cyr`'s `test_error` uses the
two-argument `err_code_of(tag, val)`.

Note that `is_err_result(ipc_send_frame(a, "", 0))` — a Result passed directly
as a call argument — needs no change: the tag lands in the first parameter
register, which is exactly what `is_err_result` wants.

## [2.7.1] - 2026-08-30

Namespace and toolchain patch. No behaviour change: **479 assertions** pass
across the three non-infra suites, and the 15-benchmark suite shows no
regressions.

### Fixed — flat-namespace collisions with libro and the stdlib

Cyrius has one flat function namespace, so two libraries a consumer links that
define the same name resolve by include order and the loser is silently
shadowed. Three of majra's internal symbols were doing that:

- **`_sub_new` → `_majra_sub_new`.** `libro` defines `_sub_new` too, with a
  different signature *and* different semantics: `(pattern)` allocating 24 bytes
  via `alloc`, against majra's `(chan, filter_fn)` allocating 40 via `fl_alloc`.
  In a consumer linking both — daimon does — majra's won by include order, so
  `libro.cyr`'s one-argument call reached majra's two-argument function with an
  uninitialised second argument and the wrong allocation size. Reported from
  daimon 2.1.1.

- **`sha1` → `_majra_sha1`, `_sha1_rotl32` → `_majra_sha1_rotl32`.** The cyrius
  stdlib now ships `lib/sha1.cyr`, whose `sha1` has a **different arity** —
  `sha1(data, len, digest_out)` against majra's `sha1(data, len)`. A consumer
  linking both would bind two-argument calls to a three-argument function.
  Both symbols are internal to the WebSocket upgrade handshake, called from one
  site in `src/ws.cyr`, and appear in no public API listing, so this is not a
  breaking change.

### Fixed — the build was broken

`[deps].stdlib` never declared **`chrono`** or **`random`**, though `src/`
calls `clock_now_ms`, `clock_now_ns`, `clock_epoch_secs`, `sleep_ms` and
`random_bytes`. `cyrius build src/main.cyr` failed outright with *"refusing to
emit binary with 2 reachable undefined function(s)"*. The manifest's own comment
claimed the list was a "legacy hint" superseded by `lib sync --full` — it is
not: the list still drives which modules are auto-prepended, so an undeclared
module is vendored into `lib/` but never included. Both are now declared.

### Changed

- **Cyrius pin `6.5.35` → `6.5.36`**; `lib/` resynced with `lib sync --full`
  (108 files), `cyrius.lock` regenerated, all four dist profiles rebuilt.

  The lock regeneration is a required step here and easy to miss: `lib sync`
  does not touch `cyrius.lock`, and `cyrius deps` only rewrites it after it
  actually copies something. majra declares no `[deps.NAME]` git dependencies —
  only `[deps].stdlib` — so `cyrius deps` is a no-op and nothing regenerates the
  lock, leaving CI's `cyrius deps --verify` failing on the nine stdlib files that
  changed between 6.5.35 and 6.5.36 (`io`, `sandhi`, `sankoch`, `sigil`,
  `tls_native_hs12` and four `syscalls_*`). The fix is `cyrius deps --lock`,
  which rehashes `lib/` directly. Sibling repos with git deps do not hit this,
  because their `cyrius deps` run rewrites the lock as a side effect.

### Known issues

- **`ws_recv_frame` and `ws_send_text` still collide with `lib/ws.cyr`**, and
  majra's implementations differ from the stdlib's. Unlike the symbols fixed
  above, these are **documented public API** — README points consumers at them
  directly — so renaming them is a breaking change and belongs in a minor, not
  this patch. Until then, a consumer that links both majra and the stdlib `ws`
  module gets whichever came last in include order.

## [2.7.0] — 2026-08-22 — finishing what the audits deferred

**629** assertions green across four suites (core 299, expanded/backend 152,
patra-queue 28, core-binary 150), 0 failed. Fuzz 3/3, soak 4/4, benchmarks
17/17, examples 2/2, `cyrius deny` 0 violations.

The four additive APIs the two hardening passes deferred. A MINOR because each
adds public functions; **no existing signature changed** and no existing
behaviour changed except where noted below.

### `pubsub_unsubscribe` + per-subscriber lag policy

The deferral both audits documented most carefully. Fan-out blocks by design —
2.5.3 established that backpressure contract — so a subscriber ABANDONED
without draining wedged publishes to its topic permanently, and there was no
unsubscribe with which to break it.

`chan_try_send` was tried during the first audit and rejected: it trades a
wedge for silent message loss. So the policy is now per subscription and the
caller's to choose, with **BLOCK remaining the default**:

| Policy | On a full ring |
|---|---|
| `PUBSUB_LAG_BLOCK` | park until there is room (default, unchanged) |
| `PUBSUB_LAG_DROP_NEWEST` | discard the message being published |
| `PUBSUB_LAG_DROP_OLDEST` | evict the oldest queued message, then enqueue |
| `PUBSUB_LAG_UNSUBSCRIBE` | self-heal: the subscription deactivates itself |

New: `pubsub_unsubscribe`, `pubsub_unsubscribe_pattern`,
`pubsub_subscribe_with_policy`, `pubsub_set_policy`, `pubsub_subscriber_count`,
`pubsub_dropped_count`. Drops are counted per subscription, so a lagging
consumer is observable rather than silent.

**Unsubscribe tombstones, it does not remove.** `pubsub_publish` snapshots each
subscriber list and walks it unlocked, which is sound only because pushes
append and never shift — the invariant 2.5.3 relied on. A `vec_remove` would
move live entries under an in-flight walk, so unsubscribe clears an `active`
flag instead. Reclamation replaces the vec rather than shifting one, so an
in-flight walk keeps reading valid memory.

Consequence, documented on the function: **delivery stops promptly, not
instantly.** A publish already walking its snapshot may deliver one more
message, so the channel stays valid and caller-owned.

### Parallel DAG tier execution — opt-in, and measured first

`dag.cyr` executed tiers serially while the module header claimed
`thread_create`/`join` parallelism. The roadmap gated this on a measurement
rather than an intuition, so it was measured:

| | |
|---|---|
| `thread_create` + `thread_join` | **89.4 µs** |
| a CPU-bound step body | **0.184 µs** |
| ratio | **~486×** |

Break-even is a step lasting roughly 89 µs. Below that, parallel tiers are
dramatically *slower*; above it — an HTTP call, a query — the spawn cost
vanishes. majra cannot tell which kind of step it has, so **it does not
choose: the default stays serial** and `workflow_def_set_parallel(def, n)`
opts in, with the numbers recorded at the call site.

Serial and parallel share one `_dag_run_step`, so retry, backoff and the
null-result fallback cannot drift apart. Every step writes into its own job
slot; nothing is shared between workers and **no worker touches the context**.
Tier-mates are independent by construction, so deferring all context writes
until the batch joins is equivalent to writing them as we go — and it means the
executor never has to synchronise against majra's own state. `n` is a hard cap,
applied as bounded batches rather than a thread per step.

Two caveats stated in the code: the **executor must be thread-safe**, and
**POLICY_FAIL is weaker under parallelism** — a failing step's tier-mates have
already run by the time the failure is observed, so the run's outcome stays
deterministic but a sibling's side effects are not prevented.

### Type-tagged heartbeat trackers

The residual half of a memory-safety finding carried across two releases.
`chb_fleet_stats` reads a mutex pointer at offset 16, which on a basic
`hb_tracker` was 8 bytes past the allocation — read, then locked. 2.6.9 added a
caller-declared kind; 2.6.10 found the two-argument constructor still had to
*trust* it, because the two tracker types were indistinguishable from their
pointers.

Both layouts now carry a magic at offset 0, so `majra_admin_new` **detects**.
Detection also overrides an incorrect explicit kind passed to
`majra_admin_new_ex`, so a caller can no longer reintroduce the out-of-bounds
read by lying about its tracker.

### Per-key rate-limit statistics

`/ratelimit` reported the limiter's global counters regardless of the key, so
an operator reading `/ratelimit?key=tenant-a` saw fleet-wide totals. 2.6.9
labelled the response `"scope":"global"`; this is the actual answer.

New: `ratelimit_stats_for_key`, the `ratelimit_key_*` accessors, and
`ratelimit_stats_free`. `/ratelimit?key=<k>` is now `"scope":"key"`; an unseen
key is reported unknown rather than as zeroes that would look like a quiet
tenant.

### Behavioural notes

- `hb_tracker` 16 → 24 bytes, `chb_tracker` 24 → 32, `TokenBucket` 16 → 32,
  Subscriber 16 → 40, WorkflowDefinition 32 → 40. All internal layouts; no
  accessor signature changed.
- The ratelimit eviction test probes freelist recycling with a size-matched
  `fl_alloc`, which must track the TokenBucket's real size or it lands in a
  different size class. Noted in place.

### Testing

582 → 629 assertions. Four of the new suites are **mutation-verified** — the
tracker detection, the pubsub drop counter, the transport vtable arity, and the
parallel-tier overlap each turn red when the fix is reverted. The parallel
tests assert peak observed concurrency, so "it used the width it was given" and
"it never exceeded it" are both checked rather than assumed.

## [2.6.10] — 2026-08-22 — repairing 115 findings introduced 50 new ones

**560** assertions green across four suites (core 150, expanded 252, backend
130, patra-queue 28), 0 failed. Fuzz 3/3, soak 4/4, benchmarks 17/17, examples
2/2, `cyrius deny` 0 violations.

The second P(-1) pass required by [`CLAUDE.md`](CLAUDE.md) step 10 — *"repeat
if heavy"*. 2.6.9 rewrote roughly 7,000 lines repairing the first audit's 115
findings, and **those repairs had never been audited**.

**68 confirmed, 10 refuted — and 50 of the 68 were introduced by 2.6.9 itself.**
Full write-up in
[`docs/audit/2026-08-22-audit-pass2.md`](docs/audit/2026-08-22-audit-pass2.md).

That number is the point of this release. Every 2.6.9 fix was individually
reasonable and the suite was green at every step, and it still shipped a
critical security-control bypass, a memory-safety fix that was a verified
no-op, a self-deadlock, and a use-after-free it created out of a merely-racy
read.

### CRITICAL — the rate limiter fails open after an idle period

To stop fast polling discarding fractional credit, 2.6.9 replaced an
unconditional clock reset with `consumed_ns = refill * 1000000000 / rate_x1000`.
`refill` is bounded by nothing — only `tokens` is clamped to burst — so a bucket
idle long enough overflows i64, `consumed_ns` comes back NEGATIVE, and
`last_ns + consumed_ns` drives the clock **backward**. Every later call then
sees a larger elapsed time, refills to full burst, and returns allowed: a
permanent, silent bypass for that key. For a 1000 req/s limiter that is ~2.6
hours idle, i.e. a reconnecting tenant reaches it unaided.

### The socket-permission fix was a no-op, and the header promised otherwise

2.6.9 called `fchmod(fd, 0600)` **after** `bind(2)`. `bind` creates the
filesystem inode from the sockfs mode masked by umask and `connect(2)` checks
*that* inode; `fchmod` afterwards touches only the sockfs inode. Reproduced
under umask 022: the path stays at **0755** while `fstat` reports 0600.

This made 2.6.9 worse than the gap it replaced, because the module header began
asserting owner-only access and majra checks no peer credentials — so a
consumer trusting it got a world-connectable endpoint where connecting *is*
authenticating. `ipc_bind` had no test at all; it has one now, mutation-verified.

### Other high-severity 2.6.9 regressions

- **The RESP parser truncated ordinary Redis replies.** `if (elem == 0) {
  return arr; }` cannot tell a read failure from a nil bulk string or the
  integer `:0`, so a rate-limiter reply or an `MGET` with a missing key came
  back empty with its remaining elements still queued — offsetting the
  connection permanently. No hostile server needed.
- **Encrypted IPC could self-deadlock.** `recv` was put under the same mutex as
  `send` and held across a blocking `read(2)`, so a receiver waiting on a silent
  peer blocked every send on that handle. Split into independent send/recv
  mutexes.
- **The circuit breaker latched OPEN forever** if a half-open probe never
  reported back.
- **`sha1` stopped being reentrant** — the leak fix moved its schedule to
  module scope, so concurrent callers got a digest of neither message.
- **An existing `.patra` file lost every job on upgrade** — the `STR` → `TEXT`
  change was not detected on reopen, so jobs dequeued with empty payloads and
  were still marked running.
- **`chb_get` became a use-after-free** — it returns the internal `NodeState`
  pointer, and 2.6.9 started freeing those on eviction. Now returns a
  caller-owned copy.
- **`namespace_new`'s new 0 return had no guards behind it.**
- **`mq_dequeue` consumed concurrency slots nothing could return**, ratcheting
  a queue toward its cap until it stopped dequeuing.

### Pre-existing, missed by the first pass

**SQL injection in the PostgreSQL workflow API.** `pg_save_workflow_def`,
`pg_get_workflow_def` and `pg_delete_workflow_def` spliced caller strings into
single-quoted literals with no escaping. Pass 1 found and fixed exactly this
shape in `patra_queue` and did not look here — a lens gap: its `syscall-fs-sql`
lens was pointed at `patra_queue` and `main.cyr`, so `postgres_backend`'s
storage API fell between that lens and the wire-protocol one.

Also: no inbound PostgreSQL message was ever freed (one leak per row on a
multi-row query), and `_barrier_state_new` / `chb_register_with_telemetry` /
`relay_evict_stale_dedup` each still carried the exact defect 2.6.9 fixed in
their twin.

### Tests that could not fail

The pass audited 2.6.9's own new assertions and found tautologies — which is
how the first audit's bugs shipped. `test_ws_framing` ran everything against
`fd = -1`, where the guard path and the failure path both return -1.
`test_resp_limits` asserted only that constants were positive. Nothing anywhere
exercised `transport_send`/`_recv` or the malformed-DAG rejection.

All four are real now, and the two most load-bearing are **mutation-verified**:
dropping `_resp_poison` turns the RESP test red, and restoring `fncall2` makes
the transport test observe `len` as a stack value instead of 7.

### New

- `docs/guides/migration-2.6.9.md` — the consumer migration guide for both
  releases, covering all three signature changes, the behavioural changes, and
  the `.patra` format change.
- `redis_is_alive`, and a RESP parser that poisons a connection it can no
  longer parse rather than letting the caller keep using a desynced stream.
- `mq_take_queued` — removing a queued job without treating it as an execution.
  `fleet_rebalance` and `fleet_deregister_node` were using `mq_dequeue`, which
  refuses at the concurrency cap, so a saturated node could neither be
  rebalanced nor drained.
- Teardown functions for everything majra hands out; see the migration guide.

### Not fixed, deliberately

`majra_admin_new`'s two-argument default still trusts its contract — the two
tracker types are not distinguishable from their pointers, and flipping the
default keeps incorrect callers safe only by silently removing `/fleet` from
every correct one (verified: it turns two legitimate assertions red). The real
fix, a type tag in both layouts, is filed as 2.7.0 work. Full `workflow_execute`
teardown and `_resp_buf`'s process-global line buffer are likewise structural.
The four deliberate deferrals from pass 1 stand unchanged.

## [2.6.9] — 2026-08-22 — the first P(-1) hardening pass

**515** assertions green across four suites (core 150, expanded 236, backend
101, patra-queue 28), 0 failed, from a cold `rm -rf build lib` rebuild. Dep
hashes 108 verified / 0 failed. Fuzz 3/3, soak 4/4, benchmarks 17/17, examples
2/2, `cyrius deny` 0 violations.

The first audit under the P(-1) process, and the first entry in `docs/audit/`.
**115 findings confirmed, 2 refuted** across 23 `src/` modules — every one
produced by one reviewer and re-checked by a separate adversarial verifier
instructed to default to *refuted* when uncertain. Full write-up, method, and
the complete finding list in
[`docs/audit/2026-08-22-audit.md`](docs/audit/2026-08-22-audit.md).

| Severity | Count |
|---|---|
| Critical | 2 |
| High | 30 |
| Medium | 49 |
| Low | 34 |

### ⚠ Breaking changes

Three public signatures moved. All three are unavoidable — the old forms cannot
be made correct.

- **`encrypted_ipc_new(ipc_fd, key_ptr)` → `encrypted_ipc_new(ipc_fd, key_ptr,
  role)`.** Pass `ENCRYPTED_IPC_INITIATOR` at one end and
  `ENCRYPTED_IPC_RESPONDER` at the other. See the critical finding below.
- **`majra_admin_serve(admin, addr, port)`** now takes `addr` as a dotted-quad
  string and parses it. It previously forwarded the value to `sockaddr_in`,
  which wants a packed integer — so the documented `"127.0.0.1"` call bound to
  the low 32 bits of a `char*`.
- **`transport_send` / `transport_recv`** now forward all three arguments the
  vtable contract documents. No in-tree caller existed; a consumer implementing
  the documented 3-arg signature was reading a garbage length.

Also behavioural, without a signature change:

- **`namespace_new` now returns 0** for a prefix containing `/`, `:`, `#`, `+`
  or a control byte.
- **`patra_queue`'s `payload` column is now `TEXT`** rather than `STR`. An
  existing `.patra` file keeps its old 255-byte-capped column; delete or
  migrate it.
- **`mq_job_count`** now counts jobs that have not reached a terminal state,
  because terminal transitions release the record. It previously only grew.

### CRITICAL — both directions of an encrypted IPC channel shared one nonce space

Both endpoints share one pre-shared key, and each derived nonces from its own
counter starting at 0 with **nothing in the 12-byte nonce distinguishing the two
directions**. The first message each way used a byte-identical `(key, nonce)`
pair, and so did every later pair at the same counter.

Under AES-GCM this is the one failure the construction cannot survive: an
identical `(key, nonce)` means an identical keystream, so XORing the two
ciphertexts yields the XOR of the two plaintexts — and a nonce collision leaks
the GHASH subkey, which lets an attacker forge tags for arbitrary messages.
Confidentiality and integrity fall together.

The role now occupies nonce byte 0. Added replay protection at the same time
(AEAD gives integrity, not freshness — a captured frame replayed cleanly
forever): the peer's counter must strictly increase and its nonce must carry
the *peer's* role, so an attacker cannot reflect our own frames back at us.

### CRITICAL — PostgreSQL NULL columns crashed the client

`_pg_read_be32` composes four **zero-extended** `load8` results, so it can never
return a negative number: PostgreSQL's NULL sentinel (int32 `-1`, on the wire as
`FF FF FF FF`) came back as `4294967295`. The `col_len < 0` NULL guard in
`pg_query` was therefore unreachable dead code, and a NULL column took the value
branch — `fl_alloc(4294967296)` plus a 4 GiB `memcpy` out of a DataRow body a
few bytes long.

Reachable from ordinary traffic, not a hostile server: majra's own
`pg_init_workflow_tables` declares five nullable columns. `test_live` never
fired it because it only selects non-NULL literals. Verified with a compiled
probe before fixing, and fixed with a sign-extending `_pg_read_i32`.

### Highlights from the 30 high-severity findings

- **WebSocket never implemented the 127 / 64-bit length form**, so the sentinel
  was used as a literal payload length and the eight length bytes were consumed
  as payload — a peer-controlled frame desync. External research put two 2026
  CVEs on this exact code shape (CVE-2026-54466, CVE-2026-1528).
- **`ws_send_text` emitted headerless payloads** at 65536 bytes or more: the
  if/elif chain had no else.
- **RESP bulk length wrapped into a tiny allocation.**
  `$9223372036854775807` makes `blen + 2` wrap negative; `_fl_class` routes a
  negative size down the `size <= 16` path, so `fl_alloc` returned a 16-byte
  block that `str_new` labelled `INT64_MAX` long.
- **`redis_connect` and `pg_connect` ignored `host`**, always dialling
  loopback.
- **The managed queue's concurrency cap was advisory** — checked in one
  critical section, incremented in another.
- **`mq_cancel` had no effect on delivery**; dequeue overwrote the state
  unconditionally.
- **`fleet_rebalance` corrupted its source node's accounting**: a steal marks
  the job RUNNING and nothing reversed it, so a node eventually stopped
  dequeuing entirely.
- **`relay_send` emitted out of sequence order** — the sequence was claimed
  under the mutex, the fan-out done after releasing it.
- **The token bucket refilled at zero under fast polling**: the truncated
  refill was 0 but the clock was reset anyway, discarding fractional credit.
- **`patra_queue` spliced caller payloads into SQL literals**, and discarded
  every `patra_exec` return.
- **`cbarrier_arrive_and_wait` returned results through file-scope globals**
  serialised only by the per-set mutex, so concurrent barrier sets clobbered
  each other.
- **The admin endpoint read 8 bytes past an `hb_tracker`** and locked whatever
  it found.
- **`namespace_new` was unvalidated**, and it is a tenant-isolation boundary: a
  `#` in a prefix turned that tenant's own wildcard into a cross-tenant
  subscription.
- **`src/ipc.cyr`'s socket was left at the ambient umask** (world-connectable
  on a typical 022 process) with no peer-credential check — connecting *was*
  authenticating. Now 0600.

### Performance

Measured head-to-head against a `dda5b72` build of the same benchmark, three
trials each: `pubsub_publish_nosub` **-35%**, `fleet_stats_100` **-16%** (both
from removing `map_keys` bump allocations from hot paths), `ratelimit_check`
and `circuit_state` unchanged. One regression below the flag threshold:
`pq_enqueue` **+7.9%** — the priority-queue code was not modified, so this is
most likely code-layout movement.

`circuit_state` first regressed 2ns → 49ns from the mutex added for the
half-open probe gate; a lock-free fast path for the common below-threshold case
restored it to 3ns.

### Tests

410 → 515 assertions, concentrated on the defects themselves. `src/ipc.cyr`
shipped in all four dist profiles with **no test in any suite** — which is why
its defects went unnoticed — and now round-trips over a real socketpair.

`tests/soak/soak_queue.cyr` asserted `job_count == total_enqueued`; it was
codifying the unbounded-growth leak, and now asserts the map drains to 0.

### Not fixed, deliberately

pubsub's blocking fan-out (a backpressure contract 2.5.3 established and a test
asserts; dropping would trade a wedge for silent message loss), PostgreSQL
SCRAM-SHA-256 + TLS (a feature, not a repair — the connect now fails closed on
auth type 10 rather than downgrading), per-key ratelimit stats, and parallel DAG
tier execution. Each is documented at the call site and listed in the audit.

## [2.6.8] — 2026-08-22 — the folded-module sweep finishes the job

**410** assertions green across four suites (core 150, expanded 200, backend 43,
patra-queue 17), 0 failed. Dep hashes **108 verified / 0 failed**. Fuzz (3/3),
soak (4/4), benchmarks (17/17) and examples (2/2) clean from a cold
`rm -rf build lib` rebuild.

### Changed — `[deps.sigil]` git dep → `[deps].stdlib`

**2.6.7 fixed the version and left the shape.** That release swept every
`[deps.X]` where X is a folded stdlib module and moved sigil 3.12.7 → 3.12.9 to
match the toolchain. It read the hazard as *a stale pin downgrading a folded
module* — true, but the smaller half. The declaration itself was the problem.

`distlib` classifies a git dep **out of the stdlib leaves**, so
`dist/majra-signed.deps` and `dist/majra-backends.deps` were published without
naming `sigil` at all — the two profiles that exist *because* they carry crypto.
Verified in a clean room against the shipped 2.6.7 sidecar: a consumer
provisioning exactly what it declares gets

```
warning: undefined function 'ed25519_init'
warning: undefined function 'ed25519_sign'
warning: undefined function 'ed25519_verify'
warning: undefined function 'ct_eq_bytes_lens'
OK
```

— note the `OK`. An undefined fn lowers to a trapping `ud2`, so this is not a
build failure a consumer would notice; it is a **SIGILL the first time an
envelope is signed**. Both sidecars now carry `sigil`, and the same clean-room
build resolves all four symbols.

This is the identical shape the manifest already warns about for sakshi
(*"kavach hit exactly that"*) — sigil was simply never re-read under that rule
after the 6.5.x fold made it a stdlib module. The `⚠ do not re-add` note now
sits over both.

**Consequence for pinning**: sigil tracks the toolchain fold; the cyrius pin is
the only knob that moves it. `cyrius.lock` drops to **zero git deps** — 108
pure hashes, no commit-pin line — and `cyrius deps` resolves nothing, which
removes the overlay-ordering hazard both 2.5.2 and 2.6.7 were written to
counteract.

### Changed — Cyrius pin 6.5.31 → 6.5.35

Snapshot holds at **108 files**. Three move: `patra` 1.13.9 → 1.13.10, plus
`bayan` and `vani` (majra calls neither). Every other folded module is
unchanged, sigil included — 6.5.35 folds the same 3.12.9 the manifest already
named, so this bump carries no dep-version movement of its own.

No formatter drift: 0/23 `src/` files reformat under 6.5.35, where 6.5.31 had
moved `src/ws.cyr`. Lint output is byte-identical under both pins (the
`src/error.cyr` bare-`ERR_*` notes and the `src/admin.cyr:77` untracked deferral
are pre-existing, and unchanged).

**No benchmark delta.** Rather than assert this, the same `benches/bench_all.bcyr`
was built against both toolchains and run head-to-head. A first-pass read
suggested a +6.4% `pattern_wildcard_+` regression and a −28%
`pubsub_publish_nosub` win; across four further trials both pins converge inside
noise on every target (`pq_enqueue` 567–587ns both, `pattern_wildcard_+` 100–111
vs 101–102ns). The first-run spread was warm-up, not codegen.

### Fixed — `base64_encode` / `base64_decode` → `majra_base64_encode` / `majra_base64_decode`

`src/ipc_encrypted.cyr` defined `base64_encode` and `base64_decode`, and so does
`lib/bayan.cyr` — as thin wrappers over `bayan_base64_encode` /
`bayan_base64_decode`. `cyrius distlib backends` had been reporting it for as
long as bayan has carried those aliases:

```
warning:dist/majra-backends.cyr:4396:1: duplicate fn 'base64_encode' (last definition wins; first defined in lib/bayan.cyr)
warning:dist/majra-backends.cyr:4427:1: duplicate fn 'base64_decode' (last definition wins; first defined in lib/bayan.cyr)
```

The usual duplicate-symbol warning is benign — two definitions that agree, one
of them wins, nobody notices. **These two do not agree.** majra's
`base64_decode` allocates a 16-byte `{ptr, len}` struct and returns a pointer to
it; bayan's returns a scalar `i64`. Under `last definition wins`, a consumer of
`dist/majra-backends.cyr` whose include order puts bayan after majra silently
retargets *majra's own* decode call sites at bayan's implementation, and the
`load64(dec)` / `load64(dec + 8)` unpacking reads whatever happens to sit at
that address. Not a wrong answer — a wild read.

It was never observed corrupting anything in-tree, because
`tests/test_backends.tcyr` establishes an include order that puts majra last and
the bundle is emitted in that same order. But that is ordering doing the work,
not correctness, and the ordering belongs to the *consumer*, not to us.

Renamed with the `majra_` prefix already used for the other cross-cutting public
surface (`majra_admin_*`, `majra_err`). Both warnings are gone — confirmed
against this release's manifest, not just the one the fix was written on, since
the sigil stdlib-leaf move above changes how `distlib` classifies leaves. The
private helpers `_b64_encode_byte` / `_b64_decode_byte` / `_b64_chars` were
already underscore-scoped and don't collide, so they keep their names.

Only `dist/majra-backends.cyr` moves — the base, signed, and admin profiles
deliberately exclude `src/ipc_encrypted.cyr` and `src/ws.cyr`.

**Why this ships in a PATCH.** A name whose meaning was decided by the
consumer's include order was never covered by the API promise, so renaming out
of the collision isn't an API change to break. Recorded in
[`docs/development/semver.md`](docs/development/semver.md) § Documented
exceptions, which this release also adds, along with the two conditions that
gate it — the definitions must genuinely disagree, and the rename must produce a
compile error at every affected call site.

**Consumer migration.** A consumer calling majra's `base64_encode` /
`base64_decode` gets a compile error, not a silent behaviour change. Two ways
out:

- **Want majra's `{ptr, len}` decode** — rename the call to
  `majra_base64_encode` / `majra_base64_decode`.
- **Only ever wanted a base64** — call bayan's `base64_encode` /
  `base64_decode` (or `bayan_base64_*` directly) and drop the majra dependency
  for that call. Note the different decode contract: scalar, not `{ptr, len}`.

### Bundle movement, in full

Three of the four bundle bodies stay byte-identical — for `majra`,
`majra-signed` and `majra-admin` the whole `dist/*.cyr` diff is a banner line,
because those profiles deliberately exclude `src/ipc_encrypted.cyr` and
`src/ws.cyr`. **`dist/majra-backends.cyr` moves**, and only by the rename: two
`fn` definitions and one call site.

All four `.deps` sidecars are regenerated; `majra`, `majra-signed` and
`majra-backends` gain `sigil`.

## [2.6.7] — 2026-08-20 — the last folded-module pin that lagged the toolchain

**410** assertions green across four suites (core 150, expanded 200, backend 43,
patra-queue 17), 0 failed. Dep hashes 108 verified / 0 failed. Fuzz, benchmarks
and examples clean.

### Changed — `[deps.sigil]` 3.12.7 → 3.12.9

**This is the fix.** sigil is a *folded* stdlib module, and `cyrius deps`
applies a declared dep's copy on top of the `lib sync --full` snapshot on every
resolve. A `[deps.sigil]` behind the fold therefore downgrades `lib/sigil.cyr`
for every transitive consumer — and majra sits under both **agnosai** and
**bote**.

It was never actually observed downgrading anything: agnosai pins sigil 3.12.9
directly and libro pins 3.12.9, so in practice one of those won and
`lib/sigil.cyr` resolved to 3.12.9 everywhere checked. But that is resolution
*order* doing the work, not correctness — the identical shape, in patra, is what
broke agnosai's CI at 2.0.2 and took four repos to trace.

Found by sweeping the whole dependency closure — every `[deps.X]` where X is a
folded stdlib module, compared against what the pinned toolchain ships. This was
the only remaining mismatch of five such declarations.

### Changed — Cyrius pin 6.5.20 → 6.5.31

Eleven minors behind. Picks up the folds shipped since (sakshi 2.4.11, patra
1.13.9, yukti 2.3.8, niyama 1.0.7, mabda 4.1.0, ganita 1.1.4, yantra 1.0.3).

`src/ws.cyr` reformatted for 6.5.31's canonical continuation indent — 0/23 files
were unformatted under 6.5.20, 1/23 under 6.5.31, so this is the formatter
moving, not drift. `git diff -w -- src/` is empty. Only `dist/majra-backends.cyr`
changed as a result, since the base/signed/admin profiles deliberately exclude
the backend modules.

### Fixed — `version-bump.sh` told you to regenerate 2 of 4 bundles

Its next-steps line read `cyrius distlib && cyrius distlib backends`, omitting
`signed` and `admin`. The CI gate checks all four and fails on any stale bundle,
so following the script's own instructions produced a red build. Corrected to
list every profile.

## [2.6.6] — 2026-08-13 — the relay's fan-out could wedge its sender

### Fixed

- **relay** — **a full subscriber ring blocked the SENDER, forever.** Both
  fan-out paths pushed with `chan_send`, which futex-waits for space; Rust's
  `Relay` is a `tokio::sync::broadcast` and `Relay::send` is
  `let _ = self.tx.send(..)` (`fleet/relay.rs:133`) — it **never blocks**. A full
  ring overwrites its oldest slot and the lagging receiver observes
  `RecvError::Lagged`. Now `chan_try_send`, so a full ring drops rather than
  waits.

  ⚠ **2.6.5 is what made this reachable.** Before it, every subscriber channel
  was 256 deep regardless of the capacity asked for, so wedging needed 256
  undrained messages; honouring the capacity made it reachable at whatever depth
  the caller names — `relay_with_capacity(id, 2)` deadlocked on the **third**
  send. Reproduced directly: three sends against a depth-2 relay never returned,
  killed by `timeout`. majra has no unsubscribe, so the wedge is permanent
  rather than transient, and an agnosai caller wedges a pooled worker thread.

  Found by an adversarial review of the 2.6.5 change set, not by the suite —
  the 2.6.5 capacity test filled the ring with `chan_try_send` **directly on the
  channel**, routing around `relay_send` and so around the blocking call.

### Added

- A deadlock guard: a depth-2 relay takes a third and fourth `relay_send` and
  both return. Mutation-verified — restoring `chan_send` hangs the suite
  (`timeout` rc 124) rather than failing an assertion.

## [2.6.5] — 2026-08-13 — the relay's capacity was discarded and its timestamp was unportable

### Fixed

- **relay** — **`capacity` was accepted and thrown away.** `relay_subscribe`
  hardcoded `chan_new(256)`, so a relay built asking for 4 and one asking for
  4096 behaved identically; Rust's `Relay::new` sizes its `broadcast::channel`
  from the argument. New `relay_with_capacity(node_id, capacity)` and
  `relay_capacity(r)`; `relay_new` delegates with the 256 default, so nothing
  that does not ask for a depth changes. A non-positive capacity falls back
  rather than building a channel nothing could be sent through.

- **relay** — **the message timestamp was CLOCK_MONOTONIC.** A RelayMessage is
  serialised and sent to another node, and Rust stamps it `DateTime<Utc>` — a
  portable instant. `time_now_ns()` measures from an arbitrary per-boot zero, so
  the number carried on the wire was meaningless outside the emitting process:
  two nodes could not order each other's messages by it, and a persisted one
  could not be read back after a reboot. Now `clock_epoch_ns()`.

  ⚠ **This changes what the field MEANS, not any decision majra makes.** Dedup
  and ordering are by `seq`, and nothing in the module compares timestamps.

  ⚠ **The wall-clock reader is majra's own `time_epoch_ns` (`src/envelope.cyr`),
  NOT the stdlib's `clock_epoch_ns`.** `chrono` is not among the modules a
  `--no-deps` build prepends, and `--no-deps` is exactly what CI passes — so the
  stdlib call compiled locally, where a full `lib sync` had put `chrono.cyr` on
  disk, and failed in CI with `undefined function 'clock_epoch_ns'`. Adding
  `chrono` to `[deps] stdlib` does **not** fix it; that list controls
  provisioning, not what a `--no-deps` build has in scope. `time_epoch_ns` sits
  beside the `time_now_ns` that already does this dance and differs only in the
  clock id (`CLOCK_REALTIME` rather than `CLOCK_MONOTONIC`), so majra's time
  sources stay in one place and no dependency is added.

  Both reported by agnosai 2026-08-13, which had carried them in
  `src/fleet/relay.cyr` as "owed to majra".

### Added

- `relay_msg_timestamp(m)` — there was no accessor for offset 40 at all.
- `RELAY_DEFAULT_CAPACITY` (256), named rather than repeated.
- 9 relay regression tests (`test_core` **189 -> 198**). Mutation-verified:
  restoring the hardcoded `chan_new(256)` and reverting to `time_now_ns()` each
  fail loudly. A depth of 2 is the capacity discriminator — the third send with
  nobody draining must be refused, where 256 swallows it.

### Changed

- The `Relay` struct grows **96 -> 104 bytes**; `capacity` is **appended**, so no
  existing field offset moves.

## [2.6.4] — 2026-08-13 — the rate limiter never refused anything

### Fixed

- **ratelimit** — **a key built per request got a fresh full-burst bucket every
  time, so neither limiter refused anything.** `ratelimit_check` and
  `sliding_window_check` store the caller's key pointer directly
  (`map_set` is `store64(ep, key)` — a borrow, not a copy), and the entry lives
  until eviction. Every real caller derives its key per request — a header, a
  peer address, a token — so the map was holding a pointer the caller was free
  to reuse or release, and once it did, the bucket became unreachable under its
  own key. Both limiters now own their key (`_ratelimit_key_own`, an `fl_alloc`
  copy on the same freelist as the bucket).

  ⚠ **It passed the obvious test.** A string literal is one pooled address
  reused at every call site, so `ratelimit_check(rl, "k1")` in a loop shares a
  bucket and looks correct — which is how this survived since the module was
  written. The regression tests build every key at a fresh address.

  Reported by agnosai on 2026-08-13, measured through its HTTP handler: three
  identical requests produced **3 active keys and 0 rejections**.

- **ratelimit** — **the eviction sweep leaked its own scratch on every run.**
  `map_keys` builds a vec and `to_remove` was a second one; both come from
  `vec_new_a(default_alloc())` — the global **no-free** bump — and `vec_push`
  growth abandons each old buffer there as well. A 100k-key sweep burned well
  over a megabyte that never came back, so the routine whose entire purpose is
  bounding a limiter's memory consumed more of it the better it worked. The
  sweep now **allocates nothing**: it walks the entries array through the map's
  own public accessors (`map_entries` / `map_cap`), the same iteration
  `map_keys` and `map_iter` do internally. Deleting during the walk is safe
  because `map_delete` only tombstones the slot it finds — it never moves,
  reallocs or rehashes.

- **ratelimit** — **eviction leaked both halves of every bucket it removed.**
  `ratelimit_evict_stale` called `map_delete` and dropped the key and the
  16-byte bucket on the floor, so the one mechanism built to bound a limiter's
  memory grew it instead — unbounded under churning keys. Both are now returned
  with `fl_free`, after the `map_delete` that needs the key to find the entry.
  Safe because `_map_find` never key-compares a tombstone and `_map_grow_a`
  rehashes only live entries, so the stale pointer left in the slot is never
  dereferenced.

### Notes

- ⚠ **`ratelimit_check`/`sliding_window_check` take a cstr, not a `Str`.** The
  bucket map is `KeyTypeCstr` — it hashes with `hash_str` and compares with
  `streq`, both reading bytes from the pointer. A `Str` VALUE passed instead is
  read as its header, whose first eight bytes are the data pointer, so identical
  content at two addresses hashes two ways. That mismatch is what agnosai hit.
  Callers holding a `Str` must pass `str_cstr(s)`. Documented at both entry
  points; the signatures are unchanged.
- ⚠ `sliding_window_*` still has **no eviction sweep**, so its entries live for
  the process. That predates this release and is unchanged by it; only
  `ratelimit_*` is bounded in time.

### Added

- **ratelimit** — `total_evicted` in `ratelimit_stats` (offset 24) is now wired
  to a real counter, cumulative across sweeps, and surfaced by
  `_admin_ratelimit_json`. It had been hardcoded `0` with an "unused for now"
  note; with eviction now reclaiming memory, the churn it measures is worth
  seeing. `RateLimiter` grows 48 -> 56 bytes, which is the same freelist class.
- 6 ratelimit/sliding-window regression tests — `test_core` **159 → 189
  assertions**, plus one in `test_backends` for the new `evicted` field (**242 →
  249** across the three runnable suites). Every one keys on bytes at a fresh
  address, because a string literal is one pooled address reused at every call
  site and a pointer-keyed limiter passes happily under literals.
  Mutation-verified, 7 probes / 7 kills: borrowing the key in either limiter,
  dropping either `fl_free` in the sweep, swapping the map to `map_new_str`, and
  a sweep that ignores its idle threshold are all caught.

## [2.6.3] — 2026-08-12 — the `fl_alloc` stopgap is retired; upstream fixed it properly

### Changed

- **Toolchain pinned to cyrius 6.5.20** (was 6.5.18), which makes **`fl_alloc`
  thread-safe** — the defect majra reported from `test_relay_receive_is_reentrant`
  on 2026-08-10. The fix landed in 6.5.19; 6.5.20 is taken because it re-folds
  **patra 1.13.0**, and patra reaches majra as a stdlib module. patra 1.12.12 —
  what every earlier snapshot folded — carried its own `[deps.sakshi]` at
  **2.4.2** against the 2.4.10 the same snapshot shipped, and `cyrius deps`
  overlays a git dep's resolution on top of the `lib sync --full` snapshot on
  **every `cyrius build`**, recursing through sibling manifests. majra was never
  hit (it consults no patra manifest — patra arrives from the fold, and majra's
  `src/` calls no sakshi symbol), but the pin should name a snapshot without the
  hazard in it.

  The filing described **one** race: two threads popping the same block off
  `_fl_heads[cls]`. Upstream found **five** and locked all of them behind a
  process-wide CAS spinlock — `fl_init`'s check-then-set, the pop, the push, the
  arena bump, and an arena refill whose `mmap` left a **~2 µs unlocked window**
  (roughly 1,000× wider than the pop) that could return a block **running off the
  end of its mapping**. The large (>4096) path stays lock-free; it touches no
  shared state. The lock costs nothing until threads exist (a `_threads_active`
  gate).

- **`relay_receive_ex` allocates its result struct AFTER the unlock again.**

  2.6.1 pulled the 16-byte `fl_alloc` *inside* the critical section as a
  stopgap, because an unsynchronised `fl_alloc` could hand two concurrent
  `relay_receive` callers the same block — which corrupted the dedup table (a
  message arriving under another sender's sequence, then rejected as a
  duplicate) and, under real contention, faulted.

  ⚠ **That stopgap was never a complete fix**, and the header said so: it
  serialised majra against *majra* while any other thread in the process calling
  `fl_alloc` still raced it. With the allocator fixed upstream, the block goes
  back outside the lock, which is where it belongs — it is private to the call
  and nothing under the lock reads it. **The lock is held across a
  subscriber-list walk on a hot pub/sub path**, so shortening it is the point of
  undoing the workaround, not a cosmetic tidy.

  No API change; `relay_receive` / `relay_receive_ex` return the same struct.

## [2.6.2] — 2026-08-11 — the priority queue: O(n²) drain, and an unguarded negative index

### Performance — a pop is now O(1) amortised, and 6,000x faster at depth

`pq_dequeue` took the front of a tier with `vec_get(tier, 0)` followed by
`vec_remove(tier, 0)`. `vec_remove` shifts every remaining element down a slot, so
**one pop cost O(n) in the tier depth and draining a queue of n cost O(n²)**.

Measured, mean cost of a single `pq_dequeue` while draining a tier of that depth:

| depth | before | after |
|---|---|---|
| 2,000 | 2.00 µs | **34 ns** |
| 4,000 | 4.02 µs | **34 ns** |
| 8,000 | 7.92 µs | **33 ns** |
| 16,000 | 15.56 µs | **34 ns** |
| 200,000 | 198.70 µs | **33 ns** |

Before, doubling the depth doubled the per-pop cost — the signature of a linear pop
rather than cache noise; at 200,000 a full drain was roughly **40 seconds of memmove**.
After, the cost is flat across a 100x range, which is what O(1) looks like.

⚠ **This was never the pathological case — it is the DESIGN case.** A priority queue
exists so that low-priority work is *allowed* to accumulate behind high-priority work,
so the deep-tier path is precisely the one that has to stay cheap. Reported by a
consumer (agnosai) whose `llm/inference_queue` puts background summarisation behind
interactive crew tasks.

**How.** Each tier gains a read index; a pop advances it instead of moving the
survivors, and the consumed prefix is reclaimed once the head passes the midpoint —
so each surviving item is copied at most once per doubling of the head, amortised
O(1). A fully drained tier costs nothing to reclaim: length and head both reset with
no copying, which is the common shape for a queue that empties between bursts.

⚠ **Swap-with-last was NOT used**, though it is the other obvious O(1) trick. It
destroys FIFO within a priority level, which `queue_item_new`'s monotonic id and
`ManagedQueue`'s semantics both depend on.

### Changed

- `PriorityQueue` is **88 bytes**, was 48 — five read heads at offsets 48-87. The
  tier pointers (0-39) and the total (40) keep their offsets, so `pq_len` and
  `pq_is_empty` are untouched. Nothing outside `src/queue.cyr` reads the struct
  directly; verified by grep before the layout change.

### Fixed — `pq_enqueue` clamped only ONE end, and the missing end was memory-unsafe

The over-range clamp (`pri >= NUM_PRIORITIES`) had always been there. A **negative**
priority went straight through to `load64(pq + pri * 8)`, which for `pri = -1` reads
eight bytes **before** the struct and then `vec_push`es onto whatever that decoded to.
An out-of-bounds read followed by a write through the result — not a wrong answer, a
memory-safety bug.

Reachable from anything that computes a priority rather than naming one:
`queue_item_new(priority, payload)` stores the caller's value verbatim, so a consumer
mapping its own enum onto this one is a single arithmetic slip from `-1`.

Both ends now clamp to `PRIORITY_NORMAL`.

⚠ **Without the guard the suite does not fail an assertion — it dies mid-test.** The
three preceding queue tests print `ok`, then the process is gone: no assertion message,
no summary line. Verified by removing the guard and running.

`test_queue_priority_clamping` covers `-1`, a far-negative, and an over-range value;
asserts all three land in NORMAL **in arrival order** (clamping must not reorder), and
that a real `PRIORITY_CRITICAL` still preempts a clamped item.

### Changed — lint is clean across `src/`, was 13 warnings in two files

All 13 were `line exceeds 120 characters`, pre-existing and untouched by the
queue work: 8 in `src/ws.cyr`, 5 in `src/postgres_backend.cyr`.

⚠ **`src/postgres_backend.cyr`'s were long SQL literals, and the emitted SQL is
byte-identical** — verified by reassembling every `pg_exec` / `str_builder`
string from `git show HEAD:` and from the new file and comparing the two sets:
**8 strings, identical**. The three `CREATE TABLE` statements now build through
`str_builder`, which is the idiom `pg_save_workflow_def` in the same file already
used; the splits fall on `, ` boundaries inside the column list.

⚠ **A `\`-continued string literal was NOT used**, in either file.
`cyrius fmt` reindents inside multi-line literals and the leading spaces land
**in the string** — which for a SQL statement means silently corrupted DDL. The
`ws.cyr` HTTP/101 response is split into three `add_cstr` calls at header
boundaries for the same reason.

`ws.cyr`'s other seven were the SHA-1 big-endian word assembly and the 20-byte
digest spill; both are now one operation per line and read better for it.

### Added

- `test_queue_deep_fifo_and_compaction` — the existing FIFO test used **three**
  items, too shallow to reach the interesting states. This drains 500 at one
  priority across ~9 compactions, refills after a full drain (the head-reset
  branch), and runs 400 interleaved push/pops so the head advances while the tier
  never empties.

  ⚠ It asserts the **backing vec length**, not just order. Deleting `_pq_compact`
  outright leaves every ordering assertion passing — order is correct either way —
  while the tier grows to hold all 400 pushes forever. That is a memory defect an
  order test structurally cannot see. Both mutants (compaction removed; head not
  reset after compacting) are verified to fail this suite.

**Gate:** 4 suites, **159 + 42 + 36 assertions, 0 failures**, with live Redis and
PostgreSQL. `cyrius lint` clean across every file in `src/`, `cyrius fmt` clean
across `src/`, `tests/` and `benches/`, `vet` 27 deps / 0 untrusted, `deny` 0
violations, `deps --verify` 107/107, all four `dist/` bundles regenerated and
idempotent. Toolchain and deps were already current: cyrius **6.5.18**, sigil
**3.12.7**; `lib/` diffs clean against the pinned snapshot.

## [2.6.1] — 2026-08-10 — `relay_receive` raced the ALLOCATOR, not the relay

### Fixed — a concurrent `relay_receive` could be handed another sender's message

`relay_receive_ex` allocated its result struct with `fl_alloc(16)` **after** releasing its
mutex. **`fl_alloc` is not thread-safe** — `lib/freelist.cyr` manipulates the global
`_fl_heads` free lists with plain loads and stores, no mutex and no atomics — so two
threads in that window could be handed the **same block**.

The symptom was not a crash at the allocation. It was wrong data in the dedup table: a
message arriving under another sender's sequence number and correctly rejected as a
duplicate, surfacing as an intermittent

```
FAIL: every strictly-increasing message from sender-a is accepted
FAIL: no message was wrongly dropped as a duplicate
```

— which reads like a defect in the dedup logic, the one part of this path 2.6.0 had just
audited. Under heavier contention it **faulted** instead of failing an assertion.

⚠ **2.6.0's reentrancy fix was correct and is untouched.** It made the dedup table's
mutation safe. This is a second, independent race in the same function, in an allocation
that happens *after* that mutex is dropped — which is why auditing the locking again
would never have found it. The fix allocates the 16 bytes inside the critical section, a
section that already walks the subscriber list.

Measured, 40 concurrent instances of `tests/test_core.tcyr`:

| build | failures |
|---|---|
| before | **4 / 40**, one a core dump |
| after | **0 / 40** |

A single run passes either way; only contention separates them, which is why this reached
CI rather than a local test sweep.

### Fixed — the reentrancy test was measuring the allocator, not the relay

`test_relay_receive_is_reentrant` built its 400 messages per worker **inside** the worker
threads, with `fl_alloc`. The two workers therefore raced the allocator, and the test
could fail for a reason unrelated to `relay_receive`'s reentrancy. Messages are now built
up front on the calling thread and the workers only read them, so the test measures the
invariant it names.

Filed upstream as
`cyrius/docs/development/issues/2026-08-10-fl-alloc-is-not-thread-safe-and-says-nothing.md`:
`lib/freelist.cyr` documents neither the constraint nor a safe variant, and it ships
beside `thread.cyr`.

### Changed

- **Toolchain pin 6.5.14 → 6.5.18.**
- **`[deps.sigil]` 3.12.6 → 3.12.7.**
- **`sakshi` moved from `[deps.sakshi]` into `[deps].stdlib`, at 2.4.10.**

  That git pin was **defensive**, and the thing it defended against is gone. It existed
  because sigil's own manifest declared `[deps.sakshi]`, and `cyrius deps` overlays a git
  dep's resolution on top of the `lib sync --full` snapshot — so left implicit, sigil
  silently downgraded `lib/sakshi.cyr` on every build behind an unnamed "1 bundled lib(s)
  differ" warning. **sigil 3.12.7 dropped that dep**, so there is nothing to counteract:
  `patra` reaches majra as a *stdlib* module from the snapshot, not as a git dep, so its
  manifest is never consulted. majra's `src/` calls no sakshi symbol and none of the four
  bundles reference one.

  ⚠ **Do not re-add a `[deps.sakshi]` here to "pin" it.** On a library that publishes
  bundles, a git dep makes `distlib` reclassify the module out of the **stdlib leaves**,
  dropping it from the `.deps` sidecars and breaking clean-room consumers — kavach hit
  exactly that and had to revert it.

### Verified

- **241 assertions, 0 failures** across all four suites, including `tests/test_live.tcyr`
  (36) run against **real Redis and PostgreSQL** in Docker rather than skipped — the
  containers, and the `pg_hba.conf` rewrite the CI job performs, were stood up locally so
  the live path was actually exercised.
- `cyrius bench` clean.
- All four `dist/` bundles regenerated — umbrella **and** the `backends` / `admin` /
  `signed` profiles. ⚠ A bare `cyrius distlib` writes only `dist/majra.cyr`; each profile
  needs its own `cyrius distlib <name>`, and skipping them ships a bundle stamped with the
  previous version.
- **40 concurrent instances of `test_core`, 0 failures**, against 4/40 before the fix.
- `lib/sakshi.cyr` holds at **2.4.10 through a build**, with no shadow warning.

## [2.6.0] — 2026-08-08

**`relay_receive` was not reentrant, and three smaller relay defects alongside
it.** All four were reported by agnosai, which drives majra's relay from a
100-worker `sandhi_server_run_pooled` pool. Minor bump rather than patch: two
new public functions and one appended stats field.

### Fixed — `relay_receive` raced itself (Critical for threaded consumers)

Two independent problems, either one sufficient to corrupt a dedup decision:

- **It stashed its arguments and dedup state in FILE-SCOPE globals** —
  `_recv_r`, `_recv_msg`, `_dedup_map`, `_dedup_key`, `_dedup_seq`. Their own
  comment said they "predate cc5", were a cc3 local-clobbering workaround, and
  were kept because removing them "would require a structural refactor". That
  refactor is this release: they are parameters, and the globals are gone.
- **It took no lock at all**, while every other mutating entry point
  (`relay_send`, `relay_subscribe`, `relay_evict_stale_dedup`) locked `r + 40`.
  So the `seen` map was mutated unsynchronised even setting the globals aside.

`relay_receive` now holds the mutex across the dedup decision, the eviction
sweep and the counter updates, then **releases it before the subscriber
fan-out** — the same shape 2.5.3 gave `pubsub_publish`, so a slow or full
subscriber channel cannot block an unrelated receive.

**Verified by a threaded test, not by inspection.** `test_relay_receive_is_reentrant`
runs two workers with distinct sender ids, 400 messages each, strictly
increasing sequences — so with correct per-call state there is no interaction
and every receive must be accepted. Against the pre-fix code it fails
reproducibly (3/3 runs) on `no message was wrongly dropped as a duplicate`:
the race made real messages look like replays.

Also removed: `_relay_check_dedup`, dead since `relay_receive` inlined its
logic — referenced only by the comment that justified the globals.

### Fixed — `is_broadcast` was computed and thrown away

`relay_receive` derived whether a message was a broadcast and then returned the
bare message, so a consumer could not tell a broadcast from a direct message
without re-inspecting the envelope.

**Added `relay_receive_ex`**, returning an `IncomingMessage` (16 B:
`incoming_is_broadcast`, `incoming_msg`). `relay_receive` is unchanged in
behaviour and return type — it now delegates and drops the flag — so existing
consumers keep working.

### Added — sequence-gap detection

A gap means at least one message from a sender was lost in transit. The message
is still delivered; the gap is what a caller needs to request a resend.

- **`relay_last_seq(r, from)`** — the last sequence seen from a sender, or `-1`
  if unknown. Taken under the lock.
- **`sequence_gaps`** in `relay_stats`, counted when `seq != last + 1`, and also
  when a *first* message from a new sender arrives at `seq != 1`.
- A duplicate is **not** counted as a gap — it increments `duplicates_dropped`,
  as before.

⚠ **`relay_stats` grew from 40 to 48 bytes, with `sequence_gaps` APPENDED at
offset 40.** Offsets 0–32 are unchanged, so a reader built against 2.5.x still
reads the right fields; `test_relay_stats_layout_unchanged` pins each one.

### Documented — bounded dedup opens a replay window

`relay_set_max_dedup` evicts the least-recently-seen sender when the table
overflows, and evicting a sender forgets its last-seen sequence — so that
sender's already-delivered messages become acceptable again and are fanned out a
second time. This is **off by default** (`relay_new` sets `0` = unbounded) and
that default is correct for a strict deliver-once contract; the behaviour is now
stated at the call site rather than left to be discovered.

### Changed — toolchain and dependencies

- `cyrius` **6.5.10 → 6.5.14**. Three-step resolve, 107 files.
- `[deps.sigil]` **3.12.1 → 3.12.6** — five releases of RSA fixes, including the
  PKCS#1 v1.5 and PSS **authentication bypasses** (a forged signature verifying)
  that 3.12.3–3.12.6 closed. majra reaches sigil through `ipc_encrypted` and the
  TLS path, so this is not optional.
- `[deps.sakshi]` stays 2.4.8 — already what the 6.5.14 fold carries
  (hash-verified identical).

### Verification

`test_core` **142 passed / 0 failed** (was 112 — 30 new assertions), plus
`test_backends` 42/42 and `test_patra_queue` 17/17. The **full soak set** was run
because this touches relay dedup: `soak_relay` (dedup correct, eviction
bounded), `soak_queue`, `soak_pubsub`, `soak_heartbeat` — all OK. All four dist
profiles regenerated and verified to carry the new API.

⚠ **Pre-existing and NOT fixed here:** `cyrius distlib`'s self-check reports
`undefined variable 'CLOCK_MONOTONIC'` in the generated bundles
(`src/envelope.cyr:37` uses it; `lib/syscalls.cyr:40` includes the platform file
that defines it). This is **not** a consumer-visible defect — a program that
includes `dist/majra.cyr` builds and links fine, verified — and it reproduces on
2.5.3 with 8 errors, so it predates this release. Worth its own investigation.

## [2.5.3] — 2026-07-28

**Two silent data-loss races and a namespace-isolation bypass in the routing
core.** This is the first release in the 2.5 line to change `src/` logic — all
four dist bundle bodies move. Every fix below was reproduced with a probe
before the change and re-run after: the probes are the acceptance criteria, and
the durable ones are now in-tree as regression assertions. **321/321 CI**
(150 core + **112** expanded, up from 96 + 42 backends + 17 patra_queue) +
3/3 fuzz + 4/4 soak + **36/36 live**.

The trigger was a third-party report that "majra's pubsub subscribe path is
broken", filed with no repro. It was right, for a reason the reporter didn't
identify — and the same root cause was also eating queue jobs.

### Fixed
- **`pubsub_subscribe` could hand a caller a channel that was never registered
  (silent, ~0.1-0.9% under contention).** All three subscribe entry points ran
  `chan_new` + `_sub_new` **before** taking the hub mutex. `chan_new` is safe —
  it uses `alloc`, which carries a CAS spinlock — but `_sub_new` uses
  `fl_alloc`, and `lib/freelist.cyr` pops its size-class free list with a plain
  load/store pair and **no lock at all**. Two concurrent subscribers could
  therefore be handed the *same* 16-byte subscriber block; both wrote it, the
  vec received the same pointer twice, and one caller walked away with a live
  channel that no subscriber entry pointed at. That caller's `chan_recv` blocks
  **forever**, and `pubsub_publish` counted the aliased subscriber twice so the
  delivered count concealed it. Measured: **1-7 orphaned channels per 800**
  concurrent subscribes, 5 of 8 runs affected; **0 across 10 runs** after
  moving the lock above the allocations. Regression test:
  `test_pubsub_concurrent_subscribe`.
- **`mq_enqueue` silently lost jobs under concurrency — the same class, worse
  blast radius.** It performed `queue_item_new` (an `fl_alloc`), `_next_job_key()`,
  and `fl_alloc(72)` all before locking, and `_next_job_key()` increments the
  `_mq_next_job_id` global with a plain read-modify-write. Two enqueues could
  take the **same job key**, and the second `map_set` overwrote the first job
  with no error anywhere. Measured: **788-796 of 800** jobs surviving, 3 of 6
  runs affected; **800/800 across 6 runs** after extending the existing mutex to
  cover key generation and both allocations. Regression test:
  `test_managed_queue_concurrent_enqueue`.
- **A lagging subscriber froze the entire hub, including unrelated topics and
  `pubsub_subscribe` itself.** `pubsub_publish` held the hub mutex across
  `chan_send`, which **blocks** when a subscriber's 64-slot channel is full — so
  the publisher parked inside the critical section. Publishes to other topics
  with empty channels blocked; `pubsub_subscribe` on a brand-new topic blocked.
  Measured behind a single slow-but-well-behaved consumer: publish latency on an
  unrelated, always-empty topic went **4.7us → 10.7ms avg / 213ms worst**, versus
  the ~1us/op in `docs/architecture/overview.md`. Publish now snapshots each
  subscriber list as a `(data, len)` pair under one short lock and walks it
  unlocked — safe because `vec_push` grows into a *new* bump-allocated buffer
  and never frees the old one, and pushes only append. `hashed_channel_send` had
  the identical shape and got the same treatment. Regression test:
  `test_pubsub_no_head_of_line_block` (it hangs rather than fails if this
  regresses — the honest signal for a liveness bug).
- **`pubsub_publish` over-reported `delivered` on closed channels.**
  `chan_send` returns −1 for a closed channel; the count incremented anyway.
  Now only a `chan_send` returning 0 counts.

### Changed — pattern matching (behavior change, read this)
- **`#` and `+` are now honored only when they occupy a whole level.**
  Previously both were matched anywhere in a token, so a pattern could escape
  its namespace prefix: **`"tenant-a#"` matched `"tenant-a-evil/secret"`** and
  `"sensors/temp+"` matched `"sensors/temperature"`. `namespace_wildcard(ns)`
  builds exactly `"<prefix>/#"`, so a single dropped `/` turned tenant isolation
  into a prefix scan over other tenants. `#` must additionally be the final
  character (MQTT-3.1.1 §4.7.1.2); anywhere else it is now a literal byte.
- **`"<prefix>/#"` now also matches the bare topic `"<prefix>"`**, per
  MQTT-3.1.1 §4.7.1.2 ("`sport/#` also matches the singular `sport`, since `#`
  includes the parent level"). Previously it did not.
- These two items **change matching semantics**, which `docs/development/semver.md`
  treats as off-limits for a PATCH. They ship in a patch anyway because the old
  behavior is a defect against the module's own documented "MQTT-style" contract
  and the first item is a security bug — but a consumer that (deliberately or
  accidentally) relied on mid-token wildcards will see subscriptions stop
  matching. 8 new assertions in `test_pubsub_pattern_matching_extended` pin the
  new semantics.

### Performance
- **Net neutral after two optimization passes; no regression >10%.** 17 targets
  × 7 trials, pre-fix vs post-fix, compared on min *and* median. The naive
  correct version cost **+110% on `pattern_exact`** and **+40% on
  `pubsub_publish_nosub`** — the former from computing wildcard alignment on
  every character, the latter from a `map_get` (string hash) per loop iteration.
  Both were restructured: alignment is checked inside each wildcard branch so a
  literal byte costs what it always did, and publish snapshots once instead of
  re-resolving the map per subscriber. Final: `pattern_exact` **−2.4%**,
  `pubsub_publish_nosub` **+0.3%**, `pubsub_1sub_publish` **+0.3%**. The one
  residual is `pattern_wildcard_#` at **+4ns** (+8.9% min / +11.1% median) —
  that is the level-alignment check itself, and it is the price of the
  isolation fix.

### Distribution
- All four bundle **bodies** change (first `src/` logic change in the 2.5 line):
  `majra.cyr` 3,187 → **3,284** lines, `majra-signed.cyr` 3,333 → **3,430**,
  `majra-admin.cyr` 3,320 → **3,417**, `majra-backends.cyr` 4,788 → **4,885**.
  The `signed` and `admin` `.deps` sidecars gain `alloc`, which those profiles
  now reference directly.

## [2.5.2] — 2026-07-28

**Toolchain pin `6.4.62` → `6.4.83` + sigil `3.11.1` → `3.12.1` (latest) +
sakshi pinned forward `2.4.3` → `2.4.6`, and a `cyrius bench` repair.** No
majra source-logic change: the four dist bundle **bodies stay byte-identical**
(the whole `git diff dist/` is four banner lines, 2.5.1 → 2.5.2; the `.deps`
sidecars regenerate identically). Full matrix re-ran clean under the new pin —
**305/305 CI** (150 core + 96 expanded + 42 backends + 17 patra_queue) +
**3/3 fuzz** + **4/4 soak** + **17/17 bench** targets.

The 6.4.62 → 6.4.83 span leaves majra's surface alone: the `lib sync --full`
snapshot holds at **99 files**, `cyrius.lock` holds at **99 hashes + 1
commit-pin**, and `cyrius lint` output is byte-identical across all 23 `src/`
files under the two toolchains (both linters run against the same tree, 104
lines of output, zero diff). One toolchain change is visible in-tree, via the
stdlib snapshot's bundled sakshi — see below.

### Changed
- Toolchain pin `6.4.62` → `6.4.83`; `[deps.sigil]` tag `3.11.1` → `3.12.1`.
  sigil's `dist/sigil.cyr` grows 25,391 → **26,254 lines**. majra's sigil
  footprint is unchanged at six symbols — `ed25519_{init,sign,verify}`
  (`src/signed_envelope.cyr`) + `aes_gcm_{global_init,encrypt,decrypt}`
  (`src/ipc_encrypted.cyr`); the constant-time pk compare is still stdlib
  `ct_eq_bytes_lens`. `core` and `admin` pull no sigil.
- **The two pins are an atomic move: the crypto profiles now floor at cyrius
  ≥ 6.4.64.** sigil 3.12.1 stopped hardcoding its crypto-bank thread-local slot
  (`_SIGIL_CBANK_SLOT = 8` at 3.11.1) and now allocates it dynamically —
  `_SIGIL_CBANK_SLOT = -1` plus a CAS-gated `thread_local_alloc()`. That symbol
  does not exist in the 6.4.62 stdlib snapshot (`TLOCAL_MAX_SLOTS = 16`, no
  allocator); it first appears in **6.4.64** (`TLOCAL_MAX_SLOTS = 128`).
  Verified by building the same consumer against both sigil bundles on both
  snapshots. So **sigil 3.12.1 cannot be paired with cyrius 6.4.62** — the build
  fails with `refusing to emit binary with N reachable undefined function(s)`.
  sigil's own comment says "requires cyrius >= 6.4.65"; 6.4.64 is where the
  symbol lands, so 6.4.65 is conservative-safe. majra's builds were never at
  risk (`tests/test_backends.tcyr` pulls `lib/tls.cyr` → `lib/thread_local.cyr`
  ahead of sigil), but **downstream consumers of `majra-signed` /
  `majra-backends` are** — see the README note below.
- **README's consumer include contract was incomplete, and is now verified
  rather than asserted.** The dist bundles are pure `src/` concatenation with
  **zero `include "lib/…"` lines**, so the consumer supplies every stdlib module
  both majra *and sigil* reach into — but the README only ever named `lib/ct.cyr`
  and (for admin/backends) `lib/sandhi.cyr`. Building a clean consumer against
  each shipped bundle shows `signed` additionally needs `thread_local`, `io`,
  `fs`, `chrono`, `bayan`, `keccak`, `random`; `admin` needs `net`, `io`,
  `chrono`, `async`, `dynlib`, `fdlopen`, `sakshi`, `random` + `tls` before
  `sandhi`; `backends` needs the union. README now carries the per-profile table.
  **`lib/thread_local.cyr` was already required at sigil 3.11.1** (for
  `thread_local_{init,get,set}`) — that gap is pre-existing, not new here.
- **New explicit `[deps.sakshi]` block, pinned to the published latest
  (`2.4.6`).** sakshi reaches majra's compilation unit only transitively (patra
  for the durable queue, sigil for its logging floor) — but sigil's own manifest
  declares `[deps.sakshi] tag = "2.4.3"`, and `cyrius deps` overlays that
  resolution *on top of* the `lib sync --full` snapshot, which ships 2.4.6 under
  the 6.4.83 pin. Left implicit, every build **downgraded** `lib/sakshi.cyr` and
  printed `./lib/ shadows version-pinned … sakshi 2.4.3 (pinned: 2.4.6)`.
  Declaring it at the top level pins the resolution forward and the warning is
  gone. The span is backward-compatible for majra: 2.4.4 is purely additive
  (128-bit W3C trace-id), 2.4.5 fixes the agnos `_sk_open` `O_RDWR`→`AO_WRONLY`
  fold (a real read-path bug on the agnos target), 2.4.6 is a pin catch-up.
  `cyrius.lock`'s commit-pin moves `2.4.3` → `2.4.6`; the hash count is unchanged.

### Fixed
- **`cyrius bench` / `cyrius audit` could not compile `benches/bench_all.bcyr`.**
  Both resolve the manifest `[deps].stdlib` list into the compilation unit —
  which includes `tls` and `sandhi` — while the bench entry point included
  neither `fdlopen` (called by `lib/tls.cyr`) nor `async` (called by sandhi). The
  driver stopped at `error: refusing to emit binary with 4 reachable undefined
  function(s)`, so `cyrius bench` reported `0 passed, 1 failed` without running a
  single benchmark. The entry point now carries the same explicit toolchain
  includes the test entry points already had (`async`, `dynlib`, `fdlopen` — see
  `tests/test_backends.tcyr`). **This was pre-existing, not a 6.4.83
  regression** — reproduced identically at the 2.5.1 state with
  `CYRIUS_HOME` pinned to 6.4.62. CI was unaffected because it builds benches
  via `cyrius build --no-deps benches/*.bcyr`, which never injects the manifest
  stdlib set; the breakage was confined to the `bench`/`audit` convenience path
  the release process actually leans on.

### Docs
- **[`cyrius-quirks.md`](docs/development/cyrius-quirks.md) §6 rewritten — it was
  describing 6.1.x behavior that no longer holds.** The entry claimed an
  undefined symbol is *always* a warning + runtime `ud2`. The toolchain now
  splits on reachability: a **reachable** call site is a hard `error: refusing
  to emit binary with N reachable undefined function(s)` and **no binary is
  written**, while an **unreachable** one still warns and emits the `ud2`.
  Verified empirically at both 6.4.62 and 6.4.83 — this is a stale-doc fix, not
  a 6.4.83 change. The entry also now records that reachability is computed over
  whatever the *driver* injects, so a green CI (`--no-deps`) does not imply
  `cyrius audit` compiles — the trap this release's bench fix walked into.
- §7 gained the snapshot-shadowing rule (a `lib sync --full` copy can be
  silently downgraded by a `cyrius deps` overlay carrying an inherited tag) and
  its stale `cyrius lib sync` invocations were corrected to `--full`; same
  correction in [`testing.md`](docs/guides/testing.md), which still had the
  pre-6.4.x form. §5's "latest sigil" reference caught up 3.7.10 → 3.12.1.
- [`threat-model.md`](docs/development/threat-model.md) had two pre-existing
  stale claims: the Crypto-trust-boundary line still cited the **sigil 3.7.8**
  pin (four bumps behind) and Supply Chain still said "one first-party dep".
  Both corrected; the latter now also notes that a transitive dep whose version
  is inherited from another manifest is not a version majra controls.
- `state.md` / `dependency-watch.md` / `roadmap.md` / `doc-health.md` /
  `README.md` / `CLAUDE.md` refreshed for the new pins.

### Verified
- 150 core + 96 expanded + 42 backends + 17 patra_queue = **305/305, 0 failed**.
- 3/3 fuzz harnesses (500 iters × 10s timeout), 4/4 soak suites.
- **Live integration: 36/36, 0 failed** — 7 Redis + 4 PostgreSQL categories
  against `redis:7-alpine` + `postgres:16-alpine`. (`state.md` had recorded 32
  for this suite; `docs/guides/testing.md` had the correct 36. Corrected.)
- Clean-consumer builds against all four shipped bundles (`core`, `signed`,
  `admin`, `backends`) — each compiles and runs from an entry point that has
  only the documented include set, which is how the README table above was
  derived rather than asserted.
- `cyrius vet src/main.cyr` → 27 deps, 0 untrusted, 0 missing;
  `cyrius deny src/main.cyr` → 27 deps, 0 violations; `cyrius fmt --check`
  clean across `src/` + `tests/` + `fuzz/` + `benches/`.
- Cold rebuild from scratch (`rm -rf build lib && lib sync --full && deps &&
  build --no-deps`) passes, and `cyrius deps --verify` reports **99 verified,
  0 failed** against the committed lockfile. The sakshi commit-pin
  (`bfc127f8…`) matches GitHub's `2.4.6` tag object, and the resolved
  `lib/sigil.cyr` hashes identical to `dist/sigil.cyr` at sigil's `3.12.1` tag
  — so the local `path = "../sigil"` resolution and CI's git resolution agree.
- **Benchmarks: no regression.** 17 targets × 7 trials on each pin (6.4.62
  baseline vs 6.4.83), compared on both min and median: every delta lands
  within **±3.4%**, none over the 10% flag threshold. The eye-catching
  single-run swings (`pattern_wildcard_+` "+24%", `barrier_cycle` "+13%") were
  run-to-run noise — the same 6.4.83 binary produced both 85 ns and 118 ns for
  `pattern_exact` — which is why the comparison is distribution-based.

## [2.5.1] — 2026-07-13

**Toolchain pin `6.3.15` → `6.4.62` + sigil `3.9.8` → `3.11.1` (latest) + a
sigil-footprint review.** No majra source-logic change: the four dist bundle
**bodies stay byte-identical** (only the version banner moves 2.5.0 → 2.5.1).
Full matrix re-ran clean under the new pin — **305/305 CI** (150 core + 96
expanded + 42 backends + 17 patra_queue) + **3/3 fuzz** + **4/4 soak**.

The cyrius 6.3.15 → 6.4.62 span is almost entirely agnos syscall wrappers,
the async-runtime target split, and DX diagnostics — nothing touching majra's
surface. Two toolchain changes are visible in-tree:
- **`cyrius lib sync` default is now the declared `[deps].stdlib` *subset*
  (40 files); the whole snapshot is `--full` (99 files).** CI + release
  already invoke `cyrius lib sync --full`; the CLAUDE.md quick-start was
  corrected to match. `cyrius.lock` carries **99** resolved-file hashes.
- **Per-profile `distlib` `.deps` sidecars re-subsetted** (cyrius 6.4.48 fix +
  the 6.3.32 built-in `std` group). The three profile sidecars drop `fmt`/
  `syscalls` (now implied by the always-resolved `std` group) and `assert`
  (test-only, unreferenced by the bundles); `signed`/`admin` additionally drop
  `alloc`, while `backends` keeps `alloc` (referenced directly by its extra
  modules). The `.cyr` bodies are unchanged; regeneration is idempotent, so
  the CI freshness gate stays green.

### Sigil-footprint review (`[lib.<type>]` per-primitive profiles)
sigil 3.11.0 added twelve per-primitive `[lib.<type>]` distlib profiles
("pull only the crypto you need"). majra's **entire** sigil surface is six
symbols — `ed25519_{init,sign,verify}` (`src/signed_envelope.cyr`) and
`aes_gcm_{global_init,encrypt,decrypt}` (`src/ipc_encrypted.cyr`); the
constant-time pk compare is stdlib `ct_eq_bytes_lens`, **not** sigil. The
`core` and `admin` profiles correctly pull **no** sigil.
- **majra keeps the full `dist/sigil.cyr`.** Its only local sigil consumer
  (`tests/test_backends.tcyr`) exercises *both* primitives, and the two narrow
  closures `sigil-ed25519.cyr` + `sigil-aes.cyr` (~2k lines each) **overlap on
  121 functions** (Ed25519 uses SHA-512 internally; both share sigil's u256
  field arithmetic + crypto-scratch + random floor). Combined they emit 121
  "last-definition-wins" duplicate-fn warnings — noisier and more fragile than
  the full bundle's single *deduplicated* closure (which resolves clean). sigil
  publishes no `dist/sigil/index.cyml`, so the clean `modular = [...]` dedup
  path is unavailable. The per-primitive win is real only for a **single**-
  primitive consumer — a `signed`-only downstream (e.g. secureyeoman) should
  pull `dist/sigil-ed25519.cyr` (~2k lines) instead of the full 25,391-line
  bundle. Recorded in [`dependency-watch.md`](docs/development/dependency-watch.md).
- The bump also banks sigil **3.9.9**'s crypto-bank thread-local-slot fix
  (`_SIGIL_CBANK_SLOT` moved 0 → 8): slot 0 collided with **patra**'s SQL
  scratch slot, corrupting state in a process that links *both* — exactly the
  `backends` profile (sigil crypto + `patra_queue`).

### Fixed
- **Undersized `var X[N]` buffers in the test/soak harnesses (same class the
  2.5.0 audit fixed in `src/`, missed in the non-CI files).** A function-local
  `var X[N]` is **N bytes**, so a 16-byte `struct timespec` written into
  `var ts[2]` (2 bytes) overflows. Since cyrius 6.3.13 moved `var X[N]` locals
  onto the guarded thread stack, `tests/soak/soak_heartbeat.cyr`'s phase-B
  offline-eviction sleep was silently corrupting its own node count →
  **`FAIL B: nodes prematurely evicted after cycle 1`** (the soak set is not in
  the default CI pass, so it went uncaught at 2.5.0 despite already being live
  at 6.3.15). Every over-written buffer is now sized to the bytes it holds:
  `soak_heartbeat.cyr` + `test_core.tcyr` `ts[2]→ts[16]`; `test_backends.tcyr`
  `key[4]→key[32]` (×2), `nonce[2]→nonce[12]`, `buf[2]→buf[4]`. All four soak
  suites now pass (was 3/4). An adversarial review pass empirically pinned the
  underlying rule and corrected [`cyrius-quirks.md`](docs/development/cyrius-quirks.md) §4:
  a **function-local** `var buf[N]` is **N bytes**, but a **module-level/global**
  `var buf[N]` is **N × 8 bytes** (N `i64` slots) — so the shipped globals
  (`redis_backend.cyr` `_resp_buf[512]` = 4096 B, `error.cyr` `_err_msg_buf[64]`
  = 512 B) are correctly sized and were *not* touched.

### Changed
- Toolchain pin `6.3.15` → `6.4.62`; `[deps.sigil]` tag `3.9.8` → `3.11.1`.

## [2.5.0] — 2026-06-30

**agnos target support for the core pub/sub engine** (base-stack agnos-readiness
migration, tier 1 — the shared blocker under bote/t-ron/hoosh). majra had **zero**
`CYRIUS_TARGET_AGNOS` guards, so its core engine failed to compile on `--agnos`
(`undefined variable SYS_FUTEX`). The core (`dist/majra.cyr`) is now agnos-clean:

- **`barrier.cyr` / `queue.cyr`** — the `futex(FUTEX_WAIT/WAKE)` fast-path (no such
  syscall on agnos, and `SYS_FUTEX`/`FUTEX_*` are Linux-only stdlib constants) is
  now `#ifndef CYRIUS_TARGET_AGNOS`-guarded. On agnos the wait becomes a
  `sys_sched_yield()` spin-yield (cooperative scheduler) and the wake is a no-op —
  correct producer/consumer + barrier semantics on the single-core model.
- **`envelope.cyr`** — `time_now_ns` uses `sys_uptime_ms()` (#40, monotonic) on
  agnos instead of `clock_gettime` (#228, out of the frozen 0-63 range); UUID
  generation uses `sys_getrandom` (#45) instead of the Linux `getrandom` (#318).
- **`dag.cyr`** — retry backoff uses `sys_sleep_ms()` (#41) on agnos instead of
  `nanosleep` (#35, = `sysinfo` on agnos → mis-dispatch).
- **`ipc.cyr`** — AF_UNIX domain-socket transport (in the core bundle) fail-closes
  on agnos (`ipc_bind`/`ipc_accept`/`ipc_connect` → `Err(ERR_IPC)`), keeping the raw
  Linux socket numbers (41/42/43/49/50) off the agnos target.

Toolchain pin `6.2.11` → `6.3.15`. Host build byte-identical (all changes are
additive `#ifdef` branches). Core dist verified agnos-clean (`SYS_FUTEX`
references are all `#ifndef`-guarded; no raw `228`/`318`/`35`).

**Known residual (non-core):** `patra_queue.cyr` — the optional persistent-queue
backend — pulls `patra`, whose `lib/patra.cyr` still references `SYS_LSEEK`
unguarded on agnos. `patra_queue` is **excluded from the default `dist/majra.cyr`**
(core) profile, so no consumer that pulls the core engine (bote/t-ron/hoosh) is
affected; it only blocks a full `--agnos` build of the majra daemon + the
`backends` profile. Tracked for the patra migration.

### Fixed
- **Undersized array-local buffer overflows (host crash under cyrius ≥ 6.3.13).**
  Several `var X[N]` locals were too small for the bytes written into them:
  `var ts[2]` (2 bytes) for a 16-byte `struct timespec` (`envelope.cyr`
  `time_now_ns`, `dag.cyr` backoff, `main.cyr`), `var buf[2]` for 16 random bytes
  (`envelope.cyr` `uuid_generate`), and 1-byte frame headers written 2–4 bytes
  (`ipc.cyr`, `ws.cyr`, `postgres_backend.cyr`). A function-local `var X[N]` is
  **N bytes**, so these overflowed. It was *latent* before cyrius **6.3.13**, when
  local arrays lived in a shared global/BSS buffer (the overflow scribbled adjacent
  globals harmlessly); 6.3.13 moved `var X[N]` locals onto the **thread stack**
  (with a `PROT_NONE` guard page), so the same overflow now smashes the stack →
  `SIGSEGV`. Surfaced as a `test_core` segfault in `test_relay_skip_routing` (it
  calls `time_now_ns`) the moment the pin moved to 6.3.15. Every buffer is now
  sized to the bytes actually written. `test_core` **96/96**, `test_patra_queue`
  **17/17** green.

### Added
- agnos (`CYRIUS_TARGET_AGNOS`) support for the core engine (barrier/queue/
  envelope/dag/ipc): futex→sched_yield, clock→uptime_ms, getrandom→#45,
  nanosleep→sleep_ms, AF_UNIX IPC fail-closes.

### Changed
- Toolchain pin `6.2.11` → `6.3.15`.

## [2.4.7] — 2026-06-15

Cyrius toolchain minor bump **6.1.35 → 6.2.11** (first move onto the
6.2.x line) plus a routine dependency bump **sigil 3.7.10 → 3.7.14**
(latest). No majra source-logic change; the four distribution bundle
bodies are byte-identical to 2.4.6 (only the version banner moves). The
6.2.x stdlib snapshot grew the lib-sync set **88 → 97 files**, and
sigil 3.7.14 rolls transitive **agnosys 1.3.2 → 1.4.3**. All 305 CI
assertions + 3 fuzz harnesses + 4 soak suites pass under the new
toolchain.

### Changed

- **Cyrius toolchain pin 6.1.35 → 6.2.11** (`cyrius.cyml [package].cyrius`).
  First step onto the 6.2.x line; stdlib / codegen fixes pulled in via
  `cyrius lib sync` + `cyrius deps`. The lib-sync snapshot is now 97
  `.cyr` files (was 88 under 6.1.35).
- **sigil 3.7.10 → 3.7.14** (`[deps.sigil]`). Routine patch bump tracking
  latest. Transitive **agnosys 1.3.2 → 1.4.3**. The four bundle bodies
  stay byte-identical — sigil's `signed`/`backends` surface is unchanged
  across 3.7.10 → 3.7.14.
- **`cyrius.lock`** now carries SHA-256 over **97** resolved files (was
  88), reflecting the larger 6.2.x stdlib snapshot. CI's
  `cyrius deps --verify` enforces the match.

## [2.4.6] — 2026-06-11

Cyrius toolchain refresh within the 6.1.x line. Pin **6.1.24 → 6.1.35**,
and a routine dependency bump **sigil 3.7.8 → 3.7.10** (latest). No
majra source-logic change; the four distribution bundle bodies are
byte-identical to 2.4.5 (only the version banner moves). The one
mechanical adjustment the toolchain forced: `bigint` was dropped from
the cyrius 6.1.35 stdlib snapshot (94 → 88 files), and majra never
called it — sigil 3.x bundles its own `u256_*` field arithmetic — so
its lone stale `include` and the `[deps] stdlib` hint entry were
removed. All 305 CI assertions + 3 fuzz harnesses + 4 soak suites pass
under the new toolchain.

### Changed

- **Cyrius toolchain pin 6.1.24 → 6.1.35** (`cyrius.cyml [package].cyrius`).
  Eleven patch-level cyrius releases of stdlib / codegen fixes pulled in
  via `cyrius lib sync` + `cyrius deps`.
- **sigil 3.7.8 → 3.7.10** (`[deps.sigil]`). Routine patch bump now that
  sigil tracks latest under the cyrius 6.x toolchain (the 2.9.0 asm-NI
  pin was retired at 2.4.5). Transitive **agnosys holds at 1.3.2**. The
  four bundle bodies stay byte-identical — sigil's `signed`/`backends`
  surface is unchanged across 3.7.8 → 3.7.10.
- **`bigint` removed from the stdlib surface.** The cyrius 6.1.35 stdlib
  snapshot dropped `lib/bigint.cyr` (snapshot 94 → 88 files). majra had
  no `big_*` call sites — `tests/test_backends.tcyr` carried a stale
  `include "lib/bigint.cyr"` (a leftover from before sigil 3.x bundled
  its own `u256_*` ops) and `cyrius.cyml [deps] stdlib` listed `bigint`
  as a hint. Both removed; `cyrius deps` no longer errors on the missing
  module. `cyrius.lock` now carries **88** hashes (was 94).

### Verified

- Core (main.cyr smoke): **150/150**.
- `tests/test_core.tcyr`: **96/96**.
- `tests/test_backends.tcyr`: **42/42** — `aes_gcm_roundtrip`,
  `encrypted_ipc`, `signed_envelope`, `admin` all green on the sigil
  3.7.10 surface under cyrius 6.1.35.
- `tests/test_patra_queue.tcyr`: **17/17**.
- Fuzz (heartbeat/pubsub/queue): clean. Soak (queue/pubsub/relay/
  heartbeat): clean. All four dist bundles regenerated at v2.4.6
  (bodies byte-identical to 2.4.5; only the version banner moved).

## [2.4.5] — 2026-06-10

Cyrius 6.x migration. Toolchain pin **5.10.44 → 6.1.24**, and with the
6.x compiler the long-standing sigil crypto-NI blocker finally clears:
sigil moves **2.9.0 → 3.7.8** (latest), the first sigil bump since the
2.4.0 line. No majra API, ABI, or wire-format drift; the four
distribution profiles keep their public surface. All 305 CI assertions
+ 3 fuzz harnesses + 4 soak suites pass under the new toolchain.

### Changed

- **Cyrius toolchain pin 5.10.44 → 6.1.24** (`cyrius.cyml [package].cyrius`).
- **sigil 2.9.0 → 3.7.8** (`[deps.sigil]`). The 2.9.0 pin existed solely
  to dodge the AES-NI / Ed25519-NI `[rbp-N]` asm-offset SIGILL on cyrius
  5.10.x. Under cyrius 6.x that whole failure class is gone — sigil's NI
  asm migrated to the `param_load` pseudo (cyrius 6.0.67+), so the latest
  release rides the toolchain cleanly. Transitively rolls **agnosys 1.0.4
  → 1.3.2** (zero `SYS_OPEN` refs — the dormant aarch64 cross-build
  blocker is resolved as a side effect).
- **Build workflow: `cyrius lib sync` now precedes `cyrius deps`, and
  builds pass `--no-deps`.** Cyrius 6.x split stdlib provisioning
  (`cyrius lib sync` copies the version-pinned 94-file snapshot into
  `./lib/`) from git-dep resolution (`cyrius deps`). A bare `cyrius deps`
  leaves a partial `./lib/` that omits the toolchain modules
  agnosys/sandhi reach into (`slice`, `tls`), and cyrius 6.1.x compiles
  an unresolved call to a runtime-trapping `ud2` rather than failing the
  build — so the omission surfaces as a SIGILL, not a link error.
  `cyrius.lock` now carries 94 hashes (was 3). CI + release workflows
  updated.

### Migrated

- **`src/admin.cyr` → sandhi server API.** The HTTP server surface was
  renamed `http_*` → `sandhi_server_*` in the cyrius 6.x stdlib reorg
  (`http_send_status` → `sandhi_server_send_status`, `http_server_run` →
  `sandhi_server_run`, etc. — same signatures). The `HTTP_*` status
  constants are unchanged. The admin/backends bundles carry the new
  calls; consumers of those profiles must include `lib/sandhi.cyr`.
- **`src/signed_envelope.cyr`: `ct_eq` → `ct_eq_bytes_lens`.** sigil
  retired its bundled `ct_eq` at 3.0.2; the constant-time dual-length
  compare now comes from the stdlib `lib/ct.cyr`. signed/backends
  consumers must include `lib/ct.cyr`.
- **Test/fuzz entry-point include surface widened** for the cyrius 6.x
  stdlib split: `tests/test_backends.tcyr` adds ct/chrono/async/sakshi/
  dynlib/fdlopen/tls; `tests/test_patra_queue.tcyr` and
  `fuzz/fuzz_queue.fcyr` add the `thread` (mutex moved off `sync.cyr`'s
  twin) / `src/metrics.cyr` includes they were transitively relying on.

### Verified

- Core (main.cyr smoke): **150/150**.
- `tests/test_core.tcyr`: **96/96**.
- `tests/test_backends.tcyr`: **42/42** — `aes_gcm_roundtrip`,
  `encrypted_ipc`, `signed_envelope`, and `admin` all green on the
  sigil 3.7.8 surface under cyrius 6.1.24 (these are exactly the paths
  that ud2-SIGILL'd before the `ct_eq` / lib-sync fixes).
- `tests/test_patra_queue.tcyr`: **17/17**.
- Fuzz (heartbeat/pubsub/queue): clean. Soak (queue/pubsub/relay/
  heartbeat): clean. All four dist bundles regenerated at v2.4.5.

## [2.4.4] — 2026-05-11

Cyrius toolchain refresh. No source change; no API, ABI, or
wire-format drift. All 305 CI assertions + 3 fuzz harnesses + 4
soak suites pass under the new pin. Sigil stays held at 2.9.0 —
upstream P1 ([sigil asm stack-frame drift](https://github.com/MacCracken/sigil/blob/main/docs/development/issues/2026-05-10-cyrius-510-asm-stack-frame-drift-breaks-ni-paths.md))
is still open at sigil 3.1.1 (the 5/11 sigil patch was the
stdlib annotation pass, not the NI-path fix).

### Changed

- **Cyrius toolchain pin bumped 5.10.34 → 5.10.44** (`cyrius.cyml [package].cyrius`).
  Ten patch-level cyrius releases worth of stdlib / codegen
  bugfixes pulled in via `cyrius deps`. `cyrius.lock` unchanged
  — sigil/sakshi/agnosys all resolve to the same git tags
  (2.9.0 / 2.0.0 / 1.0.0).
- **Dist bundles regenerated** at v2.4.4. Bundle bodies are
  byte-identical to 2.4.3; only the version banner line moved.
  Sizes unchanged: `dist/majra.cyr` 3127 lines / 85 KB,
  `dist/majra-signed.cyr` 3273 lines / 90 KB,
  `dist/majra-admin.cyr` 3259 lines / 90 KB,
  `dist/majra-backends.cyr` 4727 lines / 137 KB.

### Verified

- Core (main.cyr smoke): **150/150**.
- `tests/test_core.tcyr`: **96/96**.
- `tests/test_backends.tcyr`: **42/42** — including
  `signed_envelope`, `aes_gcm_roundtrip`, and `encrypted_ipc`,
  which sit directly on the sigil 2.9.0 surface and would have
  SIGILL'd at the first asm dispatch had the toolchain bump
  perturbed the reference paths.
- `tests/test_patra_queue.tcyr`: **17/17**.
- Fuzz (`cyrius fuzz`): **3/3** harnesses pass (heartbeat / pubsub / queue).
- Soak: **4/4** (queue 5k ops, pubsub 2000 topics, relay dedup +
  eviction, heartbeat 100 nodes × 20 cycles + auto-eviction).
- `cyrius lint src/main.cyr`: 0 warnings.
- `cyrius vet src/main.cyr`: 27 deps, 0 untrusted, 0 missing.
- `cyrius fmt src/main.cyr --check`: clean.

## [2.4.3] — 2026-05-10

`patra_queue` retire-the-workarounds patch. No API or wire-format
change; all 305 assertions still pass. Cleans up the only meaningful
piece of tech debt the 2.4.2 toolchain bump exposed.

### Changed

- **`src/patra_queue.cyr` now uses server-side SQL** for its three
  hot paths. patra (resolved via the cyrius stdlib at v1.9.3 now,
  not the 1.1.1 the workarounds were written against) supports
  `WHERE`, `ORDER BY`, `LIMIT`, and the `COUNT`/`MAX` aggregates:
  - `_pq_load_next_id`: `SELECT MAX(id) FROM jobs` — single-row
    aggregate, no full-table scan to find the largest id at open.
  - `patra_queue_dequeue`: `SELECT * FROM jobs WHERE status = 0
    ORDER BY priority ASC, id ASC LIMIT 1` — the dequeue ordering
    (lower priority number = higher priority, ties broken by id)
    is now server-side. Drops the ~30-line client-side scan + sort.
  - `_pq_count_where_status`: `SELECT COUNT(*) FROM jobs WHERE
    status = N` — single-int aggregate result instead of
    fetching every row to bump a counter.
  Behaviour preserved against `tests/test_patra_queue.tcyr`
  (17/17). Useful at queue sizes where the prior O(n) scans were
  starting to matter; correct at any size.
- **`tests/test_patra_queue.tcyr`** ported from raw `syscall(SYS_UNLINK, ...)`
  to the `sys_unlink()` helper — same arch-portability cleanup as
  `src/ipc.cyr` got in 2.4.2.

## [2.4.2] — 2026-05-10

Toolchain + dep refresh. No source API changes; no consumer-visible
behaviour drift. Brings majra onto the same cyrius/sigil floor as
the rest of the first-party tree (agnosys 1.2.4, agnostik 1.2.1,
libro 3.0.1-track).

### Changed

- **Cyrius toolchain pin bumped 5.4.17 → 5.10.34.** Matches the
  current first-party floor (agnosys/agnostik). Notable upstream
  changes spanning this range: arch-peer include resolution now
  expects `~/.cyrius/versions/<V>/lib` (5.10.9+) — CI installer
  updated accordingly; richer fmt/lint/vet/capacity surfaces;
  DCE (`CYRIUS_DCE=1`) available for release binaries; raised
  fixup cap; stdlib `ct_eq_bytes` family (the prerequisite for
  sigil's 3.0.2 `src/ct.cyr` retirement).
- **Sigil dep held at 2.9.0.** Investigated 2.9.5 and 3.1.0 — both
  fail under cyrius 5.10.34 with SIGILL inside different inline-asm
  hot paths (2.9.5: ed25519; 3.1.0: aes-gcm). The asm blocks in
  sigil 2.9.5+ hardcode `[rbp-N]` parameter offsets that match
  cyrius's pre-5.5 stack-frame layout but drift under 5.10.x's
  expanded prologue. 2.9.0 keeps the software AES + reference
  ed25519 paths (no architecture-specific asm dispatch), so it
  rides through the toolchain bump unchanged. Re-evaluate once
  sigil ships an AES-NI/ed25519 path that emits cyrius-stable
  asm or migrates off raw byte arrays. Filing the offset-drift
  upstream as an issue.
- **`lib/` is no longer committed.** Added `/lib/` to `.gitignore`;
  the directory is repopulated by `cyrius deps` from the
  version-pinned manifest. Matches agnosys / agnostik / yukti /
  patra convention. Prevents stale stubs from prior cyrius
  versions sitting in tree.
- **HTTP server surface moved from vendored copy to stdlib `sandhi`.**
  The old `lib/http_server.cyr` (committed in-tree during the M1
  fold-out window) is gone. `src/admin.cyr` and
  `tests/test_backends.tcyr` now pull `HTTP_BAD_REQUEST` /
  `http_send_status` / `http_server_run` from `lib/sandhi.cyr`,
  which is the cyrius stdlib bundle of sandhi 1.3.3 (folded into
  the stdlib at the M6 milestone). `tls` added to `[deps] stdlib`
  because sandhi references `TLS_EARLY_DATA_ACCEPTED` at parse
  time — without it, cyrius's deps-aware build can't validate
  the dep graph.
- **`src/ipc.cyr` ported to `sys_unlink()`** (was raw
  `syscall(SYS_UNLINK, ...)`). The portable helper picks the right
  syscall per target arch; raw `SYS_UNLINK` is x86_64-only and
  blocks cross-builds. Code-hygiene change — keep using the helpers
  on either side of the syscall boundary so a future aarch64 build
  isn't blocked by majra's own code.
- **aarch64 cross-build is NOT wired into CI.** Tried it; blocked
  downstream-of-the-sigil-pin: with `[deps.sigil] = "2.9.0"` we get
  agnosys 1.0.4 transitively, and that agnosys version's
  `lib/agnosys.cyr:791` uses raw `syscall(SYS_OPEN, ...)` (x86_64-only;
  aarch64 Linux uses `SYS_OPENAT`). The 5.10.34 cc5_aarch64 errors on
  the undefined symbol even with `CYRIUS_DCE=1`. **Note: agnosys
  mainline (1.2.4) has zero `SYS_OPEN` refs** — the bug was fixed
  upstream long ago. We just can't pick up the fixed agnosys without
  bumping past sigil 2.9.0, which is gated on the asm-stack-frame
  drift issue (see roadmap "Waiting on upstream"). When the sigil
  P1 lands, agnosys rolls forward transitively and the aarch64 build
  unblocks. All majra consumers run x86_64 server-side; no blocker
  for shipping 2.4.2 without an aarch64 artifact.
- **CI installer fetches the source archive at the version tag** for
  `lib/` (the stdlib snapshot). 5.10.x release tarballs ship `bin/`
  + `deps/` only — no `lib/`. The official `install.sh` covers this
  via a source bootstrap (`git clone` + self-host build), but CI
  doesn't need the bootstrap path; fetching the tagged source archive
  and copying `lib/` from it is the minimal-cost equivalent.
- **CI / release modernized.** Adopted the agnosys/agnostik pattern:
  versioned `~/.cyrius/versions/<V>/lib` toolchain layout (required
  by 5.10.9+ for arch-peer include resolution), `cyrius deps` step,
  `cyrius.lock` hash verification (best-effort until the lockfile
  lands in-tree), aarch64 cross-build (best-effort when
  `cc5_aarch64` ships), all four `cyrius distlib` profiles in the
  freshness gate, fmt-by-diff (drift detection works around the
  `--check` no-op in cyrius 5.9+).
- **CLAUDE.md** — cyrius pin reference + sigil tag refreshed; quirks
  list trimmed for the cc5 5.10.x floor; lib/ now described as
  resolved-by-`cyrius deps` rather than vendored-in-tree.

## [2.4.1] — 2026-04-20

Docs + soak-test cleanup cycle. No API changes; no new deps.

### Added
- **Three new soak targets** — `soak_pubsub` (2000-topic dispatch), `soak_relay` (dedup correctness + eviction under `max_dedup`), `soak_heartbeat` (register/heartbeat/deregister + auto-eviction). All pass cleanly on 5.4.17. See `tests/soak/README.md`. Completes the soak-test infrastructure seeded in 2.4.0.

### Changed
- **Docs sweep across the tree** — README (v2.4.x module map + 4 dist profiles + sigil-dep note), CLAUDE.md (305-assertion matrix, cc5 5.4.17 quirks, new `map_new_str` guidance), `docs/architecture/overview.md` (new modules + 4-profile matrix), `docs/development/dependency-watch.md` (first-party sigil dep per-profile), `docs/development/threat-model.md` (rows for signed_envelope, admin, patra_queue), `docs/guides/testing.md` (current 341 assertions with separate `test_patra_queue` entry).
- **Roadmap** — QUIC + AES-NI paired as the next sigil arc (sigil 2.10 or 2.9.1 will bundle X25519 + AES-NI dispatch wiring). HKDF-as-gap note removed (shipped in sigil 2.9.0).

## [2.4.0] — 2026-04-20

Engineering-backlog minor release. All four roadmap items shipped;
additive-only (no breaking changes to the 2.3.x surface).

### Changed
- **Cyrius toolchain pin bumped to 5.4.17** (was 5.4.12-1 at start of 2.4.0-dev cycle). Brings in: (a) the `lib/hashmap.cyr` Str-key fix (5.4.14) — new `map_new_str()` + content-derived `hash_str_v`; resolves the ~3% collision rate surfaced by majra's own soak test and filed as `cyrius/docs/development/issues/stdlib-hashmap-str-key-collision.md`; (b) refreshed `lib/fnptr.cyr` and `lib/toml.cyr`; (c) bundled `lib/sigil.cyr` now 2.9.0.
- **Sigil dep bumped 2.8.4 → 2.9.0** (`cyrius.cyml` `[deps.sigil]`, `lib/sigil.cyr` refreshed). 2.9.0 adds HKDF (RFC 5869) and stages the AES-NI scaffold; majra's AES-GCM surface is unchanged on the wire, and the software AES-GCM path still runs (AES-NI is deferred at the sigil layer pending the cc5 inline-asm codegen fix scheduled for 5.5.x — filed at `cyrius/docs/development/issues/inline-asm-stores-silently-drop-when-fn-included.md`).
- **`src/queue.cyr`** switched from `map_new()` to `map_new_str()` for the managed-queue job map. Soak test's `mq_job_count` invariant is now authoritative (was informational-only under the hashmap bug). All 305 assertions pass.

### Added

- **Soak-test infrastructure** (`tests/soak/`) with `soak_queue.cyr`
  as the first target — 5k-round managed-queue lifecycle stress.
  Flushed out a real upstream cyrius stdlib bug along the way:
  `hash_str` in `lib/hashmap.cyr` expects a cstr but is routinely
  called with Str struct pointers (via `map_set(m, str_from_int(id),
  ...)`) — produces ~3% collision rate. Filed upstream at
  `cyrius/docs/development/issues/stdlib-hashmap-str-key-collision.md`.
  Soak test reports the `mq_job_count` (map-backed) discrepancy
  informationally and asserts on counter-backed `mq_total_completed`
  for the authoritative invariant. `tests/soak/README.md` documents
  the workflow.

- **Sigil-signed envelopes** (`src/signed_envelope.cyr`) — Ed25519
  signatures over a deterministic canonical encoding of envelope
  fields (`id_hi|id_lo|timestamp|to_kind|len-prefixed from|to_name|
  payload`). API: `signed_envelope_new(e, sk, pk)` /
  `signed_envelope_verify(se, expected_pk)`. Verify codes: 0 ok,
  1 bad input, 2 pk mismatch, 3 invalid signature. 9 assertions
  in `test_backends` — clean roundtrip, tamper detection, identity
  binding via `expected_pk`.

- **HTTP admin/metrics endpoint** (`src/admin.cyr`) — read-only
  observability surface over `lib/http_server.cyr`. Routes: `/health`,
  `/fleet` (JSON fleet stats), `/ratelimit` (JSON ratelimiter stats).
  Localhost-only by default; NO auth, NO mutation. Operator-facing,
  intended behind a reverse proxy for anything beyond a single host.
  5 assertions in `test_backends` — handler wiring and JSON body
  content. Socket-accept loop test belongs in `test_live` (follow-up).

- **Patra-backed persistent queues** (`src/patra_queue.cyr`) — durable
  alternative to the in-memory managed queue. Single `jobs` table
  in a `.patra` file, survives process restart. API:
  `patra_queue_new(path)` / `patra_queue_enqueue(q, priority, payload)`
   / `patra_queue_dequeue(q)` / `patra_queue_complete(q, id)` /
  `patra_queue_fail(q, id)` plus queued/running/completed counts.
  Priority matches `src/queue.cyr` convention (CRITICAL=0 highest,
  BACKGROUND=4 lowest). 17 assertions in a new `test_patra_queue`
  entry point (separate from `test_backends` to stay under the cc5
  16384 fixup cap) — enqueue, priority-ordered dequeue, complete,
  and reopen-with-persistence verified.

- **Two new dist profiles** to keep the default bundle lean:
  - `[lib.signed]` → `dist/majra-signed.cyr` (core + signed envelopes,
    requires sigil at consume-time) — 3215 lines
  - `[lib.admin]` → `dist/majra-admin.cyr` (core + admin endpoint) —
    3201 lines

### Tests (all suites on 5.4.12-1)

- core (`./build/majra`): 150 pass
- expanded (`tests/test_core.tcyr`): 96 pass
- backends (`tests/test_backends.tcyr`): 42 pass (was 25 in 2.3.1, +17 from
  signed_envelope + admin)
- patra_queue (`tests/test_patra_queue.tcyr`): 17 pass (new entry point)
- **Total: 305 assertions, up from 271 in 2.3.1** (+34)
- Fuzz: 3/3 clean, bench 17/17 clean
- Soak: `soak_queue` runs 5k ops to completion (flags the hashmap
  informational metric as expected)

### Notes

- The patra_queue dequeue and filter paths scan all rows client-side
  because patra 1.1.1 returns a null result set for queries with a
  `WHERE` clause (verified; works for WHERE without problem once given
  the right syntax but our column-list SELECTs returned null for
  reasons that looked schema-dependent — kept the SELECT * + client
  filter path for now; revisit when patra gains a more tolerant SQL
  parser or we adopt column indices directly).
- Admin endpoint is **localhost-only by design** — binding to 0.0.0.0
  without a fronting proxy that handles auth is a misuse.



## [2.3.1] — 2026-04-20

Patch release: wires sigil 2.8.4's real AES-256-GCM into `src/ipc_encrypted.cyr`
(the 2.3.0 stub was non-functional — no downstream consumer was relying on
the previous plaintext-in-base64 behavior), and rolls the Cyrius toolchain
pin forward through the 5.4.9–5.4.12-1 arc. Tests 267 → 271 (+4 from a
revived multi-threaded `cbarrier_arrive_and_wait` case that crashed under
5.4.8 and was fixed upstream in 5.4.10).

### Changed
- **Cyrius toolchain pin bumped to 5.4.12-1** (was 5.4.8 when 2.3.0 shipped). Brings in four upstream fixes: (a) the `_thread_spawn` inline-asm clone trampoline in `lib/thread.cyr` (5.4.10) that fixes the RBP/child-stack race crashing multi-threaded `cbarrier_arrive_and_wait` — see cyrius `docs/development/issues/majra-cbarrier-arrive-and-wait-crash.md` (filed by majra 2.3.0); (b) an aarch64 SP-alignment fix in the same trampoline (5.4.11, LDP-pair load instead of two LDRs to avoid SIGBUS); (c) the `cyriusly` version-manager script + arch-peer syscalls packaging restored in 5.4.12 (5.4.11 release tarballs dropped `cyriusly` from `bin/`); (d) the bundled `lib/sigil.cyr` now reliably resolves to 2.8.4 in 5.4.12-1 (5.4.10 and 5.4.12 shipped stale 2.8.3 snapshots — being fully addressed in the 5.4.x closeout by removing hardcoded-version multi-sourcing). majra independently vendors `lib/sigil.cyr` at 2.8.4 per the `[deps.sigil]` pin, so the stdlib bundle version isn't load-bearing here.

### Fixed
- **Multi-threaded `cbarrier_arrive_and_wait` now works.** `tests/test_core.tcyr` revives the 3-thread blocking test that was stubbed-out with a non-blocking-only fallback under 5.4.8. Expanded suite: 92 → 96 assertions. Removed the local `tests/repro_aaw_crash.cyr` — fixed upstream.

### Added
- **Real AES-256-GCM** in `src/ipc_encrypted.cyr` — the crypto path is no longer a stub. Wires in sigil 2.8.4's `aes_gcm_encrypt` / `aes_gcm_decrypt` (NIST SP 800-38D, constant-time tag verification, key zeroization on close).
- **sigil vendored as a dep** — `cyrius.cyml` gains `[deps.sigil] tag = "2.8.4"` pointing at `dist/sigil.cyr`; `lib/sigil.cyr` (bundled ~5.8k lines) is committed so CI doesn't need `cyrius deps` resolution for the backends profile.
- **AES-GCM roundtrip test** in `tests/test_backends.tcyr` — encrypts, decrypts with valid tag, and decrypts with a flipped-bit tag to confirm the AEAD contract (error + zeroed plaintext) holds through the wire layer. Backend suite: 20 → 25 assertions.

### Changed
- **Wire format for encrypted IPC** changed from `base64(nonce || plaintext_stub)` to `nonce(12) || ciphertext(N) || tag(16)` — the real GCM shape, no base64 overhead. Incompatible with any prior (stub-era) frames, but there were no such frames in production: the prior impl was plaintext-in-base64 and never semantically secure.
- **Removed stub AES S-box** from `src/ipc_encrypted.cyr` (was 32 of 256 bytes, never functional). Sigil owns the full FIPS-197 S-box now.
- **`encrypted_ipc_close`** now zeroes the 32-byte key buffer before close (defense-in-depth; was leaving the PSK in memory).

### Docs
- **`docs/development/roadmap.md`** — AES-256-GCM moves from "Open Items" (AES-NI stub) to shipped-via-sigil. AES-NI hardware acceleration remains deferred at the sigil layer (pending Cyrius inline asm).

## [2.3.0] — 2026-04-19

Brings majra onto the modern Cyrius 5.4.x manifest + distribution
convention. No runtime behavior change; this is the scaffold
refresh libro did in its 1.1.0 → 2.0 arc, catching majra up.

### Changed
- **Cyrius toolchain pinned to 5.4.8** (cc5), up from 3.2.6 (cc3). 14-minor jump pulls in: `\r` escape, negative literals, compound assignment, undefined-function-as-error, 16384 fixup cap (up from 8192), and the PE-aware backend from 5.4.8.
- **Manifest `cyrius.toml` → `cyrius.cyml`** — matches first-party convention (libro, yukti, cyrius, sakshi, patra, sigil). Now uses `[package] / [build] / [lib] / [lib.backends] / [deps]` sections. `version = "${file:VERSION}"` makes `VERSION` the single source of truth.
- **CI toolchain resolution**: `.github/workflows/{ci,release}.yml` no longer hardcode `CYRIUS_VERSION`. They grep the pin out of `cyrius.cyml` at install time, same shape as libro / yukti.
- **`scripts/version-bump.sh`** simplified — `cyrius.cyml` uses `${file:VERSION}` so there's nothing to sed in the manifest after a bump.

### Added
- **`dist/majra.cyr`** (core engine, ~3k lines) and **`dist/majra-backends.cyr`** (~4.2k lines, adds redis / postgres / ipc_encrypted / ws). Produced by `cyrius distlib` (default) and `cyrius distlib backends` respectively. Consumers (daimon, AgnosAI, hoosh, sutra, stiva) pick which surface to pull via `[deps.majra] modules = ["dist/majra.cyr" | "dist/majra-backends.cyr"]`. Same distribution contract as libro — see `CLAUDE.md` § Distribution Contract.
- **`[lib.backends]` profile** in `cyrius.cyml` — bundles the 4 backend modules alongside the core 15 for consumers that want the full surface.
- **CI manifest-completeness gate** — asserts every `include "src/*.cyr"` in `src/main.cyr` is listed under `[lib] modules`. Mirrors libro's guard; prevents silently shipping a bundle missing a module.
- **CI dist-freshness gate** — regenerates both bundles and fails if `git diff dist/` is non-empty. Bundles must be regenerated and committed alongside any `src/` change.
- **Release asset**: both `dist/*.cyr` bundles now attached to the GitHub Release alongside the source tarball and `build/majra` binary.

### Docs
- **`CLAUDE.md` rewritten** — dropped cc3-era quirks that are resolved under cc5 (`\r`, negative literals, `+=`, fixup cap, `map_get`-after-`map_set`). Added the distribution contract and CI gates. Build commands reflect `cyrius.cyml` / `cyrius distlib`.
- **`README.md` updated** — `v2.3.0` header, `[deps.majra]` integration snippet, build section reflects `dist/` bundles. Removed the `0 - priority` idiom from the Redis quickstart (cc5 supports negative literals).
- **`docs/architecture/overview.md`** — added "Distribution profiles" table explaining `dist/majra.cyr` vs `dist/majra-backends.cyr`; backends section renamed to `[lib.backends] profile only`; cc3-era "clobbers locals" principle rewritten to reflect cc5 improvement.
- **`docs/development/roadmap.md`** — relay dedup + barrier `arrive_and_wait` moved to "revisit under cc5" (cc3 root cause expected to be fixed); added patra 1.1.1 integration and `lib/http_server.cyr` evaluation items.
- **Relocated stale benchmark dumps** — `benchmark-rustvcyrius2.md` + `benchmarks.md` moved from repo root into `docs/benchmarks/`. Empty `programs/` directory removed.

### Source modernization (cc5 idioms)
- **`src/redis_backend.cyr`** — `_sb_crlf` now uses `str_builder_add_cstr(sb, "\r\n")`; dropped the byte-13/byte-10 `store8` hack and its 4-line scratch buffer. Replaced `return 0 - 1;` with `return -1;`.
- **`src/dag.cyr`** — `map_set(in_degree, sid, 0 - 1)` → `map_set(in_degree, sid, -1)`.
- **`src/main.cyr`** — backend-module include comment reframed: the split is now a distribution-profile decision, not a fixup-cap workaround (cap is 16384 on cc5, up from 8192 on cc3).

### Stdlib refresh
- **17 stdlib modules re-vendored from Cyrius 5.4.8** — `alloc`, `args`, `base64`, `bench`, `chrono`, `fmt`, `fnptr`, `hashmap`, `http`, `json`, `math`, `patra`, `sakshi`, `str`, `string`, `toml`, `vec`. `sakshi_full.cyr` kept as-is (not in upstream).

### Repo hygiene
- **`.gitignore` pruned** — removed Rust-era entries (`/target/`, `criterion/`, `proptest-regressions/`, `supply-chain/.cache/`, `lcov.info`, `tarpaulin-report.html`, `fuzz/target/`) that remained after the 2.0 Rust→Cyrius port. Added `.claude/`.

## [2.2.0] — 2026-04-09

### Changed
- **Cyrius toolchain updated to v3.2.6** (cc3 compiler)
- **Stdlib synced to v3.2.6** — updated `hashmap.cyr`, `hashmap_fast.cyr`, `json.cyr`, `string.cyr`
- **`map_count` → `map_size`** across all source modules (17 call sites) — uses new idiomatic alias
- **Chained `if/break` fix** in `postgres_backend.cyr` — uses compound `||` conditions per cc3 3.2.6 fix
- **Bench file extension**: `bench_all.cyr` → `bench_all.bcyr` for `cyrius bench` auto-discovery

### Added
- **New stdlib modules from 3.2.6**:
  - `patra.cyr` — structured storage, SQL queries, transactions, SHA-256
- **New stdlib functions**:
  - `map_get_or(m, key, default)` / `fhm_get_or(m, key, default)` — get with default value
  - `map_size(m)` / `fhm_size(m)` — count aliases
  - `strstr(haystack, needle)` — substring search

### Fixed
- `json.cyr` upstream fix: chained `if/break` inside while loops (broken in cc3 < 3.2.6)

## [2.1.1] - 2026-04-09

### Changed
- Cyrius toolchain pinned to v3.2.5 (cc3 compiler, minimum version)

## [2.1.0] — 2026-04-09

### Changed
- **Cyrius stdlib synced to v3.2.1** — vendored `lib/` updated from 28 to 35 modules, all existing modules refreshed to upstream
- **Binary size**: 93 KB → 108 KB (expanded stdlib)
- **Build tooling references**: `cc2` / `cyrb` → `cyrius` across README, CONTRIBUTING, dependency-watch docs
- **Test runner**: fixed benchmark invocation (direct build+run instead of `cyrius bench`)

### Added
- **7 new stdlib modules** vendored from Cyrius 3.2.1:
  - `sakshi.cyr` / `sakshi_full.cyr` — structured logging/tracing (v0.8.0, enum-based log levels)
  - `base64.cyr` — base64 encode/decode
  - `chrono.cyr` — timestamp formatting and parsing
  - `csv.cyr` — RFC 4180 CSV parser/writer
  - `hashmap_fast.cyr` — optimised hashmap variant
  - `http.cyr` — minimal HTTP/1.0 client
- **Upstream stdlib improvements** pulled into 9 existing modules:
  - `assert.cyr` — `assert_lt`, `assert_gte`, `assert_lte`, `assert_nonnull`
  - `io.cyr` — file locking: `file_lock`, `file_unlock`, `file_trylock`, `file_lock_shared`
  - `string.cyr` — `atoi()` for string-to-integer parsing
  - `regex.cyr` — bugfix: `str_replace` now uses `str_data`/`str_len` correctly
  - `str.cyr` — bugfix: `str_join` uses `str_builder_add` for Str separators
  - `syscalls.cyr` — inotify wrappers: `sys_inotify_init`, `sys_inotify_add_watch`, `sys_inotify_rm_watch`
  - `hashmap.cyr` — `map_iter` support via fnptr
  - `callback.cyr` — syscalls include for timing
  - `tagged.cyr` — `option_print`/`result_print` support

### Fixed
- Stale `cc2`/`cyrb` references in documentation (README.md, CONTRIBUTING.md, dependency-watch.md)
- Test runner benchmark command (`cyrius bench` → direct build+run of `benches/bench_all.cyr`)

## [2.0.0] — 2026-04-08

**Full port from Rust to Cyrius.** All 19 modules re-implemented from scratch with zero external dependencies.

### Changed
- **Language**: Rust → Cyrius (compiled via `cc2`, statically linked)
- **Build system**: Cargo → `cyrb` / direct `cc2` compilation
- **Dependencies**: 25 Rust crates → 0 (Cyrius stdlib only)
- **Binary output**: library crate → standalone executable (~93 KB)
- **Generics**: `T: Send + Clone + Serialize` → `i64` (pointer to heap struct)
- **Traits**: `MajraMetrics`, `Transport`, `WorkflowStorage` → function pointer vtables
- **Async/await**: tokio → threads + mutexes + futex wait/wake
- **DashMap**: → mutex-protected hashmap
- **Floating point**: `f64` rate tokens → fixed-point i64 (x1000 scaling)
- **UUID**: `uuid` crate → 128-bit random via `getrandom` syscall
- **Timestamps**: `chrono` → `clock_gettime(CLOCK_MONOTONIC)` nanoseconds

### Added
- **Redis backend** (`redis_backend.cyr`) — full RESP2 protocol implementation over TCP: SET/GET/DEL, sorted sets (ZADD/ZPOPMIN/ZCARD), PUBLISH, HSET/HGET, EVAL, KEYS, SETEX, EXPIRE
- **PostgreSQL backend** (`postgres_backend.cyr`) — wire protocol v3: startup, cleartext auth, simple query, row parsing, workflow table DDL/CRUD
- **WebSocket** (`ws.cyr`) — RFC 6455: SHA-1 implementation (RFC 3174), base64 encode/decode, WebSocket handshake (Sec-WebSocket-Accept), frame send/recv with masking, ping/pong
- **Encrypted IPC** (`ipc_encrypted.cyr`) — AES-256-GCM framing with nonce management, base64 wire encoding, key rotation. Crypto stubs ready for AES-NI (x86_64) and aarch64 intrinsics
- **295 test assertions** across 4 suites: core (144), expanded (92), backends (25), live (36)
- **17 benchmarks** covering all major operations
- **2 examples**: managed_queue, pubsub_tiers
- **Test runner**: `tests/test.sh` runs all suites + benchmarks

### Removed
- **QUIC transport** — deferred until sigil crypto port (TLS 1.3 dependency)
- **SQLite persistence** — no SQLite binding in Cyrius
- **Prometheus metrics** — replaced by generic function pointer vtable
- **Logging module** — `println` suffices

### Known Issues
- Cyrius compiler local variable clobbering across function calls — mitigated via globals
- Relay dedup and barrier `arrive_and_wait` affected by hashmap lookup issue in nested call contexts
- No `\r` escape in Cyrius string literals — RESP/HTTP/WebSocket use raw byte 13

## [1.0.4]

### Changed
- **License changed from AGPL-3.0-only to GPL-3.0-only** — updated `Cargo.toml`, `deny.toml`, `README.md`, `CONTRIBUTING.md`, `CLAUDE.md`, and `LICENSE` file
- **Dependencies updated** — 25 packages bumped to latest compatible versions (ICU 2.1→2.2, wasm-bindgen 0.2.115→0.2.117, libc 0.2.183→0.2.184, and others)

## [1.0.3]

### Fixed
- **`ws` feature missing `futures-util` dependency** — `ws` feature used `futures_util::{SinkExt, StreamExt}` but did not gate `dep:futures-util`, causing compilation failure when `ws` was enabled without `redis-backend` (which happened to bring `futures-util` in under `full`)

## [1.0.2]

### Changed
- **`redis` dependency upgraded from 0.27 to 1.x** — aligns with redis crate stable 1.0 release. No API changes required; `get_multiplexed_async_connection()`, `AsyncCommands`, `Script::invoke_async()` remain compatible. Consumers pinned to `redis 0.27` via majra can now use `redis 1.x` directly without version conflicts.

## [1.0.1]

### Added
- `EncryptedIpcConnection::rekey()` — key rotation API with nonce counter reset
- `EncryptedIpcConnection::needs_rekey()` / `messages_sent()` — nonce exhaustion tracking (warns at 2^31, errors at 2^32)
- `SlidingWindowLimiter` — approximate sliding-window rate limiter (~5% accuracy of exact, O(1) memory/time per key)
- `WorkflowEngine::resume()` — durable workflow execution: reload step results from storage, skip completed steps, resume from interruption point
- `ConnectionPool::with_circuit_breaker()` — per-endpoint circuit breaker (configurable failure threshold + cooldown)
- `CircuitBreakerConfig`, `CircuitState` — circuit breaker types (Closed/Open/HalfOpen)
- `ConnectionPool::circuit_state()` / `reset_circuit()` — circuit breaker introspection and manual reset
- `Relay::compact_dedup()` — DashMap shrink-to-fit to reclaim dead capacity after eviction
- `RateLimiter::compact()` / `SlidingWindowLimiter::compact()` — DashMap shrink-to-fit
- `NamespacedMetrics` — per-tenant metrics partitioning via prefix delegation
- Subscriber count warning at 40+ receivers per pattern (broadcast quadratic slowdown)
- Cached Redis Lua script SHA for `RedisRateLimiter` (EVALSHA optimization)
- `DirectChannel<T>` — zero-overhead broadcast channel, 73M msg/s, no topic routing
- `HashedChannel<T>` + `TopicHash` — hashed topic routing with coarse timestamp, 16M msg/s
- `TypedPubSub<T>` dual-pipe refactor — exact-topic subscribers use O(1) DashMap lookup (fast path), wildcard-only patterns iterate (slow path)
- 7 new dual-pipe + DirectChannel + HashedChannel benchmarks
- 4 new `SlidingWindowLimiter` tests

### Changed
- `TypedPubSub` internal storage split into `exact_subscriptions` + `pattern_subscriptions` for O(1) exact-topic publish
- `PostgresWorkflowStorage::connect_with_pool_size()` documents pool sizing formula (`cores * 2 + 1`, 10 MB/connection)
- Architecture overview documents three-tier pub/sub, circuit breaker, DashMap fragmentation mitigation

## [1.0.0] — 2026-03-26

**First stable release.** API freeze. Full feature coverage across pub/sub, queues, relay, IPC, heartbeat, rate limiting, barriers, DAG workflows, fleet scheduling, and distributed backends.

### Added

#### DAG workflow engine (`dag` feature)
- `WorkflowEngine<S, E>` — tier-based DAG executor with parallel step scheduling, retry with exponential backoff, and 4 error policies (Fail/Continue/Skip/Fallback)
- `TriggerMode` — `All` (AND) and `Any` (OR) join semantics for dependency resolution
- `WorkflowStorage` trait — db-agnostic async storage for definitions, runs, and step runs
- `StepExecutor` trait — consumer-defined step execution logic
- `InMemoryWorkflowStorage` — DashMap-backed default storage with retention policy (`evict_older_than`, `with_max_runs`)
- `SqliteWorkflowStorage` — SQLite-backed storage (behind `sqlite` feature)
- `topological_sort_tiers()` — modified Kahn's algorithm returning parallelizable tiers with trigger-mode-aware in-degree
- `WorkflowDefinition`, `WorkflowRun`, `StepRun` — full execution tracking types
- `WorkflowContext` — step output accumulation for downstream reference
- Validation: cycle detection, referential integrity for deps and fallbacks
- Cooperative cancellation via `AtomicBool` per run

#### Multi-tenant scoping (`namespace` module)
- `Namespace` — prefix-based tenant isolation for topics, keys, and node IDs
- `topic()`, `key()`, `node_id()`, `pattern()`, `wildcard()` — scoped identifier builders
- `strip_topic()`, `strip_key()` — reverse mapping to extract bare identifiers

#### PostgreSQL storage backend (`postgres` feature)
- `PostgresWorkflowStorage` — `WorkflowStorage` impl backed by `deadpool-postgres` connection pool
- `PostgresQueueBackend` — PostgreSQL persistence for `ManagedQueue` (mirrors `SqliteBackend` API)
- `ManagedQueue::with_postgres()` constructor
- Automatic table creation with `majra_` prefix
- `connect()`, `connect_with_pool_size()`, and `from_pool()` constructors

#### IPC encryption (`ipc-encrypted` feature)
- `EncryptedIpcConnection` — AES-256-GCM wrapper around `IpcConnection` using `ring`
- Pre-shared 256-bit key, monotonic nonce counter per direction
- `send()` / `recv()` encrypt/decrypt JSON payloads transparently

#### WebSocket bridge for pubsub (`ws` feature)
- `WsBridge` — bridges `PubSub` topics to WebSocket clients via `tokio-tungstenite`
- Clients subscribe via `{"subscribe": "pattern"}` JSON handshake
- `WsBridgeConfig` — configurable `max_connections` (default 1024)

#### Distributed rate limiting (`redis-backend` feature)
- `RedisRateLimiter` — distributed token-bucket rate limiter via atomic Redis Lua script
- Auto-expiring keys, compatible API style with in-process `RateLimiter`

#### Distributed heartbeat tracker (`redis-backend` feature)
- `RedisHeartbeatTracker` — cross-instance health coordination via Redis key TTLs
- `register()`, `heartbeat()`, `is_online()`, `get_metadata()`, `list_online()`, `deregister()`

#### Typed pub/sub (`TypedPubSub<T>`)
- `TypedPubSub<T>` — generic, type-safe pub/sub hub with backpressure, replay, and filters
- `BackpressurePolicy` — `DropOldest` (default) or `DropNewest`
- Automatic dead-subscriber cleanup on publish (configurable interval)
- `try_subscribe()` — capacity-checked subscription with `max_subscriptions` limit

#### Rate limiter enhancements
- `evict_stale(max_idle)` — periodic sweep of idle keys
- `RateLimitStats` — `total_allowed`, `total_rejected`, `active_keys`, `total_evicted`

#### Relay enhancements
- `send_request()` / `reply()` — request-response correlation via UUID and oneshot channels
- `evict_stale_dedup(max_idle)` — TTL-based dedup table eviction
- `evict_stale_requests(timeout)` — TTL-based pending request cleanup
- `set_max_dedup_entries()` — configurable dedup table cap with LRU eviction
- `RelayMessage::correlation_id` and `is_reply` fields

#### Observability & logging
- `metrics` module — `MajraMetrics` trait with no-op default and Prometheus implementation
- `NamespacedMetrics` — per-tenant metrics partitioning via prefix delegation
- `logging` feature — structured tracing via `MAJRA_LOG` env var
- Structured `#[instrument]` spans on ManagedQueue operations

#### Distributed primitives
- `AsyncBarrierSet` — async barrier with `arrive_and_wait()` and `AtomicBool` release flag
- `transport` module — `Transport` trait, `TransportFactory`, `ConnectionPool` with stale eviction
- `ConnectionPool::evict_stale(max_idle)` — TTL-based idle connection cleanup

#### Code quality
- `#[non_exhaustive]` on all public enums
- `#[must_use]` on all pure return types
- `#[inline]` on all hot-path accessors
- `///` doc comments on every public item
- `Counter` and `evict_from_dashmap` utilities

#### Repository infrastructure
- GitHub Actions CI (10-job pipeline) and release workflow
- LICENSE, CONTRIBUTING.md, SECURITY.md, CODE_OF_CONDUCT.md
- Makefile, `deny.toml`, `codecov.yml`, `rust-toolchain.toml`
- Fuzz targets (queue, pubsub, heartbeat)
- `supply-chain/` (cargo-vet), `scripts/version-bump.sh`
- `benchmarks.md` — 3-point trend tracking
- `docs/development/dependency-watch.md` — pinned versions and upgrade paths
- Live Redis integration test (`redis_live_full_lifecycle`) covering pub/sub, queue, rate limiter, heartbeat
- Live PostgreSQL integration test (`postgres_live_workflow_storage`) covering workflow CRUD
- 220 tests (unit + integration + doc-tests), 25+ benchmarks

### Changed
- `matches_pattern()` rewritten to iterative zero-allocation with inline depth tracking
- `ManagedQueue::dequeue()` releases tiers lock before DashMap mutation
- `ManagedQueue::cancel()` drops DashMap guard before awaiting tiers lock
- `RateLimiter` internals swapped from `Mutex<HashMap>` to `DashMap`
- `Relay` dedup map swapped to `DashMap`, stats to `AtomicU64`
- `ConnectionPool::acquire()` drops lock before async connect
- `PostgresWorkflowStorage::connect_with_pool_size()` — configurable pool size (was hardcoded to 16)
- Replay buffer fast-path for exact topic subscriptions (O(1) vs O(n) pattern scan)

### Fixed
- `AsyncBarrierSet::arrive_and_wait()` missed-wakeup race
- `TypedPubSub::publish()` delivered counter accuracy under `DropNewest`
- SQLite `persist()` no longer panics on serialisation failure
- IPC `write_frame` uses `u32::try_from` to prevent silent truncation

## [0.22.3] — 2026-03-22

### Changed
- Version bump for stiva 0.22.3 ecosystem release

## [0.21.3] - 2026-03-21

### Added

#### Thread safety
- `ConcurrentPriorityQueue<T>` — async-aware wrapper with `Notify`-based blocking dequeue
- `ConcurrentHeartbeatTracker` — `DashMap`-backed tracker with all `&self` methods
- `ConcurrentBarrierSet` — `DashMap`-backed barrier manager
- Compile-time `Send + Sync` assertions on all public types

#### Managed queue (`ManagedQueue<T>`)
- `ResourceReq` / `ResourcePool` — GPU-aware dequeue filtering
- `ManagedQueueConfig` — max concurrency enforcement
- `JobState` enum — `Queued → Running → Completed / Failed / Cancelled`
- `ManagedItem<T>` — lifecycle-tracked queue item
- `QueueEvent` — broadcast events on state transitions
- TTL-based eviction via `evict_expired()`
- `sqlite` feature — `SqliteBackend` persistence with WAL mode

#### Fleet & heartbeat
- `GpuTelemetry`, `FleetStats`, `EvictionPolicy`
- `register_with_telemetry()`, `heartbeat_with_telemetry()`, `fleet_stats()`

#### Error types
- `MajraError::InvalidStateTransition`, `ResourceUnavailable`, `Persistence`

### Changed
- `RateLimiter` and `Relay` internals to `DashMap` + `AtomicU64`

## [0.21.0] - 2026-03-21

### Added
- `envelope` — Universal message envelope with Target routing
- `pubsub` — Topic-based pub/sub with MQTT-style wildcard matching
- `queue` — Multi-tier priority queue with DAG dependency scheduling
- `relay` — Sequenced, deduplicated inter-node message relay
- `ipc` — Length-prefixed framing over Unix domain sockets
- `heartbeat` — TTL-based health tracking with Online → Suspect → Offline FSM
- `ratelimit` — Per-key token bucket rate limiter
- `barrier` — N-way barrier synchronisation with deadlock recovery
- `error` — Shared error types (MajraError, IpcError)
- Feature-gated modules: default = pubsub + queue + relay + heartbeat

[Unreleased]: https://github.com/MacCracken/majra/compare/2.12.0...HEAD
[1.0.4]: https://github.com/MacCracken/majra/compare/v1.0.3...v1.0.4
[1.0.3]: https://github.com/MacCracken/majra/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/MacCracken/majra/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/MacCracken/majra/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/MacCracken/majra/compare/v0.22.3...v1.0.0
[0.22.3]: https://github.com/MacCracken/majra/compare/v0.21.3...v0.22.3
[0.21.3]: https://github.com/MacCracken/majra/compare/v0.21.0...v0.21.3
[0.21.0]: https://github.com/MacCracken/majra/releases/tag/v0.21.0
