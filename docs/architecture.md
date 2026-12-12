# Architecture (contributor guide)

How evilution turns a source file into a mutation-testing report, and where to
plug in new behavior. This is an internals map for contributors — none of the
classes named here are a public API (see [public_api.md](public_api.md)); they
can move or change in any release.

For deeper dives on two subsystems that have their own docs, see
[isolation.md](isolation.md) (fork vs in-process, sandboxing, signal safety) and
[integrations.md](integrations.md) (RSpec / Minitest / Test::Unit specifics).

## The one-paragraph version

Evilution parses each target file with [Prism](https://github.com/ruby/prism)
into an AST with exact byte offsets. Every method becomes a *subject*, and so
does every value-object definition outside a method (`Point = Data.define(:x)`),
every other constant assignment outside a method (`LIMIT = 10`), every scope
declared with a literal body (`scope :recent, -> { ... }`), every guard or
callback written out inside an AASM `event` or `state`, and the conditions and
bodies of callback and validation declarations — in a class body or in a
concern's `included` / `prepended` block. Each
mutation *operator* walks a subject's AST and emits *mutations* — byte-range
edits applied by source-level surgery (no AST unparsing). For every mutation,
evilution copies the file, applies the edit, runs the covering specs in an
isolated worker, and records whether the tests noticed (`killed`) or not
(`survived`). Results are aggregated into a `Summary`, scored, and handed to a
reporter.

## High-level flow

```mermaid
flowchart TD
    CLI["exe/evilution → Evilution::CLI<br/>Commands::Run"] --> CFG["Config<br/>(YAML + CLI + env, frozen)"]
    CFG --> RUN["Runner#call<br/>(orchestrator)"]
    RUN --> SUB["SubjectPipeline<br/>AST::Parser → Subject per method"]
    SUB --> BASE["BaselineRunner<br/>record already-failing specs"]
    SUB --> PLAN["MutationPlanner<br/>Mutator::Registry → Mutation objects<br/>dedupe · disable · sig · equivalent"]
    PLAN --> EXEC["MutationExecutor<br/>jobs=1 Sequential · jobs>1 Parallel::Pool"]
    BASE --> EXEC
    EXEC --> ISO["Isolation::Fork / InProcess<br/>apply mutation → Integration runs specs"]
    ISO --> STAT["classify_status<br/>killed / survived / error / timeout / unresolved"]
    STAT --> SUM["Result::Summary<br/>counts + score"]
    SUM --> REP["ReportPublisher → Reporter::{CLI,JSON,HTML}"]
    REP --> OUT["stdout / evilution-report.html<br/>+ optional Session::Store"]
```

## Module map

Everything lives under `lib/evilution/`.

| Namespace | Responsibility | Key entry points |
|---|---|---|
| `CLI`, `CLI::Commands::*` | Parse argv, build `Config`, dispatch subcommands (`run`, `session`, `compare`), map result to exit code. | `cli.rb`, `cli/commands/run.rb` |
| `Config`, `Config::*` | Merge `.evilution.yml` + CLI flags + env, validate, freeze. | `config.rb`, `config/sources.rb`, `config/validators/*` |
| `Runner`, `Runner::*` | Orchestrate the whole run. Each stage is its own collaborator. | `runner.rb`, `runner/*` |
| `AST`, `Subject` | Prism parse, find method subjects, source surgery, pattern matching, heredoc spans. | `ast/parser.rb`, `ast/source_surgeon.rb`, `subject.rb` |
| `Mutator`, `Mutator::{Classes,Modules,Syntax}` | 155 operators (default profile) grouped by Ruby class, module, or syntax. | `mutator/base.rb`, `mutator/registry.rb`, `mutator/<category>/<group>/*.rb` |
| `Mutation` | An immutable mutation record (original/mutated sources, slice, location, parse status). | `mutation.rb` |
| `SpecResolver`, `SpecSelector` | Map a source file to its covering spec files (layout heuristics + explicit mappings). | `spec_resolver.rb`, `spec_selector.rb` |
| `Isolation::{Fork,InProcess}`, `ProcessSupervisor` | Run one mutation's tests in isolation; process-group lifecycle, sandboxing, TERM/KILL ladder. | `isolation/fork.rb`, `process_supervisor.rb` |
| `Integration::{RSpec,Minitest,TestUnit}` | Apply a mutation and run the configured test framework; report the raw outcome. | `integration/base.rb`, `integration/rspec.rb` |
| `Parallel::{Pool,WorkQueue}` | Fan mutations across worker processes for `jobs > 1`. | `parallel/pool.rb`, `parallel/work_queue.rb` |
| `WorkerDatabase` | In each parallel worker of a preloaded Rails app, move `ActiveRecord::Base` off the shared test database: to the worker's `TEST_ENV_NUMBER` database, or to a copy of a SQLite one (`WorkerDatabase::Copies`). | `worker_database.rb`, `worker_database/` |
| `Result::{MutationResult,Summary}` | Per-mutation result + aggregated, scored summary. | `result/mutation_result.rb`, `result/summary.rb` |
| `Result::{SubjectScore,SubjectScorer,NeutralReason}` | Score each subject on its own, and record why a neutral is neutral — what the file-level score does not speak for. | `result/subject_scorer.rb`, `result/neutral_reason.rb` |
| `Reporter::{CLI,JSON,HTML,Suggestion}` | Render a `Summary` to text / JSON / HTML. | `reporter/*` |
| `Session`, `Compare` | Persist runs to `.evilution/results/*.json`; diff two sessions. | `session/store.rb`, `compare.rb` |
| `Coverage`, `Equivalent`, `Baseline`, `Cache`, `Hooks`, `MCP` | Coverage-based example targeting, equivalent-mutation detection, baseline capture, incremental cache, lifecycle hooks, MCP server. | respective dirs |

## Require conventions

Most directories under `lib/evilution/` have a parent file of the same name
(`runner.rb` next to `runner/`) that declares the namespace. The rules:

- **Every child requires its parent.** A file in `runner/` starts with
  `require_relative "../runner"`, a file in `cli/commands/` with
  `require_relative "../commands"`, and so on down the tree. Mutation
  groups and operators only require their parent when its namespace is missing,
  so the gem entry point can load them without circular require warnings.
- **A parent declares its namespace before requiring its children.** Usually
  the class or module is defined first and children are required at the
  bottom. Where the parent's own body needs its children loaded first (for
  example a constant built from them), it opens with an empty declaration —
  `class Evilution::CLI; end` — then requires the children, then defines the
  rest. `cli.rb` and `integration/rspec/state_guard.rb` do this.
