# frozen_string_literal: true

require_relative "../runner"
require_relative "../ast/inheritance_scanner"
require_relative "../ast/uncovered_code"
require_relative "../diagnostic"
require_relative "../git/changed_files"
require_relative "../mutator/line_range_filter"
require_relative "test_like_targets"

class Evilution::Runner::SubjectPipeline
  autoload :Target, File.expand_path("subject_pipeline/target", __dir__)

  def initialize(config, parser:, registry: Evilution::Mutator::Registry.for_profile(config.profile))
    @config = config
    @parser = parser
    @registry = registry
    @target = Target.parse(config.target)
  end

  def call
    subjects = parse_subjects
    @subjects_by_file = subjects.group_by(&:file_path)
    subjects = filter_by_descendants(subjects) if target.descendants?
    subjects = filter_by_target(subjects) if target.method?
    subjects = filter_by_line_ranges(subjects) if config.line_ranges?
    subjects
  end

  def target_files
    @target_files ||= resolve_target_files
  end

  # Warns about the target files named like test files and remembers them.
  # Only the names count, so it runs before #call: a spec file passed by
  # mistake is reported even when #call then finds no subject to mutate.
  def report_test_like_targets
    @test_like_target_files = Evilution::Runner::TestLikeTargets.new.call(target_files)
  end

  # Target files named like test files; empty until #report_test_like_targets
  # has run.
  def test_like_target_files
    @test_like_target_files || []
  end

  # Every subject #call parsed, before the target and line ranges filtered
  # them; empty before #call and once #report_uncovered_code is done with
  # them.
  def parsed_subjects
    (@subjects_by_file || {}).values.flatten
  end

  # Warns about the targeted lines that hold code outside every subject and
  # that no mutation reached either. mutated_lines: the lines mutations were
  # generated for, per file -- known only once #call's subjects are planned.
  #
  # A line range is checked as given; a whole file only when it has no
  # subjects at all -- every class with an `include` or a DSL call would
  # otherwise warn.
  def report_uncovered_code(mutated_lines = {})
    by_file = @subjects_by_file || {}
    @subjects_by_file = nil
    @uncovered_code = target_files.filter_map do |file|
      uncovered_entry(file, by_file.fetch(file, []), mutated_lines.fetch(file, []))
    end
    @uncovered_code.each { |entry| warn_uncovered(entry) }
  end

  # Those lines, as `{ file:, lines: ["2-4", "9"] }` per file, once
  # #report_uncovered_code has run.
  def uncovered_code
    @uncovered_code || []
  end

  private

  attr_reader :config, :parser, :registry, :target

  # The parser finds every subject there is; those of a kind no operator of
  # this run mutates are left out, so that they neither count as covering
  # their lines nor show up with nothing generated for them.
  def parse_subjects
    target_files.flat_map { |file| parser.call(file) }.select { |subject| registry.accepts?(subject) }
  end

  def uncovered_entry(file, file_subjects, mutated_lines)
    range = config.line_ranges[file]
    return unless range || file_subjects.empty?

    lines = Evilution::AST::UncoveredCode.call(file, file_subjects, lines: range, mutated_lines: mutated_lines)
    { file: file, lines: lines.map { |run| line_label(run) } } unless lines.empty?
  end

  # Spelled the way a range is passed on the command line: `2-4`, or `9`.
  def line_label(run)
    run.size == 1 ? run.first.to_s : "#{run.first}-#{run.last}"
  end

  def warn_uncovered(entry)
    Evilution::Diagnostic.warn(
      "[evilution] #{entry[:file]}:#{entry[:lines].join(", ")} holds code outside every subject; " \
      "no mutations target those lines. Of the DSL calls in a class body, only scopes, aasm machines, and " \
      "callback or validation declarations with options or an inline block or lambda are mutated."
    )
  end

  def resolve_source_glob
    pattern = target.value
    files = Dir.glob(pattern)
    raise Evilution::Error, "no files found matching '#{pattern}'" if files.empty?

    files.sort
  end

  def filter_by_descendants(subjects)
    inheritance = Evilution::AST::InheritanceScanner.call(target_files)
    class_names = resolve_descendant_set(target.value, inheritance)
    raise Evilution::Error, "no classes found matching '#{target}'" if class_names.empty?

    subjects.select { |s| class_names.include?(s.name.split(/[#.]/).first) }
  end

  def resolve_descendant_set(base_name, inheritance)
    descendants = Set.new
    known = inheritance.key?(base_name) || inheritance.value?(base_name)
    return descendants unless known

    descendants.add(base_name)
    changed = true
    while changed
      changed = false
      inheritance.each do |child, parent|
        next unless descendants.include?(parent)
        next if descendants.include?(child)

        descendants.add(child)
        changed = true
      end
    end
    descendants
  end

  def filter_by_target(subjects)
    matched = subjects.select { |subject| target.selects?(subject) }
    raise Evilution::Error, build_no_match_error if matched.empty?

    matched
  end

  # With --since the target files are the changed ones, and none having
  # changed means there is nothing to mutate, not that the git-changed files
  # stand in.
  def resolve_target_files
    return resolve_source_glob if target.source_glob?
    return config.target_files unless config.target_files.empty? && !config.since?

    @used_git_fallback = true
    Evilution::Git::ChangedFiles.new.call
  end

  def build_no_match_error
    base = "no subject matched '#{target}'"
    return "#{base} in the files changed since #{config.since}" if config.since?
    return base unless @used_git_fallback

    "#{base}; scanned git-changed files only. Pass file paths or " \
      "--target source:<glob> to scan the full codebase."
  end

  def filter_by_line_ranges(subjects)
    filter = Evilution::Mutator::LineRangeFilter.new(config.line_ranges)
    subjects.select do |subject|
      subject_start = subject.line_number
      filter.cover?(subject.file_path, subject_start..(subject_start + subject.source.count("\n")))
    end
  end
end
