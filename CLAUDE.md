# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`ruby_xid` is a Ruby gem: a port of the Go library [rs/xid](https://github.com/rs/xid). It generates 12-byte, time-sortable unique IDs (4B timestamp, 3B machine id, 2B pid, 3B counter) and encodes them as 20-char base32-hex strings (`[0-9a-v]{20}`). Runtime has no dependencies beyond the Ruby stdlib.

## Commands

```bash
rake test                                  # compiles the C extension (if a toolchain exists), then runs the suite
rake test_pure                             # same tests with the compiled extension hidden (pure-Ruby path)
rake compile                               # build ext/xid_native into lib/xid/; warns and continues on failure
rake clean                                 # remove build output
ruby -I lib test/test_ruby_xid.rb -n test_name   # run a single test (minitest); uses whatever is already compiled
rake benchmark                             # simple_benchmark.rb, no extra gems
rake benchmark_full                        # benchmark.rb, needs benchmark-ips and bson gems
rake publish                               # builds the gem and pushes to RubyGems (irreversible; bump version in ruby_xid.gemspec first)
```

There is no linter configured.

## Architecture

The gem has a pure-Ruby implementation plus an **optional C extension** (`ext/xid_native/`, loaded from `lib/xid/xid_native.{so,bundle}`). `lib/ruby_xid.rb` tries to `require` the extension at the end and silently falls back to Ruby on `LoadError`. Every change to generation or encoding must work in both paths; `test/test_native.rb` compares them.

- `lib/ruby_xid.rb` defines `Xid` and the nested `Xid::Generator`.
  - `Xid` holds the ID as a **12-byte binary String** in `@value`, not an array. The `value` method returns `bytes` only for backward compatibility. Field readers (`pid`, `counter`, `time`, `machine`) use `getbyte` and slicing on that string.
  - `Xid::Generator` is a process-wide singleton in the `@@generator` class variable. It is created lazily on the first `Xid.new`, with the machine id taken from an MD5 of the hostname and a random counter start. The 5-byte machine+pid prefix is packed once at construction. Counter increment and the final `pack('Na5NX')` share one `Mutex` critical section. Reading the counter outside the lock produces duplicate IDs under threads.
  - `Xid#next` mutates the receiver in place and returns the new string. It does not return a new `Xid`.
  - Comparison (`==`, `<`, `>`) compares the string forms. This works because base32-hex preserves sort order.
- `lib/xid/base32.rb` defines `Xid::Base32`, which relies on Ruby's `Integer#to_s(32)` and `String#to_i(32)` using the same `0-9a-v` alphabet as base32-hex. `b32encode` pads 96 bits to 100 and left-pads to 20 chars. `b32decode` returns an Array of 12 byte integers, which `Xid.from_string` passes to `new`.

## Notes

- Performance was tuned on purpose (binary-string storage, integer-based base32, precomputed generator prefix). The rationale and trade-offs are in `docs/plans/2026-02-23-performance-optimization-design.md`, and measured results are in `BENCHMARK_COMPARISON.md`. Re-run `rake benchmark` after touching the hot paths (`Generator#generate`, `Base32.encode`, `Base32.decode`).
- The gemspec declares `required_ruby_version >= 1.9.3`, and the benchmarks were measured on Ruby 2.6. Avoid syntax or stdlib features that break old Rubies unless you also change that constraint.
- The test suite includes Go reference test vectors for compatibility, plus a 100-thread × 100-ID thread-safety test. Keep both passing when changing the generator or the encoding.
- `Xid.from_string` validates with an anchored regex (`\A...\z`) and then calls `new`, so subclasses get instances of their own class.
- The C extension replaces `Xid::Base32.b32encode` and `decode_binary`, and `Xid.build_generator` returns `Xid::Native` instead of `Xid::Generator`. The Ruby originals stay as `Base32.ruby_encode` and `ruby_decode_binary`, and the parity tests use them as the reference. C needs no mutex because it never calls back into Ruby between reading and writing the counter. A `pthread_atfork` handler updates the pid in forked children.
- `ext/xid_native/extconf.rb` writes a no-op Makefile when there is no compiler or the engine is not MRI, so `gem install` succeeds without a toolchain. Keep that behaviour. The gemspec lists only `.rb` files under `lib/` so a locally compiled binary never ends up in the gem.
