# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

# The RSpec integration clears RSpec.world before every run. Called in process
# from this suite, it clears the list of groups the suite itself is running
# through, and RSpec then stops early with 0 failures and exit status 0. The
# runs here are separate processes, because a run cut short cannot report it.
RSpec.describe "Host example groups across in-process integration runs" do
  let(:spec_dir) { File.expand_path("../..", __dir__) }
  let(:dir) { Dir.mktmpdir("evilution_host_groups") }
  # Random ordering iterates over a new array, which clearing the world's own
  # does not touch, so only a run in defined order can be cut short. SPEC_OPTS
  # would override the order given here.
  let(:command) do
    [
      { "SPEC_OPTS" => nil },
      RbConfig.ruby, "-S", "rspec", "-I", spec_dir, "--require", "spec_helper", "--no-color",
      "--order", "defined", "--format", "progress", "a_first_spec.rb", "b_second_spec.rb"
    ]
  end
  let(:run) { Open3.capture2e(*command, chdir: dir) }

  before do
    File.write(File.join(dir, "a_first_spec.rb"), first_spec)
    File.write(File.join(dir, "b_second_spec.rb"), <<~RUBY)
      RSpec.describe("second") { it("fails") { expect(1).to eq(2) } }
    RUBY
  end

  after { FileUtils.rm_rf(dir) }

  context "when an example clears the RSpec world" do
    let(:first_spec) { 'RSpec.describe("first") { it("clears") { RSpec.clear_examples } }' }

    it "still runs the spec files after it" do
      output, status = run

      expect(output).to include("2 examples, 1 failure")
      expect(status.exitstatus).to eq(1)
    end
  end

  context "when an example replaces the list of groups" do
    let(:first_spec) do
      <<~RUBY
        HOST_GROUPS = RSpec.world.example_groups
        RSpec.describe("first") do
          it("replaces") { RSpec.world.instance_variable_set(:@example_groups, []) }
          it("sees the host's list again") do
            expect(RSpec.world.example_groups).to eq(HOST_GROUPS)
            expect(HOST_GROUPS.length).to eq(2)
          end
        end
      RUBY
    end

    it "gives the next example the host's groups back" do
      output, = run

      expect(output).to include("3 examples, 1 failure")
    end
  end
end
