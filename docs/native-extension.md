# Native extension

This is what the C extension does.

It makes `Xid.new`, `Xid#to_s` and `Xid.from_string` faster. It is optional. Without it, the gem runs on pure Ruby and behaves the same.

## What it replaces

Three things move to C:

- ID generation (`Xid::Generator#generate` becomes `Xid::Native.generate`).
- Base32 encoding (`Xid::Base32.b32encode`).
- Base32 decoding (`Xid::Base32.decode_binary`).

The source is `ext/xid_native/xid_native.c`. About 170 lines.

The Ruby versions stay in the gem. They are `Xid::Generator`, `Base32.ruby_encode` and `Base32.ruby_decode_binary`. Tests use them as the reference.

## How it loads

`lib/ruby_xid.rb` tries to require `xid/xid_native` at the end of the file. If that raises `LoadError`, nothing happens. The Ruby code stays in place.

Check which one is active:

```ruby
Xid.const_defined?(:Native)   # true when the extension is loaded
```

## How it builds

Installing the gem runs `ext/xid_native/extconf.rb`.

If a compiler and the Ruby headers exist, the library is built. If not, `extconf.rb` writes a Makefile that does nothing. The install still succeeds. The gem then runs on pure Ruby.

The same happens on JRuby and TruffleRuby. Only MRI builds the extension.

For development:

```bash
rake compile    # build into lib/xid/; warns and continues on failure
rake clean      # remove build output
```

`rake test` runs `compile` first.

## Why no mutex

The Ruby generator needs a mutex. The C one does not.

C code runs while holding Ruby's global VM lock. The counter is read and advanced before any call back into Ruby. No other thread can run in between.

## Forking

The process id is stored in every ID. After `fork`, the child must use its own.

The extension registers a `pthread_atfork` handler. It writes the child's pid into the prefix. There is no cost per call.

The Ruby generator caches the pid when it is created. It does not follow forks.

## Speed

Ruby 2.6.10, `benchmark-ips`, one run each. Run-to-run noise is 5 to 12 percent.

For comparison, `BSON::ObjectId.new.to_s` took 521 ns on the same machine.

| Operation | Pure Ruby | With extension |
|---|---|---|
| `Xid.new` | 490 ns | 208 ns |
| `Xid.new.to_s` | 860 ns | 273 ns |
| `Xid.from_string` | 1,070 ns | 206 ns |

Same machine, 100,000 iterations each, in milliseconds:

| Operation | Original | Pure Ruby now | With extension |
|---|---|---|---|
| `Xid.new` | 48.9 | 45.5 | 23.2 |
| `Xid.new.to_s` | 208.6 | 82.3 | 21.4 |
| `from_string` | 630.9 | 106.7 | 16.9 |
| field extraction | 25.2 | 24.5 | 26.1 |

"Original" is the code before the optimization work in this branch. "Pure Ruby now" has the faster base32, the counter fix and the precomputed prefix.

Field extraction does not change. It reads bytes from a Ruby string in both versions.

`Xid.new` is not 7 times faster, even though C generation is. About 135 ns of the 208 ns is Ruby: allocating the `Xid` object and running `initialize`.

## Testing both paths

```bash
rake test        # compiles, then runs everything with the extension
rake test_pure   # hides the compiled library, runs the same suite on pure Ruby
```

`test/test_native.rb` compares C and Ruby on random input. It also checks counter wrap at 24 bits and the pid after `fork`. Native-only tests are skipped when the extension is not loaded.

Any change to generation or encoding must pass both commands.
