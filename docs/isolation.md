# Isolation strategies

Evilution runs every mutant inside an isolated environment so a misbehaving
mutant cannot corrupt the runner's state or the surrounding test suite. The
`--isolation` flag (and the `isolation:` config key) selects which strategy
is used.

## Strategies

| Strategy     | What it does                                                           | When to use                                                |
| ------------ | ---------------------------------------------------------------------- | ---------------------------------------------------------- |
| `auto`       | Default. Picks `fork` for Rails projects and packaged gems, `in_process` otherwise. | Leave this on unless you have a specific reason to change. |
| `fork`       | Forks a fresh child process per mutant. Parent `SIGKILL`s on timeout.  | Rails / ActiveRecord projects; any code that uses mutexes, monitors, or async-interrupt masks. |
| `in_process` | Runs the mutant inside the runner process under `Timeout.timeout`.     | Pure-Ruby libraries that do not use async-interrupt masks. |

## Why fork is the default for Rails projects

Rails wraps every ActiveRecord transaction in
`Thread.handle_interrupt(Exception => :never)` to guarantee that a transaction
either commits cleanly or rolls back cleanly — it must never exit the
transaction block with a half-delivered exception. The mask is
[load-bearing for transaction correctness][rails-handle-interrupt].

That mask interacts badly with `Timeout.timeout`. The Timeout gem schedules a
timer thread which fires `Thread#raise` at the main thread when the deadline
hits. Ruby receives the `raise`, inspects the interrupt mask, sees
`Exception => :never`, and **queues the exception for later delivery** — "later"
meaning "when the masked block exits". If the mutant is stuck in an infinite
loop inside the transaction, the block never exits, the queued exception is
never delivered, and the runner hangs indefinitely.

This is not a bug in Timeout or in Rails. Each component is correct in
isolation. They simply do not compose for in-process timeout-based
cancellation. The only primitive that can escape a masked-interrupt section
in the same thread is an out-of-band kernel signal — `SIGKILL` from another
process. That is exactly what the `fork` strategy provides.

Because of this, `auto` resolves to `fork` whenever the target files live
under a detected Rails root (i.e. a directory containing
`config/application.rb`). If you explicitly pass `--isolation in_process` on
a Rails project, evilution emits a warning naming the hazard and proceeds
anyway — sometimes you know the code under test never enters a masked
section, and that is your call to make.

