# frozen_string_literal: true

require "optparse"
require_relative "../parser"
require_relative "../../version"
require_relative "file_args"

class Evilution::CLI::Parser::OptionsBuilder
  def self.build(options)
    new(options).build
  end

  def initialize(options)
    @options = options
  end

  def build
    OptionParser.new do |opts|
      opts.banner = "Usage: evilution [command] [options] [files...]"
      opts.version = Evilution::VERSION
      add_separators(opts)
      add_core_options(opts)
      add_filter_options(opts)
      add_flag_options(opts)
      add_runner_mode_options(opts)
      add_output_options(opts)
      add_profile_options(opts)
      add_extra_flag_options(opts)
      add_session_options(opts)
      add_compare_options(opts)
    end
  end

  private

  def add_separators(opts)
    opts.separator ""
    opts.separator "Line-range targeting: lib/foo.rb:15-30, lib/foo.rb:15, lib/foo.rb:15-"
    opts.separator ""
    opts.separator "Commands: run (default; alias: mutate), init, session {list,show,diff,gc}, subjects,"
    opts.separator "         tests {list}, util {mutation}, environment {show}, compare, mcp, version"
    opts.separator ""
    opts.separator "Options:"
  end

  def add_core_options(opts)
    opts.on("-j", "--jobs N", Integer, "Number of parallel workers (default: 1)") { |n| @options[:jobs] = n }
    opts.on("-t", "--timeout N", Integer,
            "Per-mutation timeout in seconds, the same for every mutation",
            "(default: derived from the baseline, see --timeout-factor)") { |n| @options[:timeout] = n }
    add_adaptive_timeout_options(opts)
    opts.on("-f", "--format FORMAT", "Output format: text, json, html") { |f| @options[:format] = f.to_sym }
  end

  def add_adaptive_timeout_options(opts)
    opts.on("--timeout-factor K", Float,
            "Without --timeout: limit each mutation to K x the baseline time of its spec files (default: 10)") do |k|
      @options[:timeout_factor] = k
    end
    opts.on("--timeout-floor N", Float, "Without --timeout: shortest such limit in seconds (default: 10)") do |n|
      @options[:timeout_floor] = n
    end
    opts.on("--timeout-ceiling N", Float, "Without --timeout: longest such limit in seconds (default: 60)") do |n|
      @options[:timeout_ceiling] = n
    end
  end

  def add_filter_options(opts)
    add_spec_filter_options(opts)
    add_targeting_options(opts)
    add_uncovered_options(opts)
  end

  def add_spec_filter_options(opts)
    opts.on("--min-score FLOAT", Float, "Minimum mutation score to pass") { |s| @options[:min_score] = s }
    opts.on("--output FILE", "Write the report to FILE instead of stdout") { |f| @options[:output] = f }
    opts.on("--spec FILES", Array, "Spec files to run (comma-separated; repeatable)") { |f| append_spec_files(f) }
    opts.on("--spec-dir DIR", "Include all specs in DIR") { |d| expand_spec_dir(d) }
    opts.on("--spec-pattern GLOB",
            "Restrict resolved spec candidates to files matching GLOB") { |p| @options[:spec_pattern] = p }
  end

  def add_targeting_options(opts)
    opts.on("--no-example-targeting",
            "Disable per-mutation example targeting (run all examples in resolved spec files)") do
      @options[:example_targeting] = false
    end
    opts.on("--example-targeting MODE", %w[lexical coverage full_file],
            "Per-mutation targeting: lexical (default, name-grep), coverage (run only the",
            "examples that execute the mutated line), or full_file (run all resolved examples)") do |m|
      apply_example_targeting_mode(m)
    end
    opts.on("--example-targeting-fallback MODE", %w[full_file unresolved],
            "Fallback when example targeting finds no match: full_file (default) or unresolved") do |m|
      @options[:example_targeting_fallback] = m
    end
    opts.on("--target EXPR",
            "Filter: method (Foo#bar), type (Foo#/Foo.), namespace (Foo*),",
            "class (Foo), glob (source:**/*.rb), hierarchy (descendants:Foo)") do |m|
      @options[:target] = m
    end
  end

  def add_uncovered_options(opts)
    opts.on("--[no-]skip-uncovered",
            "With --example-targeting coverage, report a mutation as uncovered without running it",
            "when no example executes any line it changes (default: enabled)") do |v|
      @options[:skip_uncovered] = v
    end
    opts.on("--[no-]probe-first",
            "Experimental: run each method's body-to-raise mutant first; when it survives, report the",
            "method's other mutants as survivors implied by it, without running them (default: disabled)") do |v|
      @options[:probe_first] = v
    end
  end

  # Map the single --example-targeting flag onto the two underlying config axes:
  # full_file is "targeting off" (run all resolved examples); lexical/coverage
  # turn targeting on and select the strategy.
  def apply_example_targeting_mode(mode)
    if mode == "full_file"
      @options[:example_targeting] = false
    else
      @options[:example_targeting] = true
      @options[:example_targeting_strategy] = mode.to_sym
    end
  end

  def add_flag_options(opts)
    opts.on("--fail-fast", "Stop after N surviving mutants " \
                           "(default: disabled; if provided without N, uses 1; use --fail-fast=N)") { @options[:fail_fast] ||= 1 }
    opts.on("--no-baseline", "Skip baseline test suite check") { @options[:baseline] = false }
    opts.on("--[no-]incremental",
            "Cache verdicts per method; skip re-running them until the method or its specs change. " \
            "Use --no-incremental to override `incremental: true` from the config file for one run.") do |v|
      @options[:incremental] = v
    end
    opts.on("--[no-]canary",
            "Run a proof-of-life synthetic mutation at session start; abort if " \
            "the pipeline misreports it (default: enabled). Use --no-canary to skip.") do |v|
      @options[:canary] = v
    end
    opts.on("--[no-]stop-on-kill",
            "Stop each mutation's test run at the first failure that decides the verdict " \
            "(default: enabled). Use --no-stop-on-kill to run every selected example.") do |v|
      @options[:stop_on_kill] = v
    end
    add_killer_first_option(opts)
    opts.on("--stdin", "Read target file paths from stdin (one per line)") { @options[:stdin] = true }
  end

  def add_runner_mode_options(opts)
    opts.on("--integration NAME", "Test integration: rspec, minitest, test-unit (default: rspec)") { |i| @options[:integration] = i }
    opts.on("--isolation STRATEGY", "Isolation: auto, fork, in_process (default: auto)") { |s| @options[:isolation] = s }
    opts.on("--preload FILE", "Preload FILE in the parent process before forking " \
                              "(default: auto-detect spec/rails_helper.rb -> spec/spec_helper.rb -> " \
                              "test/test_helper.rb for Rails projects)") { |f| @options[:preload] = f }
    opts.on("--no-preload", "Disable parent-process preload even for Rails projects") { @options[:preload] = false }
    opts.on("--warmup NAME", "After preload, warm lazily-initialised framework state once " \
                             "in the parent: none, rails (default: none)") { |w| @options[:warmup] = w }
    add_worker_database_options(opts)
  end

  def add_worker_database_options(opts)
    opts.on("--[no-]copy-worker-databases",
            "With --jobs > 1 and a preloaded Rails app, give each worker its own copy of a SQLite",
            "test database the workers would otherwise share (default: enabled)") do |v|
      @options[:copy_worker_databases] = v
    end
  end

  def add_output_options(opts)
    opts.on("--suggest-tests", "Generate concrete test code in suggestions (RSpec or Minitest)") { @options[:suggest_tests] = true }
    opts.on("--no-progress", "Disable progress bar") { @options[:progress] = false }
    opts.on("--quiet-children",
            "Redirect each child process's stdout/stderr to per-pid files under " \
            "tmp/evilution_children (or --quiet-children-dir DIR), keeping parent output clean.") do
      @options[:quiet_children] = true
    end
    opts.on("--quiet-children-dir DIR",
            "Directory for --quiet-children per-pid log files (default: tmp/evilution_children)") do |d|
      @options[:quiet_children_dir] = d
    end
  end

  def add_profile_options(opts)
    opts.on("--profile NAME", "Operator profile: default, strict (default: default). " \
                              "strict adds aggressive mutators for pre-merge audits.") { |p| @options[:profile] = p }
    opts.on("--strict", "Shortcut for --profile=strict") { @options[:profile] = "strict" }
  end

  def add_killer_first_option(opts)
    opts.on("--[no-]killer-first",
            "With RSpec and stop-on-kill, run first the examples that killed nearby mutations, then the " \
            "cheapest (default: disabled). Only for suites whose examples pass in any order.") do |v|
      @options[:killer_first] = v
    end
  end

  def add_extra_flag_options(opts)
    add_mutation_behavior_options(opts)
    add_session_persistence_options(opts)
    add_misc_extra_options(opts)
  end

  def add_mutation_behavior_options(opts)
    opts.on("--skip-heredoc-literals", "Skip all string literal mutations inside heredocs") { @options[:skip_heredoc_literals] = true }
    opts.on("--[no-]skip-sites PRESETS", Array,
            "Leave low-value code unmutated, comma-separated: logging, debug_output, error_messages,",
            "requires (default: none). --no-skip-sites overrides skip_sites from the config file") do |presets|
      @options[:skip_sites] = presets || []
    end
    opts.on("--related-specs-heuristic", "Append related request/integration/feature/system specs for includes() mutations") do
      @options[:related_specs_heuristic] = true
    end
    opts.on("--fallback-full-suite", "Run the whole test suite when no matching spec/test resolves " \
                                     "for a mutation (default: mark the mutation :unresolved and skip)") do
      @options[:fallback_to_full_suite] = true
    end
    opts.on("--show-disabled", "Report mutations skipped by # evilution:disable") { @options[:show_disabled] = true }
  end

  def add_session_persistence_options(opts)
    opts.on("--baseline-session PATH", "Compare against a baseline session in HTML report") { |p| @options[:baseline_session] = p }
    opts.on("--save-session", "Save session results to .evilution/results/") { @options[:save_session] = true }
  end

  def add_misc_extra_options(opts)
    opts.on("-e", "--eval CODE", "Evaluate code snippet (for util mutation)") { |c| @options[:eval] = c }
    opts.on("-v", "--verbose", "Verbose output") { @options[:verbose] = true }
    opts.on("-q", "--quiet", "Suppress output") { @options[:quiet] = true }
  end

  def add_session_options(opts)
    opts.on("--results-dir DIR", "Session results directory") { |d| @options[:results_dir] = d }
    opts.on("--limit N", Integer, "Show only the N most recent sessions") { |n| @options[:limit] = n }
    # One flag read per command: a git ref where files are mutated, a date
    # where sessions are listed.
    opts.on("--since REF|DATE", "run, subjects: mutate only the lines changed since git REF",
            "(from its merge base with HEAD, uncommitted changes included);",
            "session list: sessions since DATE (YYYY-MM-DD)") do |value|
      @options[:since] = value
    end
    opts.on("--older-than DURATION", "Delete sessions older than DURATION (e.g., 30d, 24h, 1w)") do |d|
      @options[:older_than] = d
    end
  end

  def add_compare_options(opts)
    opts.on("--against PATH", "Prior mutation run to compare against (used with `compare` command)") do |p|
      @options[:against] = p
    end
    opts.on("--current PATH", "Current mutation run to compare (used with `compare` command)") do |p|
      @options[:current] = p
    end
  end

  def expand_spec_dir(dir)
    append_spec_files(Evilution::CLI::Parser::FileArgs.expand_spec_dir(dir))
  end

  def append_spec_files(files)
    @options[:spec_files] = Array(@options[:spec_files]) + files
  end
end
