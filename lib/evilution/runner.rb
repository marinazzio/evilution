# frozen_string_literal: true

require "fileutils"
require_relative "../evilution"

# @api private
class Evilution::Runner
  # Autoloaded: canary.rb subclasses Evilution::Error at class-body eval
  # time, which is not yet defined while evilution.rb is mid-load. Deferring
  # the load until first reference lets evilution.rb finish defining Error.
  autoload :Canary, File.expand_path("runner/canary", __dir__)

  attr_reader :config

  def initialize(config: Evilution::Config.new, on_result: nil, hooks: nil)
    @config = config
    @on_result = on_result
    @hooks = hooks
    @parser = Evilution::AST::Parser.new
    @registry = Evilution::Mutator::Registry.for_profile(config.profile)
    @cache = config.incremental? ? Evilution::Cache.new(keys: Evilution::Cache::Keys.for(config)) : nil
  end

  def call
    install_signal_handlers
    configure_child_output
    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    clock = Evilution::Runner::PhaseClock.new

    subjects = clock.measure(:subject_discovery) { discover_subjects }
    log_memory("after parse_subjects", "#{subjects.length} subjects")

    clock.measure(:preload) { perform_preload }
    log_memory("after preload") if rails_root_detected?
    emit_parallel_db_warning

    clock.measure(:canary) { run_canary }
    baseline_result = clock.measure(:baseline) { run_baseline(subjects) }
    plan = clock.measure(:planning) { plan_mutations(subjects) }
    execution = clock.measure(:execution) { run_mutations(plan.enabled, baseline_result) }
    outcome = clock.measure(:finalize) { finalize(plan, execution, subjects) }

    duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time
    summary = build_summary(outcome: outcome, duration: duration, plan: plan, execution: execution,
                            baseline_result: baseline_result, phases: clock.to_h)
    output_report(summary)
    save_session(summary)

    summary
  end

  def parse_and_filter_subjects
    subject_pipeline.call
  end

  private

  attr_reader :parser, :registry, :cache, :on_result, :hooks

  def subject_pipeline
    @subject_pipeline ||= Evilution::Runner::SubjectPipeline.new(config, parser: parser, registry: registry)
  end

  # The cache keys a subject apart from the rest of its file, which takes
  # every subject of the file, whether this run mutates it or not.
  #
  # Target files named like test files are warned about here, before the
  # long part of the run, so a spec file passed by mistake can be fixed
  # without waiting for the report.
  def discover_subjects
    subjects = subject_pipeline.call
    cache.index(subject_pipeline.parsed_subjects) if cache
    @test_like_target_files = test_like_targets.call(subject_pipeline.target_files)
    subjects
  end

  def test_like_targets
    Evilution::Runner::TestLikeTargets.new(spec_files: config.spec_files)
  end

  def mutation_planner
    @mutation_planner ||= Evilution::Runner::MutationPlanner.new(config, registry: registry)
  end

  def target_spec_audit
    @target_spec_audit ||= Evilution::Runner::TargetSpecAudit.new(config)
  end

  def isolation_resolver
    @isolation_resolver ||= Evilution::Runner::IsolationResolver.new(
      config,
      target_files: -> { subject_pipeline.target_files },
      hooks: @hooks
    )
  end

  def isolator
    isolation_resolver.isolator
  end

  def rails_root_detected?
    isolation_resolver.rails_root_detected?
  end

  # With coverage targeting, the lines the preload runs are counted: the
  # coverage map is built in a child forked after it, and needs the preloaded
  # files, and what ran while they loaded, to tell which lines no test executes.
  # Only when the tests run in forked children, which hand the counting back
  # before they run (Evilution::Coverage::LoadTracker.release_inherited): a
  # test run in this process would find it paused, and could not start it.
  def perform_preload
    tracker = Evilution::Coverage::LoadTracker.new
    isolation_resolver.perform_preload { tracker.start if count_preload? }
  ensure
    tracker.pause if tracker
  end

  def count_preload?
    config.coverage_targeting? && isolation_resolver.fork_isolation?
  end

  def plan_mutations(subjects)
    plan = mutation_planner.call(subjects)
    subject_pipeline.report_uncovered_code(plan.mutated_lines)
    release_subject_nodes(subjects)
    clear_operator_caches
    plan
  end

  # What the summary needs once the mutations have run: every result, with
  # the equivalent mutations folded in, and the audit of the target files.
  Outcome = Data.define(:results, :target_file_count, :unresolved_target_files)
  private_constant :Outcome

  def finalize(plan, execution, subjects)
    results = execution.results + equivalent_results(plan.equivalent)
    log_memory("after run_mutations", "#{results.length} results")
    audited_files = subjects.map(&:file_path).uniq.sort
    Outcome.new(results: results, target_file_count: audited_files.length,
                unresolved_target_files: target_spec_audit.call(audited_files))
  end

  def build_summary(outcome:, duration:, plan:, execution:, baseline_result:, phases:)
    Evilution::Result::Summary.new(
      results: outcome.results, duration: duration, truncated: execution.truncated,
      skipped: plan.skipped_count, skipped_sites: plan.skipped_sites,
      disabled_mutations: plan.disabled_mutations,
      unresolved_target_files: outcome.unresolved_target_files,
      target_file_count: outcome.target_file_count,
      infra_retried: execution.infra_retried,
      uncovered_code: subject_pipeline.uncovered_code,
      test_like_target_files: @test_like_target_files || [],
      baseline_failures: baseline_result ? baseline_result.failures : [],
      timings: run_timings(phases, baseline_result, execution)
    )
  end

  def run_timings(phases, baseline_result, execution)
    Evilution::Result::RunTimings.new(
      phases: phases,
      baseline_spec_files: baseline_result ? baseline_result.spec_file_durations : {},
      workers: execution.worker_stats
    )
  end

  def release_subject_nodes(subjects)
    subjects.each(&:release_node!)
  end

  def clear_operator_caches
    Evilution::Mutator::Base.clear_parse_cache!
  end

  def equivalent_results(mutations)
    mutations.map do |mutation|
      mutation.strip_sources!
      Evilution::Result::MutationResult.new(mutation: mutation, status: :equivalent, duration: 0.0)
    end
  end

  def baseline_runner
    @baseline_runner ||= Evilution::Runner::BaselineRunner.new(config, hooks: @hooks)
  end

  def diagnostics
    @diagnostics ||= Evilution::Runner::Diagnostics.new(config)
  end

  def mutation_executor
    @mutation_executor ||= Evilution::Runner::MutationExecutor.new(
      config,
      isolator: isolator,
      baseline_runner: baseline_runner,
      cache: cache,
      hooks: @hooks,
      diagnostics: diagnostics,
      on_result: on_result
    )
  end

  def run_baseline(subjects)
    baseline_runner.call(subjects)
  end

  def run_canary
    return unless config.canary?

    Evilution::Runner::Canary.new(
      config: config,
      isolator: isolator,
      integration_class: baseline_runner.integration_class,
      hooks: @hooks
    ).call
  end

  def run_mutations(mutations, baseline_result = nil)
    mutation_executor.call(mutations, baseline_result)
  end

  # Workers forked from a preloaded app get copies of a shared SQLite
  # database, so the advice to give each worker its own is only for runs
  # whose workers cannot: copies off, no preloaded app, or a preloaded
  # connection the copies leave alone (a file: URI, one set up outside
  # database.yml).
  def emit_parallel_db_warning
    return if config.copy_worker_databases? && Evilution::WorkerDatabase.copies_cover?

    Evilution::ParallelDbWarning.warn_if_sqlite_parallel(config)
  end

  def configure_child_output
    unless config.quiet_children
      Evilution::ChildOutput.log_dir = nil
      return
    end

    # Resolve to absolute now — fork children chdir into a per-mutation
    # sandbox (EV-wqxu / GH #1278) before suppress_child_output runs, so a
    # relative log_dir would reopen $stdout/$stderr at <sandbox>/<log_dir>
    # which does not exist and the child dies with Errno::ENOENT before
    # marshaling any result back.
    dir = File.expand_path(config.quiet_children_dir)
    begin
      FileUtils.rm_rf(dir)
      FileUtils.mkdir_p(dir)
    rescue SystemCallError => e
      raise Evilution::ConfigError,
            "quiet_children_dir #{dir.inspect} is not writable: #{e.class}: #{e.message}. " \
            "Pass --quiet-children-dir <writable path> or drop --quiet-children."
    end
    Evilution::ChildOutput.log_dir = dir
  end

  def install_signal_handlers
    %w[INT TERM].each { |sig| install_signal_handler(sig) }
  end

  def install_signal_handler(sig)
    prev_handler = Signal.trap(sig) do
      Evilution::TempDirTracker.cleanup_all
      # EV-jwao / GH #1332: workers are their own process-group leaders, so a
      # terminal Ctrl-C reaches only the parent's group. Forward to each worker
      # group here -- the parent's fatal-signal death skips work_queue#map's
      # `ensure cleanup_workers`, so this trap is the reliable forwarding hook.
      # EV-dg69: the signal-safe registry is now owned by ProcessSupervisor.
      Evilution::ProcessSupervisor.signal_all(sig)

      case prev_handler
      when Proc, Method
        prev_handler.call
      when "IGNORE"
        # Do nothing — signal is ignored
      else
        Signal.trap(sig, "DEFAULT")
        Process.kill(sig, Process.pid)
      end
    end
  end

  def report_publisher
    @report_publisher ||= Evilution::Runner::ReportPublisher.new(config)
  end

  def output_report(summary)
    report_publisher.publish(summary)
  end

  def save_session(summary)
    report_publisher.save_session(summary)
  end

  def log_memory(phase, context = nil)
    diagnostics.log_memory(phase, context)
  end
end

require_relative "config"
require_relative "ast/parser"
require_relative "memory"
require_relative "mutator/registry"
require_relative "isolation/fork"
require_relative "isolation/in_process"
require_relative "integration/rspec"
require_relative "integration/minitest"
require_relative "reporter/json"
require_relative "reporter/cli"
require_relative "reporter/html"
require_relative "reporter/suggestion"
require_relative "git/changed_files"
require_relative "result/mutation_result"
require_relative "result/summary"
require_relative "baseline"
require_relative "coverage/load_tracker"
require_relative "cache"
require_relative "parallel/pool"
require_relative "process_supervisor"
require_relative "session/store"
require_relative "temp_dir_tracker"
require_relative "rails_detector"
require_relative "parallel_db_warning"
require_relative "worker_database"
require_relative "child_output"
require_relative "runner/subject_pipeline"
require_relative "runner/target_spec_audit"
require_relative "runner/test_like_targets"
require_relative "runner/mutation_planner"
require_relative "runner/isolation_resolver"
require_relative "runner/baseline_runner"
require_relative "runner/diagnostics"
require_relative "runner/mutation_executor"
require_relative "runner/report_publisher"
require_relative "runner/phase_clock"