- **Top-level files (`lib/evilution/*.rb`) are the exception.** Their parent is
  `lib/evilution.rb`, the gem's entry point, which loads everything. A
  top-level file that only needs the root module requires `version.rb`, which
  defines `module Evilution` and nothing else. Only a file that genuinely needs
  the whole gem requires `../evilution` — `runner.rb`, whose collaborators
  reach every operator through `Mutator::Registry`.

The parent require and the parent's own `require_relative` of its children
form a cycle (`runner.rb` → `runner/canary.rb` → `runner.rb`). It is inert:
Ruby does not load a file twice, so a re-entrant require of a file already
being loaded returns immediately, and the namespace already exists because the
parent declared it first. Reviews flagging it as a circular require can be
answered with this section.

Loading an arbitrary file on its own (`require "evilution/cli/command"` in a
fresh process) is not a goal. The parent requires make most files work that
way, but not all: a base class whose subclasses are required by the parent
(`cli/command.rb`) cannot finish defining itself before those subclasses load.
Load the gem through `require "evilution"`.

## Data flow, source → result

Driven entirely by `Evilution::Runner#call` (`runner.rb:24`). Each step names the
class that owns it.

1. **Config** — `Config#initialize` merges YAML + CLI + env (`Config::Sources.merge`),
   applies `DEFAULTS`, freezes. `Runner#initialize` builds the `AST::Parser`,
   `Mutator::Registry.for_profile(config.profile)`, and (if `incremental`) a `Cache`
   keyed per subject by `Cache::Keys` (see README, "Incremental cache"). Once the
   subjects are found, every parsed subject is handed to `Cache#index`, so the cache
   can key a subject apart from the rest of its file.
