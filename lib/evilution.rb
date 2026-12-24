# frozen_string_literal: true

require_relative "evilution/version"
require_relative "evilution/memory"
require_relative "evilution/config"
require_relative "evilution/subject"
require_relative "evilution/result"
require_relative "evilution/mutation"
require_relative "evilution/ast"
require_relative "evilution/parallel"
require_relative "evilution/ast/source_surgeon"
require_relative "evilution/ast/parser"
require_relative "evilution/ast/inheritance_scanner"
require_relative "evilution/ast/pattern"
require_relative "evilution/ast/sorbet_sig_detector"
require_relative "evilution/ast/local_reads"
require_relative "evilution/ast/regexp_pattern"
require_relative "evilution/ast/pattern/matcher"
require_relative "evilution/ast/pattern/parser"
require_relative "evilution/hooks"
require_relative "evilution/hooks/registry"
require_relative "evilution/hooks/loader"
require_relative "evilution/mutator"
require_relative "evilution/mutator/base"

# Symbol operators use Enumerable's selector table.
require_relative "evilution/mutator/modules"
require_relative "evilution/mutator/classes"
require_relative "evilution/mutator/syntax"

require_relative "evilution/mutator/registry"
require_relative "evilution/equivalent"
require_relative "evilution/equivalent/heuristic"
require_relative "evilution/equivalent/detector"
require_relative "evilution/process_supervisor"
require_relative "evilution/isolation"
require_relative "evilution/isolation/fork"
require_relative "evilution/isolation/in_process"
require_relative "evilution/parallel/pool"
require_relative "evilution/session"
require_relative "evilution/session/store"
require_relative "evilution/session/diff"
require_relative "evilution/git"
require_relative "evilution/git/changed_files"
require_relative "evilution/integration"
require_relative "evilution/integration/base"
require_relative "evilution/integration/rspec"
require_relative "evilution/integration/minitest"
require_relative "evilution/result/mutation_result"
require_relative "evilution/result/neutral_reason"
require_relative "evilution/result/subject_score"
require_relative "evilution/result/subject_scorer"
require_relative "evilution/result/summary"
require_relative "evilution/reporter"
require_relative "evilution/reporter/json"
require_relative "evilution/reporter/cli"
require_relative "evilution/reporter/html"
require_relative "evilution/reporter/suggestion"
require_relative "evilution/reporter/progress_bar"
require_relative "evilution/spec_resolver"
require_relative "evilution/baseline"
require_relative "evilution/cache"
require_relative "evilution/cli"
require_relative "evilution/disable_comment"
require_relative "evilution/runner"

# Evilution has no public Ruby API. The entire `Evilution::` namespace is
# internal and may change in any release, including patches. The stable,
# SemVer-governed contract is the CLI, `.evilution.yml` config keys, session
# JSON files, the MCP tool schemas, and process exit codes. See
# docs/public_api.md and docs/versioning.md.
# @api private
module Evilution
  # Captured at load time, before any isolator can chdir into a per-mutation
  # sandbox. Used as the anchor for resolving project-relative paths (spec
  # files, source files for eval) from inside a chdir'd child so the CWD
  # sandbox (EV-wqxu / GH #1278) cannot break spec resolution or eval __FILE__.
  PROJECT_ROOT = Dir.pwd.freeze unless defined?(PROJECT_ROOT)

  # Flag set by isolators (Evilution::Isolation::Fork in the forked child,
  # Evilution::Isolation::InProcess around the test_command) so spec
  # resolution and source eval anchor relative paths to PROJECT_ROOT instead
  # of Dir.pwd. Without this gate, a caller that intentionally chdirs to a
  # different project (e.g. a fixture layout in tests) would have its lookups
  # inadvertently fall back to the evilution dev tree.
  def self.in_isolated_worker!
    @in_isolated_worker = true
  end

  def self.in_isolated_worker?
    @in_isolated_worker == true
  end

  def self.with_isolated_worker
    previous = @in_isolated_worker
    @in_isolated_worker = true
    yield
  ensure
    @in_isolated_worker = previous
  end

  # Marks the stretch in which the tests run against a mutation whose source has
  # already loaded. A fork child that dies in it reports the death as the
  # mutation's doing; one that dies earlier cannot say so.
  #
  # The child asks at exit, and by then the block is over in one of two ways.
  # A stack overflow that exhausts the machine stack before the VM's own makes
  # Ruby run neither `rescue` nor `ensure`, so the mark is still set. Which of
  # the two stacks gives out first depends on the stack limit of the process,
  # not on the Ruby version. Otherwise the exception unwinds through here, the
  # mark is cleared, and the exception itself is kept to be recognised by.
  def self.while_running_tests
    previous = @running_tests
    @running_tests = true
    @tests_left_by = nil
    yield
  rescue Exception => e # rubocop:disable Lint/RescueException -- recorded and re-raised, never handled
    @tests_left_by = e
    raise
  ensure
    @running_tests = previous
  end

  def self.running_tests?
    @running_tests == true
  end

  # Whether a process dying on `error` is dying of its test run.
  def self.died_running_tests?(error)
    running_tests? || @tests_left_by.equal?(error)
  end

  # Set by fork isolation in the child it forks for one mutation. Such a
  # process applies its mutation, runs the tests and ends, so work that only
  # serves a later mutation in the same process can be left out of it.
  def self.single_mutation_process!
    @single_mutation_process = true
  end

  def self.single_mutation_process?
    @single_mutation_process == true
  end

  # Base directory for resolving project-relative paths. An isolated worker
  # has chdir'd into a per-mutation sandbox (EV-wqxu / GH #1278), so callers
  # in that context must anchor against PROJECT_ROOT rather than Dir.pwd —
  # otherwise spec files, source eval __FILE__, and $LOAD_PATH entries
  # resolve into the sandbox and break the run. In any other context (normal
  # use, tests that intentionally chdir into a fixture project layout, etc.)
  # the caller's Dir.pwd remains the truth.
  def self.project_base_dir
    in_isolated_worker? ? PROJECT_ROOT : Dir.pwd
  end

  class Error < StandardError
    attr_reader :file

    def initialize(message = nil, file: nil)
      super(message)
      @file = file
    end
  end

  class ConfigError < Error; end
  class ParseError < Error; end
  class IsolationError < Error; end
end
