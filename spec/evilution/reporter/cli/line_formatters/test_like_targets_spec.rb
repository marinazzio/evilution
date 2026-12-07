# frozen_string_literal: true

RSpec.describe Evilution::Reporter::CLI::LineFormatters::TestLikeTargets do
  subject(:formatter) { described_class.new }

  def summary_with(files)
    instance_double(
      Evilution::Result::Summary,
      test_like_target_files: files.freeze,
      test_like_targets?: !files.empty?
    )
  end

  describe "#format" do
    it "returns nil when no target looks like a test file" do
      expect(formatter.format(summary_with([]))).to be_nil
    end

    it "names each test-looking target and the --spec form to run it with" do
      files = ["spec/a_spec.rb", "test/test_b.rb"]

      expect(formatter.format(summary_with(files))).to eq(
        "! Targets named like test files were mutated as code, not run as specs " \
        "(to run them as specs, add them to --spec):\n    " \
        "spec/a_spec.rb\n    " \
        "test/test_b.rb"
      )
    end
  end
end