2. **Subjects** — `Runner::SubjectPipeline#call` resolves target files (explicit,
   `source:<glob>`, or `Git::ChangedFiles`; with `--since REF` the command layer has
   already replaced the file arguments and line ranges by `Git::SinceScope`, which
   reads `Git::ChangedLines` into one `LineSet` of changed lines per file, and the
   same line-range filtering then applies), then `AST::Parser#call` runs
   `Prism.parse` and `AST::SubjectFinder` (a `Prism::Visitor`) emits one
   `Evilution::Subject` per `def` node (kind `:method`), plus one per
   `Data.define` / `Struct.new` assigned to a constant or used as a superclass
   outside any method (kind `:constant`, named after the constant), plus one per
   `scope :name, -> { }` / `lambda { }` / `proc { }` written directly in a class
   body (kind `:scope`, named `Class.name` after the class method it defines;
   it spans the declaration and its node is the body; a scope declared in a
   concern's `included do ... end` or `prepended do ... end` is named after the
   concern), plus one per literal
   callable inside an `event` or `state` of a class-body `aasm do ... end` --
   keyword values (`guard: -> { }`, also inside arrays), those of the event's
   `transitions`, and callback blocks (`before { }`) -- kind `:aasm`, named
   `Class#event` / `Class#state?` after the method the declaration defines, so
   one event may contribute several subjects of the same name (a machine in a
   concern's `included do ... end` or `prepended do ... end` is found too, and
   named after the concern);
   and one per
   literal callable of a class-body callback or validation declaration
   (`validate`, `validates`, `validates_*`, `before_*`, `after_*`, `around_*`)
   -- an `if:` / `unless:` condition, or the callback itself as a block or
   lambda -- kind `:callback`, named as the declaration reads
   (`Order.validate(:credit_limit)`, `Order.before_save`; one in a concern's
   `included do ... end` or `prepended do ... end` is named after the concern).
   Optional
   descendant/target/line-range filters follow.
3. **Baseline** — `Runner::BaselineRunner#call` builds the integration from
   `Runner::INTEGRATIONS` (`rspec`/`minitest`/`test_unit`) and records spec files
   that already fail *before* any mutation, so their mutations aren't miscounted.
   An optional `Runner::Canary` proves the pipeline can observe a known mutation.
4. **Mutations** — `Runner::MutationPlanner#call` flat-maps subjects through
   `Mutator::Registry#mutations_for`. The planner reads each file once and hands
   that one source to every operator of every subject in it. The registry
   instantiates each operator whose
   `subject_kinds` include the subject's kind (`:method`, `:scope`, `:aasm` and `:callback` by default) and
   runs `operator.call(subject, filter:, file_source:)`; the filter
   (`AST::SkipFilter`) skips a mutation an `ignore_patterns` pattern matches
   (`AST::Pattern::Filter`) or that lies in a site of a `skip_sites` preset
   (`AST::SkipSites::Presets`), counting skips per preset; each operator subclasses
   `Mutator::Base` and calls `add_mutation`, which runs `AST::SourceSurgeon` and
   builds an immutable `Evilution::Mutation`. Whether the mutated source parses
   is `AST::SyntaxCheck`'s call: Prism first and, on an interpreter that
   compiles with parse.y (Ruby 3.3, or `--parser=parse.y`), parse.y as well,
   since the two disagree on a few constructs. A mutation inside a method
   subject's `def ... end` is checked on the def alone (`AST::DefRegion`) when
   that settles it, and its eval source is then the file's cached
   neutralization with the mutation spliced in (`Mutator::LoadSources`,
   `Integration::Loading::Neutralization#carry`); anything the def alone
   cannot settle -- the original or the mutated def does not parse alone, an
   endless def, an encoding comment, a class-body call holding the def --
   parses and neutralizes the whole mutated file as before, so no verdict
   depends on the shortcut. A
   mutation's `diff` hands Diff::LCS only the lines around the change
   (`Mutation::LineDiff`), with the same output as over the whole file. The
   planner then **deduplicates**
   (by `file_path` + mutated source), and filters **disabled** (`DisableComment`),
   **Sorbet `sig`** (`AST::SorbetSigDetector`), and **equivalent**
   (`Equivalent::Detector`) mutations. Equivalent ones become `:equivalent`
   results directly.
