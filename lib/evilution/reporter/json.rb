# frozen_string_literal: true

require "json"
require "time"
require_relative "suggestion"

require_relative "../reporter"
require_relative "../session/schema"
require_relative "../encoding_normalizer"

class Evilution::Reporter::JSON
  def initialize(suggest_tests: false, integration: :rspec, subjects: Subjects.new, baseline: Baseline.new, timings: Timings.new,
                 encoding_normalizer: Evilution::EncodingNormalizer.new)
    suggestion = Evilution::Reporter::Suggestion.new(suggest_tests: suggest_tests, integration: integration)
    @mutation_detail = MutationDetail.new(suggestion: suggestion, timings: timings)
    @subjects = subjects
    @baseline = baseline
    @timings = timings
    @encoding_normalizer = encoding_normalizer
  end

  def call(summary)
    ::JSON.generate(@encoding_normalizer.call(build_report(summary)))
  end

  private

  def build_report(summary)
    report = {
      schema_version: Evilution::Session::Schema::CURRENT_VERSION,
      version: Evilution::VERSION,
      timestamp: Time.now.iso8601,
      summary: build_summary(summary),
      coverage_gaps: build_coverage_gaps(summary),
      subjects: @subjects.call(summary),
      timings: @timings.call(summary),
      **result_categories(summary)
    }
    append_disabled_to_report(report, summary)
    report
  end

  def result_categories(summary)
    direct_categories(summary).merge(derived_categories(summary))
  end

  def direct_categories(summary)
    {
      survived: map_details(summary.survived_results),
      killed: map_details(summary.killed_results),
      neutral: map_details(summary.neutral_results),
      equivalent: map_details(summary.equivalent_results),
      unresolved: map_details(summary.unresolved_results),
      unparseable: map_details(summary.unparseable_results),
      uncovered: map_details(summary.uncovered_results)
    }
  end

  def derived_categories(summary)
    {
      timed_out: map_details(summary.results.select(&:timeout?)),
      errors: map_details(summary.results.select(&:error?))
    }
  end

  def map_details(results)
    results.map { |r| build_mutation_detail(r) }
  end

  def append_disabled_to_report(report, summary)
    return unless summary.disabled_mutations.any?

    report[:disabled] = summary.disabled_mutations.map { |m| build_disabled_detail(m) }
  end

  def build_summary(summary)
    data = build_core_summary(summary).merge(build_metrics_summary(summary))
    append_optional_summary_fields(data, summary)
    data
  end

  def build_core_summary(summary)
    {
      total: summary.total,
      killed: summary.killed,
      survived: summary.survived,
      timed_out: summary.timed_out,
      errors: summary.errors,
      neutral: summary.neutral,
      equivalent: summary.equivalent,
      unresolved: summary.unresolved,
      unparseable: summary.unparseable,
      uncovered: summary.uncovered
    }
  end

  def build_metrics_summary(summary)
    {
      score: summary.score.round(4),
      duration: summary.duration.round(4),
      killtime: summary.killtime.round(4),
      efficiency: summary.efficiency.round(4),
      mutations_per_second: summary.mutations_per_second.round(2)
    }
  end

  def append_optional_summary_fields(data, summary)
    append_diagnostic_summary_fields(data, summary)
    data[:truncated] = true if summary.truncated?
    data[:skipped] = summary.skipped if summary.skipped.positive?
    data[:skipped_sites] = summary.skipped_sites unless summary.skipped_sites.empty?
    peak = summary.peak_memory_mb
    data[:peak_memory_mb] = peak.round(1) if peak
  end

  # What the run had to say about itself rather than about the mutations: a
  # target that was never tested, work that had to be redone serially, a
  # target that looks like a test file, survivors a red baseline took out of
  # the score.
  def append_diagnostic_summary_fields(data, summary)
    data[:unresolved_target_files] = summary.unresolved_target_files if summary.unresolved_targets?
    data[:infra_retried] = summary.infra_retried if summary.infra_retried.positive?
    data[:uncovered_code] = summary.uncovered_code if summary.uncovered_code?
    data[:test_like_target_files] = summary.test_like_target_files if summary.test_like_targets?
    data.merge!(@baseline.call(summary))
  end

  def build_mutation_detail(result)
    @mutation_detail.call(result)
  end

  def build_coverage_gaps(summary)
    summary.coverage_gaps.map do |gap|
      {
        file: gap.file_path,
        subject: gap.subject_name,
        line: gap.line,
        operators: gap.operator_names,
        count: gap.count,
        mutations: gap.mutation_results.map { |r| build_mutation_detail(r) }
      }
    end
  end

  def build_disabled_detail(mutation)
    {
      operator: mutation.operator_name,
      file: mutation.file_path,
      line: mutation.line,
      diff: mutation.diff
    }
  end
end

require_relative "json/subjects"
require_relative "json/baseline"
require_relative "json/timings"
require_relative "json/mutation_detail"
