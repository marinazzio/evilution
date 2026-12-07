# frozen_string_literal: true

require "stringio"

RSpec.describe Evilution::Runner::TestLikeTargets do
  subject(:check) { described_class.new(stream: stream) }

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

    it "returns a test_-prefixed target nested below a test directory" do
      expect(check.call(["test/unit/test_bar.rb"])).to eq(["test/unit/test_bar.rb"])
    end

    # A test_ prefix is the Minitest convention only inside a test directory;
    # elsewhere it is an ordinary name for code, such as a TestResult model.
    it "ignores a test_-prefixed target outside a test directory" do
      files = ["app/models/test_result.rb", "lib/evilution/integration/test_unit.rb", "test_helper.rb"]

      expect(check.call(files)).to eq([])
    end

    # test_helper.rb is the Minitest counterpart of spec_helper.rb: a helper
    # that sets up the suite, not a test, so suggesting --spec for it is wrong.
    it "ignores test_helper.rb inside a test directory" do
      expect(check.call(["test/test_helper.rb", "test/unit/test_helper.rb"])).to eq([])
    end

    # MCP clients pass absolute paths; a "test" directory above the project
    # root says nothing about the file.
    it "ignores a test directory above the project root in an absolute path" do
      check = described_class.new(stream: stream, root: "/home/me/test/shop")

      expect(check.call(["/home/me/test/shop/app/models/test_result.rb"])).to eq([])
    end

    it "flags a test_-prefixed target under the project's test directory given as an absolute path" do
      check = described_class.new(stream: stream, root: "/home/me/test/shop")

      expect(check.call(["/home/me/test/shop/test/test_bar.rb"])).to eq(["/home/me/test/shop/test/test_bar.rb"])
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

    # A repeated --spec adds to the list, so naming only the test-looking
    # targets is enough; repeating every spec already passed (all of a
    # --spec-dir, say) would bury the one file that matters.
    it "says the target is mutated as code and suggests adding only it to --spec" do
      check.call(["spec/bar_spec.rb"])

      expect(stream.string).to eq(
        "[evilution] spec/bar_spec.rb looks like a test file but was given as a file to mutate, so evilution " \
        "mutates it as code. To run it as a spec instead, add --spec spec/bar_spec.rb " \
        "(MCP: add it to the spec array).\n"
      )
    end

    it "suggests every test-looking target comma-separated in a single --spec" do
      check.call(["spec/a_spec.rb", "lib/foo.rb", "test/test_b.rb"])

      expect(stream.string).to end_with(
        "To run them as specs instead, add --spec spec/a_spec.rb,test/test_b.rb (MCP: add them to the spec array).\n"
      )
    end

    it "writes to stderr by default" do
      expect { described_class.new.call(["spec/bar_spec.rb"]) }
        .to output(%r{spec/bar_spec\.rb looks like a test file}).to_stderr
    end

    it "prints nothing when no target looks like a test file" do
      expect(check.call(["lib/foo.rb", "app/models/test_result.rb"])).to eq([])
      expect(stream.string).to eq("")
    end
  end
end