5. **Spec resolution** — per subject, `SpecSelector#call(source_path)` picks specs
   (explicit `spec_files` → `spec_mappings` → `SpecResolver#resolve_specs` layout
   heuristics). Example-level targeting narrows to examples that reference the
   mutated token (`ExampleFilter` / `CoverageExampleFilter`). Separately,
   `Runner::TargetSpecAudit` asks the same selector once per target file in the
   parent, so a file that resolves to no spec at all is a fact the summary
   carries rather than a handful of `unresolved` mutations. Before any mutation
   runs, `MutationExecutor` calls `Integration::Base#warm_targeting`: the RSpec
   integration parses each source file and its resolved spec files once in the
   parent (`ExampleFilter#warm` fills `SourceAstCache` / `SpecAstCache`), so
   every forked child inherits the parses instead of repeating them and losing
   them on exit. Warming stops where the bounded caches are full rather than
   evicting what it warmed first; later files are parsed by their children.
6. **Execute** — `Runner::MutationExecutor#call` picks a strategy by `config.jobs`:
   `Strategy::Sequential` for `jobs == 1`, `Strategy::Parallel` (via
   `Parallel::Pool` / `WorkQueue`) for `jobs > 1`. Either way each mutation reaches
   `@isolator.call(mutation:, test_command:, timeout:)`, the timeout chosen per
   mutation by `MutationExecutor::TimeoutPolicy` (the given `--timeout`, or a
   multiple of the baseline time of the mutation's spec files). The parallel pool's
   workers live for the whole run and take the next mutation as soon as they
   finish one, so a slow mutation holds up only its own worker; results stream
   back through `Strategy::Parallel::OrderedDelivery`, which puts them in
   mutation order before the notifier (progress, `--fail-fast`) and the reports
   see them. On fail-fast the pool sends nothing more, lets the mutations in
   flight finish and shuts its workers down; their results are not reported
   but still go to the `--incremental` cache. Under in-process isolation each
   worker runs a single mutation and is replaced, since the mutation runs in
   the worker itself.
   Before either strategy runs a mutation, `MutationExecutor::RunlessVerdict`
   gives the verdicts that need no run: `:unparseable` for a mutated source that
   does not parse, and — with coverage targeting and `skip_uncovered` —
   `:uncovered` for a mutation whose changed lines no example executes
   (`Integration::RSpec#uncovered?` → `CoverageExampleFilter#uncovered?` →
   `Coverage::Map#uncovered?`). The map knows the executable lines nothing ran
   (`missed_lines`) only for files the build vouches for: every example of the
   spec files ran, none forked (a forked process counts apart), and the file
   loaded while lines were counted — under fork isolation the runner counts
   from before the preload (`Coverage::LoadTracker`) and `MapBuilder` hands the
   parent's counts to its forked child, whose own start at zero. Every other
   child forked to run tests (`ProcessSupervisor#spawn`, the baseline) stops
   that counting first (`LoadTracker.release_inherited`), so a spec helper can
   start coverage itself. A mutation that adds or removes a local variable
   assignment runs regardless (`AST::LocalDeclaration`). The cached map
   (`Coverage::MapStore`) is keyed on every project file the build loaded and
   every file under the spec directories as well as on the targets, specs and
   helpers. These results are never cached and are scored as survivors.
   With `probe_first`, `MutationExecutor::ProbeFirstRun` runs the batch in two:
   first each subject's sentinel (`method_body_to_raise` at the subject's
   line, see `MutationExecutor::ProbeFirst`; none for a method with its own
   `rescue` or `ensure`, which can swallow the raise), then the rest, each
   batch through the same strategy and one notifier. A sentinel that survived (or is
   uncovered) makes `RunlessVerdict` report the subject's other mutations
   `:survived` with `implied_by` set, without a run; they are not cached either.
   Each mutation also goes to the integration with the tests that killed its
   neighbours earlier in the run (`MutationExecutor::KillHistory`: same line,
   then same subject, latest first), through `Integration::Base#prioritize`
   before the isolator runs, so a forked child inherits it. A parallel run
   looks them up when the pool sends the mutation (`Strategy::Parallel::
   HintedItems`) and records each kill the moment its result is read
   (`WorkQueue#map(on_arrival:)`), ahead of the ordered delivery. The RSpec
   integration (`Integration::RSpec::KillerFirst` / `ExampleOrder`) runs those
   killers first, then the cheapest examples by their baseline time
   (`Baseline::Result#example_durations`), when the run stops at its first kill
   and `killer_first` is set (off by default: a suite whose examples depend on
   their defined order would report kills that order does not produce); it
   sends back the killing example's id (`killing_test`) and the number of
   examples that ran (`examples_run`) either way. A reordered run that times
   out is run again in the defined order (`MutationExecutor::IsolatedRun`, via
   `Integration::Base#reorders?` / `#in_defined_order`), and that run decides.
   `MutationExecutor::TimedRun` runs an `IsolatedRun` under each limit: under
   the adaptive limit first, then, when that times out in the defined order
   too, under the fixed one, so a mutation that times out every way is judged
   by a run in the defined order under the fixed limit.
