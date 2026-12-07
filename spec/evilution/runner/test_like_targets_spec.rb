# frozen_string_literal: true

require "stringio"

RSpec.describe Evilution::Runner::TestLikeTargets do
  subject(:check) { described_class.new(spec_files: spec_files, stream: stream) }

  let(:spec_files) { [] }
  let(:stream) { StringIO.new }

  describe "#call" do
    it "returns the targets named like an RSpec spec file" do
      expect(check.call(["lib/foo.rb", "spec/bar_spec.rb"])).to eq(["spec/bar_spec.rb"])
    end

    it "returns the targets named like a Minitest file ending in _test.rb" do
      expect(check.call(["test/bar_test.rb"])).to eq(["test/bar_test.rb"])
    end

    it "returns the targets named like a Minitest file starting with test_" do
      expect(check.call(["test/test_bar.rb"])).to eq(["test/test_bar.rb"])
    end

    # Only the file name counts: a helper under spec/support is often mutated
    # on purpose, and a lib file whose directory says "test" is still code.
    it "ignores a target whose directory, not its name, says spec or test" do
      expect(check.call(["spec/support/helpers.rb", "lib/test/runner.rb", "lib/latest_spec_version.rb"])).to eq([])
    end

    it "reports each file once, in sorted order" do
      files = ["spec/b_spec.rb", "spec/a_spec.rb", "spec/b_spec.rb"]

      expect(check.call(files)).to eq(["spec/a_spec.rb", "spec/b_spec.rb"])
    end

    it "warns once, naming every such target" do
      check.call(["spec/a_spec.rb", "lib/foo.rb", "test/test_b.rb"])

      expect(stream.string.lines.size).to eq(1)
      expect(stream.string).to include(
        "spec/a_spec.rb, test/test_b.rb look like test files but were given as files to mutate, " \
        "so evilution mutates them as code."
      )
    end

    it "says the target is mutated as code and suggests the comma-separated --spec" do
      check.call(["spec/bar_spec.rb"])

      expect(stream.string).to eq(
        "[evilution] spec/bar_spec.rb looks like a test file but was given as a file to mutate, so evilution " \
        "mutates it as code. To run several spec files, pass them to --spec comma-separated: " \
        "--spec spec/bar_spec.rb\n"
      )
    end

    context "when spec files were passed too" do
      let(:spec_files) { ["spec/foo_spec.rb"] }

      it "suggests the spec files passed followed by the test-looking targets" do
        check.call(["lib/foo.rb", "spec/bar_spec.rb"])

        expect(stream.string).to end_with("--spec spec/foo_spec.rb,spec/bar_spec.rb\n")
      end
    end

    context "when a test-looking target was also passed as a spec file" do
      let(:spec_files) { ["spec/foo_spec.rb", "spec/bar_spec.rb"] }

      it "suggests it once" do
        check.call(["spec/bar_spec.rb"])

        expect(stream.string).to end_with("--spec spec/foo_spec.rb,spec/bar_spec.rb\n")
      end
    end

    it "writes to stderr by default" do
      expect { described_class.new(spec_files: []).call(["spec/bar_spec.rb"]) }
        .to output(%r{spec/bar_spec\.rb looks like a test file}).to_stderr
    end

    it "prints nothing when no target looks like a test file" do
      expect(check.call(["lib/foo.rb", "app/models/test_result.rb.erb"])).to eq([])
      expect(stream.string).to eq("")
    end
  end
end
