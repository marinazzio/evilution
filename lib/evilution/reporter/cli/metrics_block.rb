# frozen_string_literal: true

require_relative "../cli"
require_relative "line_formatters/mutations"
require_relative "line_formatters/skipped_sites"
require_relative "line_formatters/score"
require_relative "line_formatters/baseline_neutralized_notice"
require_relative "line_formatters/error_rate_warning"
require_relative "line_formatters/unresolved_rate_warning"
require_relative "line_formatters/unresolved_targets"
require_relative "line_formatters/uncovered_code"
require_relative "line_formatters/test_like_targets"
require_relative "line_formatters/infra_retry_notice"
require_relative "line_formatters/duration"
require_relative "line_formatters/efficiency"
require_relative "line_formatters/peak_memory"

class Evilution::Reporter::CLI::MetricsBlock
  DEFAULT_LINES = [
    Evilution::Reporter::CLI::LineFormatters::Mutations.new,
    Evilution::Reporter::CLI::LineFormatters::SkippedSites.new,
    Evilution::Reporter::CLI::LineFormatters::Score.new,
    Evilution::Reporter::CLI::LineFormatters::BaselineNeutralizedNotice.new,
    Evilution::Reporter::CLI::LineFormatters::ErrorRateWarning.new,
    Evilution::Reporter::CLI::LineFormatters::UnresolvedRateWarning.new,
    Evilution::Reporter::CLI::LineFormatters::UnresolvedTargets.new,
    Evilution::Reporter::CLI::LineFormatters::UncoveredCode.new,
    Evilution::Reporter::CLI::LineFormatters::TestLikeTargets.new,
    Evilution::Reporter::CLI::LineFormatters::InfraRetryNotice.new,
    Evilution::Reporter::CLI::LineFormatters::Duration.new,
    Evilution::Reporter::CLI::LineFormatters::Efficiency.new,
    Evilution::Reporter::CLI::LineFormatters::PeakMemory.new
  ].freeze

  def initialize(lines: DEFAULT_LINES)
    @lines = lines
  end

  def call(summary)
    @lines.filter_map { |line| line.format(summary) }
  end
end