7. **Isolate + test** — `Isolation::Fork#call` (default for Rails/gems) spawns a
   sandboxed worker through `ProcessSupervisor#spawn` (own process group, TERM →
   grace → KILL ladder, sandbox reap), applies the mutation
   (`Integration::Loading::MutationApplier`), and runs `Integration::Base#call` →
   `run_tests`. The child's result is marshaled back over a length-prefixed pipe.
   After reading it the parent waits on that pipe for the child to close it,
   then polls for the child's exit with a short backoff (1 ms doubling up to
   50 ms), all bounded by `REAP_DEADLINE`. A reaped child's pid is never
   signalled or waited on again (it may be reused), but its process group is
   still sent one TERM, so grandchildren the tests left behind do not outlive
   the mutation.
   A fork child does not evaluate the original file again after its tests
   (`Evilution.single_mutation_process?`): it exits right after reporting.
   `Isolation::InProcess` is the lighter path for plain-Ruby projects.
8. **Status** — outcome flags come from the integration
   (`Integration::RSpec::ResultBuilder`: passed / test_crashed / examples-loaded
   guard / unresolved); the final symbol is chosen by
   `Isolation::Fork#classify_status`: `:timeout` → `:killed` (crash) →
   `:unresolved` → `:error` → `:survived` (tests passed) → default `:killed`.
   A crash is a test that raised, or a mutated source that raised while it was
   loaded and whose original still loads (`MutationApplier` marks it
   `load_crashed` after evaluating the original); a load failure the original
   shares stays an `:error`. A mutant that froze a class its file declares
   would fail the original too, on that class; `Loading::FrozenNamespaces`
   sets such a class aside (removes its constant) so the original defines it
   afresh for that check, then puts the frozen class back, unless the class
   was frozen before the mutant was applied.
   A `NeutralizationPipeline` can reclassify results into `:neutral` — either
   because the tests failed on nothing but examples that were already failing
   at baseline (`Neutralizer::BaselineFailed`) or because the test process
   crashed on infrastructure rather than on the mutation
   (`Neutralizer::InfraError`). Each records a `Result::NeutralReason`, since
   the two want opposite responses. For the first, the baseline reports the
   ids of its failing examples (`Integration::RSpec::ExampleIds`, absolute path
   plus position, so they compare across working directories;
   `Integration::Minitest::TestIds`, `Class#test`;
   `Integration::TestUnit::TestIds`, `test(Class)`), the integration is built
   with them (`known_failures:`, held as `Integration::KnownFailures`), and a
   failed run whose failed examples are all among them comes back flagged
   `known_failures_only`; a survivor is never neutralized. A survivor is re-run
   against its whole spec file before it is reported
   (`Integration::RSpec#confirm?`), as is a targeted run flagged that way, so a
   narrowed example set cannot invent one; after a parallel pass,
   `MutationExecutor::InfraRetry` re-runs the infrastructure-neutralised
   mutations serially, once the contention that caused them is gone.
