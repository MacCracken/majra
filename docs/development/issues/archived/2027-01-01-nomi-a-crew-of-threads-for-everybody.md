# A crew of threads for everybody — RESOLVED

**Status:** ✅ **RESOLVED in majra 2.14.0** (2027-01-02, pin 6.8.9). Was 🟡 **OPEN**.
**Resolution:** `src/crew.cyr` and `dist/majra-crew.cyr`, with the six functions under the names below and nomi's behaviour: the same bits for any number of
threads, 0 as a crew, awake between `up` and `down`. Its tests are `tests/test_crew.tcyr`, on the shipped bundle, and it runs on x86_64, aarch64 and riscv64 (qemu),
Windows (wine) and agnos (QEMU). Three things are more than nomi's copy has: a job within a task and a second thread with the same crew no longer hang, a job
may have any number of tasks, and riscv64 is told that a thread only waits. An empty job takes 0.18 µs with two threads and 0.49 with eight.
The crew is in no other bundle, so it can stand beside `dist/majra-relay.cyr` or any other.
**Adoption:** take `dist/majra-crew.cyr`, write `majra_crew_` for `nomi_crew_`, and delete the copy. The bundle needs seven modules of the standard library
and builds on cyrius 6.7.24 as well as on 6.8.9.

**Placement:** a module `src/crew.cyr`, and a small bundle of its own, `dist/majra-crew.cyr`.
**Discovered:** 2027-01-01, in nomi 0.1.0, a library that sculpts meshes with brushes.
**Severity:** Low: nomi has a copy until then.
**Affects:** majra 2.13.5.
**Needed by:** nomi. tawami, kiran, pravash, raasta, kana and hada could follow.

## Summary

Seven libraries have code of their own that spreads one job over several threads, 100 to 390 lines each: tawami `src/crew.cyr`, kiran `src/jobs.cyr`, pravash `src/par.cyr`, raasta and kana `src/parallel.cyr`, hada `src/share.cyr`, and now nomi. The
maintainer decided on 2027-01-01 that majra gets it once for all.

It is another thing than majra's queues and its DAG. A job there takes some 89 µs to be worth a thread. Here hundreds of jobs of a few microseconds follow each other within a frame, and a job costs some 0.6 µs with eight threads, as tawami has measured
(its ADR 0019).

## The code

nomi's `src/crew.cyr`, 240 lines, needs only the standard library: `atomic`, `thread`, `freelist`, `fnptr`, `syscalls` and, outside of Linux, `chrono`. It is tawami's, which has been in use since its 0.2.0, without worlds and notes.

```cyrius ignore
var c = majra_crew_new(8);                     # the caller's own thread among them
majra_crew_up(c);                              # wakes them, for many jobs
majra_crew_do(c, &smooth, world, tasks);       # smooth(world, k) for every k below `tasks`
majra_crew_down(c);                            # lets them sleep
majra_crew_drop(c);
```

- A job is a function and a number of tasks that have nothing to do with each other. Each thread has a share, always the same one, and takes from the others' when it is done. So nobody waits for a thread that has lost its core before it began.
- How a job is cut into tasks never depends on the number of threads, so results have the same bits for any.
- 0 is a crew as well: the caller alone. That is what one gets where threads or memory are refused.
- Between `up` and `down` the threads wait awake. Between `down` and `up` they sleep.

## Tests

In nomi's `tests/threads.tcyr`: 1,600 jobs with 0 to 995 tasks each, by 1, 2, 4 and 8 threads, awake and asleep, and every task is done exactly once. And a sculpture after twelve strokes has the same bits with 1, 2, 4 and 8. They pass on
x86_64, on aarch64 under qemu and on Windows under wine. A real aarch64, which orders memory more loosely, has run tawami's in its CI.

## What would do

The module under majra's names, its bundle, and its tests. nomi drops its copy with the release.
