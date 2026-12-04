# minitest

Spinel port of [minitest](https://github.com/minitest/minitest) 6.1.0, with `Minitest::Mock` and `Object#stub` from [minitest-mock](https://github.com/minitest/minitest-mock).

The same test file runs under CRuby and compiles with Spinel, and prints the same output under both, so `spin test` can compare the two.

## Usage

```ruby
require "minitest/autorun"

class GreeterTest < Minitest::Test
  def setup
    @greeter = Greeter.new
  end

  def test_greet
    assert_equal "hello bob", @greeter.greet("bob")
  end
end
```

Add it to a project with `spin add minitest --path ../spinel-minitest` (or `--git`).

## Output

Suites run sorted by class name and test methods run sorted. Each failure and error is printed, then a summary line:

```
Failure: GreeterTest#test_greet:
Expected: "hello bob"
  Actual: "hi bob"

1 runs, 1 assertions, 1 failures, 0 errors, 0 skips, 0 excluded
```

Seed, progress dots and timing are printed with `-v`. `-n`/`--name`/`-i`/`--include` and `-e`/`--exclude` take a name or a `/regexp/`, and `-s`/`--seed` (or `SEED`) seeds suites that set `run_order` to `:random`. The shuffle is done in Ruby, so a seed gives the same order under CRuby and Spinel.

`Minitest.exclude("GreeterTest#test_greet", "reason")` leaves a test out. The run reports an error for an excluded name that does not match a test, unless the run is filtered with `-n` or `-e`.

## Differences from minitest

- The default `run_order` is `:sorted` (minitest uses `:random`).
- `assert_equal` diffs are computed in Ruby (minitest runs `diff -u`).
- `assert_same` and `refute_same` messages leave out object ids, and `assert_raises` messages leave out the backtrace. A Spinel release build returns `[]` from `Exception#backtrace`; `-v` prints the backtrace of an error when there is one.
- `Object#stub` raises NotImplementedError under Spinel, which lacks a per-object method table. A `Minitest::Mock` cannot mock methods that Object defines (`to_s`, `==`, ...).
- `make_my_diffs_pretty!` and `parallelize_me!` are accepted and do nothing.
- Not ported: `Minitest::Spec` and expectations (`describe`/`it` define methods with computed names), benchmarks, `capture_subprocess_io`, plugins and the rake task.
- `Minitest::Guard` adds `spinel?`.

## Tests

```
spin test
```

Each `test/*.rb` is compiled with Spinel and compared with its `.expected` snapshot. `spin test --regen` rewrites the snapshots from CRuby.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/wtn/spinel-minitest.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