9. **Aggregate + report** — `Result::Summary` counts each status and computes
   `score = killed / score_denominator` (total minus error/neutral/equivalent/
   unresolved/unparseable; `uncovered` stays in, as a survivor). `Runner::ReportPublisher#publish` selects a reporter by
   `config.format` and writes it; `Session::Store` optionally persists the run.
   `Summary#success?` is also false when a target file resolved to no spec, whatever
   the score. `Commands::Run` maps `summary.success?(min_score:)` to exit code
   `0`/`1` (`2` on error), and `CLI::ExitGuard` — installed by the executable before
   anything can preload the project — has the final word on the process status, so a
   preloaded spec helper's at-exit hook cannot replace it. The guard also ends a run
   that a mutation took down under in-process isolation with `2`, where Ruby would
   end it with `1`.

## How to add a new mutator

A mutator is a `Prism::Visitor` subclass that emits byte-range edits.

1. **Create the operator** in `lib/evilution/mutator/<category>/<group>/<name>.rb`.
   Use `classes` for Ruby classes, `modules` for Ruby modules, and `syntax` for
   language constructs and operations. An integer literal operator goes in
   `lib/evilution/mutator/classes/integer/`. Use `mutator/classes/integer.rb`
   as a template for a new group.

   ```ruby
   # frozen_string_literal: true

   require_relative "../integer" unless defined?(Evilution::Mutator::Classes::Integer)

   class Evilution::Mutator::Classes::Integer::MyThing < Evilution::Mutator::Base
     def visit_integer_node(node)          # a Prism visit_*_node hook
       add_mutation(
         offset: node.location.start_offset,
         length: node.location.length,
         replacement: "42",                # the source text to splice in
         node: node
       )
       super                               # ALWAYS call super to keep walking
     end
   end
   ```

   - Implement one or more `visit_<node_type>_node(node)` methods (the Prism node
     names — `visit_call_node`, `visit_if_node`, …). Call `super` so child nodes
     are still visited.
   - Emit edits only through `add_mutation(offset:, length:, replacement:, node:)`.
     It handles heredoc-span extension, the mutation filter, source surgery, and
     builds the immutable `Mutation`. Never edit source strings directly.
   - The operator's registered name is auto-derived from the class name
     (`MyThing` → `my_thing`); that string is the `operator` field in JSON output
     and is part of the public contract, so name it deliberately.
   - Operators see method, scope, aasm and callback subjects. One that also applies to value-object
     definitions outside a method overrides `self.subject_kinds` to return
     `%i[method constant]`; a constant subject's node is the definition's
     `CallNode`.
   - Every other assignment to a constant outside a method (`LIMIT = 10`) is a
     `:constant_write` subject, whose node is the whole assignment.
     An operator write (`LIMIT += 1`) is one too, under the same name.
     `ConstantWriteToNil` takes no other kind and nils the value of a plain
     assignment only. `CompoundAssignment` handles the operator writes, and
     with the literal operators extends `Mutator::ConstantValueSubjects` to
     take constant-write subjects alongside the default kinds. `SubjectPipeline` drops subjects of a kind no registered operator
     accepts (`Registry#accepts?`). Re-evaluating the mutated file assigns the constant again
     and the restore source puts it back; what read the constant while
     the file first loaded (a class-body call, a constant in another file
     computed from it) keeps the old value.
   - A scope subject's mutation only takes effect if the mutated file re-runs
     its `scope` call, which `BodyCallNeutralizer` would otherwise blank: the
     eval source keeps that one call (`keep_offset`). Its `restore_source` is
     the original file with the same call kept.
   - Every mutation carries a `restore_source`, which `Integration::Base#call`
     evaluates after the tests: the original file, class-body calls
     neutralized. An in-process run would otherwise leave the last mutation
     of a file applied while the next file is mutated, and that file's tests
     would fail on its behalf. A fork child skips it: it exits right after
     reporting, so nothing would run against the restored file. For a subject with no declaration to keep it
     is one string per file, built once and shared
     (`Mutator::RestoreSourceCache`).
   - A scope in a concern's `included` block has two audiences. The kept
     `included` call registers the mutated block for classes that include the
     concern later (`ConcernStateCleaner` clears the old one first, on apply
     and on restore: a concern ignores a block handed to it twice from the
     same place). For classes that include it already, the eval source guards
     every other call of the block with `ConcernRedeclaration.skipping?` and
     follows the block with `ConcernRedeclaration.call(self)`, which runs the
     block on each of them with the guard up, so only the scope is declared
     again. Both additions go on existing lines; no line number moves.
   - A method defined in a concern's `included` or `prepended` block, or a
     constant assigned there, is handled the same way: the parser marks every
     subject written in such a block (`Subject#concern_hook?`), and
     `Mutator::Base` keeps the block for it as it does for a scope. The other
     methods of the block and the constants it assigns are guarded like its
     calls, so only the mutated one is defined again and no constant loses
     what it has gathered. For a `prepended` block the eval source ends it with
     `ConcernRedeclaration.call(self, :prepended)`, which runs it on the
     classes that prepend the concern (it comes before them in their
     ancestors) rather than on those that include it. A method the class has
     defined itself over one of the block's is put back afterwards
     (`Integration::Loading::OwnMethods`, which tells the two apart by the
     file they were written in).
   - A callback subject's declaration is kept too, wrapped in
     `CallbackRedeclaration.call(self, __FILE__, lines) { ... }`. Callbacks do
     not replace on re-declaration: a symbol callback moves to the end of its
     chain, a block or validator is added beside the first. The helper reads
     the chains, runs the declaration and rebuilds them through
     `__update_callbacks`, so the new callbacks sit where the ones this
     declaration registered before were. Those are found by the source
     location of their procs the first time (`lines` is the declaration's
     range in the file as loaded) and from the helper's own record afterwards,
     since a mutation may add or remove lines. In a concern's `included` block
     the declaration is wrapped the same way inside the kept block, whose
     other calls are guarded: run on a class that includes the concern already
     it replaces that class's callbacks in place, run by a class including it
     later it simply declares. `BodyCallNeutralizer` leaves a blanked call's
     line breaks behind, so the evaluated source keeps the file's line numbers
     and a class loaded during one mutation can be matched by location in the
     next.
   - An aasm subject works the same way, one level down: the `aasm` call is
     kept, and inside its block every declaration but the `event` or `state`
     holding the mutation is blanked. AASM stores what an event or state holds
     by value, so re-running one replaces it; the machine's own callbacks
     (`after_all_transitions`) accumulate, which is why the rest of the block
     must not run again and why they get no subjects. For a machine inside a
     concern's `included` block the two mechanisms combine: the block is kept
     and followed by `ConcernRedeclaration.call(self)`, and both its other
     calls and the machine's other declarations are guarded with
     `ConcernRedeclaration.skipping?` instead of blanked -- a class that
     includes the concern later needs the whole machine.

