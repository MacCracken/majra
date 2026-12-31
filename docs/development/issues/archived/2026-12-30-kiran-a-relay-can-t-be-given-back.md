# A relay can't be given back: there is no `relay_free` — RESOLVED

**Status:** ✅ **RESOLVED in majra 2.13.5** (2026-12-30, pin 6.7.24). Was 🟡 **OPEN**.
**Resolution:** `relay_free(r)`, as §2 asks, and the bump heap's part as well: the two maps and the list of subscribers come from the freelist, and the
relay's mutex and those of its counters lie in their own blocks, so nothing is left. §4 holds, with bump bytes, threads and descriptors counted too: 1,000 relays,
each with two subscribers and 40 senders, leave 0 of everything (`tests/test_core.tcyr`), and the shipped relay bundle does the same on x86_64, aarch64 and
Windows (`tests/test_relay_bundle.tcyr`). The channels stay the subscribers' to free. §1's figures were confirmed at 2.13.4: 6,000 blocks and 1,048,000
bytes. **Adoption in kiran:** `kiran_net_state_drop` calls `relay_free(n.relay)` before it frees the node id, which the relay only points to.
**Filed:** 2026-12-30, by kiran (its [port plan](https://github.com/MacCracken/kiran/blob/main/docs/development/kiran-port-plan.md), row L59). Read at majra
**2.13.4** (latest tag, worktree clean), measured at **2.13.2**, which kiran pins, with cyrius **6.7.24** on Linux x86_64.
**Kind:** a gap, not a regression.
**Severity:** P3. It matters only to a program that makes more than one relay: tests, and a game that ends one world and begins the next.
**Component:** `src/relay.cyr` (`relay_new`, `relay_with_capacity`), `src/counter.cyr` (`counter_new`)

## 1. What was measured

`relay_new` and one `relay_broadcast`, a thousand times: 6,000 blocks of the freelist stay (for each relay its own 104 bytes and five counters of 16) and
1,048,000 bytes of the bump heap (the two maps, the vec of subscribers and six mutexes: 1,048 bytes for each relay).

`relay_msg_release`, `relay_unsubscribe`, `relay_stats_free` and `incoming_msg_free` are all there, so everything around a relay can be given back but the relay
itself.

## 2. What is asked for

`relay_free(r)`, for a relay that nobody uses any more: it drops the subscribers' channels from the fan-out, frees the dedup entries with their keys, the pending
requests, the counters and the block. That nobody uses it is the caller's to know, as with `chan_free`.

What the bump heap holds can't come back as long as it is taken by `map_new`, `vec_new` and `mutex_new`. With `map_new_a`, `vec_new_a` and the freelist's allocator it
could, and a mutex can lie inside the relay's own block, if `sync` has or gets a call that begins one in place. Without that part `relay_free` would
still give back what grows: the dedup entries, one for each sender.

## 3. What kiran does until then

It makes the relay only when a game asks for it, `kiran_net_relay`, so a world without one leaves nothing behind. The place in the code is marked `UPSTREAM(L59)`.

## 4. Done when

A program that makes, uses and frees a relay a thousand times has as many live freelist blocks afterwards as before.
