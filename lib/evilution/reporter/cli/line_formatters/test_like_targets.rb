# frozen_string_literal: true

require_relative "../line_formatters"

# A spec file passed as a file to mutate leaves the survivors it would have
# killed looking genuine. The warning printed while the run starts says so,
# but it is easily lost above the progress output; this line repeats it in
# the report, next to the survivors it puts in doubt.
class Evilution::Reporter::CLI::LineFormatters::TestLikeTargets
  def format(summary)
    return nil unless summary.test_like_targets?

    listing = summary.test_like_target_files.map { |path| "    #{path}" }.join("\n")
    "! Targets named like test files were mutated as code, not run as specs " \
      "(to run them as specs, add them to --spec):\n#{listing}"
  end
end