2. **Require it** in `lib/evilution/mutator/<category>/<group>.rb` with
   `require_relative "<group>/<name>"`. Keep the operator entries in alphabetical
   order. For a new group, add it to its category loader, such as
   `lib/evilution/mutator/classes.rb`, in alphabetical order.

3. **Register it** in `lib/evilution/mutator/registry.rb`: add the class to the
   `default` list (runs in every profile) — or, for an aggressive operator meant
   only for `profile: strict`, to `STRICT_EXTRA_OPERATORS` instead.

4. **Test it** under `spec/evilution/mutator/<category>/<group>/<name>_spec.rb`,
   mirroring an existing operator spec. In
   `spec/evilution/mutator/registry_spec.rb`, insert the class in registration
   order in `expected_operators` or `strict_only_operators`. Update the default
   count or the extra count in the `for_profile("strict")` test. Adding a
   `default` operator shifts mutation scores and requires a **MINOR** bump
   (see [versioning.md](versioning.md)).

## How to add a new reporter

A reporter is `.new(**opts)` + `#call(summary) -> String`. It consumes a frozen
`Evilution::Result::Summary` and returns the rendered report body.

1. **Create the reporter** in `lib/evilution/reporter/<format>.rb`:

   ```ruby
   # frozen_string_literal: true

   require_relative "../reporter"

   class Evilution::Reporter::Csv
     def initialize(integration: :rspec)   # keyword args only; keep them optional
       @integration = integration
     end

     def call(summary)                      # returns a String
       # read summary.results, summary.score, summary.killed, summary.survived,
       # summary.survived_results, etc. — see Result::Summary for the full API
       "..."
     end
   end
   ```

   The `Summary` API a reporter reads includes: counts (`total`, `killed`,
   `survived`, `errors`, `neutral`, `equivalent`, `unresolved`, `unparseable`,
   `uncovered`, `timed_out`), metrics (`score`, `score_denominator`, `success?(min_score:)`,
   `efficiency`, `peak_memory_mb`), the raw `results`, and filtered lists
   (`survived_results`, `killed_results`, …). Each result exposes `mutation`
   (`operator_name`, `file_path`, `line`, `diff`), `status`, `duration`, and
   status predicates (`killed?`, `survived?`, …).