`auto` also resolves to `fork` when the target files live under a packaged
gem (a directory containing a `*.gemspec`). A gem's library and test
framework must be loaded in the parent before forking — see [Automatic
preload](#automatic-preload) — and `in_process` cannot preload them without
polluting the host process. A non-Rails gem run under the old `in_process`
default therefore produced 0 examples / 100% errors out of the box; defaulting
gems to `fork` lets auto-preload fire (PR #1375). A plain non-Rails,
non-gem project (no gemspec) still defaults to `in_process`.

The same hazard applies to any Ruby code that uses
`Thread.handle_interrupt(... => :never)`: `Mutex#synchronize`, `Monitor#synchronize`,
`Queue`, `ActiveSupport::Notifications::Fanout` listeners, and custom cleanup
blocks that wrap "must complete" sections. If your target code can touch any
of those, prefer `--isolation fork`.

## How `in_process` ends a run that is out of time

The timeout raises `Evilution::Isolation::InProcess::Expired` into the run. It
is a `SignalException`, not a `Timeout::Error`, because it has to end the
whole test run. A test framework rescues nearly everything a test raises:
handed a `Timeout::Error`, it records one failed test and moves on to the
next, which may reach the same endless loop with no timer left to stop it.
Minitest, Test::Unit and RSpec all let a `SignalException` through, so the run
stops at once and the mutation is reported as timed out rather than killed.

It is not an `Interrupt` either. Tooling that handles Ctrl-C — maxitest, for
one — rescues `Interrupt` and skips every test from then on, which would turn
each later mutation in the process into a survivor.

One raise is all there is. Code under test, or a test, that rescues
`Exception` or `SignalException` and then loops again cannot be stopped from
inside its own process; use `--isolation fork` for it. The same goes for a
mutant that crashes the Ruby VM: under `fork` that costs one child, under
`in_process` the whole run.

## What `in_process` cannot contain

A mutant runs in the same Ruby process as evilution, so whatever takes that
process down takes the run with it.

An exception outside `StandardError` that leaves the test run is contained:
a `SystemStackError` from a mutant that recurses without end is the usual
one. It is reported for that mutation and the run goes on. The mutation is
`killed` when the exception left the tests after the mutated source loaded,
as a crashing test would be, and an `error` when it was raised earlier.

One kind of stack overflow is not contained. When the recursion goes through
`const_missing` — a mutant of a `const_missing` that is installed on `Object`
does that — Ruby may run neither `rescue` nor `ensure`, or abort outright
with a `[BUG]` report. Which one depends on the stack limit of the process
(`ulimit -s`): under the usual 8 MB the machine stack gives out first and the
process is lost, under a much larger limit the overflow unwinds like any
other. The other recursions tried (plain method calls, blocks, `send`,
`method_missing`, `to_s`, a Hash default proc) unwind normally under the
usual limit, on Ruby 3.4 and 4.0.

When the process ends this way without aborting, a line on stderr names the
mutation:

```
[evilution] the run died while testing a mutation under in-process isolation:
constant_namespace_strip: lib/foo.rb:202 (SystemStackError: stack level too deep).
In-process isolation cannot contain a mutation that takes the Ruby process down;
re-run with --isolation fork.
```

The process then ends with status 2, the status of a tool error: nothing was
measured, and the line says what to change in the invocation. Ruby's own
status for an uncaught exception is 1, which would read as a score below
`--min-score`. The hooks the project registered with `at_exit` still run
first. Ruby's backtrace of the exception is not printed; the line carries its
class and message. A run that is interrupted (Ctrl-C) keeps the status Ruby
gives it.

After a `[BUG]` abort there is no such line and no such status: Ruby's own
crash report is all there is, and the process ends as an abort does (134 from
a shell), since no `at_exit` hook runs. In both cases no report is written
and the verdicts collected so far are lost. Re-run with `--isolation fork`,
where the same mutant costs one child process.

## State a file leaves behind when it is evaluated again

`in_process` evaluates a source file once for every mutation of it, and once
more to put the original back. A fork child evaluates it once and ends. A file
whose evaluation adds to something, instead of replacing it, therefore behaves
differently under the two.

One such case is handled. A file that installs a module it never names,

```ruby
handler = Module.new { def const_missing(name) = ... }
Object.extend(handler)
```

leaves one more module on its host every time it is evaluated, and Ruby has no
way to take one off. Left alone, the mutation under test would reach the code
of every earlier mutation through `super`, fail on a predecessor's bug, and be
reported killed. Evilution remembers the anonymous modules a file's evaluation
creates and removes their methods when the file is evaluated next, so that
method lookup passes through them. Only modules are emptied, not anonymous
classes, and only the methods written in that file.

To see those modules being created without walking the heap (which touches
every object in the process, twice per evaluation), an `in_process` run
prepends a hook to `Module#initialize` and `Module#initialize_copy` (for
copies made with `dup` or `clone`) the first time it evaluates a file. It
records nothing outside an evaluation. Likewise, a run that loads
`ActiveSupport::Concern` modules prepends a hook to the concern module's
`extended`, so the concerns it must clear before each evaluation are listed
as they are defined. The heap is walked once per process for the ones that
already existed: in the parent when ActiveSupport is already loaded there
(by a preload, for instance), otherwise once in each mutation process.

A mutant can also freeze a class or module its file declares (`EMPTY =
Bag.freeze` where the original builds `Bag.new([].freeze).freeze`), and Ruby
cannot thaw it. Evilution still reports that mutant: it checks the original
against a fresh copy of the class, then puts the frozen class back, since
other files may reopen the class or include the module and keep referring to
the frozen one. Under `in_process` the class therefore stays frozen for the
rest of the run, and the later mutants of that file are reported as errors.
A `--isolation fork` run judges them, since every mutant there starts from a
process the freeze never touched.

Other things a file can add to at load time are not undone: an `at_exit`
hook, a `Signal.trap`, a `TracePoint`, a callback pushed into a registry of
some library. If the file you are mutating does one of those at the top
level, compare an `in_process` run with a `--isolation fork` run before
trusting its kills.

## Parent-process preload

Fork isolation's one downside is that every child pays the cost of loading
its test framework from scratch. For a Rails app, that is 5–15 seconds of
`require "rails/all"` per mutant — multiplied by hundreds of mutants, the
run takes hours.

To avoid that cost, evilution preloads a bootstrap file in the **parent**
process before the mutation loop begins. Once Rails is loaded in the parent,
every forked child inherits the loaded state via copy-on-write, and the child
runs its test near-instantly against an already-loaded framework.

### Automatic preload

For Rails projects (auto-detected via `config/application.rb`), evilution
automatically looks for these files in order and preloads the first one it
finds:

1. `spec/rails_helper.rb` (RSpec)
2. `spec/spec_helper.rb` (RSpec)
3. `test/test_helper.rb` (Minitest)

For a packaged gem (auto-detected via `*.gemspec`, no Rails root), evilution
preloads the conventional test helper — which loads both the gem's library
and the suite's framework/support setup so example groups register — in this
order, falling back to the gem's library entry point (`lib/<gem>.rb`):

1. `spec/spec_helper.rb` (RSpec)
2. `test/test_helper.rb` (Minitest / Test::Unit)
3. `test/helper.rb` (flat-layout convention)
4. `test/<gem>/helper.rb` (namespaced suites, e.g. ruby/csv's `test/csv/helper.rb`; the namespace is derived from the gem name, with the dotted form for dash-named gems) (PR #1386)

When a gem is detected but none of those helpers exist, evilution prints a
warning naming the locations it looked in and pointing at `--preload`, so a
non-standard test layout reads as a fixable configuration issue rather than a
silent 0% (PR #1375).

Minitest/Test::Unit helpers that `require "test_helper"` (or any non-relative
`require "support/..."`) work without `-Itest`: evilution puts the test root
on `$LOAD_PATH` for the preload just as the test runner would (PR #1373).

No configuration needed.

### Explicit preload

Override the auto-detected path with the `--preload` flag or the `preload:`
config key:

```bash
bundle exec evilution run app/models/user.rb --preload config/evilution_boot.rb
```

```yaml
# .evilution.yml
preload: config/evilution_boot.rb
```

Evilution resolves the path from the working directory. For Rails with fork
isolation, a missing explicit file triggers [automatic preload](#automatic-preload)
and a warning unless `--quiet` is set. A missing file without a fallback raises
`Evilution::ConfigError`. Load failures raise the same error with the original
exception in the message.

### Disabling preload

Pass `--no-preload` on the CLI or set `preload: false` in `.evilution.yml`:

```bash
bundle exec evilution run app/models/user.rb --no-preload
```

The MCP tool (`evilution-mutate`) disables preload unconditionally, because
the MCP server is a long-lived process that handles runs from different
projects — preloading one project's Rails stack into a shared process would
poison subsequent runs.

## Test files under `in_process` (Minitest, Test::Unit)

Under `in_process` one process runs every mutation, and Minitest and
Test::Unit learn of a test class only when it is first defined: loading its
file a second time reopens the class and registers nothing. Each test file is
therefore loaded once per process, and the classes it registered are
dispatched again for every later mutation
(`Integration::Loading::TestClassCache`).

The consequence is that code in the body of a test file runs once. Tests
generated at load time from the code under test (`OPS.each { |op|
define_method("test_#{op}") { … } }`) keep the set built on the first load,
and state held on a test class carries over from one mutation to the next.
Under `fork` every child loads the file itself, so use `--isolation fork` for
a suite that depends on either. RSpec is unaffected: it is reset and its spec
files are loaded again for each mutation.

## Sandboxed working directory

Every isolator runs `test_command.call` inside a per-mutation scratch
directory (`Dir.mktmpdir("evilution-run")`) that is removed on the way out.
Mutations that turn an absolute path into a relative one — for example
`argument_removal` on `File.join(dir, name)` collapsing to `File.write(name,
…)` — would otherwise drop files into the parent process's CWD (typically
the repo root) and leak past the run.

Project-relative paths used by `SpecResolver`, `SpecSelector`, the
`RSpec::Core::Runner` / `Minitest.load` invocation sites, and the mutated
file's `__FILE__` in `SourceEvaluator` are anchored at
`Evilution::PROJECT_ROOT` (captured at load time), so the sandbox CWD does
not break spec lookup or `require_relative` chains inside the mutant.

## Proof-of-life canary

Before any real mutation runs, `Evilution::Runner::Canary` evals a
synthetic, guaranteed-unobservable mutation through the configured
integration + isolation. A healthy pipeline must score it `:survived`; any
other status aborts the run with a diagnostic so the user never sees a
score produced by a broken pipeline (autoload mismatch, reporter-plugin
eviction, isolation defect, `fail_if_no_examples` config drift, etc.).
On by default; toggle with `--[no-]canary` or `canary: true|false` in
`.evilution.yml`. The canary mirrors the configured `--isolation` so
isolation-specific defects are caught too.

## Parallel run resilience (`--jobs N`)

Under `--jobs N` a stuck or crashed worker no longer takes the whole run down.
The work-queue dispatcher tracks a per-worker deadline: if one mutation blocks
past its timeout (e.g. a mutation that wedges a child in `ConditionVariable#wait`)
or a worker exits unexpectedly, only that worker is killed and recycled, its
single in-flight mutation is recorded as `:timeout` / `:error`, and the run
continues with the remaining work. A single pathological mutation costs you one
result, not the entire run.

The same holds for a worker whose reply cannot be trusted. The pipes between
the parent and a worker are inherited by every process the worker forks, so
code under test that writes to a descriptor it did not open can put bytes on
them. A frame that does not decode, that decodes to something other than a
result of an item the worker holds, or that stops short of the length it
announced (ten seconds are allowed for the rest) ends that worker: it is
killed and replaced, and the mutation it held is recorded as an `:error` with
the message `worker's result could not be read; the worker was replaced`.

Each worker is also its own process-group leader, so killing a worker reaps the
mutation subprocess and any grandchildren it spawned rather than orphaning them,
and a terminal interrupt (Ctrl-C) is forwarded to every worker group — an
aborted parallel run leaves no stray worker or mutation processes behind.

### One database per worker

A preloaded Rails app is booted, and its `database.yml` resolved, in the
parent, so every worker inherits a connection to the same test database. When
that is a SQLite file, workers would load fixtures into and write to one
database at once, and a test could fail on another worker's data: a kill that
depends on timing, not on the mutation. Right after the fork, before its first
mutation, each worker therefore runs `Evilution::WorkerDatabase`:

1. it re-renders `database.yml` with its own `TEST_ENV_NUMBER` and, when that
   names a different, prepared database, reconnects `ActiveRecord::Base` to
   it (the `parallel_tests` convention);
2. otherwise, with `copy_worker_databases` on (the default), it copies the
   preloaded SQLite database through SQLite's backup API into a directory of
   its own (`WorkerDatabase::Copies`) and reconnects to the copy.

The per-mutation children forked by the worker inherit the worker's
connection settings, so all of a worker's mutations run against its database.
The parent picks the copies directory under the system temp dir before the
workers fork and removes it when `WorkQueue#map` returns or raises (an
interrupt reaches the parent as an exception, so it is covered). A worker
that is recycled, times out or dies is reaped first, and its subdirectory is
deleted before its replacement forks, so frequent replacement never holds
more than one copy per worker slot on disk. The
directory is deliberately not registered with `TempDirTracker`: every forked
process inherits that tracker's `at_exit` cleanup, and a mutation child dying
through it would delete the databases of workers still running. See the
README's "Parallel Runs with SQLite" for what is and is not covered.

## Related flags

- `--timeout N` sets the per-mutation time limit. Under `fork`, this drives
  SIGKILL. Under `in_process`, this drives `Timeout.timeout` and is subject
  to the interrupt-mask hazard described above. Without it each mutation's
  limit is derived from the baseline time of its spec files
  (`--timeout-factor`, `--timeout-floor`, `--timeout-ceiling`; see the README's
  "Per-mutation timeout"). A mutation that uses up such a limit while it is
  shorter than the fixed one is run again under the fixed limit before a
  timeout is reported, and the parallel pool's per-worker deadline is twice
  the longest time a mutation of the run may take, both runs together.
- `--jobs N` runs N workers in parallel. The parallel pool respects the
  configured isolation strategy, so `--jobs 4 --isolation fork` uses fork
  isolation per-mutation inside each worker; those workers live for the
  whole run, each taking the next mutation as soon as it is done with the
  last. Under `--isolation in_process` the mutation runs in the worker
  itself, so each worker runs one mutation and is replaced by a fresh one
  forked from the clean parent: nothing one mutation leaves behind reaches
  the next.
- `--[no-]canary` toggles the proof-of-life pre-flight check (see above).

[rails-handle-interrupt]: https://github.com/rails/rails/blob/main/activesupport/lib/active_support/concurrency/thread_monitor.rb
