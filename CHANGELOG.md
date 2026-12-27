# Changelog

Versioning policy: see [docs/versioning.md](docs/versioning.md).

## [1.7.0] - 2026-12-27

### Added

- **Warning when a file to mutate is named like a test file** — `--spec a_spec.rb b_spec.rb`, with a space instead of a comma, makes `b_spec.rb` a file to mutate: the run used to go ahead against the first spec only, and the survivors the second one would have killed looked genuine. A target named `*_spec.rb` or `*_test.rb`, or `test_*.rb` under a `test/` directory (`test_helper.rb` excepted), is still mutated, but the run now warns on stderr before it starts, repeats the warning in the text report, and lists the files in `summary.test_like_target_files` of the JSON report and the MCP `evilution-mutate` response. The field is present only when there is such a file (PR #1999, GH #1868)

### Changed

- **Repeated `--spec` adds to the list** — `--spec a_spec.rb --spec b_spec.rb` now runs both files; only the last value used to count. A `--spec` after `--spec-dir` also adds to the directory's files instead of replacing them. A script that repeats `--spec` to override an earlier value now runs both (PR #1999, GH #1868)
- **Dependency bumps** — `prism` 2.1.0 -> 2.3.0 (PR #2005), `mcp` 1.12.0 -> 1.15.0 (PRs #2001, #2004, #2010 and the release update), `regexp_parser` 2.13.4 -> 2.14.0 and `json` 3.2.0 -> 3.3.2 (release update), `test-unit` 3.7.9 -> 3.8.0 (PR #2006), `rdoc` 8.1.0 -> 8.2.0 (PR #2017), `ruby/setup-ruby` 1.343.0 -> 1.349.0 (PRs #1997, #2000, #2003), `rubygems/release-gem` 1.4.2 -> 1.5.0 (PR #1996). The gemspec's version ranges are unchanged
- **CI runs on pull requests from forks** — the lint and test, memory check and bundle audit workflows ran on `push` only, so a pull request from a fork had no checks (CI only) (PR #2016, GH #2014)

### Fixed

- **`block_param_removal` no longer takes a comma inside a comment for the parameter separator** — for `def foo(a, # first, second` with `&block)` on the next line, the mutant did not parse, so it was reported `unparseable` and tested nothing. The block parameter is now removed cleanly, so such methods can gain a mutant that runs (PR #2021, GH #2015)
- **A mutant whose regexp Ruby refuses to compile is `unparseable` on every Ruby** — on Ruby 3.4 and later, the parse check let through patterns such as `/\p{Foo}/` or `/(?<=a+)b/`, which raise `SyntaxError` only when the mutant is loaded. An edit inside a regexp literal, or inside code interpolated into one, is now checked by compiling that literal. No built-in operator is known to have produced such a mutant (PR #2024, GH #2018)
- **Specs that run the RSpec integration in process no longer end the suite early** — the integration clears RSpec's list of example groups, which was the list the host run was working through, so the spec files after it could be skipped with 0 failures and exit status 0 (test-only) (PR #2019, GH #2012)

### Documentation

- **Prism requirement in the `Gemfile.local` recipe** — the README still said the gemspec declares `prism >= 1.5, < 2` there; it is `< 3`

## [1.6.1] - 2026-11-28

### Fixed

- **JSON output is written whatever the encoding of the text in it** — a diff, error message or backtrace that reached the report tagged binary (`ASCII-8BIT`), or tagged UTF-8 but holding invalid bytes, made `JSON.generate` raise (binary text holding valid UTF-8 only warned before json 3.1), so no JSON report was written. Such strings are now read as UTF-8, with invalid bytes replaced by U+FFFD. Strings that are already valid UTF-8, or tagged with another encoding, are left as they are. This covers the `--format json` report, `--save-session` files, and the MCP `evilution-mutate` response and its progress messages; the MCP progress stream used to stop at the first such string, with a warning on stderr only (PR #1993, GH #1991)
- **The memory budget specs no longer fail at random late in the suite** — on Ruby 4.0.7 CI, the mutation-generation budget read 15–25 MB of growth with nothing retained: a full GC can leave the heap room to grow before it collects again, so the next round's garbage landed on new heap pages. The probe now subtracts heap page growth from RSS growth and adds live-object growth, and new specs check that deliberate leaks, inside and outside the GC heap, are still caught. The 10 MB budget is unchanged (test-only) (PR #1994, GH #1895)

### Changed

- **Dependency bumps** — `mcp` 1.10.0 -> 1.12.0 (PR #1987 and the release update), `rubocop` 1.92.2 -> 1.93.0 (PR #1990 and the release update), `rubocop-ast` 1.51.0 -> 1.54.0 and `parser` 3.3.13.0 -> 3.3.14.0 (PR #1990), `json` 3.1.0 -> 3.2.0 (PR #1990 and the release update), `regexp_parser` 2.13.1 -> 2.13.4 (PR #1987 and the release update), `connection_pool` 3.0.2 -> 3.0.3 and `test-unit` 3.7.8 -> 3.7.9 (release update), `ruby/setup-ruby` 1.338.0 -> 1.343.0 (PR #1986), `rubygems/release-gem` 1.4.1 -> 1.4.2 (PR #1988)

### Documentation

- **Adaptive timeout: slow kills and what to tune** — a mutant that sends the code into deep recursion can take more than ten times its spec files' baseline to end in `SystemStackError` and is killed only by the 30 s re-run; the README now says so, and suggests raising `timeout_factor` or `timeout_floor`, or setting `timeout`, when many mutations show `adaptive_timeout` in their `timings`
- **Prism requirement** — the README now says `prism >= 1.5, < 3`, as the gemspec has allowed since 1.6.0

## [1.6.0] - 2026-11-17

This release is about wall time. A run now does less work per mutant: each kill check stops at the first failing example, the per-mutation timeout follows how long the mutation's specs took in the baseline, parallel workers stay up for the whole run instead of being started and stopped per batch, and each file is parsed once. Stopping at the first failure alone cut wall time by about a fifth on the benchmark corpus, with no kill lost. New opt-in switches go further: mutants on lines no test executes are reported `uncovered` without running, examples that killed nearby mutants run first, and log calls, error messages and `require` lines can be left unmutated. `--since REF` mutates only what changed since a git ref.

Several of these are on by default and can move results: `stop_on_kill`, the adaptive timeout, `ignore_patterns` matching what the documentation always said it matched, per-worker test databases for parallel Rails runs, and a few new mutants. See "Changed" and "Fixed". Pin the gem version if you need a stable score across runs.

### Added

- **`stop_on_kill`: a kill check stops at the first failing example** — RSpec, Minitest and Test::Unit stop a mutation's test run at the first failure that decides the verdict, instead of running the rest of the selected tests. Failures already failing in the baseline and infrastructure crashes do not stop the run. On by default; `--no-stop-on-kill` or `stop_on_kill: false` turns it off, and the MCP `evilution-mutate` tool takes `stop_on_kill`. Minitest classes that call `parallelize_me!` are not stopped early. A mutant whose first failure was followed by a hang or a crashing process is now `killed` rather than `timeout` or `error` (PRs #1930, #1936, #1947; GH #1880, #1932)
- **Adaptive per-mutation timeout** — when no timeout is set (CLI, config or MCP), each mutation's limit is the baseline duration of its spec files times `timeout_factor` (10), clamped to `timeout_floor` (10 s) and `timeout_ceiling` (60 s). A mutation that times out under a limit shorter than the old fixed 30 s is re-run under 30 s, and that run decides. The fixed 30 s still applies without a baseline (`--no-baseline`), when no spec resolves, when the spec file was red in the baseline, with `related_specs_heuristic`, or with in-window hooks. New flags `--timeout-factor K`, `--timeout-floor N`, `--timeout-ceiling N` and the matching config keys; a floor above the ceiling is a config error. Timed-out entries in the JSON report carry `time_limit` (PR #1961, GH #1910)
- **`uncovered` status** — with coverage targeting (`example_targeting_strategy: coverage`), a mutation whose changed lines no example executes is reported `uncovered` without being run. It counts as a survivor, so the score, `--min-score` and the exit code are unchanged. `--[no-]skip-uncovered` / `skip_uncovered` (default on; it has no effect under lexical targeting). The JSON report gains `summary.uncovered`, an `uncovered` array and `subjects[].uncovered`; session files gain the same, plus `uncovered_count`; the HTML report and the MCP status glossary list it. Session `diff` and `compare` count `uncovered` as alive (PR #1963, GH #1912)
- **`--since REF`** — `run --since REF` and `subjects --since REF` mutate only the lines changed since the merge base with `REF`, including uncommitted and untracked files. The MCP `evilution-mutate` tool takes `since`. A `--since` run with nothing to mutate exits 0 whatever `--min-score` says; a git failure, a missing file argument or `--since` combined with `--target source:` exits 2. Before this release `run --since main` was accepted and ignored (PR #1971, GH #1920)
- **`--killer-first` (opt-in)** — inside a kill check, the examples that killed the mutations next to this one run first, then the rest by baseline duration. RSpec 3.13+ only, and only with `stop_on_kill`. A reordered run that times out is re-run in the defined order. `--[no-]killer-first` / `killer_first` (default off). The JSON report now gives each RSpec mutation `killing_test` and `examples_run` (PR #1964, GH #1913)
- **`--skip-sites` (opt-in)** — leaves whole call sites unmutated by preset: `logging`, `debug_output`, `error_messages`, `requires`. `--[no-]skip-sites PRESETS` / `skip_sites` (default none); the MCP tool takes `skip_sites`. The JSON report and session files gain `summary.skipped_sites`, and the text report prints a `Skipped sites:` line (PR #1966, GH #1915)
- **`--probe-first` (opt-in, experimental)** — mutates each subject's body to a `raise` first; when no test fails, the subject's other mutants are reported as survivors without being run, each marked `implied_by: "method_body_to_raise"` in the JSON report, and the text report shows how many were implied. `--[no-]probe-first` / `probe_first` (default off). See `docs/probe_first_spike.md` (PR #1965, GH #1914)
- **Per-worker database copies for parallel Rails runs** — with `--jobs` above 1, a preloaded Rails app and a file-based SQLite test database, each worker copies the database into a temporary directory and uses its copy; the copies are removed afterwards. On by default; `--no-copy-worker-databases` / `copy_worker_databases: false` turns it off. Workers sharing one SQLite file gave wrong verdicts; on Redmine the verdicts that differed from a `--jobs 1` run went from 47 to 0 (PR #1970, GH #1919)
- **Per-phase timings in the JSON report** — a top-level `timings` object: run phases (subject discovery, preload, canary, baseline, planning, execution, finalize), baseline duration per spec file, summed per-mutation phases, and per-worker utilisation. Each mutation entry gains `timings` (apply, test run, confirmation, queue wait). The MCP tool keeps them only at `full` verbosity (PR #1956, GH #1905)
- **Mutants on constant values** — `method_call_removal` and `argument_method_call_replacement` now mutate calls in a constant's value (`LIMIT = ENV["X"].to_i` -> `ENV["X"]`) (PR #1940, GH #1888)
- **Callback and validation declarations with options are subjects** — `validates :name, presence: true`, `before_save :x, if: :y` and the like are subjects of their own (`Vote.validates(:for_lift)`), and their arguments and options are mutated; they produced no mutants before. A mutant that makes the declaration invalid when the class loads counts as a kill (PR #1943, GH #1878)
- **`environment show` and the MCP `environment` action report the adaptive timeout** — the MCP `settings` gain `adaptive_timeout`, `timeout_factor`, `timeout_floor`, `timeout_ceiling` and `copy_worker_databases`; `environment show` prints the adaptive limit instead of a bare `timeout: 30`, plus `killer_first`, `skip_uncovered`, `probe_first` and `copy_worker_databases`

### Changed

- **`ignore_patterns` matches the mutated node and its ancestors**, as `docs/ast_pattern_syntax.md` always said: a `def{...}` or `class{...}` pattern now covers the whole body, and a call pattern its receiver, arguments and block. Broad patterns skip far more than before; check yours after upgrading. `skipped` counts each ignored change once (PR #1951, GH #1946)
- **Parallel runs keep their workers for the whole run** — workers take mutations from a streaming queue instead of being started for each batch of `--jobs` mutations and waiting for its slowest one. Result order, the `--fail-fast` cut-off and reports are unchanged (PR #1957, GH #1906)
- **Less work per mutant** — a forked test process is reaped without a fixed poll, does not restore source it is about to throw away, and finds spec-targeting caches warmed by the parent; tests run with no `ObjectSpace` heap walk; each source file is read and parsed once, and the syntax check and diff cover only the changed method and lines. Output is unchanged. `docs/isolation.md` lists the hooks evilution now installs in the test process (PRs #1958, #1959, #1960; GH #1907, #1908, #1909)
- **`--incremental` caches per subject, and caches survivors** — verdicts are keyed by the subject and the run's settings (versions, verdict-affecting options, spec helpers, lockfile), so an edit elsewhere in the file keeps them. The cache moved to `tmp/evilution_cache/v2/`; caches from earlier versions are ignored and removed on first write (PR #1962, GH #1911)
- **Spec resolution prefers specs next to the source** — a nested source with no one-to-one spec picks related specs in its own mirror directory before its parent directory's spec, ranked by name, then by callers, then by mentions. Which specs run for such a file can change (PR #1937, GH #1875)
- **Prism 2.x is supported** — the dependency is now `prism >= 1.5, < 3` (PR #1924)
- **The gem no longer ships `scripts/`** — the benchmark, comparison and canary scripts are development tools for this repository; none is a gem executable or loaded by `lib/`
- **Dependency bumps** — `mcp` 1.8.0 -> 1.10.0 in the lockfile (PRs #1899, #1901, #1928), `rubocop` 1.92.0 -> 1.92.2 (PRs #1898, #1902), `ruby/setup-ruby` 1.329.0 -> 1.338.0 (PRs #1897, #1900, #1922), `activemodel` 8.1.4 -> 8.1.4.1 (PR #1923), `irb` 1.18.0 -> 1.19.0 (PR #1925), minitest and rspec patch releases (PR #1928)

### Fixed

- **A line-range target reports only mutations on its lines** — `lib/foo.rb:10-20` kept mutations whose subject overlapped the range even when the change itself was outside it. CLI `run` and `subjects`, MCP `evilution-mutate` and the MCP `subjects` action now keep only mutations that change a line in the range (PR #1938, GH #1874)
- **Parallel workers use their own test database under `--preload`** — each forked worker reconnects to its `TEST_ENV_NUMBER` database; before, all workers shared the database the preload connected to, and verdicts were wrong. An unprepared worker database falls back to the shared one with the `bin/rails db:test:prepare` command to run (PR #1939, GH #1929)
- **A Rails enum key blanked in a constant is a kill** — it was reported as `error`, and restoring the original left the enum broken (PR #1941, GH #1877)
- **Class-body mutants are labelled with the right subject** — code inside a `Data.define` / `Struct.new` block no longer lends its method name to mutants elsewhere in the class body, and `freeze_removal` no longer emits a duplicate for a `.freeze` inside such a block (PR #1944, GH #1879)
- **Coverage targeting runs the spec that includes a shared example group** — a line covered only by an `it_behaves_like` / `include_examples` group was mapped to the shared file, which on its own runs no example: the mutant ran nothing, or errored when the shared file could not load alone. Coverage targeting also really runs under `--preload` now; it fell back to lexical targeting without saying so (PRs #1963, #1976; GH #1912, #1973)
- **Coverage targeting builds its map without `--preload`** — under fork isolation the map builder failed with `NameError: uninitialized constant RSpec` and a backtrace, then fell back to lexical targeting with a misleading warning. It now loads RSpec itself; a build that still fails falls back with a one-line reason (PR #1977, GH #1974)
- **The reported test command can be pasted into a shell** — `test_command` is shell-escaped, so a targeted run on example ids (`spec/x_spec.rb[1:2]`) reproduces in zsh (PR #1976, GH #1973)
- **The config file schema lists every key** — `schema/evilution.config.schema.json` forbids keys it does not list, so editors flagged valid settings as errors: `killer_first`, `timeout_factor`, `timeout_floor`, `timeout_ceiling`, `skip_uncovered`, `probe_first`, `copy_worker_databases`, and the older `canary`, `output`, `warmup` and `example_targeting_strategy`. `integration` now accepts `test_unit`. A spec keeps the schema in step with the keys a config file may set

### Documentation

- **"A test exists but the mutant still survives: check the matcher"** — RSpec `have_attributes` matches `ActiveModel::Errors` fuzzily and hides mutations to validation messages (PR #1948, GH #1889)
- **Examples run on files, not directories** — the README and the migration guide passed `lib/` as a file argument, which fails with `Is a directory`; they now use `--target 'source:lib/**/*.rb'` or a shell-expanded glob. The README documents `test_command` in the JSON report and the actual fields of the MCP `statuses` and `environment` answers; the MCP status glossary explains the adaptive time limit and implied survivors
- **Study and spike reports** — `docs/operator_yield_study.md` measures what each operator costs and catches and proposes a smaller default profile (not shipped); `docs/mutant_schemata_spike.md` and `docs/combined_runs_spike.md` record two approaches measured and rejected (PRs #1967, #1968, #1969; GH #1916, #1917, #1918)

## [1.5.1] - 2026-10-22

### Fixed

- **`--incremental` no longer lets a killed mutant answer for its siblings** — a cache entry was keyed by operator, line and column, but operators such as `nil_replacement` and `conditional_negation` emit several mutants at one location. The first one killed answered for the rest, so a survivor was reported `killed` even on an empty cache. Entries are now keyed by the mutated source as well; entries written by earlier versions are misses, never wrong verdicts, so the first run after the upgrade re-runs them (PR #1891, GH #1873; fix by [@gipcompany](https://github.com/gipcompany))

### Changed

- **Dependency bumps** — `mcp` 1.7.0 -> 1.8.0 (PR #1893), `ruby/setup-ruby` 1.328.0 -> 1.329.0 (PR #1894)

## [1.5.0] - 2026-10-14

The `default` profile grows from 136 to 155 operators, `strict` gains one more, and several existing operators emit more mutants than before: literals, collections, constants, indexes, variable reads and compound writes are all probed more closely. Constant assignments outside a method are subjects now, as class-body code was in 1.4.0. Mutation scores will move: every new mutant is one your suite has never been measured against. Pin the gem version and the operator profile if you need a stable score across runs.

The other half of the release is about trusting a verdict. Several mutants were counted as kills they had not earned, or survived whatever the tests did; several ways a test process can die now give a verdict instead of an error or a lost run. See "Fixed". Most of these came from the stability runs on real-world repositories before this release.

### Added

- **Constant assignments are subjects** — `LIMIT = 10`, `Config::LIMIT = 10` and `TOTAL += 1` outside any method are subjects of their own, named after the constant (`Config::LIMIT`); a value-object definition (`Data.define` / `Struct.new`) stays the subject it was. The literal operators mutate the assigned value, `constant_write_to_nil` the assignment, `compound_assignment` an operator write. Code that read the constant while the file loaded keeps the old value (PRs #1822, #1823, #1827; GH #1820, #1509, #1515)
- **A concern's `prepended do ... end` block is treated like `included do ... end`** — scopes, AASM guards and callbacks, and callback and validation declarations written in it are subjects, named after the concern (PR #1851, GH #1846)
- **Nineteen operators in the `default` profile**:
  - **Literals** — `complex_literal` (`5i` -> `0i`, `1i`, `6i`, `4i`, `nil`) and `rational_literal` (`1.5r` -> `0r`, `1r`, `2.5r`, `0.5r`, `nil`) (PRs #1791, #1792; GH #1499, #1500)
  - **Constants** (epic GH #1424) — `constant_read_to_nil` (`Config::MAX` -> `nil`), `constant_namespace_strip` (`A::B::C` -> `C`, `B::C`), `constant_write_to_nil` (`LIMIT = 10` -> `LIMIT = nil`) (PRs #1818, #1819, #1823; GH #1507, #1508, #1509)
  - **Variable reads** — `variable_read_to_nil`: a read of a local, instance, class or global variable, or `self`, becomes `nil` (`build(name: @name)` -> `build(name: nil)`). It skips call receivers, `if` / `unless` / `while` / `until` conditions and the left operand of `&&` / `||` (PR #1824, GH #1512)
  - **Indexes** (epic GH #1422) — `index_receiver_to_self` (`h[k]` -> `self[k]`), `index_to_key_predicate` (`h[k]` -> `h.key?(k)`), `index_range_to_drop` (`a[n..-1]` -> `a.drop(n)`), `index_write_to_value` (`h[k] = v` -> `v`) (PRs #1814–#1817; GH #1490, #1491, #1492, #1495)
  - **`operator_write_receiver_promotion`** — `@account.balance += x` -> `@account += x` (PR #1830, GH #1518)
  - **Ruby idioms** (epic GH #1427) — `memoization_break` (`@x ||= expr` -> `@x = expr`), `short_circuit_to_eager` (`a && b` -> `a & b`), `freeze_removal` (`LIST = %w[a b].freeze` -> `LIST = %w[a b]`), `rescue_class_widening` (`rescue KeyError` -> `rescue StandardError`, `rescue Exception`), `visibility_removal` (drops `private` / `protected` / `module_function`), `attr_accessor_swap` (`attr_reader :name` -> `attr_accessor :name`, or removed), `sleep_to_zero` (`sleep delay` -> `sleep 0`) (PRs #1799, #1800, #1802–#1806; GH #1532, #1533, #1535, #1538–#1541)
  - **`round_half_mode_swap`** — `amount.round(2, half: :even)` -> `half: :up`, `half: :down`: a survivor means no example rounds a value that sits on a tie. `symbol_literal` leaves these modes alone (PR #1785, GH #1711)
- **`safe_navigation_insertion` in the `strict` profile** — `user.name` -> `user&.name`, to surface calls no test reaches with a nil receiver. It touches nearly every call with a receiver, hence `strict` (PR #1801, GH #1534)
- **More mutants from existing operators**:
  - **`integer_literal`** — `n - 1` beside `n + 1` (and `-1` for `0`), plus one sentinel past the next integer width above the literal (`42` -> `167`, int8 to int64) to surface missing overflow checks (PRs #1788, #1789; GH #1496, #1497)
  - **`float_literal`** — `Float::NAN`, `Float::INFINITY` and `-Float::INFINITY` (PR #1790, GH #1498)
  - **`array_literal`** — deletes each element in turn, and replaces a single-element array with its element (`[x]` -> `x`) (PRs #1793, #1794; GH #1501, #1502)
  - **`hash_literal`** — deletes each pair in turn, and renames each label key in turn (PRs #1795, #1796; GH #1503, #1504)
  - **`string_literal` / `symbol_literal`** — an interpolated string or symbol is replaced as a whole (`"a #{x}"` -> `""`, `nil`); a backtick or `%x` command is replaced with `nil` (PRs #1797, #1798; GH #1505, #1506)
  - **`compound_assignment`** — operator and logical writes on attributes (`obj.count += 1`, `obj.name ||= x`), on indexes (`counts[key] += 1`, `cache[key] ||= x`) and operator writes on constants, where only plain variables were mutated before (PRs #1825–#1829; GH #1513–#1517)

### Changed

- **A mutant that makes its own file fail to load is `killed`** — `OPERATORS = %i[+ -].to_set` with the array turned into `nil` raises while the file loads, before any test runs. When the original file loads, that is a kill (`error_message` starts with `load failed:`); when the original fails the same way, it stays an `error` (PR #1845, GH #1834)
- **A test process that dies on an unhandled exception gives a verdict** — under fork isolation a child that died on an exception no handler saw was an `error` reading `child exited 1 without writing a result`. While the tests ran it is now `killed`, as a crashing test would be (`error_message` starts with `child died` and names the exception); before they ran it is an `error` carrying the exception's own class (PR #1855, GH #1852)
- **Under `in_process`, an exception outside `StandardError` is contained** — a `SystemStackError` from a mutant that recurses without end is reported for that mutation (`killed`, `error_message` starting with `test run ended by`, or `error` when raised before the tests) and the run goes on (PR #1857, GH #1853)
- **Exit status 2 for an `in_process` run that a mutation took down** — when a mutation ends the process in a way that cannot be contained (a stack overflow through `const_missing` under the usual stack limit), stderr names the mutation and suggests `--isolation fork`, and the run ends with 2, the status of a tool error. It ended with Ruby's 1, which reads as a score below `--min-score`, although no report was written. A VM abort (`[BUG]`) still ends as an abort does. See [docs/isolation.md](docs/isolation.md#what-in_process-cannot-contain) (PRs #1857, #1866; GH #1853, #1863)
- **Class-body operators share one rule for which method a mutant belongs to** — `mixin_removal`, `superclass_removal`, `data_struct_member` and `alias_removal` each had their own copy and disagreed. Now the first method of the scope in source order, searching body blocks such as `included do ... end`; a class whose methods all sit in `class << self` is reached through them, where it got no class-body mutants before (PR #1784, GH #1718)

### Fixed

- **In-process isolation no longer kills mutants that fork isolation reports as survivors** — a file that installs an anonymous module on its host (`Object.extend(Module.new { def const_missing ... })`) left one more module behind each time it was evaluated, so a mutation reached every earlier mutation's code through `super` and was reported killed for a predecessor's bug. The methods of those modules are now removed when the file is evaluated again (PR #1860, GH #1856)
- **A constant mutation no longer outlives its file under `in_process`** — the original source is put back after every mutation, so `LIMIT = nil` from a file's last mutation cannot fail the tests of the next file's mutants and count as their kill (PR #1841, GH #1832)
- **Mutations of a concern with an `included` block are no longer falsely killed under fork** — re-evaluating the mutated file blanked the `included do ... end` block, so a class including the concern during the example got none of its declarations and crashed whatever the mutant did. The block is kept; the same for `prepended` (PRs #1842, #1847; GH #1833, #1843)
- **Mutations of a method defined in a concern's `included` or `prepended` block reach classes that took the concern before the run** — they survived every time, since those classes kept the original method (PR #1850, GH #1848)
- **A result that cannot be read no longer aborts the run** — under fork isolation, bytes on the result pipe that were not a result raised in the parent and the run ended without a report; the mutation is now an `error` reading `child exited 0; its result was unreadable (...)`. Under `--jobs`, a frame a worker did not write, or one cut short (ten seconds are allowed for the rest), replaces that worker and records `worker's result could not be read; the worker was replaced`, where it raised, hung or was taken for a result (PRs #1859, #1861; GH #1854, #1858)
- **No more mutants that only Prism accepts** — on an interpreter that compiles with parse.y (Ruby 3.3 by default), a mutant such as `def f(v); LIMIT ||= v; end` was marked parseable and then raised `SyntaxError` when evaluated, landing in `errors`. It is now `unparseable` there (PR #1839, GH #1821)
- **The to-nil operators leave the receiver of a definition or a compound write alone** — `def self.build` -> `def nil.build` survived whatever the tests did, one false survivor per `def self.x`; `counter.total += 1` -> `nil.total += 1` was killed by any test reaching the line (PRs #1837, #1840; GH #1831, #1838)
- **A rooted value-object definition inside a scope is named after the top level** — `module Outer; ::Point = Data.define(...)` gave `Outer::Point`, so `--target Point` missed it (PR #1836, GH #1835)

### Documentation

- **README: how to read a verdict when a test process died, and the `error` messages that are no verdict at all** — the statuses table, a new table under "Diagnosing errored mutations", and what `--isolation in_process` cannot contain (PR #1867, GH #1864)

## [1.4.0] - 2026-10-07

Two things in this release. Code that lives in a class body rather than in a method — scopes, AASM guards, callback conditions, value-object definitions — is now mutated, where a run aimed at it used to report `0 mutations`. And the `default` profile grows from 111 to 136 operators, with two more in `strict`. Mutation scores will move on both counts — every new subject and every new operator produces mutants your suite has never been measured against. Pin the gem version and the operator profile if you need a stable score across runs.

A red baseline also means something different now: it no longer hides survivors, and it no longer lets an already-failing example count as a kill. See "Changed".

Most of the subject and baseline work comes from a field report on a Rails application running 1.3.0 (GH #1740–#1744).

### Added

- **Subjects outside `def`** — subjects were methods only, so a file or a line range holding nothing but class-body code got no mutations at all:
  - **Value-object definitions** — `Point = Data.define(:x, :y)` and `class Coord < Struct.new(:lat, :lng)` outside any method are subjects of their own, named after the constant and mutated by the operators that apply to them. `--target Foo` matches a value-object constant named `Foo` (PR #1738, GH #1683)
  - **ActiveRecord scopes** — `scope :recent, -> { where(recent: true) }` with a literal body is a subject named after the class method it defines (`Order.recent`) and mutated like a method body (PR #1747, GH #1742)
  - **AASM guards and callbacks** — lambdas and blocks written out inside an `event` or `state` declaration, named after the method the declaration defines (`Order#ship`, `Order#paid?`) (PR #1755, GH #1750)
  - **Callback and validation declarations** — the conditions and bodies of `validate :credit_limit, if: -> { paid? }`, `before_save { ... }`, `before_action ..., unless: -> { ... }`, named the way the declaration reads (`Order.validate(:credit_limit)`, `Order.before_save`). The mutated declaration takes the place of the original in its callback chain, so the two do not sit side by side and mask each other (PR #1759, GH #1749)
  - **The same three inside a concern's `included do ... end` block**, named after the concern (`Publishable.published`, `Shippable#ship`, `Publishable.validates(:title)`) and re-declared on every class that already includes it (PRs #1757, #1764, #1766; GH #1748, #1756, #1758)
- **A warning when targeted lines hold code no subject covers** — a line range, or a whole file with no subject at all, that contains class-body code outside every subject (DSL calls, constant lists) now says so on stderr and in JSON as `summary.uncovered_code` (`[{ file, lines: ["2-4", "9"] }]`), instead of a bare `0 mutations` that reads as "nothing to test here" (PR #1746, GH #1741)
- **Seven operators for modern syntax (`default` profile)** — pattern matching, anonymous arguments and `Data` / `Struct` (epic GH #1428):
  - **`data_struct_member`** — drops a member, or swaps adjacent members, of a `Data.define` / `Struct.new` definition (PR #1685, GH #1543)
  - **`pin_operator_removal`** — `in ^expected` to `in expected`: the pattern captures instead of comparing (PR #1686, GH #1544)
  - **`rightward_assignment`** — `value => [a, b]` to `value in [a, b]`: a mismatch returns `false` instead of raising (PR #1687, GH #1545)
  - **`numbered_parameter_swap`** — `pairs.map { _1 - _2 }` to `pairs.map { _2 - _1 }` (PR #1688, GH #1546)
  - **`forwarded_argument_drop`** — `g(*, **, &)` to `g(**, &)`; a `...` signature is spelled out so one part can be left out (PR #1690, GH #1547)
  - **`pattern_wildcard_widening`** — `in [a, b]` to `in [a, b, *]`, `in { age: Integer }` to `in { age: _ }`: the pattern accepts shapes it rejected (PR #1692, GH #1548)
  - **`no_matching_pattern_else`** — adds an empty `else` to a `case/in` that has none, so an unmatched value yields `nil` instead of raising (PR #1694, GH #1549)
- **Seven operators for arguments, numbers and declarations (`default` profile)** (epic GH #1429):
  - **`argument_order_permutation`** — `compute(a, b)` to `compute(b, a)` for calls, `super` and `yield`. Calls that take arguments in any order, such as `OptionParser#on`, can be silenced with `ignore_patterns` (PR #1706, GH #1550)
  - **`keyword_value_swap`** — `compute(x: a, y: b)` to `compute(x: b, y: a)`, keeping the keys (PR #1707, GH #1551)
  - **`comparison_operand_swap`** — `x.age <=> y.age` to `y.age <=> x.age`: reverses a sort block or a custom ordering (PR #1710, GH #1554)
  - **`integer_division_to_fdiv`** — `a / b` to `a.fdiv(b)`: integer division keeps its remainder (PR #1712, GH #1555)
  - **`off_by_one_boundary`** — `n.times` to `(n - 1).times`, `items.first(n)` to `items.first(n - 1)`, for counts held in a variable (PR #1713, GH #1556)
  - **`format_specifier_swap`** — `format("%05d", n)` to `format("%d", n)`, `"%.2f"` to `"%f"` / `"%s"` (PR #1714, GH #1557)
  - **`alias_removal`** — drops an `alias` or `alias_method` declaration (PR #1719, GH #1561)
- **Seven structural regexp operators (`default` profile)** — built on `regexp_parser`, so each edits one token of the pattern rather than one byte (epic GH #1426; PR #1722, GH #1721):
  - **`regexp_character_type_complement`** — `/\d+/` to `/\D+/`, `/\bword/` to `/\Bword/` (PR #1725, GH #1525)
  - **`regexp_anchor_promotion`** — `^` to `\A`, `$` and `\Z` to `\z`: the pattern stops matching around newlines (PR #1726, GH #1526)
  - **`regexp_alternation_branch_deletion`** — `/cat|dog/` to `/dog/` and `/cat/` (PR #1727, GH #1527)
  - **`regexp_quantifier_minimum_swap`** — `*` to `+` and back, keeping lazy and possessive markers, so only the empty case changes (PR #1728, GH #1528)
  - **`regexp_capture_to_passive`** — `/id=(\d+)/` to `/id=(?:\d+)/`: `$1` and `m[1]` lose their value (PR #1729, GH #1529)
  - **`regexp_named_group_rename`** — `/(?<user>\w+)@/` to `/(?<_user>\w+)@/`: `m[:user]` no longer finds it (PR #1730, GH #1530)
  - **`regexp_option_removal`** — drops `i` or `m` where it changes what the pattern matches (PR #1731, GH #1531)
- **Four operators for `rescue` and `return` (`default` profile)** (epic GH #1425):
  - **`rescue_handler_promotion`** — runs a rescue handler instead of the code it protects, so the happy path never runs (PR #1732, GH #1519)
  - **`rescue_handler_concatenation`** — runs the handler after the protected code as well, so a successful run also does what the handler does (PR #1733, GH #1520)
  - **`rescue_else_concatenation`** — moves the `else` body into the protected code, so an error it raises is now rescued (PR #1734, GH #1521)
  - **`return_keyword_removal`** — `return :neg if x.negative?` to `:neg if x.negative?`: control flow continues past a guard clause (PR #1735, GH #1522)
- **Two operators in the `strict` profile**:
  - **`exception_swallow`** — `record.save!` to `record.save! rescue nil`, for statements that raise by convention: a survivor means no test makes it fail and checks the error comes out (PR #1716, GH #1558)
  - **`statement_reorder`** — swaps two adjacent statements that both act, to surface side effects whose order is never asserted (PR #1717, GH #1559)
- **`ignore_patterns` accepts every method name** — names ending in `?`, `!` or `=` and operator methods are written as they are (`call{name=valid?|save!}`, `call{name=<=>}`); names made of reserved characters go in quotes (`call{name='|'}`). They used to raise `ConfigError`, which left the new operators' noisiest call sites impossible to silence. See `docs/ast_pattern_syntax.md` (PR #1737, GH #1715)
- **`index_to_fetch` under a guard on the same key is equivalent** — `config.fetch(:size)` cannot raise inside `if config[:size]`, nor after `return unless config[:size]`; both forms are now reported `equivalent` instead of surviving on every run (PRs #1754, #1763; GH #1744, #1753)
- **A red baseline says why it was red** — the failing examples with their first error line, or the error that stopped the file before any example ran (load error, timeout, a baseline process that died), on stderr once the baseline finishes, under the score line, and in JSON as `summary.baseline_failures`. The baseline used to report pass or fail and nothing else (PR #1752, GH #1743)

### Changed

- **A red baseline no longer hides survivors, and no longer counts as a kill** — every survivor covered by a spec file that was red in the baseline used to be recorded `neutral`, although its tests had passed: real gaps disappeared behind full marks. And where the red example failed again in the mutation run, every mutation it ran against was reported `killed`. Now a survivor stays a survivor whatever the baseline did, and a mutation is `neutral` only when its tests failed on nothing but examples that were already failing. `summary.baseline_neutralized` counts those. Expect a lower score on a project with a red or flaky spec file — the earlier one was wrong in both directions (PR #1762, GH #1751)
- **The same under Minitest and Test::Unit** — tests are named `Class#test` and `test(Class)` in the baseline and in a mutation run alike (PR #1768, GH #1761)
- **`send_mutation` swaps rounding modes** — `round` to `floor` and `ceil` (PR #1712, GH #1555)
- **Dependencies** — `regexp_parser` (`>= 2.9, < 3`, the range RuboCop uses) is a new runtime dependency. `diff-lcs` is capped below 2 while `rspec-expectations` requires `< 2.0` (PRs #1722, #1704)
- **Run the MCP server through `bundle exec`** — the README setup now shows `"command": "bundle", "args": ["exec", "evilution", "mcp"]`, so the project's `Gemfile.lock` decides which gem versions are loaded (PR #1704, GH #1684)

### Fixed

- **Methods inside `class << self` are named as class methods** — they were listed as `Gateway#create_group`, so `--target Gateway.create_group` matched nothing and `Gateway.` / `Gateway#` selected the wrong set (PR #1745, GH #1740)
- **`regex_simplification` no longer mutates group syntax as if it were a quantifier or an anchor** — `/(?:ab)+/` became `/(:ab)+/`, a lookahead became a capture of `=a`, and anchors inside a `(?#comment)` were "removed", producing mutants that could never be killed (PR #1723, GH #1720)
- **`pattern_matching_array` keeps the constant of a deconstruct pattern** — mutating `Point[x, y]` also removed the `Point` check, and parenthesized, qualified and find patterns lost their shape (PR #1693, GH #1691; fix by [@mikamikasuki](https://github.com/mikamikasuki))
- **`keyword_argument` no longer removes an anonymous `**` the body forwards** — `def call(*, **, &)` forwarding `target.call(*, **, &)` produced a mutant Ruby rejects (PR #1695, GH #1689)
- **A gem activation conflict is reported as one** — with the MCP server started outside Bundler, RubyGems activated `diff-lcs` 2.0 and RSpec then refused to load; the run stopped at the proof-of-life canary with a message about the canary. It now names the conflict and the fix (PR #1704, GH #1684)
- **Eight more advisory messages can no longer be turned into errors** — a project that raises on warnings promoted evilution's own notices ("HTML report written to …", "coverage targeting unavailable", …) to exceptions; they now go through `Evilution::Diagnostic` like the rest (PR #1739, GH #1591)
- **In-process RSpec runs no longer keep about 1 MB per mutation** — each run with a suite hook left its examples reachable through `RSpec::Core::AnonymousExampleGroup` for the life of the process (65 MB to 220 MB over 150 runs, flat after the fix) (PR #1765; fix by [@gipcompany](https://github.com/gipcompany))
- **`in_process` isolation runs every mutation's tests under Minitest and Test::Unit** — only the first mutation got its tests run; each later one was an error (`no Minitest tests executed (0 test methods ran)`), and since errors are left out of the score the report read as 100% on one mutation. A test file is now loaded once per process and its classes are dispatched again for every mutation. A suite that builds tests at load time from the code under test still needs `--isolation fork`; see [docs/isolation.md](docs/isolation.md) (PR #1775, GH #1767)
- **A looping mutant no longer hangs an `in_process` run** — the per-mutation timeout raised `Timeout::Error` once; the test framework recorded one failed test and moved on to the next, which reached the same loop with no timer left. The timeout now raises a `SignalException` that ends the whole test run, and the mutation is reported `timed_out` (PR #1777, GH #1776)
- **The uncovered-code warning no longer names lines that were mutated, or top-level `require`s** — it listed an `alias_method` line the same run had mutated, and `require` / `require_relative` lines that hold nothing to mutate (PR #1773, GH #1770)
- **`optional_parameter_to_required` no longer emits mutants Ruby rejects** — optional parameters must be contiguous, so dropping the default of one that sits between two others (`def f(a = nil, b = nil, c = nil)` to `def f(a = nil, b, c = nil)`) is a syntax error. Of several optional parameters only the first is mutated, and the last unless a `*rest` parameter follows (PR #1779, GH #1771)
- **`splat_operator` leaves the rest of a pattern alone** — `x => { key:, **opts }` became `x => { key:, opts }`, which does not parse. The rest of an array or find pattern (`in [a, *rest]`) is no longer mutated either, although that mutant parsed: expect fewer `splat_operator` mutants in code that uses them (PR #1778, GH #1772; fix by [@gipcompany](https://github.com/gipcompany))
- **`splat_operator` no longer demotes a `**` that follows another `**`** — `bar(**a, **b)` became `bar(**a, b)`, a positional argument after a keyword splat (PR #1782, GH #1780)

## [1.3.0] - 2026-09-28

Operator expansion release: the `default` profile grows from 88 to 111 operators, mostly around call sites and blocks, and several existing operators gain new replacements. Mutation scores will move — every new operator produces mutants your suite has never been measured against. Pin the gem version and the operator profile if you need a stable score across runs.

The fixes come from a field report by [@rubdttcom](https://github.com/rubdttcom) on a Rails 8 / Minitest application (GH #1596–#1599); two of them landed as their own commits.

### Added

- **Nineteen new operators for call sites and message sends (`default` profile)** — call nodes were mutated only by selector swaps, receiver stripping and argument nil-substitution (epic GH #1420):
  - **`call_to_nil`** — a call to `nil`, the broadest value-level probe. Skips calls whose value is discarded, receivers of another call and attribute writes, where the result is noise (PR #1635, GH #1455)
  - **`safe_navigation_removal`** — `a&.b` to `a.b`. A survivor means no test reaches the call with a nil receiver. Skips `self` and literal receivers, which are never nil (PR #1636, GH #1457)
  - **`attribute_write_to_read`** — `a.foo = b` to `a.foo`, and `a[i] = b` to `a[i]`: proves the write is observed (PR #1637, GH #1458)
  - **`argument_propagation`** — `normalize(value)` to `value`: proves the method transforms its input (PR #1638, GH #1459)
  - **`argument_list_removal`** — `foo(a, b)` to `foo`, every argument kind at once; also covers the single-argument case `argument_removal` never reached (PR #1639, GH #1460, #1461)
  - **`keyword_argument_removal`** — drops one `key: value` pair at a call site, which no operator touched before (PR #1642, GH #1462)
  - **`double_negation_removal`** — `!!x` to `x`: distinguishes a truthy object from `true` (PR #1643, GH #1463)
  - **`regexp_anchor_to_predicate`** — `x =~ /^foo/` to `x.start_with?("foo")`, and `$` / `\Z` to `end_with?`. Line anchors also match after a newline, so a survivor means no test feeds multi-line input, or the anchor should have been `\A` / `\z` (PR #1644, GH #1464)
  - **`reduce_to_sum`** — `reduce(:+)` to `sum`: differs on empty collections, non-numeric elements and float precision (PR #1646, GH #1465)
  - **`array_coercion_to_literal`** — `Array(x)` to `[x]`: differs for `nil`, arrays and hashes (PR #1647, GH #1466)
  - **`to_i_to_integer`** — `x.to_i` to `Integer(x)`: `Integer()` rejects malformed input and honours radix prefixes (`"0x1A"`, `"012"`) (PR #1648, GH #1467)
  - **`coercion_emptying`** — `to_a` / `to_h` / `to_s` (and `to_ary` / `to_hash` / `to_str`) to `[]` / `{}` / `""`: proves the content is asserted, not just the type (PR #1650, GH #1468)
  - **`dynamic_dispatch_resolution`** — `obj.send(:m)` to `obj.m`, emitted only where visibility checks can differ (PR #1641, GH #1469)
  - **`const_get_to_constant_path`** — `X.const_get(:Y)` to `X::Y`: differs on top-level and private constants and `inherit = false` (PR #1652, GH #1470)
  - **`proc_to_lambda`** — `proc { }` / `Proc.new { }` to `lambda { }`: arity checks, array auto-splat and `return` semantics (PR #1653, GH #1471)
  - **`dig_to_fetch_chain`** — `x.dig(a, b)` to `x.fetch(a).dig(b)` (PR #1654, GH #1472)
  - **`inequality_to_negated_identity`** — `a != b` to `!a.eql?(b)` and `!a.equal?(b)`; skips `nil`, boolean and symbol literals, where all three agree (PR #1656, GH #1473)
  - **`binary_operand_promotion`** — `a + b` to `a` and `b` for arithmetic and bitwise operators, skipping integer identities such as `a + 0` (PR #1657, GH #1474)
  - **`receiver_constructor_swap`** — `Date` / `DateTime` / `Time.parse` to a stricter sibling (`iso8601`, `strptime`, …), keyed on receiver and selector (PR #1658, GH #1475)
- **`symbol_to_proc_replacement`** — applies the `send_mutation` and `collection_replacement` selector tables to `&:sym` arguments, which previously got only removal (PR #1640, GH #1482)
- **Three new operators for blocks** — blocks were only ever removed wholesale (epic GH #1421):
  - **`block_body_to_nil`** — the block body to `nil`, keeping the iteration. Skips `loop` and endless `cycle`, which would never terminate (PR #1661, GH #1483)
  - **`block_body_to_raise`** — the block body to `raise`: a survivor means the block is never invoked. Skips bodies with a `rescue` clause, which would swallow it (PR #1662, GH #1484)
  - **`block_body_promotion`** — `Base.transaction { save! }` to `save!` for parameter-less blocks: exposes wrappers whose effect is never tested, such as transactions whose rollback nothing triggers (PR #1663, GH #1485)
- **`warmup: rails` / `--warmup rails`** — after `--preload`, warms Rails state that otherwise initialises on each fork's first request (I18n, routes, asset paths, templates when `actionview_precompiler` is installed). Every step is side-effect free and skipped with a note if it does not apply. See "Warming up Rails before forking" in the README (PR #1671, GH #1599)

### Changed

- **Larger selector tables** — new swaps in `send_mutation` (`bytes`/`chars`, `start_with?`/`end_with?`, `ceil`/`floor`, `to_s` -> `to_str` and the other implicit conversions, `even?`/`odd?`, `pred`/`succ`, `is_a?` -> `instance_of?`, `obj.method(:m)` -> `public_method`, …), `collection_replacement` (`any?` -> `empty?`/`none?`, `find` / `max` / `min` -> `first`/`last`, `fetch` -> `key?`, `delete_if` -> `reject`, `each_with_index` -> `each`, …) and `comparison_replacement` (ordering comparisons to `eql?` / `equal?`, `=~` -> `match?`) (PRs #1649, #1651, #1655, #1659, #1660; GH #1476–#1480)
- **`bang_method` knows every standard-library bang pair** — the list grew from a 24-name sample to every String, Array, Hash and Set method with an in-place twin (PR #1645, GH #1481)

### Fixed

- **`tests list` resolves specs the way `run` does** — it always used the RSpec layout, so Minitest and Test::Unit projects saw `(no spec found)` for every source, and it ignored `spec_mappings` and `spec_pattern`. A source mapped to several spec files now lists each (PR #1667, GH #1596; fix by @rubdttcom)
- **A preload outside `test/` or `spec/` no longer shadows gems** — the preload's own directory went onto `$LOAD_PATH`, so `--preload config/evilution_preload.rb` made `require "puma"` load the app's `config/puma.rb` (PR #1668, GH #1597; fix by @rubdttcom)
- **The baseline follows `fallback_to_full_suite` and `spec_mappings`** — for a source with no resolved test it ran the whole test directory even with the fallback off, and printed "running full suite"; in a real Rails suite that run timed out silently. A source declared only through `spec_mappings` also fell back to the directory, and its survivors were then reported `neutral` against a mapped test that passes. The baseline now uses the same spec selection as `run`, skips unresolved sources unless the run falls back, and reports a timed-out baseline explicitly (PR #1669, GH #1598)
- **Projects that raise on warnings no longer error every mutation of a file with a neutralized class-body call** — before re-evaluating a mutated file, evilution replaces non-idempotent class-body calls such as `deprecate :lift, :coerce` with `nil`, which Ruby flags under `-w` as "possibly useless use of nil in void context". A suite that raises on warnings (dry-monads) then scored 545 of 546 mutations of `maybe.rb` as errors; the replacement is now `()` (GH #1673)

## [1.2.0] - 2026-09-21

Reporting honesty release. A run now says what it did **not** measure instead of letting the headline score speak for the whole target set: files that resolved to no spec fail the run, subjects nothing reached are named, neutral results record why, and the printed verdict and the exit code finally share one threshold. The `default` profile also grows from 80 to 88 operators, so mutation scores will move — every new operator produces mutants your suite has never been measured against. Pin the gem version and the operator profile if you need a stable score across runs.

Most of this release comes from a field report on 1.1.0 ([discussion #1584](https://github.com/marinazzio/evilution/discussions/1584)): eight months of side-by-side runs against `mutant` on a private Rails application, filed as GH #1603–#1608.

### Added

- **Eight new mutation operators for method definitions (`default` profile: 80 -> 88)** — the operator set mutated method bodies only to `nil`, `self` or `super`, and never touched parameter lists (GH #1419):
  - **`method_body_to_raise`** — whole body to a bare `raise`. Where body-to-nil asks whether the return value matters, this asks the prior question of whether the method is called at all on a path the suite asserts; a method whose result is discarded survives the nil mutation but not this one (PR #1609, GH #1447)
  - **`method_body_to_super`** — whole body to a bare `super`, for plain overrides. `method_body_replacement` emits the same replacement only when the body *already* calls super, so the case worth probing was never reached. Emitted only where a super target exists: an explicit superclass, or `include`/`prepend` for instance methods and `extend` for singleton ones (PR #1610, GH #1448)
  - **`typed_default_return`** — single-expression body to the empty value of the type its trailing call returns (`users.map(&:name)` -> `[]`, `users.count` -> `0`). A survivor means the suite asserts the shape of what comes back but never its content (PR #1611, GH #1449)
  - **`block_parameter_drop`** — drops a block's single parameter: `users.each { |u| touch(u) }` -> `users.each { touch(u) }`. A survivor means the block never ran on an asserted path (PR #1612, GH #1453)
  - **`optional_parameter_to_required`** — `def f(a = 1)` -> `def f(a)`. A survivor means no example calls the method without that argument, so the default is never exercised (PR #1613, GH #1450)
  - **`optional_default_injection`** — overwrites an optional parameter with its own default at the top of the body. The mirror of the above: it asks whether any value *other* than the default is ever asserted (PR #1614, GH #1451)
  - **`block_destructuring_expansion`** — `|(k, v), i|` -> `|k, v, i|`, emitted only where the group has a sibling parameter, since a lone group and a flat list bind identically for a single yielded array (PR #1615, GH #1452)
  - **`forwarding_super_to_explicit`** — bare `super` to `super()`. Bare super forwards the current arguments, `super()` forwards none, so a survivor means the forwarded arguments never reach an assertion (PR #1616, GH #1454)
- **Per-subject score breakdown** — the run's score is computed per file, which says nothing about a method inside it that no example reaches; a well-tested file that gains untested methods still reported 100%. Every report now scores each subject separately. The text report names the subjects the file-level score does not speak for, and JSON carries every subject under `subjects` with `killed`, `verified`, `score` and `reached` (PR #1621, GH #1605)
- **Neutral results record why they are neutral** — `neutral` covered both "the spec was already red" and "the test process died on infrastructure", which want opposite responses. Each neutral now carries a reason; the text report groups by it and names the failing spec or the crash class, and JSON entries carry `neutral_reason` as `{ kind, detail }` (PR #1622, GH #1606)
- **`--output FILE`** — writes the report to a file instead of stdout, for projects whose preloaded spec helper writes to stdout on exit (PR #1620, GH #1608)

### Changed

- **A target file that resolves to no spec now fails the run** — previously it contributed a handful of `unresolved` mutations and disappeared behind the other files' score: adding one well-tested file to the same command turned a 0% file into a `PASS`. Such files are now named, and the run exits non-zero whatever the score. `--fallback-full-suite` suppresses this, since nothing goes untested there. JSON carries `summary.unresolved_target_files` (PR #1617, GH #1603)
- **The printed verdict and the exit code share one threshold** — `Result:` was rendered against a hard-coded 80% while the exit code used `min_score`, whose default is `0.0`, so a run could print `FAIL (score 0.00% < 80.00%)` and exit 0. The reporter now uses the run's own `min_score`, and with no gate configured it prints the score instead of a verdict: `Result: 66.67% (no minimum score set)`. Exit-code semantics are unchanged (PR #1618, GH #1604)
- **The score line says how much of the run it covers** — `Score: 100.00% (10/10 verified of 17 mutations, 7 neutral)` whenever mutations were left out of the denominator. A run that measured everything still prints the plain pair (PR #1622, GH #1606)
- **Evilution owns its exit status and, in JSON mode, stdout** — `--preload` loads the project's spec helper into the parent process, and an at-exit hook it installs (SimpleCov calls `exit` with its own status, and prints its coverage report) replaced evilution's exit code and appended text after the JSON document. The executable now installs a guard that has the final word on the status, and JSON mode points stdout at stderr once the document is written (PR #1620, GH #1608)

### Fixed

- **Survivors are confirmed against the whole spec file** — per-mutation targeting selects examples by matching the enclosing method's name against example bodies, which keys on incidental identifier text: on evilution's own code a local variable named `row` selected two examples and hid six kills, reporting survivors the suite actually covered. A survivor is now re-run against the whole resolved file before it is reported. Only survivors pay for it, and only where the subset was narrower than the file (PR #1629, GH #1624)
- **Neutral counts no longer move with `--jobs`** — parallel workers contending on a shared database crash the test process, and those crashes are demoted to `:neutral` so they cannot inflate the kill count (GH #814). Since the contention exists only while the pool runs, the same workload scored 24 killed / 0 neutral at `-j 1` and 6 killed / 18 neutral at `-j 4`. Mutations neutralised that way are now re-run one at a time once the pool is done, and the run reports how many it had to redo. Such crashes are also never written to the `--incremental` cache, where a cached `:killed` would have hidden a real survivor on the next run (PR #1619, GH #1607)
- **`--format json` is parseable under `in_process` isolation** — RSpec redirects its own output only when the stream its configuration holds is the current `$stdout`; in-process isolation swaps `$stdout` for a null IO, and `--preload` builds the configuration before that swap, so RSpec kept writing to the real stdout ahead of the document. The run now claims RSpec's streams outright (PR #1631, GH #1627)
- **`method_body_replacement` no longer emits a bare `super` for a method that has no parent to call** — a `super` inside a *nested* def made the enclosing method eligible, producing a mutant that raises `NoMethodError` on contact: a kill that proves nothing (PR #1630, GH #1625)
- **Canary failures name the underlying error** — the proof-of-life check reported that it failed without saying why (PR #1592)
- **Advisory warnings bypass `Kernel#warn`** — a project whose `Warning` handler raises could turn an evilution advisory into a fatal error mid-run (PR #1590)
- **`ConcernStateCleaner` handles ActiveSupport deprecation proxies** — sending messages to a module that intercepts them left concern state uncleared (PR #1587)
- **Empty results from a child report exit status and signal** — a worker that died without producing a result said only "empty result from child" (PR #1585, GH #1580)

## [1.1.0] - 2026-08-23

Control-flow and pattern-matching operator expansion: the `default` profile grows from 74 to 80 operators, and three existing operators gain mutations they were silently missing. Adding operators to `default` is a MINOR change under [docs/versioning.md](docs/versioning.md), and mutation scores will move — every new operator produces mutants your suite has never been measured against. Pin the gem version and the operator profile if you need a stable score across runs.

### Added

- **Six new mutation operators for control flow and pattern matching (`default` profile: 74 -> 80)** — closing the value-level and branch-level gaps in an operator set that previously mutated control-flow nodes only at the keyword level (epic EV-170m, GH #1418):
  - **`boolean_operand_promotion`** — drops one side of a compound boolean: `a && b` becomes `a` and `b`, and the same for `||` and the `and` / `or` keyword forms. Kills tests that only ever exercise one side of a condition, which `boolean_operator_replacement` cannot: it swaps the operator but always keeps both operands (EV-170m.2, PR #1565, GH #1431)
  - **`boolean_expression_to_nil`** — replaces a whole compound boolean with `nil`, targeting conditions that are run for their side effects rather than their value (EV-170m.3, PR #1566, GH #1432)
  - **`if_branch_swap`** — replaces the if-branch with the else body and drops the else: `if c; x; else; y; end` becomes `if c; y; end`. Both outcomes of the condition change, which is out of reach of `conditional_negation` (pins the predicate to one branch) and `conditional_branch` (blanks one body to `nil`) (EV-170m.5, PR #1567, GH #1434)
  - **`loop_body_to_raise`** — replaces a `while` / `until` body with a bare `raise`, so a survivor means no test ever enters the loop. The raise ends the loop on its first iteration, so the mutant cannot spin (EV-170m.8, PR #1569, GH #1437)
  - **`case_in`** — the first operator to visit Ruby's pattern-matching grammar (`Prism::CaseMatchNode`): drops one `in` clause from a `case/in`, or drops its `else`. Input that used to match then falls through to a later arm, to the `else`, or — with neither — raises `NoMatchingPatternError` (EV-170m.14 / EV-170m.15, PRs #1573 / #1574, GH #1443 / #1444)
  - **`pattern_predicate`** — one-line pattern match to `false`: `x in Integer` becomes `false`. The mutant differs from the original only on inputs the pattern actually matches, so a survivor means no test ever feeds it a matching value (EV-170m.16, PR #1575, GH #1445)
- **`case_when` covers two more shapes** — an empty `when` arm now gets a `raise` inserted, and a multi-condition arm is shortened one value at a time (`when a, b` becomes `when a` and `when b`). Neither was previously reachable: dropping an empty arm is indistinguishable from falling through to a missing `else`, and whole-arm removal cannot tell which of several listed values a test exercises (EV-170m.11 / EV-170m.12, PRs #1571 / #1572, GH #1440 / #1441)

### Fixed

- **`conditional_branch` ignored `unless` entirely** — the operator defined only `visit_if_node`, so neither `unless c; x; end` nor `unless c; x; else; y; end` received any branch-body mutation, while the equivalent `if` forms received one per branch. Prism gives `unless` its own node type and names the else slot `else_clause` rather than `IfNode`'s `subsequent`; both forms now share the branch handling, so `unless` bodies — including the modifier form — get the same branch-to-`nil` mutants (EV-9mrs, PR #1578, GH #1568)
- **MCP list responses omitted the mandatory `resultType` field** — protocol revision 2026-07-28 (SEP-2322) makes `resultType` mandatory on list results, and the `mcp` gem echoes back that revision while still omitting the field. Strict clients therefore rejected the whole list and saw a server exposing no tools at all. `Evilution::MCP::CompleteResultServer` now marks every list result `"complete"` (PR #1417)

### Changed

- **Post-form loops (`begin ... end while c`) verified across the loop operators** — `loop_body_to_raise` reaches through the `BeginNode` that Prism reports as the loop's statements, so the wrapper, and with it the guaranteed first iteration, survives the mutation; editing the outer span would have rewritten the loop as `raise while c`, which tests the condition first. `loop_flip` and `begin_unwrap` gained the post-form coverage they never had, including the fact that unwrapping such a loop legitimately drops its run-once guarantee. A sweep of every operator over post-form loops found no mutation that fails to parse (EV-170m.10, PR #1570, GH #1439)
- **Shared operator primitives (`Mutator::Primitives`)** — `mutate_to_nil` and `promote_child`, built on `Base#add_mutation(skip_unparseable: true)`. Operators built on them skip rather than emit when the result would not parse in its surrounding context, so a promotion that cannot parse no longer reaches the `unparseable` bucket that the point operators still populate (EV-170m.1, PR #1564, GH #1430)
- **Dependency bumps** — `mcp` 0.24.0 -> 1.2.0 (PRs #1411, #1413, #1414, #1563), CI Ruby versions and gem dependencies (PR #1415), `ruby/setup-ruby` 1.318.0 -> 1.321.0 (PRs #1409, #1412), `actions/checkout` 7.0.0 -> 7.0.1 (PR #1410), `rubygems/release-gem` 1.4.0 -> 1.4.1 (PR #1562)

## [1.0.0] - 2026-07-15

First stable release. From `1.0.0` onward evilution follows [Semantic Versioning](https://semver.org): the public contract — CLI commands and flags, `.evilution.yml` configuration keys, session JSON files, the MCP tool schemas, and process exit codes — is frozen and covered by the SemVer guarantees and deprecation cycle in [docs/versioning.md](docs/versioning.md). The `1.0.0` milestone is the culmination of the readiness work that shipped across the `0.31`–`0.35` line (config and session-JSON schema versioning, MCP tool-contract stabilization, the CLI flag deprecation sweep, real-world Rails validation, the parallel/isolation stress suite, and running evilution against its own suite to a mutation-score target).

### Added

- **Contributor architecture guide (`docs/architecture.md`)** — a single internals map for contributors: a high-level flow diagram, a module map of every `Evilution::` namespace, the end-to-end data flow from source file to scored result, and step-by-step recipes for adding a new mutator, reporter, or test integration. Linked from the README "Development" and "Internals" sections (EV-fkw0, PR #1407, GH #863)

### Changed

- **Public Ruby API frozen as internal (`docs/public_api.md`)** — evilution has no public Ruby API. The entire `Evilution::` namespace is internal and may change in any release; the supported, SemVer-governed surface is the CLI, config file, session JSON, MCP tools, and exit codes. The top-level `Evilution` module and the primary entry points (`Runner`, `CLI`, `Config`) carry an `@api private` YARD marker, the new [docs/public_api.md](docs/public_api.md) documents the contract surfaces, and [docs/versioning.md](docs/versioning.md) is updated to match (the MINOR trigger now covers "introducing a public Ruby facade where none exists" and the deprecation cycle no longer references a Ruby `@deprecated` path) (EV-jj18, PR #1406, GH #854)
- **Dependency bumps** — `mcp` 0.21.0 → 0.24.0 (PRs #1402/#1403), plus CI/tooling updates (`rubocop` 1.88.2, `ruby/setup-ruby` 1.318.0, `actions/checkout` 7)

## [0.35.0] - 2026-06-24

### Added

- **Test::Unit now scores out-of-the-box: a dedicated canary spec plus a Test::Unit spec resolver** — `--integration test-unit` shared minitest's runtime but not its file conventions, so two things silently broke. (1) The proof-of-life canary always wrote either an RSpec `_spec.rb` or a minitest `_test.rb` and only ever generated RSpec/minitest source; under `test-unit` the synthetic mutation loaded nothing, scored `:error`, and aborted the run before any real mutation ran. The canary now emits a `Test::Unit::TestCase` subclass into a `_test.rb` file for `test-unit` (and keeps the `_test.rb`/`_spec.rb` split keyed on the integration). (2) The config spec-resolver builder fell through to the default `spec/`/`_spec.rb` resolver for `test-unit`, which resolved nothing for a `test/`-rooted suite; it now reuses minitest's `test/` + `_test.rb` resolver since test-unit gems mirror that layout (PR #1386)
- **Auto-preload finds namespaced gem test helpers (`test/<gem>/helper.rb`)** — gems that namespace their suite keep the bootstrap at `test/<gem>/helper.rb` (e.g. ruby/csv: `test/csv/helper.rb`) rather than a flat `test/test_helper.rb`. The conventional preload chain missed it, so autodetect fell back to the bare gem entry point (`lib/<gem>.rb`) — which never sets up the test framework — and the canary aborted. The gem-helper search now also looks for the namespaced form, deriving the directory from the gem name (dotted form for dash-named gems plus the flat form): `test/<gem>/helper.rb`. `Evilution::GemDetector.gem_name` is exposed publicly so callers can build these conventional paths (PR #1386)

### Fixed

- **`SpecResolver` resolves flat `test_`-prefixed Test::Unit/minitest files (`test/test_connection_pool_timed_stack.rb`)** — some minitest/Test::Unit gems flatten a nested source's path into a single `test_`-prefixed file at the test root (`lib/connection_pool/timed_stack.rb` → `test/test_connection_pool_timed_stack.rb`, with no `test/connection_pool/` subdir), so the resolver found nothing and scored `:unresolved`. The resolver now derives a flat candidate from the **full** lib-relative path (every segment joined with `_`) — deliberately not from namespace-dropped variants, which would yield bare-basename forms (`test_timed_stack.rb`) that collide across namespaces and are already covered by the existing `test_<name>.rb` convention. Top-level sources produce nothing here, and the flat candidate ranks below the mirrored layouts so a 1:1 file always wins. Minitest suffix only (PR #1385)
- **Unresolved-mutation warnings now name concrete recovery paths for behaviour-named spec layouts** — `SpecResolver` intentionally does not guess for **behaviour-named** layouts (specs named by behaviour, not by lib path, so nothing ties a source file to a spec — e.g. aasm's `lib/aasm/base.rb`, exercised through the public API by `spec/unit/{event,callbacks,guard,api}_spec.rb`). A fuzzy match there would report a misleading score, so every mutation stays `:unresolved` (a coverage gap, `errors=0`). The minitest, RSpec, and Test::Unit unresolved warnings now spell out the explicit opt-ins — name the covering specs via `--spec`/`--spec-dir`, or run the whole suite per mutation with `--fallback-full-suite` — so a behaviour-named layout reads as a fixable resolution choice rather than a silent 0%. Documented in the README "Unresolved mutations — behaviour-named spec layouts" section (PR #1384)

## [0.34.0] - 2026-06-16

### Added

- **Coverage-based example targeting (`--example-targeting coverage` / `example_targeting_strategy: coverage`)** — the default `lexical` strategy picks per-mutation examples by name-grepping example bodies for the mutated method/class token, which over-selects (any example that merely *mentions* the name) and under-selects (examples that exercise the code without naming it). The new `coverage` strategy instead runs exactly the examples that **execute the mutated line**, derived from a cached full-suite line-coverage map (`Coverage` stdlib), and falls back to `lexical` for any file the map has not built yet. Enable it with `--example-targeting coverage` (CLI) or `example_targeting_strategy: coverage` (`.evilution.yml`); the YAML key accepts `lexical` or `coverage`. The CLI flag additionally accepts `full_file` to run every resolved example (equivalent to `example_targeting: false` in `.evilution.yml`). See [docs/superpowers/specs/2026-06-07-coverage-based-targeting-design.md](docs/superpowers/specs/2026-06-07-coverage-based-targeting-design.md) (PRs #1364/#1365)
- **Auto spec-resolution now expands dir-grouped test layouts (`test/unit/<class>/*_test.rb`)** — `Evilution::SpecResolver` resolved a source file only to a single mirror test file, so projects that group a class's tests in a *directory* named after the source (e.g. `state_machines`: `lib/state_machines/branch.rb` → `test/unit/branch/*_test.rb`, 51 files) resolved nothing and scored 0.0 out of the box. The resolver now also matches a grouped directory and expands it into its test files (`*_test.rb` plus the `test_*.rb` prefix convention), ranked below the deterministic file mirror so a 1:1 spec still wins. `SpecSelector` consumes the resulting list and keeps working with custom resolvers that implement only the older `#call` contract. Repro that went 0.0 → 0.92 out of the box: state_machines (EV-bi41, PR #1374, GH #1371)

### Fixed

- **Non-Rails gems now preload and score out-of-the-box instead of erroring on every mutation** — auto-preload fired only for Rails projects, so a plain rspec/minitest **gem** run with the default `auto` isolation got no parent-process preload (its library and test framework were never loaded), and every mutation errored with `0 examples loaded` / a `NameError` (e.g. `undefined method 'delegate'`) — a 0.0 score with a cryptic cause. `auto` isolation now resolves to `fork` when a `*.gemspec` is detected (not just a Rails root), and the non-Rails autodetect chain now prefers the conventional test helper (`spec/spec_helper.rb` → `test/test_helper.rb` → `test/helper.rb`) — which loads the library *and* the suite's framework/support setup so example groups register — falling back to the gem's `lib/<gem>.rb` entry. When a gem is detected but no conventional helper exists, evilution prints an actionable warning naming the locations it searched and the `--preload` escape hatch, instead of a silent 0%. Out-of-box repros: factory_bot, webmock, http (442 errors → real scores) (EV-z03y, PR #1375, GH #1372)
- **Parent-process preload puts the test root on `$LOAD_PATH` for minitest/Test::Unit projects** — `IsolationResolver` only ever added `spec/` to `$LOAD_PATH` before requiring the preload file, even for `--integration minitest`. A `test/test_helper.rb` that does a non-relative `require "support/..."` (relying on the runner's `-Itest`) then failed preload with a `LoadError`. Preload is now integration-aware: rspec stays `spec/`-only (so a bare `require "support/foo"` still resolves from `spec/` in projects that have both dirs), while minitest/Test::Unit routes through `Integration::Loading::TestLoadPath` — the same policy the per-mutation test load uses — putting the test root on `$LOAD_PATH`. Repro: httprb/http (`require "support/capture_warning"`) now resolves without `RUBYOPT=-Itest` (EV-5hk5, PR #1373, GH #1370)
- **Worker and per-mutation child process lifecycle consolidated into `ProcessSupervisor`** — process-group creation (`setpgid`), signal forwarding (SIGINT/SIGTERM → worker groups), and child reaping were spread across `Isolation::Fork`, the parallel worker, and a separate `WorkerRegistry`. They are now centralized in a single `Evilution::ProcessSupervisor`, which removes `WorkerRegistry`, tolerates benign `setpgid` races (`ESRCH`) silently, warns rather than raises on unexpected `EPERM`, and ensures sandbox cleanup on failure — closing process/FD-leak windows on interrupted or worker-recycling runs (PRs #1358 fixes GH #1337, #1360 fixes GH #1339)
- **`WorkQueue::Dispatcher` per-worker timeout tracking extracted into `DeadlineTracker`** — the per-worker deadline bookkeeping that kills and recycles only a stuck worker (rather than aborting the whole run) is now an isolated, separately-tested `DeadlineTracker` collaborator, simplifying the dispatcher and hardening timeout management under load (PR #1369)

## [0.33.0] - 2026-06-07

### Added

- **Auto spec-resolution now finds specs in non-mirrored test layouts (`spec/unit`, `spec/lib`, `test/unit`, `test/lib`) instead of scoring 0% out of the box** — when `--spec` is omitted, `Evilution::SpecResolver` previously only resolved tests that mirrored the `lib/` tree 1:1 (`lib/foo/bar.rb` → `spec/foo/bar_spec.rb`). Projects that park their suites under a `unit`/`lib` bucket (`spec/unit/foo/bar_spec.rb`, `test/unit/foo/bar_test.rb` — a very common convention) resolved nothing, so every mutation reported `:unresolved` and the score collapsed to 0.0 with no actionable signal. The resolver now layers conventional-subdir candidates (`CONVENTIONAL_SUBDIRS = %w[unit lib]`) and parent-directory fallbacks on top of the deterministic mirror, ranking full mirrors above dropped-namespace and bare-basename guesses. When mutations still cannot be paired with a spec, a new **unresolved-rate warning** surfaces in both CLI (`reporter/cli/line_formatters/unresolved_rate_warning.rb`) and HTML (`reporter/html/sections/unresolved_details.rb`) output with a best-guess suggestion per source file, so a high unresolved rate reads as a resolution problem to fix (pass `--spec`, adjust layout) rather than a silently meaningless 0%. Repros that went 0.0 → real scores out of the box: webmock, doorkeeper, concurrent-ruby (EV-z7f5, PR #1347, GH #1325)
- **Opt-in parallel/isolation stress + load suite (`rake stress`) plus a weekly CI guardrail** — a new `:stress`-tagged spec (`spec/evilution/parallel/stress_spec.rb`) drives `Evilution::Parallel::WorkQueue` and `Evilution::Isolation::Fork` far past the per-class fixtures: 10k items at `-j8` with worker recycling, simultaneous worker-timeout and worker-death cascades (folding the EV-gl1e per-item-timeout recovery regression), deadline precision under scheduling churn, sustained-load RSS bounds, and hundreds of real forked mutation runs mixing fast and blocking children. It asserts the invariants that matter under load — correct ordered results, no deadlocks (every run is `Timeout`-wrapped), no zombie/unreaped workers (non-blocking `waitpid(WNOHANG)`), no FD leaks, bounded memory growth. Excluded from the default run; lifted by `RUN_STRESS=1` (set automatically by `rake stress`). A scheduled `.github/workflows/stress.yml` runs it weekly (Mondays 06:00 UTC) and on demand with CI-tuned scale knobs (`STRESS_JOBS`/`STRESS_ITEMS`/`STRESS_FORK_MUTS`/`STRESS_RUN_TIMEOUT`). The full-scale run surfaced no new defects — the EV-gl1e/EV-cnx8/EV-jwao/EV-2sh8 isolation hardening below holds under load (EV-axze, PR #1348, GH #861)

### Fixed

- **A single stuck or dead worker no longer aborts the entire parallel run** — `Evilution::Parallel::WorkQueue::Dispatcher` enforced timeouts with a coarse pool-wide watchdog: one mutation that blocked past `item_timeout` (e.g. a checkout-breaking mutation that stalls a child in `ConditionVariable#wait`) raised `"worker timed out after Ns"` as the run's `first_error` and tore down every worker, and a worker that exited unexpectedly (`handle_dead`) did the same. The dispatcher now tracks a **per-worker deadline**: it kills and recycles only the stuck worker, marks just that worker's in-flight item with a `WorkQueue::TIMED_OUT` / `DIED` sentinel, and continues the remaining work. `Strategy::Parallel` translates the sentinels into `:timeout` / `:error` `MutationResult`s. connection_pool jobs=4 (which previously whole-run-aborted) now completes with the stuck mutation scored `:timed_out` and a real non-zero score (EV-gl1e, PR #1329, GH #1324)
- **Worker SIGKILL now reaps grandchild processes instead of orphaning them** — when the dispatcher SIGKILLed a stuck pool worker, any grandchildren the worker had forked (the per-mutation test subprocess and anything *it* spawned) were left orphaned to init, leaking processes across a long run. Each worker now makes itself a process-group leader (`Process.setpgid(pid, pid)` in `Worker.spawn`) and `Worker#kill` signals the whole group (`-pid`) with a single-pid fallback, so killing a worker takes its entire subtree down (EV-cnx8, PR #1331, GH #1327)
- **Terminal interrupts (Ctrl-C) now forward to worker process groups instead of leaking them** — once workers ran in their own process groups (above), a SIGINT/SIGTERM to the evilution parent no longer reached the workers' groups, so an interrupted parallel run could leave workers and their mutation children alive. A new `WorkerRegistry` tracks live worker pgids; the `Runner` signal handler forwards the terminating signal to every registered group. The worker registers its pgid **before** `setpgid` to close a trap race where a signal could arrive after the child had changed groups but before the registry knew about it (EV-jwao, PR #1333, GH #1332)
- **A mutation that blocks a grandchild no longer hangs the per-mutation timeout** — `Evilution::Isolation::Fork` makes the per-mutation child its own process-group leader (`Process.setpgid(0, 0)`) before running the test command, so when the mutation spawns a grandchild that blocks (or traps interrupts), the timeout's TERM → KILL ladder reaches the whole subtree and the child is bounded rather than wedged behind a blocking grandchild (EV-2sh8, PR #1335, GH #1330)
- **Minitest / test-unit projects whose test helper is loaded via `require "test_helper"` no longer error every mutation with `LoadError`** — the mutation child did not place the project's test root on `$LOAD_PATH`, so a suite that does a bare `require "test_helper"` (the standard Minitest convention) raised `LoadError` and every mutation reported `:error`, collapsing the run. A new `Evilution::Integration::Loading::TestLoadPath` prepends the relevant test directories to `$LOAD_PATH` for the load, and restores it afterward; the Minitest and Test::Unit integrations both route their test-file loads through it. Repro: state_machines (EV-52hf, PR #1341, GH #1326)
- **In-process isolation no longer leaks RSpec global configuration into the host process** — an `--isolation=in_process` run mutates `RSpec.configuration` while dispatching each mutation, and two of those fields (`color_mode` and `output_stream`) were left mutated after the run, bleeding RSpec's color setting and redirected output stream into the host process that invoked evilution. A new `ConfigurationState` strategy (wired into `StateGuard`) snapshots and restores the affected configuration fields around each in-process run, so the host's RSpec state is unchanged afterward (EV-dwqw, PR #1345/#1346, GH #1343)
- **Flaky `fork_spec` sandbox-cleanup example decoupled from global `/tmp`** — the spec asserting that a child timeout cleans up its sandbox temp directory keyed off the shared `/tmp`, so concurrent activity made it intermittently fail. It now scopes to its own directory, removing the false negative (test-only) (EV-dlnn, PR #1344, GH #1342)

## [0.32.0] - 2026-05-31

### Added

- **`--integration test-unit` runs mutations against projects whose suites use the `test-unit` gem** — Rails projects that `require "test/unit/rails/test_help"` make `ActiveSupport::TestCase` inherit from `Test::Unit::TestCase`, and the existing Minitest integration could not dispatch them (`Minitest::Runnable.runnables` is empty because the test classes are not Minitest runnables at all). A dedicated `Evilution::Integration::TestUnit` orchestrator now wires a framework loader (disables the `Test::Unit::AutoRunner` at_exit handler so it does not fire on evilution exit), a subject-class registry (diffs `Test::Unit::TestCase` descendants across `load` to scope each mutation to freshly-loaded suites without a public registry-clear API), a dispatcher (`Test::Unit::UI::Console::TestRunner` with output captured to a `StringIO`), a spec resolver (`test/foo_test.rb` convention, matching Minitest), and a result builder shaping the `passed`/`test_crashed`/`no_tests_ran`/`unresolved` hashes that `classify_status` consumes. `Evilution::Integration::TestUnitCrashDetector` mirrors the Minitest analogue, distinguishing `Test::Unit::Failure` (assertion) from `Test::Unit::Error` (exception/crash) via `TestResult.add_listener(FAULT, ...)`. CLI accepts both `--integration test-unit` and `--integration test_unit`; the MCP `evilution-mutate` tool advertises `test-unit` in its JSON schema enum. Kaminari canary (`kaminari-core/lib/kaminari/models/page_scope_methods.rb`) now scores 63.60% (272 mutations dispatched) where 0.30.x scored 0.00% with the Minitest integration. See [docs/integrations.md](docs/integrations.md). Suggest-tests templates for test-unit are not yet implemented; runs with `--suggest-tests --integration test-unit` fall back to the generic operator-level phrasing (EV-d7re epic + sub-beads EV-8qiy/EV-uv11/EV-bcjp/EV-aqxd/EV-vumz/EV-zhqc/EV-akt2/EV-6az9/EV-d3av, PRs #1314/#1315/#1316/#1318/#1320/#1321, GH #1267)

### Fixed

- **Pool workers no longer hang indefinitely in `Process.wait` when a per-mutation child writes a payload but does not exit promptly** — `Evilution::Isolation::Fork#reap_and_decode` called unbounded `Process.wait(pid)` after reading a length-prefixed payload from the marshal pipe. If the per-mutation child had written the payload but was still stuck in `execute_in_child` waiting on a subject grandchild the mutation broke (or a grandchild had written garbage bytes that looked like a valid header+body to the parent's inherited write fd), the pool worker blocked forever; the per-mutation timeout had no effect because `wait_for_result` had already returned. `Evilution::Parallel::WorkQueue::Dispatcher`'s `item_timeout` then fired `"worker timed out after 30s"` and SIGKILLed the pool worker, leaving the per-mutation child orphaned to init. `reap_and_decode` now bounds the wait by `REAP_DEADLINE = 1.0`s and falls through to the TERM → GRACE_PERIOD → KILL → safe_wait ladder when the child has not exited, so a stuck child takes ~3s worst-case instead of indefinite. Previously-unmeasurable parallel/ + toplevel/ self-baseline directories (parallel/work_queue.rb, parallel/work_queue/dispatcher.rb, parallel/work_queue/worker.rb, isolation/, toplevel) now all produce real summaries (EV-dgjv, PR #1296, GH #1295)
- **`script/run_self_baseline` toplevel batch invocation now passes `--isolation=fork`** — every subdir invocation explicitly passed `--isolation=fork`, but the trailing toplevel batch (`lib/evilution/*.rb` files) omitted it. Default isolation auto-picked in_process for the non-Rails self-mutation, which (combined with RSpec's per-example `Timeout::Error` swallow) caused the toplevel batch to hit dispatcher item_timeout and report `NO_SUMMARY`. The toplevel cmd now matches the per-subdir cmd, so all 20 self-baseline dirs are measurable (EV-dgjv, PR #1296, GH #1295)

## [0.31.0] - 2026-05-27

### Added

- **Proof-of-life canary at session start** — before any real mutation runs, `Evilution::Runner::Canary` evals a synthetic, guaranteed-unobservable mutation through the configured integration + isolation. A healthy pipeline must score it `:survived`; any other status aborts the run with a diagnostic, so the user never sees a score that was produced by a broken pipeline (autoload mismatch, reporter-plugin eviction, isolation defect, `fail_if_no_examples` config drift, etc.). On by default; toggle with `--[no-]canary` or `canary: true|false` in `.evilution.yml`. Mirrors the configured `--isolation` so isolation-specific defects are caught too (EV-kcuf, PR #1268, GH #1233)

### Fixed

- **Mutation children no longer pollute the working tree with files written to relative paths** — every isolator (fork and in_process) now `Dir.chdir`s into a per-mutation sandbox directory for the duration of `test_command.call`, and removes the sandbox on the way out. Any mutation that turns an absolute path into a relative one — `argument_removal` on `File.join(dir, name)`, `method_call_removal` on `File.expand_path(rel, base)`, etc. — used to write `File.write(name, …)` into the parent process's CWD (typically the repo root) and leak past the run; baselining `lib/evilution/runner/canary.rb` deposited 43 stray files (`canary_<pid>_<hex>_spec.rb`, `evilutioncanary_<pid>_<hex>.rb`) before this fix. Spec resolution and source eval anchor project-relative paths to `Evilution::PROJECT_ROOT` (captured at load), so the sandbox CWD does not break `SpecResolver`, `SpecSelector`, `MutationApplier`, `SourceEvaluator`, or the `RSpec::Core::Runner` / `Minitest.load` invocation sites (EV-wqxu, PR #1281, GH #1278)
- **`MutationApplier` registers the mutation in `$LOADED_FEATURES` BEFORE evaluating the source, not after** — a sibling `require_relative` chain that loops back to the mutated file during the eval itself (e.g. `lib/evilution/mcp/*.rb` tools whose body requires a peer that requires this file back) re-read the *original* source from disk and clobbered the mutation mid-eval. Every such mutation silently survived. The feature-loaded marker now runs immediately before `@source_evaluator.call`, so the in-progress eval is the canonical source any concurrent require sees. Without this, fork workers started from the same pre-`require` snapshot and the whole file scored 0% (EV-ekax, PR #1272, GH #1269)

## [0.30.4] - 2026-05-16

### Fixed

- **Minitest integration no longer errors every mutation when the project test helper calls `Minitest::Reporters.use!`** — a regression shipped in 0.30.3. The EV-5dxk zero-tests guard read `summary.count` from a `SummaryReporter` that evilution adds to its `CompositeReporter`. But when the target's test helper uses the `minitest-reporters` gem (`Minitest::Reporters.use!` — an extremely common setup), that plugin **replaces** the composite's reporters during `Minitest.init_plugins`, evicting evilution's own `SummaryReporter`. `summary.count` then never advanced — it read 0 even when tests ran — so the guard false-fired and every mutation was reported as errored ("no Minitest tests executed"), collapsing the score to a meaningless 0/0. `run_minitest` now derives the dispatched test-method count from the runnable registry (`Minitest::Runnable.runnables`), which is immune to reporter plugins. Surfaced by the EV-7764 pagy stability canary (EV-xfaj, PR #1260, GH #1259)
- **In-process isolation no longer false-kills genuinely-equivalent mutations and inflates the score** — `run_minitest` returned `passed: reporter.passed?`. When the target test helper calls `Minitest::Reporters.use!`, `init_plugins` replaces the composite's reporters with `minitest-reporters`' `DelegateReporter`, which delegates to a process-global reporter created once by `use!` and never reset between runs. Under in-process isolation one process runs every mutation in sequence, so that reporter's failures accumulate: `reporter.passed?` then reported `false` for every mutation after the first genuine kill, false-killing real survivors. On the pagy `request.rb` canary, in-process scored 98.44% against fork's correct 82.81%. `run_minitest` now attaches evilution's own fresh `SummaryReporter` to the composite **after** plugin init (so init_plugins cannot evict it) and reads the run's verdict from that per-run reporter; in-process and fork now converge (EV-wu8w, PR #1264, GH #1263)
- **`MinitestCrashDetector` survives reporter-plugin eviction** — the same `Minitest::Reporters.use!` swap that evicted evilution's `SummaryReporter` also detached the `MinitestCrashDetector`, which was attached to the composite before `initialize_minitest_state`. With the detector evicted, `build_minitest_result`'s `detector.only_crashes?` path went dead on `minitest-reporters` projects: a crash-only mutation result lost its `test_crashed` / `error` / `error_class` crash diagnostics and returned a plain killed result. The detector is now attached after plugin init alongside the `SummaryReporter`, keeping it in the live composite (EV-8z2n, PR #1265, GH #1262)

## [0.30.3] - 2026-05-16

### Fixed

- **Fork isolation no longer clobbers the eval'd mutation when the spec `require`s a lazily-loaded target file** — `MutationApplier` evals the mutated source straight into the VM, which does not register a `$LOADED_FEATURES` entry. When the project lazy-loads the target file (only the spec references it) and the spec then `require`s it, `require` found nothing loaded and re-read the **original** file from disk, clobbering the mutation before any test ran. Every mutation then silently survived. In-process runs masked it — the first mutation's spec-load populated `$LOADED_FEATURES` for the rest of the process — but under fork isolation each worker restarts from the same pre-`require` snapshot, so the whole file scored 0%. `MutationApplier` now registers the mutated file's canonical (`File.realpath`) path in `$LOADED_FEATURES` after applying the mutation, so a later `require`/`require_relative` is a no-op. Surfaced by the EV-7764 pagy stability canary: `gem/lib/pagy/classes/request.rb` went from 0% to 82.8% under `--jobs 4` (EV-vxgl, PR #1256, GH #1253)
- **Minitest integration reports `:error` instead of a misleading 0% when zero test methods run** — if the dispatched Minitest run executed no test methods (the resolved spec registered no `Minitest::Runnable` suite — commonly because the project's tests use a different framework such as the `test-unit` gem, or `--spec` points at the wrong file), `reporter.passed?` returned `true` for the empty run and every mutation was scored *survived*, producing a meaningless 0%. `run_minitest` now reports the dispatched test-method count; a zero-count run yields an error-shaped result so `classify_status` maps it to `:error` and the high-error-rate warning fires, instead of silently inflating the denominator. The Minitest analogue of the EV-720r RSpec fix. Surfaced by the EV-9cd2 kaminari stability canary (kaminari runs on `test-unit`, not Minitest) (EV-5dxk, PR #1257, GH #1254)

## [0.30.2] - 2026-05-15

### Fixed

- **`method_body_replacement` no longer corrupts methods with a method-level `rescue`/`ensure`** — for the shorthand form `def foo; stmts; rescue => e; ...; end` (no explicit `begin`), Prism makes `DefNode#body` a `BeginNode` whose `location` spans the *entire* `def...end` block — the `def` keyword and matching `end` included. The operator replaced that whole range with `nil` / `self` / `super`, obliterating the method framing and leaving the replacement dangling at the enclosing class/module scope; `super` replacements then raised `NoMethodError: super called outside of method` at load time, and the run miscounted every such mutation as an error. The operator now targets only the leading statements (`body.statements`) when the body is a `BeginNode`, preserving the `rescue`/`else`/`ensure` clauses and the `def` framing; methods with a rescue/ensure-only body (no leading statements) emit no mutation. Super *detection* still scans the full body, so a `super` call in any clause keeps the bare-super replacement candidate. Surfaced by the EV-5rtm redis-rb stability canary — 5 methods in `lib/redis/client.rb` (`ensure_connected`, `call_v`, `blocking_call_v`, `pipelined`, `multi`) all-errored before this fix (EV-9a6c, PR #1251, GH #1247)
- **`Minitest.autorun` stub now runs before the user `--preload` file** — the EV-7u9c fix (0.30.1) stubbed `Minitest.autorun` from `Integration::Minitest#ensure_framework_loaded` and `run_baseline_test_file`, both of which execute *after* `Runner#perform_preload`. When the user passed `--preload <file>` and that file required `minitest/autorun` (typical for `spec_helper.rb` / `test_helper.rb`), the `at_exit` handler was installed during preload — before the stub took effect — and the misleading "invalid option: --integration" banner returned at process exit. `Evilution::Runner::IsolationResolver#perform_preload` now invokes `Evilution::Integration::Minitest.stub_autorun!` immediately before requiring the preload file when `config.integration == :minitest`; it is a no-op for the RSpec integration. Surfaced by the EV-xqv3 rouge stability canary, whose `spec/spec_helper.rb` requires `minitest/autorun` (EV-5nxs, PR #1249, GH #1248)

## [0.30.1] - 2026-05-15

### Fixed

- **Minitest 5.11+ / 6.x reporter contract: `MinitestCrashDetector` now implements `prerecord(klass, name)`** — `Minitest::AbstractReporter` calls `prerecord` on every reporter immediately before each test runs; the crash detector implemented `start` / `report` / `record` / `passed?` but not `prerecord`, so on any project using Minitest ≥ 5.11 every mutation aborted with `undefined method 'prerecord' for an instance of Evilution::Integration::MinitestCrashDetector` and the run reported score 0.0 / all-errored regardless of actual test behavior. PR #1207 (EV-l6gx) addressed the `run_all_suites` vs `__run` dispatch gap but did not audit the reporter interface; this patch closes the remaining hole. Surfaced by the EV-5rtm redis-rb stability canary against Minitest 6.0.6 (EV-ju3o, PR #1243, GH #1240)
- **`Minitest.autorun` no longer installs an at-exit handler when invoked by evilution-loaded user helpers** — Minitest-based projects (redis-rb, mail, others) routinely have `test/helper.rb` do `require "minitest/autorun"`, which installs an `at_exit` block calling `Minitest.run(ARGV)`. Evilution loads those helpers during baseline and per-mutation execution, so the handler ran at evilution's own process exit, saw the original `ARGV` (still carrying `--integration`, `--spec`, `--preload`, ...), and Minitest's option parser printed a misleading "invalid option: --integration" usage banner after the mutation summary. `Evilution::Integration::Minitest.stub_autorun!` is now invoked right after `require "minitest"` in both the orchestrator's baseline path (`run_baseline_test_file`) and the per-instance `ensure_framework_loaded`; it redefines `Minitest.autorun` to a no-op (idempotently, keyed on the redefined method's `source_location`) so subsequent `require "minitest/autorun"` calls in user code never register the handler. Cosmetic-only fix: mutation scoring and exit code were already correct (EV-7u9c, PR #1244, GH #1241)

## [0.30.0] - 2026-05-15

### Added

- **Two new mutation operators bring the default registry to 74** — `LastExpressionRemoval` strips a trailing literal (`true`/`false`/`nil`/integer/symbol) from a method body, targeting the idiomatic `def predicate?; side_effect; true; end` pattern where the explicit literal return value is the high-signal behavior under test (EV-74e3, PR #1236). `ArgumentMethodCallReplacement` drops a method call appearing in argument position (`fn(x.attr)` → `fn(x)`, also inside hash values, array elements, and keyword arguments), surfacing the common log-payload / structured-data substitution pattern under its own operator name instead of buried under `method_call_removal` (EV-m47s, PR #1237)
- **`MutationPlanner` now deduplicates byte-identical mutations across operators** — key is `(file_path, mutated_source)`; first-registered operator wins. Eliminates wasted compute and inflated denominators when multiple operators produce the same edit (e.g. `statement_deletion` + `last_expression_removal` both deleting a trailing literal). `DeadCode` equivalence heuristic widened to recognize `last_expression_removal` so unreachable trailing literals retain equivalent-classification regardless of which operator name survives dedup (PR #1236 and follow-up review)
- **`BodyCallNeutralizer`: strip non-idempotent class/module body calls before re-eval in fork workers** — DSL registries (`register_mixin`, plugin registration, etc.) raise on second invocation because they assume single-eval semantics. The parent's preload already executed them; re-running them in the child fork is wasted work that aborts the eval before the mutated method takes effect. The neutralizer walks the Prism tree, replaces non-allowlisted top-level call statements with `nil` byte-for-byte, and extends the replacement range to cover heredoc bodies and terminators. Lazy-load-aware: a `$LOADED_FEATURES` snapshot taken at parent preload-end gates neutralization on whether the target file was actually preloaded — first-load-in-child files (e.g. roda's `lib/roda/plugins/typecast_params.rb`) are left intact so subsequent statements depending on those DSL-defined methods do not cascade `NameError` (#1195, EV-70hd PR #1232)
- **Setup-warning subsystem surfaces silent mutation failures** — when ≥80% of mutations error with ≥80% of those errors sharing a single error class, the warning formatter emits a class-specific hint (`NameError` → preload pointer; `LoadError` → require path; etc.) telling the user the run's numbers are unreliable and where to look. Wired into the CLI text reporter; visible in MCP `evilution-mutate` output too (#1216, #1168)
- **`mutate` CLI alias for `run`** — `evilution mutate path/foo.rb` is now equivalent to `evilution run path/foo.rb`; matches the `gem` name users reach for first (#1172)
- **`--preload PATH` flag with explicit fallback + error surface** — supersedes implicit autoloading. Resolves the path with explicit error messages when the file is missing or unreadable; falls back to the inferred convention only when explicitly opted in. MCP option parser accepts boolean `false` to disable preload entirely (#1171)
- **Method splicing for live method redefinition (`Evilution::Mutator::Splice`)** — supports method-level swaps in workers that previously required full source re-eval. Plumbed alongside the existing source-evaluator strategy (#1194)
- **Fork-protocol length-prefixed payloads** — replaces the ad-hoc line-terminated protocol that could hang when payload contents contained newlines. Worker self-baseline script can now use multiple jobs safely; the previous skip list for fork-using files was removed (#1176, #1177, #1178)
- **MCP / session / config schema versioning** — MCP tool envelopes carry `Evilution::MCP::CONTRACT_VERSION` (currently `1`); session JSON files declare a `schema_version`; configuration files (`.evilution.yml`) validated against a versioned schema. Forward compatibility now follows a documented policy (#856, #857, #858)
- **`docs/versioning.md`** — explicit policy on what counts as the public contract, what triggers a major bump, and how deprecations work. Linked from the top of `CHANGELOG.md` and the `## Versioning` section of `README.md` (#864)
- **Dual-runtime harness scripts for self-mutation testing** — run evilution's own suite against mutated evilution code in a separate Ruby process, isolating bootstrap effects (#1175)

### Fixed

- **Mutation scoring no longer silently inflates kills when RSpec returns nonzero with zero examples loaded** — `Baseline` now accepts `test_files:` and honors `--spec` at the baseline phase (previously the `--spec` flag was only consulted at mutation time, so the misleading "No matching test found... Use --spec to specify the test file" warning fired even when the user *did* pass `--spec`). `Integration::RSpec#execute_run` captures `RSpec.world.example_count` after the run; if the status is nonzero and zero examples loaded, `ResultBuilder#from_run` returns an explicit error hash so `classify_status` reports `:error` instead of falling through to `:killed`. Without this, environments with `fail_if_no_examples = true`, autoload mismatches, or spec-file load failures would mark every mutation as killed regardless of whether any example ran (EV-720r, PR #1234)
- **`class X < Struct.new(...)` (or `Data.define`, dynamic `Class.new`) no longer crashes the eval with `TypeError: superclass mismatch`** — `RedefinitionRecovery` now handles `TypeError` for messages containing "superclass mismatch": strips the constants the source declares (same path as the existing `ArgumentError 'already defined'` recovery) and retries once. If the retry still raises, the mutation reports `:error` rather than being silently miscounted as survived. Unblocks sinatra's `lib/sinatra/base.rb` and similar Rack-middleware-style anonymous-parent class patterns (EV-lqpn, PR #1235)
- **Gem detector now disambiguates multiple gemspecs in a single root** — when a repository ships e.g. `dotenv.gemspec` alongside `dotenv-rails.gemspec`, the previous `Dir.glob.first` was filesystem-order-dependent and often picked the wrong companion gem, triggering `uninitialized constant Rails` at preload. New three-tier resolution: exact-entry match against the target's `lib/foo.rb` path, then first-lib-subdirectory match, then the shortest gemspec basename as the conventional "parent" gem (EV-b0ee, PR #1224)
- **Heredoc-body orphaning across mutation operators centralized in `Evilution::AST::HeredocSpan`** — operators whose byte edit straddles a `<<~MARKER` anchor (argument_removal, argument_nil_substitution, method_call_removal, statement_deletion, method_body_replacement, block_removal, conditional_branch, string_interpolation, etc.) previously emitted unparseable mutations whenever the kept range included the heredoc opener without its body/terminator. `Mutator::Base#add_mutation` now extends the byte range via a single shared visitor; when the replacement itself re-references a heredoc anchor, the mutation is skipped rather than emitted as broken bytes (EV-bjot, PR #1223)
- **`receiver_replacement` skips reserved-keyword method names** — replacing `obj.if` (where `if` is the method name spelled as a Ruby keyword) with bare `if` produced unparseable Ruby. The operator now strips writer-form `=` suffixes and bails out when the candidate is a Ruby reserved keyword (EV-xsg2, PR #1222)
- **`rescue_removal` removes the orphan `else` clause when stripping the sole `rescue`** — `begin; ...; rescue Foo; ...; else; ...; end` with the rescue clause removed previously left a dangling `else` without a matching `rescue`, which is invalid Ruby. The operator now visits `BeginNode` directly and computes structural clause boundaries, dropping orphan else atoms (EV-kws8, PR #1221)
- **`explicit_super` "remove all args" trims the dangling comma** — `super(a, b)` → `super()` was correctly handled; `super(a, b,)` → `super(,)` was not. The trailing-args boundary now walks block-start / rparen / args-end so the resulting `super` is always parseable (EV-05tp, PR #1230)
- **`positional-after-keyword` syntax error in argument removal** — eliminated cases where positional arg removal left a kwarg followed by a positional in the result, which Ruby rejects (#1202)
- **Interpolated-node string parts no longer crash mutators on non-string segments** — `visit_interpolated_symbol_node` / `visit_interpolated_regular_expression_node` / `visit_interpolated_x_string_node` now skip embedded StringNode parts instead of treating them as standalone string literals (EV-nmhi, #1201)
- **`block_param_removal` anonymous-forward safety check** — body uses of `&` / `*` / `**` previously crashed when the corresponding block-param was removed. The operator now scans the body for anonymous forwards before deciding to remove (EV-2cv1, #1200)
- **`string_literal` adjacent-string concatenation handled** — Ruby implicitly concatenates adjacent string literals at parse time; mutating one half could leave a syntactically wrong fragment. The operator now detects adjacent quoted literals via Prism's part-type predicates and `opening_loc`, and skips when the result would be unparseable (#1220)
- **`string_literal` backslash-continuation handling** — multi-line literals joined by trailing `\` survived mutation as half-statements; now correctly span the continuation range (#1196)
- **`BodyCallNeutralizer` heredoc handling preserves parseable output** — when a neutralized call carried a heredoc argument, the replacement-range collector now walks every variant of interpolated-string / x-string / interpolated-symbol / regex with a `heredoc?` predicate and extends the end offset to the heredoc terminator's line (#1208)
- **Minitest version compatibility (Minitest 6 removed `__run`)** — `Integration::Minitest` now dispatches to the correct runner method based on the installed Minitest version; integration spec updated to assert the dispatch contract without `NoMethodError` regressions (#1207)
- **Nil-replacement crash in parallel cleanup accessors** — pool teardown could call accessors on partially-initialized worker state; nil-guards added in the affected paths (#1174)
- **`indexable?` skips symbol/string keys** — the index-conversion operators no longer attempt receiver mutation on call sites whose argument is itself a symbol/string literal (the receiver is necessarily indexable in those cases; the mutation produced no new signal) (#1173)
- **Error rate warning formatter wired into text reporter** — high error rates now produce a visible single-line warning before the mutations breakdown (#1168)

### Changed

- **MCP `evilution-mutate` default verbosity tightened to fit agent token caps** — minimal verbosity reports only the high-signal slice (summary + survived); full verbosity audited for unresolved-diffs leaks. Error sampling at minimal verbosity (cap per error class) prevents deadlock when thousands of mutations fail with the same exception (#1169, #1170, EV-r1tt)

## [0.29.0] - 2026-05-06

### Changed

- **Internal codebase hygiene sweep — `Metrics/AbcSize` ceiling tightened from `25` → `17`** — every method exceeding the new threshold was refactored via pure extract-method (no behavior change). ~48 sites across `lib/evilution/{ast,cli,compare,config,disable_comment,integration,mcp,mutation,mutator,parallel,reporter,runner,session,spec_ast_cache}` plus supporting `scripts/` utilities. No public API, CLI flag, or output changes; mutation operators and report emission are bit-identical. The upper bound on per-method ABC is now strictly enforced repo-wide — only `lib/evilution/runner.rb` remains in `.rubocop_todo.yml` (#371, PR #1160 + per-file sub-PRs)
- **Tuple-return methods across the runner pipeline migrated to named `Data.define` value objects** — internal-only refactor introducing typed return shapes for `Runner::MutationExecutor#call` (→`ExecutionResult`), `Runner::MutationPlanner#call` (→`Plan` plus internal `GenerationResult` / `DisabledFilterResult` / `SigFilterResult` / `EquivalentFilterResult`), `Parallel::WorkQueue` outputs, `Cache#partition` (→`Partition`), `Config.normalize_limit` (→`LimitResult`), `Mutation::Slicer.collect_chain` (→`Chain`), `slice_affected_lines` (→`AffectedSlices`), `CLI::Parser::FilesAndRanges` (→`ParsedPaths`), and assorted CLI command helpers. Improves call-site readability without affecting external behavior (#948, PR #1094; #949, PR #1095; #950, PR #1096; #951, PR #1097; #952, PR #1098; #953, PR #1099; #954, PR #1100; #955, PR #1101; #956, PR #1102)

## [0.28.0] - 2026-05-03

### Added

- **Operator profiles: `default` (current 72-operator set) and `strict` (adds aggressive truthiness mutators)** — pre-merge audits can opt into a more sensitive operator mix. The `strict` profile registers `PredicateToNil`, which replaces every `x.predicate?` call with `nil` to surface tests that only assert truthiness rather than exact return values. Wired through CLI (`--profile=strict`, `--strict` shortcut), `.evilution.yml` (`profile: strict`), and a new `Evilution::Mutator::Registry.for_profile(:default | :strict)` factory. `default` is unchanged, so existing CI runs are not affected (#920, PR #926)
- **Multi-file batch invocation documented** — `evilution path/a.rb path/b.rb path/c.rb` runs every file in a single Runner invocation so the framework (Rails, Sorbet, etc.) and the `preload` chain load **once** in the parent process. With `--isolation=fork` (default for Rails projects under `auto`), every per-mutation fork branches off the warmed parent — materially faster than `for f in ...; do bundle exec evilution run "$f"; done`. README now has a "5a. Multi-file batch scan" workflow section and an end-to-end runner spec covers two positional file paths; session save/load preserves per-file paths in `survived[].file` (#922, PR #927)

### Fixed

- **`Compare::Normalizer` mis-classified Mutant payload lines whose mutated source started with `--` or `++` as unified-diff headers** — pre-existing bug in `extract_from_mutant_diff` that would, for example, drop a removed line `--flag` (emitted as `---flag` in the diff). The new `DiffExtractor::Mutant` requires a trailing space after `---`/`+++` to match a header, preserving real payload. Equivalent Evilution/Mutant mutations on such lines now hash identically and `compare` no longer reports false additions/removals (#917, PR #934)

### Changed

- **Internal `Evilution::Compare::Fingerprint` SOLID refactor** — module-function form replaced with a class taking injectable `(extractor:, normalizer:)` collaborators and a `#call(diff:, file_path:, line:)` interface. Diff parsing extracted into `Evilution::Compare::DiffExtractor::{Evilution,Mutant}` strategy classes (one per format, common duck-typed interface), enabling open/closed extension for future tools without touching the orchestrator. `Compare::Normalizer` constructs both fingerprints once and reuses them across records (#917, PR #934)
- **`Evilution::Mutation` migrated to value-object composition** — sources, slice, parse status now Data.define-backed value objects (#822, PR #907)
- **`Evilution::Result::MutationResult` encapsulates memory and error state in dedicated Data.define value objects** — `MemoryStats` and `ErrorInfo` instead of flat positional fields (#823, PR #907)
- **`Reporter::Suggestion` registry/templates and the RSpec/Minitest template builders unified** — single `build` entrypoint per format (#824, PR #908; #849, PR #905; #850, PR #904)
- **`Reporter::HTML` namespace inlined into `report.rb`** — separate `namespace.rb` removed, autoload pattern adopted for sub-templates (#826, PR #909)
- **`Compare::LineNormalizer` extracted into its own class** — whitespace collapse separated from fingerprint orchestration (#829, PR #832)
- **`Evilution::Config` attribute assignment migrated to a transformation map** — single source of truth for type coercion across simple attributes (#830)
- **`Runner` `require` chain consolidated** — sub-component loading now centralized; circular-require pitfalls in `MutationExecutor` resolved with `Module#autoload` for child strategy/neutralizer files (#831)
- **Process cleanup helpers extracted into `Evilution::ProcessCleanup`** — `safe_kill(sig, pid)` and `safe_wait(pid)` shared by `Baseline`, `Isolation::Fork`, and `WorkQueue::Worker`, replacing scattered inline `rescue` modifiers swallowing `Errno::ESRCH`/`ECHILD` (#838)
- **`ProgressStreamer` and `Loop` error handling tightened** — generic `StandardError` rescues replaced with specific `Errno::EPIPE`/`Errno::EBADF`/etc.; once-only warning suppression added so a flood of failures cannot drown stderr (#827, #840)
- **Crash detector predicate methods renamed** — `has_*?` → `*?` per Ruby/RSpec conventions (`have_X` matcher calls `has_X?`; the renamed methods are still picked up by `be_X` matchers used in specs) (#839)
- **Rubocop hygiene sweep across 6 sites** — `Style/RescueModifier`, `Lint/UnusedMethodArgument`, `Lint/SuppressedException` (3 instances), `Security/Eval`, and `Security/MarshalLoad` (3 instances) inline disable comments removed in favor of either narrowed code, explanatory rescue-body comments, or main-`.rubocop.yml` per-file Excludes documented with the underlying trust boundary (#832, #833, #834, #835, #836, #837)

### Documentation

- **README "Operator Profiles" subsection** — explains the `default` vs `strict` profiles, how to opt in (CLI, config, shortcut), and what `strict` adds today (#920, PR #926)
- **README "5a. Multi-file batch scan" workflow** — documents Rails-loads-once amortisation and qualifies the speed claim by isolation mode (`fork` vs `in_process`) (#922, PR #927)
- **`.evilution.yml` template gained a `profile:` block** — generated by `evilution init` (#920, PR #926)

## [0.27.0] - 2026-04-26

### Added

- **`prism` declared as a runtime dependency (`>= 1.5, < 2`)** — Rails 7.1 stacks pin `prism 0.19` (which lacks `IfNode#subsequent`), causing a `NoMethodError` on the first `if` evilution mutated. Bundler now refuses incompatible prism versions at install time instead of crashing at runtime (#876, PR #891)
- **`--[no-]incremental` CLI flag** — `--no-incremental` overrides `incremental: true` from the config file for one invocation (cold-cache debugging, CI escape hatch). Last flag wins when both forms are given (#878, PR #897)
- **`--quiet-children` and `--quiet-children-dir DIR` flags** — redirect each forked worker's stdout/stderr to per-pid files under `tmp/evilution_children/<pid>.{out,err}` (configurable). Keeps parent output clean when app initializers (Datadog, Bullet, etc.) emit warnings on every fork. Trade-off: live worker errors only appear in the side files (`tail -f tmp/evilution_children/*.err`) (#880, PR #899)
- **Preload autodetect chain extended** — `Runner::IsolationResolver` now probes `spec/rails_helper.rb` → `spec/spec_helper.rb` → `test/test_helper.rb` (was: rails_helper + test_helper only). Rails projects that consolidate everything into `spec/spec_helper.rb` no longer need an explicit `preload:` setting. When the chain finds nothing under a Rails project, raises a `ConfigError` listing every path tried and pointing at `--preload` / `--no-preload` (#879, PR #898)
- **`evilution version` prints the bundled `mcp` gem version** — second line shows `mcp gem X.Y.Z (server compatibility)`. Run inside the same bundle the MCP server uses to confirm what's loaded after a `bundle update` (#883, PR #894)
- **Public feedback channel exposed across CLI and MCP surfaces** — when a run hits friction (`errored`, `unparseable`, or `unresolved` buckets > 0; baseline failure; MCP error response), evilution surfaces a single GitHub Discussions URL so agents can suggest filing feedback. CLI text reports gain a one-line footer; the CLI error-exit path emits the same line on stderr (both suppressed by `--quiet`, `--format=json`, `--format=html`). MCP `evilution-mutate` responses embed `feedback_url` + `feedback_hint` on friction (and always on error payloads); the `minimal` verbosity contract is preserved (no extra keys). New MCP `evilution-info action=feedback` returns `{ discussion_url, version, guidance_for_agent }` on demand for any feedback intent including missing-capability requests on clean runs. Tool descriptions and the README MCP "Feedback channel" subsection prominently document the **explicit user-consent gate** (agents must never post on the user's behalf without explicit approval) and **privacy expectations** (never include secrets, env vars, project name, file paths, source code, or class/method names from user code — the channel is public). By construction, no run-derived data is embedded in any feedback field — agent + user compose any actual payload themselves (#900, PR #901)

### Fixed

- **`Cache#store` crashed with `TypeError: no implicit conversion of nil into String` when `incremental: true` and `jobs >= 2`** — `Strategy::Parallel#run_batch` called `batch.each(&:strip_sources!)` before `@cache.store`, leaving `mutation.original_source = nil` for `Digest::SHA256.hexdigest`. Reordered so store runs before strip; added a defensive nil-source guard in `Cache#store` mirroring the existing one in `Cache#fetch` (#875, PR #890)
- **`block_removal` produced unparseable mutations on block-pass arguments (`map!(&:sym)`, `index_by(&:id)`, `flat_map(&block)`)** — operator stripped the `BlockArgumentNode` from inside the call's parens, leaving a dangling open paren. Operator now skips emission when `node.block.is_a?(Prism::BlockArgumentNode)`; explicit `{}` / `do..end` blocks are unaffected (#881, PR #895)
- **`method_body_replacement` errored at runtime when generating the `super`-replacement on methods whose enclosing class had no parent implementation** — `super`-replacement now only emitted when the original body already calls `super` (`SuperNode` or `ForwardingSuperNode`), using that as a heuristic that a super target exists in this context. Methods without `super` get only the `nil` and `self` replacements (#877, PR #892)

### Documentation

- **README "Installing on Rails 7.1 + Ruby 3.3" section** — covers the `cgi 0.5.0` (Rails-pinned) vs `cgi 0.5.1` (Ruby 3.3 default-gem) Bundler activation conflict, the sidecar `Gemfile.local` workaround (`eval_gemfile("Gemfile")` + add evilution + prism), the `BUNDLE_GEMFILE=Gemfile.local` invocation, and guidance on whether to commit or `.gitignore` the resulting `Gemfile.local.lock` (#882, PR #893)
- **README MCP "After upgrading the gem: restart the MCP server" subsection** — explains that the MCP server is a long-lived stdio process the agent host spawns; `bundle update evilution` swaps the gem on disk but the running process keeps the old code in memory until restart. Symptom is opaque "Internal error" responses to flags the old build doesn't recognize (#883, PR #894)

## [0.26.0] - 2026-04-24

### Removed

- **Deprecated MCP session tools removed** — `evilution-session-list`, `evilution-session-show`, `evilution-session-diff` shims (deprecated since #637 after consolidation into `evilution-session`) deleted (#686, PR #851)

### Fixed

- **`preload` silently ignored under `:in_process` isolation** — `Runner::IsolationResolver#perform_preload` gated the preload on `resolve_isolation == :fork`, so non-Rails projects (auto-resolving to `:in_process`) silently skipped `preload:` from `.evilution.yml` or `--preload`. Preload now runs for `:in_process` too (#868, PR #871)
- **`--target ClassName` silently narrowed to git-changed files** — when only a class/method target was given with no file scope, `Runner::SubjectPipeline#target_files` fell back to `Git::ChangedFiles`, producing a misleading `no method found matching 'X'` error when the class file was not in the working-tree diff. Target files now resolve from the configured source when a method/class target is given without explicit file scope (#869, PR #872)

### Changed

- **Internal `Evilution::Compare` refactor** — `lib/evilution/compare.rb` split into one class per file under `lib/evilution/compare/` (`Categorizer`, `Detector`, `Fingerprint`, `InvalidInput`, `Normalizer`, `Record`); `rubocop:disable Style/OneClassPerFile` removed (#825, PR #852)
- **Internal `Evilution::Integration::Base` refactor** — decomposed into focused collaborators under `Evilution::Integration::Loading::*` (`SyntaxValidator`, `SourceEvaluator`, `ConstantPinner`, `RedefinitionRecovery`, `ConcernStateCleaner`, `MutationApplier`) plus shared helpers `Evilution::AST::ConstantNames` and `Evilution::LoadPath::SubpathResolver`. `Integration::Base` now delegates mutation application to an injectable `MutationApplier`; no user-visible behavior change (#845, PR #873)

## [0.25.0] - 2026-04-21

### Added

- **`compare` command** — compare two saved mutation runs (JSON files, e.g. `.evilution/results/*.json`) and categorize each mutation into fixed / new / persistent / flaky / reintroduced buckets; supports `--against PATH --current PATH` flag binding or positional paths, emits `--format json` or `text`. Useful for CI gates that track regressions between runs (#746, #749, #750, #810, #811, #812, #813)
- **Per-mutation example targeting** — when a mutation is scoped to a specific method, the RSpec integration filters the resolved spec file to only the examples whose body text references symbols from the mutated method; typical workloads run a fraction of the file per mutation. New flags: `--no-example-targeting` disables the optimization, `--example-targeting-fallback MODE` picks between `full_file` (default) and `unresolved` when no example matches. Also adds `--spec-pattern GLOB` to restrict resolved spec candidates (#732, #800, #801, #802, #803, PR #816)
- **`:unparseable` mutation status** — mutations whose generated source fails to parse (e.g. dangling heredoc openers after `method_body_replacement`) are short-circuited before test execution and reported as a separate status, excluded from the score like `:unresolved`. Includes HTML, JSON, and text reporter support, MCP `info statuses` action, and a dedicated HTML "Unparseable" details section (#724, #725, #726, #728, #731)
- **`:neutral` details in HTML report** — surfaces mutations that were reclassified as neutral (infra errors, baseline-failed specs) in a dedicated HTML section so users can distinguish them from real kills (#758, #759)
- **Per-worker SQLite DB isolation** — `Parallel::WorkQueue` sets `ENV["TEST_ENV_NUMBER"]` per forked worker (`""` for worker 1, `"2"` for worker 2, …) following the [`parallel_tests`](https://github.com/grosser/parallel_tests) convention; Rails apps whose `config/database.yml` interpolates `TEST_ENV_NUMBER` now get one SQLite file per worker. When a parallel run is detected against a SQLite-backed `test:` section, evilution prints a one-time startup notice pointing to the README (#817, #819)
- **Infrastructure error neutralization** — results are reclassified as `:neutral` when the failure came from test infrastructure rather than the mutation itself. Two independent paths: (1) `:error` from `LoadError` / `NameError` whose first backtrace frame is `spec_helper.rb`, `rails_helper.rb`, or `spec/support/`; (2) `:killed` from a CrashDetector `test_crashed` whose sole crash class is in `INFRA_CRASH_CLASSES` (`ActiveRecord::StatementTimeout`, `ActiveRecord::Deadlocked`, `ActiveRecord::ConnectionTimeoutError`, `ActiveRecord::LockWaitTimeout`, `Timeout::Error`, `SQLite3::BusyException`). Keeps mutation scores clean under parallel DB contention and broken spec setup (#757, #814, #818)
- **Worker recycling** — `Parallel::WorkQueue` accepts `worker_max_items: N` to spawn a fresh worker after every N mutations; prevents unbounded RSS growth on long parallel runs. Defaults to no recycling. Works alongside `prefetch > 1` with bounded overshoot (#785)
- **`evil` executable** — short alias for `evilution` (handy with `alias be='bundle exec'` → `be evil run ...`) (#720)
- **`:unresolved` mutation status** — mutations whose source file has no resolvable spec/test are reported as `:unresolved` (coverage gap, not a failure) instead of erroring out; `--fallback-full-suite` still opts into running the whole suite (#718, #719)
- **MCP `info statuses` action** — returns a glossary of mutation result statuses (survived / killed / timeout / error / neutral / equivalent / unresolved / unparseable) with descriptions (#756)
- **RSpec evilution templates** — scaffold files helping users stand up evilution config and CI workflows faster (#488)
- **Peak-RSS regression spec** — benchmark fixture that asserts a 250-mutation workload stays under the documented peak-RSS budget; guards against memory regressions in isolation and pool code paths (#748)
- **Source AST caching** — caches parsed ASTs keyed by path + mtime, reducing re-parse cost when the same source file is referenced by multiple mutation plans in one run (#772, #803)
- **Survived-mutant unified diff output** — CLI and JSON surfacing of unified diffs alongside each survived entry (and in `util mutation`), matching the inline-patch format used by reviewers (#733, #735, #737, #741)

### Changed

- **Argument mutators refactored** — shared collaborators for position-style argument mutators (array/hash/call args); no user-visible behavior change (#734)
- **`MCP::Mutate` refactored** — split into focused collaborators; no user-visible behavior change (#489)
- **`ReportTrimmer` enhancements** — supports new statuses (`:unresolved`, `:unparseable`, `:neutral`) and keeps JSON/HTML output compact on big runs (#763)
- **Minitest assertion lookup refactored** — assertion values use indexed lookup instead of linear scans when matching integration mutators (perf win on large test suites) (#780)
- **`SourceSurgeon` parse status exposed** — carries a `parse_status` field through to `MutationResult` so the runner can short-circuit unparseable mutations cleanly (#724)
- **Original and mutated slices tracked on every mutation** — `Mutation` now carries both `original_slice` and `mutated_slice`, enabling accurate diff rendering without re-reading source files (#730)

### Fixed

- **`ThreadError: can't be called from trap context` in `TempDirTracker.cleanup_all`** — the signal handler installed by `Runner` called `FileUtils.rm_rf` under `Signal.trap`, which raises `ThreadError` for mutex operations executed from a trap context; now the cleanup path avoids the mutex when invoked from trap and falls back to direct enumeration with graceful `Errno::ENOENT` rescue (#793)
- **`Encoding::UndefinedConversionError` under Rails with `Encoding.default_internal = UTF-8`** — `Parallel::WorkQueue` pipes default to text mode and transcoded ASCII-8BIT Marshal payloads to UTF-8, failing on any high byte with no UTF-8 mapping; all pipe ends are now forced into `binmode` (#786, #788)
- **Zombie worker processes on mid-run errors** — when a worker exited unexpectedly or the map raised, `Parallel::WorkQueue` left children in a zombie state until the main process exited; now reaps child PIDs on every error path (#747)
- **Preload / spec_helper load errors** (continued from 0.22.x) — consolidated fallback logic so missing `rspec-core` surfaces a clear `ConfigError` rather than a bare `LoadError` in parallel runs (#742, #743, #745)

## [0.24.0] - 2026-04-14

### Added

- **`--fallback-full-suite` CLI flag** — when a mutation has no matching spec/test (spec resolver finds nothing), run the whole test suite instead of marking the mutation `:unresolved` and skipping; opt-in so the default remains fast (#697, PR #707)

### Fixed

- **`require_relative` in mutated files broken for sibling files** — the previous temp-dir copy strategy wrote the mutated source to a scratch directory where sibling source files did not exist, so any `require_relative "./sibling"` inside a mutated file failed to resolve; `Evilution::Integration::Base` now evaluates mutated source via `eval` with `__FILE__` set to the original path, so `require_relative` and `__dir__` resolve against the real source tree (#700, PR #708)

### Changed

- **Internal `Evilution::Reporter::HTML` refactor** — `lib/evilution/reporter/html.rb` (previously 410 lines) decomposed into section collaborators with one ERB template per section and CSS extracted to `lib/evilution/reporter/html/assets/style.css`; no output changes (#487, PR #712)
- **Internal `Evilution::Runner` refactor** — extracted `BaselineRunner`, `IsolationResolver`, `MutationPlanner`, `SubjectPipeline`, `Diagnostics`, `MutationExecutor`, and `ReportPublisher` collaborators; no user-visible behavior change (#486, PR #711)
- **Internal `Evilution::CLI::Parser` refactor** — decomposed into `CommandExtractor`, `FileArgs`, `OptionsBuilder`, and `StdinReader`; no user-visible behavior change (#703, PR #706)

## [0.23.0] - 2026-04-14

### Changed

- **Internal CLI refactoring** — `lib/evilution/cli.rb` was decomposed into smaller, focused units for readability and maintainability; no user-visible behavior change (#485, PR #704)

### Fixed

- **`session show` / `session diff` / `util mutation` diff output double-spaced between lines** — the text printers piped each diff line through `io.puts` even though `String#each_line` already yields a trailing newline, so every diff line was separated by a blank line; now `line.chomp` strips the trailing newline before `puts` re-adds it, rendering diffs with correct spacing (PR #704)
- **`subjects` summary printed "1 subjects, 1 mutations"** — the summary line always pluralized, producing grammatically incorrect output for single-element results; now pluralizes both nouns independently via a `pluralize` helper so single counts read "1 subject, 1 mutation" (PR #704)
- **`session show` crashed on permission errors and other `SystemCallError`s** — `Session::Store#load` can raise `Errno::EACCES` or other `SystemCallError`s (e.g. permission denied on `File.read`) which were not rescued, causing a hard crash instead of a clean exit 2; now wraps `SystemCallError` as `Evilution::Error` in `Commands::SessionShow` for parity with `Commands::SessionDiff` (PR #704)

## [0.22.7] - 2026-04-13

### Fixed

- **Rails 8 models with `enum`: every mutation errors with `ArgumentError`** — re-running the class body via `load`/`require` retriggered Rails 8's `detect_enum_conflict!` because the enum's predicate methods already existed from the first load, so mutations scored 0% on any affected file; now `remove_defined_constants` drops constants defined by the mutated source (via `remove_const` on the parent namespace) before re-loading, so the class body runs on a fresh constant and DSLs with conflict detection (enum, and any future DSL with redefinition guards) see a clean slate (#683)

## [0.22.6] - 2026-04-12

### Fixed

- **Zeitwerk re-autoloads original file during mutation load** — Zeitwerk's `const_added` hook re-autoloaded the original source when a module constant was reopened from a temp-dir copy, re-setting `@_included_block` after `clear_concern_state` already removed it; now `pin_autoloaded_constants` resolves all module/class constants from the source via `Object.const_get` before loading, preventing the autoloader from re-triggering (#680)

## [0.22.5] - 2026-04-12

### Fixed

- **`ActiveSupport::Concern` modules: all mutations error with `MultipleIncludedBlocks`** — re-evaluating a mutated concern file triggered Rails' guard because `@_included_block` (and `@_prepended_block`) was already set from the original load with a different `source_location`; now `clear_concern_state` removes these instance variables from affected concern modules before `require`/`load`, matching both original file paths and temp-dir copies via subpath suffix so consecutive mutations of the same concern also succeed (#676, PR #678)

## [0.22.4] - 2026-04-12

### Fixed

- **`LoadError: cannot load such file -- spec_helper` during preload** — `perform_preload` ran before `ensure_framework_loaded`, so `spec/` was not on `$LOAD_PATH` and `rspec/core` was not loaded when `rails_helper.rb` tried to `require 'spec_helper'` and call `RSpec.configure`; now `prepare_load_path_for_preload` adds `spec/` to `$LOAD_PATH` and loads `rspec/core` before the preload file; errors (e.g. missing `rspec-core` gem) propagate as `ConfigError` with clear context (#669, #673)

## [0.22.3] - 2026-04-12

### Fixed

- **`LoadError: cannot load such file -- spec_helper`** — projects with `--require spec_helper` in `.rspec` failed on every mutation because `spec/` was not on `$LOAD_PATH`; RSpec's CLI normally adds it, but evilution calls `RSpec::Core::Runner.run` directly, bypassing the CLI; now adds `spec/` to `$LOAD_PATH` in `ensure_framework_loaded`, `baseline_runner`, and `perform_preload`; also loads `rspec/core` before preloading so that `spec_helper.rb` can use `RSpec.configure` (#669)

## [0.22.2] - 2026-04-12

### Added

- **Rails-aware isolation auto-selection** — `isolation: :auto` (the default) now detects Rails projects by walking up from target files looking for `config/application.rb`; when Rails is detected, isolation resolves to `:fork` instead of `:in_process`, preventing indefinite hangs caused by Rails' `Thread.handle_interrupt(Exception => :never)` masking `Timeout.timeout`'s `Thread#raise` (#662, #663, PR #665)
- **Parent-process preload for fork isolation** — new `--preload FILE` / `--no-preload` CLI flags and `preload:` config key; when fork isolation is active on a Rails project, evilution auto-detects and preloads `spec/rails_helper.rb` or `test/test_helper.rb` in the parent process so forked children inherit the loaded framework via copy-on-write, eliminating per-mutation Rails boot cost (#662, PR #665)
- **`Evilution::RailsDetector` module** — lightweight filesystem-only detection of Rails roots with memoized cache and thread-safe mutex; used by both isolation resolution and preload auto-detection (#662, PR #665)
- **Isolation strategy documentation** — `docs/isolation.md` explains the three strategies, the `handle_interrupt` hazard, and preload configuration (#662, PR #665)

### Fixed

- **`run_mutations_parallel` ignoring `--isolation`** — parallel mode hardcoded `Isolation::InProcess.new` for its worker isolator, silently overriding `config.isolation`; now uses `build_isolator` so `--jobs N --isolation fork` correctly uses fork per-mutation inside workers (#663, PR #665)
- **Rails detection failing for auto-resolved targets** — `detected_rails_root` used `config.target_files` which is empty in git-changed or source-glob modes; now uses memoized `resolve_target_files` so Rails is detected regardless of how targets were specified (PR #665)
- **`SyntaxError` in preload file escaping rescue** — `perform_preload` rescued `LoadError, StandardError` but `SyntaxError` is a `ScriptError` (not `StandardError`); now rescues `ScriptError, StandardError` (PR #665)
- **Isolator built eagerly before targets resolved** — `build_isolator` ran in `initialize` before `resolve_target_files`; now lazy-initialized on first use, ensuring Rails detection has resolved targets available (PR #665)

### Changed

- **Isolation warning for explicit `in_process` under Rails** — when a user explicitly passes `--isolation in_process` on a detected Rails project, evilution emits a one-shot stderr warning about the `handle_interrupt` hang hazard and proceeds; suppressed by `--quiet` (#662, PR #665)

## [0.22.1] - 2026-04-10

### Added

- **Error class and backtrace capture** — `MutationResult` now stores `error_class` and `error_backtrace` alongside `error_message`; the backtrace array is duplicated and frozen to keep results immutable; both fields are threaded through `Isolation::Fork` (Marshal-safe across the IPC pipe), `Isolation::InProcess`, and the runner's `compact_result` / `rebuild_results` path (#648, PR #659)
- **Verbose error diagnostics** — `--verbose` now logs error class, message, and the first 5 backtrace lines for errored mutations (previously `--verbose` only showed memory/GC stats, leaving errors invisible) (#648, PR #659)
- **Error details in JSON reports** — JSON reporter output includes `error_class` and `error_backtrace` fields under `errors[]` entries when present, so downstream tools (CI, MCP consumers) can surface failure causes without re-running (#648, PR #659)

### Fixed

- **Silent load-time crashes in `Isolation::Fork`** — mutations that raised non-`SyntaxError` script errors at load time (e.g. `NoMethodError: super called outside of method`) escaped `Integration::Base`'s narrow rescue and either surfaced cryptically or went silent under fork isolation; both isolators now rescue `ScriptError, StandardError` as a safety net and report them as `:error` status with full class and backtrace (#646, PR #656)
- **`symbol_literal` operator breaking keyword arguments** — mutating symbols in label form (`foo:` inside hash literals or keyword arguments) produced invalid Ruby source; the operator now detects label-form symbols via Prism's `closing_loc` and skips them, only mutating standalone symbol literals (`:foo`) (#647, PR #657)
- **Syntax errors in mutated source crashing in-process runs** — `Integration::Base#apply_mutation` now captures `SyntaxError` during `require`/`load` and returns a structured error result instead of propagating the exception up through `call`; error results include the error class and backtrace for diagnosis (#644, #645, PR #653, PR #655)

### Changed

- **Integration::Base refactor** — `apply_mutation` split into `apply_via_require` and `apply_via_load` helpers; rescue scope moved from `#call` to `#apply_mutation` so load-time errors return a result hash while abstract-method `NotImplementedError`s still propagate as intended

## [0.22.0] - 2026-04-09

### Added

- **Minitest integration** — full Minitest support as an alternative to RSpec; abstract `Integration::Base` framework with template method pattern; `Integration::Minitest` with programmatic `Minitest.__run` execution, `MinitestCrashDetector` reporter for distinguishing assertion failures from crashes; `--integration minitest` CLI flag and `integration: minitest` config option; `SpecResolver` parameterized for Minitest file discovery (`test/`, `_test.rb`); plugin-based runner dispatch via `INTEGRATIONS` registry; baseline runner abstracted from RSpec with injectable runner callable; Minitest concrete suggestion templates using `def test_`/`assert_equal` style (#223, #224, #225, #226, #227, #228, #229, #230)
- **New mutation operators (3)** — `index_to_at` replaces `arr[0]` with `arr.at(0)` for array index access (#618); `regex_simplification` simplifies regex character classes and quantifiers (#514); `block_pass_removal` removes block arguments (`&...`) in method calls (#619)
- **Mutation density benchmarking** — comparison tools and methodology for measuring mutation density against reference tool; baseline results and operator classification documents (#523, #526, #541)

### Fixed

- **Multi-byte character offset bug** — Prism byte offsets were used with character-based `String#[]`, causing garbled source extraction for files with multi-byte characters (UTF-8 Cyrillic, Thai, CJK, etc.); fixed `AST::Parser`, `DisableComment`, and 7 mutation operators to use `byteslice`/`getbyte`; added `byteslice_source` helper to `Mutator::Base` (#615)

### Changed

- **Operator count** — 72 operators (up from 69), with new index-to-at, regex simplification, and block pass removal operators
- **Test framework support** — RSpec and Minitest both supported; documentation updated throughout CLI help, MCP tool descriptions, and README

## [0.21.0] - 2026-04-08

### Added

- **Heredoc-aware string mutations** — `string_literal` operator now skips literal text in heredocs (all variants: `<<HEREDOC`, `<<-HEREDOC`, `<<~HEREDOC`, `<<~'HEREDOC'`); still mutates string literals inside interpolated expressions (`#{"literal"}`); uses Prism's built-in `heredoc?` detection (#522, #545, #546, #547)
- **`--skip-heredoc-literals` CLI flag** — completely suppresses all string literal mutations inside heredocs, including strings within interpolated expressions; configurable via CLI flag and `.evilution.yml` (#548)
- **Temp-file mutation approach** — mutations are applied to temporary file copies instead of overwriting original source files; uses load-path redirection (`$LOAD_PATH.unshift`) so `require` resolves the mutated copy; original files are never modified during mutation runs (#537)
- **Zeitwerk-compatible load-path redirection** — forked test processes redirect the load path to pick up mutated temp files, compatible with Zeitwerk-like autoloaders (#550, #551)
- **Temp directory cleanup and tracking** — `TempDirTracker` ensures mutation temp directories are cleaned up after each run, preventing temp file accumulation (#552)
- **Integration tests for temp-file mutation** — end-to-end tests verifying original file protection, temp file cleanup, and sandbox isolation during forked mutation runs (#554)
- **Integration tests for heredoc mutation behavior** — full-pipeline tests covering plain, squiggly, non-squiggly, dash, single-quote, interpolated, nested, and mixed heredocs (#549)

### Changed

- **Mutation isolation** — mutation runs no longer modify original source files on disk; all mutations are applied to temporary copies, improving safety for concurrent usage and editor integration
- **Operator options threading** — `Registry#mutations_for` accepts `operator_options` hash, passed through to operator constructors; enables per-operator configuration like `skip_heredoc_literals`
- **Dependencies** — bumped `mcp` gem to 0.11.0; bumped `ruby/setup-ruby` CI action to 1.300.0

## [0.20.0] - 2026-04-08

### Added

- **New mutation operators (10)** — `loop_flip` swaps `while`↔`until` loops (#581); `string_interpolation` replaces `#{expr}` content with `nil` (#582); `retry_removal` removes `retry` statements from rescue blocks (#583); `case_when` removes `when` branches, replaces bodies with `nil`, removes `else` (#584); `predicate_replacement` replaces predicate method calls (`foo?`) with `true`/`false` (#585); `equality_to_identity` converts `a == b` to `a.equal?(b)` (#586); `lambda_body` replaces lambda/proc bodies with `nil` (#588); `begin_unwrap` removes bare `begin..end` wrappers (#589); `block_param_removal` removes `&block` parameters from method definitions (#590)
- **Method body replacement expansion** — `method_body_replacement` now generates `self` and `super` replacements alongside `nil` (#587)
- **SendMutation expansions** — added `downcase`↔`upcase` (#594), `strip`→`lstrip`/`rstrip`, `lstrip`→`strip`, `rstrip`→`strip`, `chomp`↔`chop` (#595) method swap pairs
- **Coverage gap detection and reporting** — survived mutations are grouped by `(file, subject, line)` into coverage gaps; reported in CLI (`N coverage gaps` header with grouped entries), JSON (`coverage_gaps` key), HTML (grouped gap entries with operator tags), and session data (#592)
- **VoidContext equivalent heuristic** — detects equivalent mutations where collection methods are swapped in void context (e.g. `each`↔`map`, `each`↔`reverse_each` when return value is unused); uses Prism AST parent-node walking (#593)
- **AliasSwap heuristic expansion** — added `count`↔`size` and `detect`↔`find` alias pairs for equivalent detection (#591)
- **Related spec heuristic** — automatically detects mutations involving `.includes()` and finds related request/integration/feature/system specs by domain name, improving test targeting for association mutations (#596)
- **Crash detection in RSpec integration** — `CrashDetector` formatter distinguishes assertion failures from runtime crashes (e.g. `NoMethodError`, `SystemStackError`); when all test failures are crashes (no assertion failures), the result includes a crash summary in the error field; reuses a single detector instance across mutation runs to avoid formatter accumulation (#597)

### Changed

- **Operator count** — 69 operators (up from 60), with new loop, string, case/when, predicate, identity, lambda, begin/end, and block parameter operators
- **Equivalent heuristic count** — 7 heuristics (up from 5), with new void context detection and expanded alias pairs

## [0.19.0] - 2026-04-07

### Added

- **Smart spec auto-detection** — `SpecResolver` maps source files to the closest matching spec using Rails conventions: controllers to request specs (`app/controllers/foo_controller.rb` → `spec/requests/foo_spec.rb`), models, services, Avo resources, and lib/ paths; falls back through parent directory patterns when exact match doesn't exist; warns when falling back to full suite so users know to use `--spec` (#530, #555)
- **`--spec-dir DIR` CLI flag** — include all `*_spec.rb` files in a directory recursively; composable with `--spec` for combining explicit files and directories (#513)
- **RSS tracking per mutation** — JSON output includes per-mutation RSS memory measurements for profiling memory behavior across mutations (#532)
- **Memory budget CI gate** — dedicated benchmark workflow with memory check step; uses realistic project classes as fixtures (#533, #567)
- **Worker hang protection** — `WorkQueue` item timeout prevents indefinite worker hangs; timeout handling for worker timing collection (#558, #559)

### Fixed

- **InProcess `suppress_output` closing `/dev/null` handle** — prevent closing the shared `/dev/null` file descriptor which caused subsequent output suppression to fail (#569)
- **Double `Process.wait` in Fork isolation** — handle empty child processes without raising (#561)

### Changed

- **RSpec integration memory management** — use clear hooks to release AST nodes and source strings between mutations, preventing memory retention across mutation runs (#543)

## [0.18.0] - 2026-04-03

### Added

- **Disable comments** — `# evilution:disable` comments to suppress mutations on specific lines, methods, or regions; inline disable for single lines, standalone disable before `def` for entire methods, range disable/enable pairs for arbitrary regions; `--show-disabled` flag reports skipped mutations in CLI, JSON, and HTML output (#321, #323, #325)
- **Sorbet `sig` filtering** — automatically detects and excludes mutations inside Sorbet `sig { ... }` blocks; cached per file for performance (#330, #334)
- **Session diff engine** — `Evilution::Session::Diff` compares two saved sessions, reporting fixed mutations, new survivors, persistent survivors, and score delta; identity matching by `[operator, file, line, subject]` (#333)
- **`session diff` CLI command** — `evilution session diff <base> <head>` with color-coded text output (green=fixed, red=new survivors, yellow=persistent) and `--format json` support (#336)
- **HTML report baseline comparison** — `--baseline-session PATH` overlays a saved session on the HTML report, highlighting regressions with badges and showing score delta (#339)
- **`util mutation` CLI command** — `evilution util mutation [-e CODE | FILE]` previews all mutations for a source file or inline Ruby snippet; supports `--format json` (#328)
- **`subjects` CLI command** — `evilution subjects [files...]` lists all mutation subjects (methods) with file locations and mutation counts; supports `--stdin` (#322)
- **`tests list` CLI command** — `evilution tests list [files...]` lists spec files mapped to source files via `SpecResolver` (#326)
- **`environment show` CLI command** — `evilution environment show` displays runtime environment: version, Ruby version, config path, and all active settings (#319)
- **Type-aware return mutation operators** — `CollectionReturn` replaces collection return values with type-aware alternatives (`[]`, `{}`); `ScalarReturn` replaces scalar return values with type-aware alternatives (`0`, `""`, `nil`) (#300, #304)
- **Keyword argument mutations** — `KeywordArgument` operator removes default values, removes optional keywords entirely, and removes `**kwargs` rest parameters (#345)
- **Multiple assignment mutations** — `MultipleAssignment` operator removes individual assignment targets and swaps 2-element order (#346)
- **Yield statement mutations** — `YieldStatement` operator removes yield, removes yield arguments, and replaces yield value with `nil` (#347)
- **Splat operator mutations** — `SplatOperator` operator removes `*` (splat) and `**` (double-splat) from method calls and array literals (#348)
- **`defined?` check mutations** — `DefinedCheck` operator replaces `defined?(expr)` with `true` (#356)
- **Regex capture reference mutations** — `RegexCapture` operator swaps numbered capture references (`$1`↔`$2`) and replaces with `nil` (#357)
- **Suggestion templates** — concrete RSpec suggestions for `collection_return` and `scalar_return` operators (#308)
- **Efficiency metrics** — summary output includes `efficiency` (killtime/wall-clock ratio), `mutations_per_second` throughput, and `killtime` aggregate; reported in CLI, JSON, and HTML (#313)
- **Parallel execution metrics** — worker statistics tracking with `busy_time`, `wall_time`, `idle_time`, and `utilization` per worker (#314)
- **Demand-driven work distribution** — `Parallel::Pool` uses pipe-based shared work queue with demand-driven dispatch and configurable prefetch; replaces batch-based distribution (#303, #307, #311)

### Changed

- **Operator count** — 60 operators (up from 52), with new return-type, keyword, assignment, yield, splat, defined?, and regex capture operators
- **CLI reporter** — survived mutations now include subject name and code diffs (#341)
- **Dependency updates** — Ruby 3.3.10 → 3.3.11 in CI (#447), ruby/setup-ruby 1.295.0 → 1.299.0, rubygems/release-gem 1.1.4 → 1.2.0

## [0.17.0] - 2026-03-30

### Added

- **Hooks system** — lifecycle hooks for mutation testing pipeline: `worker_process_start` for parallel workers, `mutation_insert_pre`/`post` for RSpec integration, `setup_integration_pre`/`post` for test setup; hook registry with registration, dispatch, and error isolation; `.evilution.yml` hooks configuration (#265, #272, #277, #282, #286, #290)
- **Index access mutation operators** — `IndexToFetch` replaces `[]` with `.fetch()`, `IndexToDig` replaces `[]` chains with `.dig()`, `IndexAssignmentRemoval` removes `[]=` assignments (#280, #283, #288)
- **Pattern matching mutation operators** — `PatternMatchingGuard` removes or negates guard clauses in `case/in` patterns; `PatternMatchingAlternative` removes, reorders alternatives in `pat1 | pat2` patterns; `PatternMatchingArray` removes or wildcards elements in array and find patterns (#293, #297, #301)
- **AST pattern language** — custom DSL for `ignore_patterns` configuration: node type matching, attribute constraints, nested patterns, wildcards (`_`, `*`, `**`), negation, and alternatives; recursive descent parser producing matcher objects; syntax spec in `docs/ast_pattern_syntax.md` (#312, #315)
- **AST pattern filter integration** — mutations matching `ignore_patterns` are skipped during generation; skipped count reported in CLI, JSON, HTML reporters and session data (#317)
- **`ignore_patterns` config** — new `.evilution.yml` key accepting an array of AST pattern strings to exclude mutations on logging/debug/infrastructure code (#320)
- **Suggestion templates** — concrete RSpec suggestions for index access mutations (`index_to_fetch`, `index_to_dig`, `index_assignment_removal`) and pattern matching mutations (`pattern_matching_guard`, `pattern_matching_alternative`, `pattern_matching_array`) (#292, #305)

### Changed

- **Operator count** — 52 operators (up from 46), with new index access, pattern matching, and hooks integration
- **Hooks wiring** — Runner passes hooks through to Fork isolator, RSpec integration, and Parallel::Pool; comprehensive test coverage for hooks lifecycle (#295)

## [0.16.1] - 2026-03-30

### Fixed

- **Critical: SourceSurgeon crashes on multi-byte UTF-8 source files** — `SourceSurgeon.apply` used `String#[]=` with Prism byte offsets, but Ruby interprets indices as character offsets for UTF-8 strings, causing `IndexError` on files containing non-ASCII characters (Cyrillic, CJK, emoji). Fixed by operating on ASCII-8BIT binary encoding before restoring original encoding (#434)

## [0.16.0] - 2026-03-29

### Added

- **Variable mutation operators** — `LocalVariableAssignment`, `InstanceVariableWrite`, `ClassVariableWrite`, `GlobalVariableWrite` replace variable assignments with `nil` to test whether stored values are actually used (#394, #395, #396, #397)
- **Rescue/ensure mutation operators** — `RescueRemoval` removes rescue clauses, `RescueBodyReplacement` replaces rescue bodies with `nil`, `InlineRescue` removes inline `rescue` fallback values, `EnsureRemoval` removes ensure blocks (#399, #400, #401, #402)
- **Loop control mutation operators** — `BreakStatement`, `NextStatement`, `RedoStatement` remove loop control flow statements to test whether early exits and restarts are necessary (#404, #405, #406)
- **BangMethod operator** — swaps bang methods with their non-bang counterparts (`sort!` → `sort`, `map!` → `map`, etc.) to test whether in-place mutation semantics matter (#413)
- **Bitwise mutation operators** — `BitwiseReplacement` swaps `&`, `|`, `^` with each other; `BitwiseComplement` removes `~` or swaps it with unary minus (#416, #417)
- **Super call mutation operators** — `ZsuperRemoval` replaces implicit `super` with `nil`; `ExplicitSuperMutation` removes arguments, removes individual arguments, or replaces `super(args)` with implicit `super` (#419, #420)
- **CollectionReplacement expansions** — added method swap pairs: `pop`/`shift`, `push`/`unshift`, `each_key`/`each_value`, `assoc`/`rassoc`, `grep`/`grep_v`, `take`/`drop`, `min`/`max`, `min_by`/`max_by`, `compact`/`flatten`, `zip`/`product`, `first`/`last`, `keys`/`values` (#407, #408, #409, #410, #411, #412)
- **SendMutation expansions** — enumerable reduction method swaps (`reduce`/`inject`, `sum`/`count`, `tally`/`group_by`, etc.) and conversion method swaps (`to_s`/`to_i`/`to_f`/`to_a`/`to_h`) (#414, #415)
- **Suggestion templates** — concrete RSpec suggestion templates for variable mutations, rescue/ensure mutations, bitwise mutations, and super call mutations (#398, #403, #418, #421)
- **TTY progress bar** — real-time progress display showing `[=====>    ] 45/100 mutations | 38 killed | 2 survived | 00:23 elapsed | ~00:28 remaining`; TTY-aware rendering (carriage return for TTY, newlines for piped output); integrated into Runner for both sequential and parallel execution (#422, #423)
- **`--no-progress` flag** — CLI flag and config option to disable the progress bar for CI/piped environments (#424)

### Changed

- **Operator count** — 46 operators (up from 30), covering variables, rescue/ensure, loop control, bang methods, bitwise operators, and super calls
- **Runner refactoring** — extracted `notify_result` method for unified result callbacks, progress bar updates, and diagnostic logging across sequential and parallel execution modes

## [0.15.0] - 2026-03-29

### Added

- **SuperclassRemoval operator** — mutates `class Foo < Bar` to `class Foo` (removes inheritance) to test whether the superclass is actually needed (#342)
- **MixinRemoval operator** — removes `include`, `extend`, and `prepend` statements individually to test whether each mixin is actually used; supports both class and module scopes (#343)
- **Suggestion templates for class/module mutations** — static and concrete RSpec suggestion templates for `superclass_removal` and `mixin_removal` operators (#344)
- **Namespace wildcard matching** (`Foo::Bar*`) — `--target` now supports trailing `*` to match all classes under a namespace prefix (#329)
- **Method-type selectors** (`Foo#`, `Foo.`) — `--target` now supports `Foo#` for all instance methods and `Foo.` for all class methods; class methods (`def self.foo`) are now captured by the parser with `.` separator (#332)
- **Descendant matching** (`descendants:Foo`) — `--target` now supports inheritance-based filtering via `Evilution::AST::InheritanceScanner` Prism visitor (#335)
- **Source glob matching** (`source:lib/**/*.rb`) — `--target` now supports file glob patterns (#338)
- **CommentMarking heuristic** — `# evilution:equivalent` inline comment marks mutations as equivalent (#384)
- **ArithmeticIdentity heuristic** — detects equivalent mutations for arithmetic identity operations like `x + 0`, `x * 1`, `x ** 1` (#383)
- **AliasSwap heuristic expansion** — added `count`/`length` and `detect`/`find` alias pairs for `collection_replacement` operator (#384)

### Changed

- **Operator count** — 30 operators (up from 28), with new structural mutation operators for class/module definitions
- **Parse tree caching** — shared parse cache on `Mutator::Base` for structural operators, cleared after each run to prevent unbounded memory growth
- **Class method support in parser** — `AST::Parser` now distinguishes instance methods (`Foo#bar`) from class methods (`Foo.bar`) via Prism's `DefNode#receiver`
- **Descendant filter** — uses `/[#.]/` split to include both instance and class methods in inheritance-based matching

## [0.14.0] - 2026-03-28

### Added

- **Session result storage** (`--save-results`) — persist mutation run results as timestamped JSON files under `.evilution/results/`; enables cross-run comparison and history browsing (#298)
- **`evilution session list`** — CLI command to list saved session results with timestamps, scores, and mutation counts (#302)
- **`evilution session show`** — CLI command to display detailed session results including per-file mutation breakdown (#306)
- **`evilution session gc`** — CLI command for garbage collection of old session results; supports `--keep` flag to control retention count (#310)
- **MCP session history tools** — `evilution-session-list` and `evilution-session-show` MCP tools for AI agent browsing of session history (#353)
- **MCP cross-run diff tool** (`evilution-session-diff`) — compares two sessions and returns fixed mutations, new survivors, and persistent survivors (#354)
- **MCP streaming test suggestions** — survived mutations stream concrete RSpec suggestions via MCP progress notifications during execution (#355)

### Changed

- **Compact class/module style** — all class and module declarations switched to compact style (e.g. `class Evilution::Session::Store`); intermediate module files added for standalone loading (#359)
- **Dependency updates** — mcp 0.9.0 → 0.9.1 (#375), rubocop 1.85.1 → 1.86.0 (#376)

## [0.13.0] - 2026-03-23

### Added

- **CompoundAssignment operator** — new mutation operator for compound assignment expressions; swaps arithmetic (`+=` ↔ `-=`, `*=` ↔ `/=`, `%=` → `*=`, `**=` → `*=`), bitwise (`&=` ↔ `|=`/`^=`, `<<=` ↔ `>>=`), and logical (`&&=` ↔ `||=`) compound assignments; also generates removal mutations (statement → `nil`); covers local, instance, class, and global variables (#234, #236, #239, #243)
- **Compound assignment suggestion templates** — concrete RSpec `it`-block suggestions for survived compound assignment mutations via `--suggest-tests` (#247)

### Changed

- **Operator count** — 28 operators (up from 27), increasing mutation density for real-world Ruby code
- **Refactored IntegerLiteral mutation logic** and updated RuboCop configuration (#360)

## [0.12.0] - 2026-03-22

### Added

- **Concrete RSpec test suggestions** (`--suggest-tests`) — surviving mutants now include ready-to-use RSpec `it` blocks instead of generic guidance; covers all operator families: arithmetic, comparison, boolean, literal, collection, conditional, structural, and nil operators (#209, #215, #216, #217, #218, #219, #220, #221)
- **MCP tool `suggest_tests` parameter** — enables concrete test suggestions in MCP tool responses (#213)

### Changed

- **RuboCop configuration cleanup** — added metrics targets and refactored cop values/exclusions (#204, #207)

## [0.11.0] - 2026-03-21

### Added

- **Nil variants for literal operators** — BooleanLiteralReplacement, IntegerLiteralReplacement, FloatLiteralReplacement, StringLiteralReplacement, and SymbolLiteralReplacement now produce a `nil` mutation alongside their existing replacements (#193)
- **NilReplacement expansion** — `nil` now mutates to `true`, `false`, `0`, and `""` (was only `true`); covers boolean, numeric, and string contexts (#197)
- **CollectionReplacement expansion** — added 8 new method swaps: `sort`↔`sort_by`, `find`↔`detect`, `any?`↔`all?`, `count`↔`length` (14 total swaps, up from 6) (#198)
- **ComparisonReplacement expansion** — added opposite direction flips: `>`↔`<`, `>=`↔`<=` alongside existing boundary and equality mutations (#199)
- **RegexpMutation expansion** — added always-matching `/.*/` variant alongside the existing never-matching `/a\A/`; each regexp now produces 2 mutations (#200)
- **ArithmeticReplacement expansion** — added bitwise shift operators `<<`↔`>>` (#189)
- **MCP verbosity control** — MCP tool responses support configurable verbosity levels (#192)

### Changed

- **Dependency updates** (#191)

## [0.10.0] - 2026-03-21

### Added

- **SendMutation operator** — new mutation operator that replaces method calls with semantically related alternatives (e.g. `detect` ↔ `find`, `map` ↔ `flat_map`, `length` ↔ `size`, `gsub` ↔ `sub`, `send` ↔ `public_send`, and more); 17 replacement pairs covering common Ruby method families
- **ArgumentNilSubstitution operator** — new mutation operator that replaces each positional argument with `nil` one at a time (e.g. `foo(a, b)` → `foo(nil, b)`, `foo(a, nil)`); skips splat, keyword, block, and forwarding arguments
- **HTML report** (`--format html`) — self-contained HTML mutation report with dark theme, color-coded mutation map, survived mutation diffs with suggestions, and score badge; written to `evilution-report.html`
- **Equivalent mutation detection** — automatically identifies mutations that produce semantically identical behavior using four heuristics: noop source (identical before/after), method body nil (empty/nil methods), alias swap (detect↔find, length↔size, collect↔map), and dead code (unreachable statements after return/raise); equivalent mutations are excluded from the mutation score denominator
- **MCP tool equivalent trimming** — diffs are stripped from equivalent mutation entries in MCP responses alongside killed and neutral entries

### Removed

- **`--diff` CLI flag** — deprecated since v0.2.0; use line-range targeting instead (e.g. `evilution run lib/foo.rb:15-30`)
- **`--no-coverage` CLI flag** — deprecated since v0.2.0; had no effect
- **`diff_base` and `coverage` config keys** — no longer recognized in `.evilution.yml`; config file warnings removed
- **`Diff::Parser` and `Diff::FileFilter` modules** — dead code removed along with specs
- **`Coverage::Collector` and `Coverage::TestMap` modules** — dead code removed along with specs

## [0.9.0] - 2026-03-19

### Added

- **ReceiverReplacement operator** — new mutation operator that drops explicit `self` receiver from method calls (e.g. `self.foo` → `foo`); catches untested self-dispatch semantics
- **Class-level `--target` filtering** — `--target Foo` now matches all methods in the `Foo` class, not just `Foo#method`; instance method targeting (`Foo#bar`) continues to work as before
- **Incremental mode** (`--incremental`) — caches killed/timeout results keyed by file content SHA256 + mutation fingerprint; skips re-running unchanged mutations on subsequent runs; atomic file-based cache in `tmp/evilution_cache/`
- **Scope-aware spec resolution** — `SpecResolver` now walks up the directory tree when an exact spec file isn't found (e.g. `app/models/game/round.rb` → `spec/models/game_spec.rb`); works with both stripped (`spec/`) and kept (`spec/lib/`) layouts

### Changed

- **MCP tool response trimming** — diffs are stripped from killed and neutral mutation entries to reduce context window usage (~36% smaller responses); survived, timed_out, and errors retain full diffs for actionability

## [0.8.0] - 2026-03-19

### Added

- **BlockRemoval operator** — new mutation operator that removes blocks from method calls (e.g. `items.map { |x| x * 2 }` → `items.map`); catches untested block logic
- **ConditionalFlip operator** — new mutation operator that flips `if` to `unless` and vice versa (e.g. `if cond` → `unless cond`); skips ternaries and `elsif` branches; catches single-branch conditional testing
- **RangeReplacement operator** — new mutation operator that swaps inclusive/exclusive ranges (e.g. `1..10` → `1...10` and vice versa)
- **RegexpMutation operator** — new mutation operator that replaces regexp patterns with a never-matching pattern (`/a\A/`), preserving flags; catches untested regex matching

## [0.7.0] - 2026-03-19

### Added

- **ArgumentRemoval operator** — new mutation operator that removes individual arguments from method calls with 2+ positional args (e.g. `foo(a, b, c)` → `foo(b, c)`, `foo(a, c)`, `foo(a, b)`)
- **Memory observability** — verbose mode (`-v`) now logs RSS and GC stats (heap_live_slots, allocated, freed) after each phase and per-mutation; includes child_rss and memory delta when available
- **Peak memory reporting** — text and JSON output include peak memory usage across all mutations
- **`rake memory:check`** — standalone memory leak detection task for pre-release validation; runs 4 checks (InProcess, Fork, mutation generation, parallel pool) and exits non-zero on regression; configurable via `MEMORY_CHECK_ITERATIONS` and `MEMORY_CHECK_MAX_GROWTH_KB` env vars
- **Neutral mutation detection** — baseline test suite run detects pre-existing failures; mutations in already-failing code are marked `neutral` instead of `survived`

### Fixed

- **Memory leak: source string retention** — `Mutation#strip_sources!` caches the diff then nils out original/mutated source strings after execution, allowing GC to reclaim them
- **Memory leak: AST node retention** — `Subject#release_node!` releases Prism AST nodes after mutation generation; nodes are no longer retained through the results chain
- **Memory leak: StringIO buffer growth** — InProcess isolation now redirects output to `/dev/null` instead of accumulating in unbounded StringIO buffers
- **Memory leak: Marshal payload bloat** — parallel pool workers now serialize only compact result hashes (status, duration, metrics) instead of full MutationResult objects with embedded Mutation/Subject/AST trees
- **Memory leak: double forking** — parallel mode uses InProcess isolation inside pool workers to avoid fork-inside-fork; sequential mode continues using Fork isolation

## [0.6.0] - 2026-03-17

### Added

- **`--stdin` flag** — read target file paths from stdin (one per line), enabling piped workflows like `git diff --name-only | evilution run --stdin --format json`; supports line-range syntax (e.g. `lib/foo.rb:15-30`); errors if combined with positional file arguments
- **MCP server** (`evilution mcp`) — Model Context Protocol server for direct AI agent integration via stdio; exposes an `evilution-mutate` tool that accepts target files, options, and returns structured JSON results
- **MethodCallRemoval operator** — new mutation operator that removes method calls while keeping the receiver (e.g. `obj.foo(x)` → `obj`); catches untested side effects and return values

## [0.5.0] - 2026-03-16

### Added

- **Parallel execution** (`--jobs N` / `-j N`) — re-introduces parallel mutation execution using a process-based pool; each mutation runs in its own fork-isolated child process; fail-fast is checked between batches
- **Per-mutation spec targeting** — automatically resolves the matching spec file for each mutated source file using convention-based resolution; falls back to the full suite if no match; `--spec` flag overrides auto-detection
- **Progress indicator** — prints `mutation 3/19 killed` progress to stderr during text-mode runs so long-running sessions no longer appear stuck; only shown when stderr is a TTY, suppressed in quiet and JSON modes

### Fixed

- **`--version` flag** — now correctly outputs the gem version instead of "version unknown"
- **RSpec noise suppression** — child process stdout/stderr is redirected to `/dev/null` so RSpec warnings no longer corrupt JSON output or flood the terminal

## [0.4.0] - 2026-03-16

### Added

- **`--fail-fast` flag** — stop after N surviving mutants (`--fail-fast`, `--fail-fast=3`, `--fail-fast 5`); defaults to 1 when given without a value
- **Structured JSON error responses** — errors in `--format json` mode now output structured JSON with `type`, `message`, and optional `file` fields
- **Convention-based spec file resolution** — automatically maps source files to their spec counterparts (`lib/` → `spec/`, `app/` → `spec/`)
- **`test_command` in mutation result JSON** — each mutation result now includes the RSpec command used, for easier debugging
- **Auto-detect changed files from git merge base** — when no explicit files are given, Evilution automatically finds changed `.rb` files under `lib/` and `app/` since the merge base with `main`/`master` (including `origin/` remotes for CI)

### Changed

- Error classes (`ConfigError`, `ParseError`) now support a `file:` keyword for richer error context

## [0.3.0] - 2026-03-13

### Added

- **Sandbox-based temp directory cleanup** — leaked temp directories from timed-out children are now reliably cleaned up
- **Graceful timeout handling** — sends SIGTERM with a grace period before SIGKILL on child timeout

### Changed

- Default per-mutation timeout increased from 10s to 30s
- Parent process now restores the original source file after each mutation (defense-in-depth)

## [0.2.0] - 2026-03-10

### Added

- **Line-range targeting** — scope mutations to exact lines: `lib/foo.rb:15-30`, `lib/foo.rb:15`, `lib/foo.rb:15-`
- **Method-name targeting** (`--target`) — mutate a single method by fully-qualified name (e.g. `Foo::Bar#calculate`)
- **Commands section** in `--help` output

### Changed

- Added `changelog_uri` to gemspec metadata
- Added GitHub publish workflow

### Deprecated

- **`--diff` flag** — use line-range targeting instead
- **Coverage-based filtering flags/config** (`--no-coverage` flag and `coverage` config key) — deprecated and now ignored; coverage-based filtering behavior has been removed from `Runner`

### Removed

- **Parallel execution** (`--jobs` flag) — simplifies codebase for AI-agent-first design; will be reintroduced later
- **File-discovery logic** from `Integration::RSpec` — spec files are now passed explicitly or default to `spec/`

## [0.1.0] - 2026-03-02

### Added

- **18 mutation operators**: ArithmeticReplacement, ComparisonReplacement, BooleanOperatorReplacement, BooleanLiteralReplacement, NilReplacement, IntegerLiteral, FloatLiteral, StringLiteral, ArrayLiteral, HashLiteral, SymbolLiteral, ConditionalNegation, ConditionalBranch, StatementDeletion, MethodBodyReplacement, NegationInsertion, ReturnValueRemoval, CollectionReplacement
- **Prism-based AST parsing** with source-level surgery via byte offsets
- **Fork-based isolation** for safe mutation execution
- **RSpec integration** for test execution
- **Parallel execution** with configurable worker count (`--jobs`)
- **Diff-based targeting** to mutate only changed code (`--diff HEAD~1`)
- **Coverage-based filtering** — skip mutations on lines no test exercises
- **JSON output** for AI agents and CI pipelines (`--format json`)
- **CLI output** with human-readable mutation testing results
- **Actionable suggestions** for surviving mutants
- **Configuration file** support (`.evilution.yml`)
- **`evilution init`** command to generate default config
- **Error handling** with clean exit codes (0=pass, 1=fail, 2=error)