2. **Require it** in `lib/evilution.rb` (next to the other `reporter/*` requires)
   **and** in `lib/evilution/runner.rb` (the runner requires reporters
   independently, near the bottom of the file).

3. **Wire the dispatch** in `Runner::ReportPublisher#build_reporter`
   (`runner/report_publisher.rb`): add a `when :csv` branch returning your class,
   and a matching `require_relative "../reporter/csv"` at the top. If the output
   should go to a file rather than stdout, extend the `#publish` write branch
   (only `:html` writes a file today; every other format is `$stdout.puts`ed).

4. **Advertise the value.** There is no strict format allowlist to update —
   `config.format` is only `to_sym`'d, not validated — but update the
   `--format` help string in `cli/parser/options_builder.rb` so `csv` is
   discoverable. (The `compare` subcommand keeps its *own* `SUPPORTED_FORMATS`
   list; touch it only if `compare` should support the new format too.)

Adding a new format is additive — a **MINOR** bump.

## How to add a new test integration (bonus)

Integrations subclass `Evilution::Integration::Base` (`integration/base.rb`),
which defines the contract: class methods `baseline_runner` / `baseline_options`,
and instance methods `run_tests(mutation)`, `ensure_framework_loaded`,
`build_args(mutation)`, `reset_state` (each `raise NotImplementedError` until
overridden). `Base#call` already handles applying the mutation and firing
`mutation_insert_pre/post` hooks. Register the new class in
`Runner::INTEGRATIONS` (`runner/baseline_runner.rb`) and allow its symbol in the
integration config validator. See [integrations.md](integrations.md) for the
framework-specific details.
