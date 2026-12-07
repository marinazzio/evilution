# frozen_string_literal: true

require "tmpdir"
require "evilution/runner"
require_relative "../support/streaming_pool"

RSpec.describe Evilution::Runner do
  # What the planner hands the registry with each subject.
  let(:planning_options) { { filter: anything, operator_options: anything, file_sources: anything } }

  let(:config) do
    Evilution::Config.new(
      target_files: ["lib/example.rb"],
      format: :json,
      timeout: 5,
      quiet: true,
      baseline: false,
      isolation: :fork,
      skip_config_file: true
    )
  end

  let(:subject_obj) { double("Subject", name: "Example#foo", file_path: "lib/example.rb", line_number: 3, release_node!: nil) }

  let(:mutation) do
    double(
      "Mutation",
      subject: subject_obj,
      operator_name: "comparison_replacement",
      original_source: "a >= b",
      mutated_source: "a > b",
      file_path: "lib/example.rb",
      line: 3,
      changed_lines: 3..3,
      column: 4,
      diff: "- a >= b\n+ a > b",
      strip_sources!: nil,
      unparseable?: false,
      unified_diff: nil
    )
  end

  let(:mutation_result) do
    Evilution::Result::MutationResult.new(
      mutation: mutation,
      status: :killed,
      duration: 0.1
    )
  end

  subject(:runner) { described_class.new(config: config) }

  # The proof-of-life canary runs inside Runner#call. Specs here stub the
  # isolation pipeline with canned results, which would trip the canary; stub
  # it to a no-op so each example tests its own concern. The "proof-of-life
  # canary" describe re-stubs Canary per example to test the canary itself.
  before do
    allow(Evilution::Runner::Canary).to receive(:new).and_return(
      instance_double(Evilution::Runner::Canary, call: nil)
    )
  end

  describe "#call" do
    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "returns a Summary" do
      result = runner.call

      expect(result).to be_a(Evilution::Result::Summary)
    end

    it "times every phase of the run, in the order they ran" do
      phases = runner.call.timings.phases

      expect(phases.keys).to eq(%i[subject_discovery preload canary baseline planning execution finalize])
      expect(phases.values).to all(be >= 0)
    end

    # EV-p4sm / GH #1603: a file evilution was pointed at that resolves to no
    # spec is carried into the summary, which fails the run on its own.
    context "when a target file resolves to no spec" do
      before do
        spec_resolver = instance_double(Evilution::SpecResolver)
        allow(Evilution::SpecResolver).to receive(:new).and_return(spec_resolver)
        allow(spec_resolver).to receive(:resolve_specs).with("lib/example.rb", any_args).and_return(nil)
        allow(spec_resolver).to receive(:call).with("lib/example.rb", any_args).and_return(nil)
      end

      it "names the file in the summary" do
        expect(runner.call.unresolved_target_files).to eq(["lib/example.rb"])
      end

      it "counts the files it audited" do
        expect(runner.call.target_file_count).to eq(1)
      end

      it "fails the run despite every mutation being killed" do
        result = runner.call

        expect([result.score, result.success?(min_score: 0.0)]).to eq([1.0, false])
      end
    end

    # A spec file passed after `--spec a_spec.rb` with a space instead of a
    # comma becomes a file to mutate; the run says so rather than quietly
    # testing against fewer specs than meant.
    context "when a target file looks like a test file" do
      around do |example|
        Dir.mktmpdir do |dir|
          @spec_target = File.join(dir, "example_spec.rb")
          File.write(@spec_target, "")
          example.run
        end
      end

      let(:config) do
        Evilution::Config.new(
          target_files: ["lib/example.rb", @spec_target], spec_files: ["spec/example_spec.rb"],
          format: :json, timeout: 5, quiet: true, baseline: false, isolation: :fork, skip_config_file: true
        )
      end

      before { allow(Evilution::AST::Parser.new).to receive(:call).with(@spec_target).and_return([]) }

      it "names the file in the summary" do
        expect(runner.call.test_like_target_files).to eq([@spec_target])
      end

      it "warns on stderr with the comma-separated --spec to use instead" do
        expect { runner.call }.to output(
          %r{#{Regexp.escape(@spec_target)} looks like a test file.*--spec spec/example_spec\.rb,#{Regexp.escape(@spec_target)}}
        ).to_stderr
      end
    end

    it "reports no test-looking target files when every target is code" do
      result = runner.call

      expect([result.test_like_target_files, result.total]).to eq([[], 1])
    end

    context "when every target file resolves to a spec" do
      before do
        spec_resolver = instance_double(Evilution::SpecResolver)
        allow(Evilution::SpecResolver).to receive(:new).and_return(spec_resolver)
        allow(spec_resolver).to receive(:resolve_specs)
          .with("lib/example.rb", any_args).and_return(["spec/example_spec.rb"])
        allow(spec_resolver).to receive(:call).with("lib/example.rb", any_args).and_return("spec/example_spec.rb")
      end

      it "reports no unresolved target files" do
        expect(runner.call.unresolved_target_files).to be_empty
      end
    end

    it "includes all mutation results" do
      result = runner.call

      expect(result.total).to eq(1)
      expect(result.killed).to eq(1)
    end

    it "records total duration" do
      result = runner.call

      expect(result.duration).to be > 0
    end

    it "parses target files from config" do
      parser = Evilution::AST::Parser.new
      expect(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      runner.call
    end

    it "generates mutations for each subject" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      runner.call
    end

    it "runs each mutation through the isolator" do
      isolator = Evilution::Isolation::Fork.new
      expect(isolator).to receive(:call).with(
        mutation: mutation,
        test_command: anything,
        timeout: 5
      ).and_return(mutation_result)

      runner.call
    end

    it "strips source strings from mutations after execution" do
      expect(mutation).to receive(:strip_sources!)

      runner.call
    end

    it "releases AST nodes from subjects after mutation generation" do
      expect(subject_obj).to receive(:release_node!)

      runner.call
    end

    context "with multiple mutations" do
      let(:mutation2) do
        double(
          "Mutation",
          subject: subject_obj,
          operator_name: "nil_replacement",
          original_source: "x",
          mutated_source: "nil",
          file_path: "lib/example.rb",
          line: 5,
          changed_lines: 5..5,
          column: 0,
          diff: "- x\n+ nil",
          strip_sources!: nil,
          unparseable?: false,
          unified_diff: nil
        )
      end

      let(:mutation_result2) do
        Evilution::Result::MutationResult.new(
          mutation: mutation2,
          status: :survived,
          duration: 0.2
        )
      end

      before do
        registry = Evilution::Mutator::Registry.default
        allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation, mutation2])

        isolator = Evilution::Isolation::Fork.new
        allow(isolator).to receive(:call).and_return(mutation_result, mutation_result2)
      end

      it "runs isolator for each mutation" do
        isolator = Evilution::Isolation::Fork.new
        expect(isolator).to receive(:call).twice.and_return(mutation_result, mutation_result2)

        runner.call
      end

      it "returns results for all mutations" do
        result = runner.call

        expect(result.total).to eq(2)
        expect(result.killed).to eq(1)
        expect(result.survived).to eq(1)
      end
    end
  end

  describe "#call with line-range filtering" do
    # The parser is stubbed over files that do not exist on disk.
    before { allow(Evilution::AST::UncoveredCode).to receive(:call).and_return([]) }

    let(:subject_in_range) do
      double("Subject",
             name: "Example#foo",
             file_path: "lib/example.rb",
             line_number: 20,
             source: "def foo\n  x + 1\nend",
             release_node!: nil)
    end

    let(:subject_outside_range) do
      double("Subject",
             name: "Example#bar",
             file_path: "lib/example.rb",
             line_number: 50,
             source: "def bar\n  y\nend",
             release_node!: nil)
    end

    let(:subject_other_file) do
      double("Subject",
             name: "Other#baz",
             file_path: "lib/other.rb",
             line_number: 1,
             source: "def baz\n  z\nend",
             release_node!: nil)
    end

    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb", "lib/other.rb"],
        line_ranges: { "lib/example.rb" => 15..30 },
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_in_range, subject_outside_range])
      allow(parser).to receive(:call).with("lib/other.rb").and_return([subject_other_file])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "includes subjects overlapping with the line range" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(subject_in_range, **planning_options).and_return([mutation])

      runner.call
    end

    it "excludes subjects outside the line range" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).not_to receive(:mutations_for).with(subject_outside_range, **planning_options)

      runner.call
    end

    it "includes all subjects from files without a line range constraint" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(subject_other_file, **planning_options).and_return([mutation])

      runner.call
    end
  end

  describe "#call with target filtering" do
    let(:matching_subject) do
      double("Subject",
             name: "Example#foo",
             file_path: "lib/example.rb",
             line_number: 3,
             release_node!: nil)
    end

    let(:non_matching_subject) do
      double("Subject",
             name: "Example#bar",
             file_path: "lib/example.rb",
             line_number: 10,
             release_node!: nil)
    end

    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example#foo",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([matching_subject, non_matching_subject])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "includes subjects matching the target" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(matching_subject, **planning_options).and_return([mutation])

      runner.call
    end

    it "excludes subjects not matching the target" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).not_to receive(:mutations_for).with(non_matching_subject, **planning_options)

      runner.call
    end

    it "raises an error when no subjects match the target" do
      no_match_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example#nonexistent",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      no_match_runner = described_class.new(config: no_match_config)

      expect { no_match_runner.call }.to raise_error(Evilution::Error, /no subject matched 'Example#nonexistent'/)
    end
  end

  describe "#call with class-level target filtering" do
    let(:foo_subject) do
      double("Subject",
             name: "Example#foo",
             file_path: "lib/example.rb",
             line_number: 3,
             release_node!: nil)
    end

    let(:bar_subject) do
      double("Subject",
             name: "Example#bar",
             file_path: "lib/example.rb",
             line_number: 10,
             release_node!: nil)
    end

    let(:other_subject) do
      double("Subject",
             name: "Other#baz",
             file_path: "lib/example.rb",
             line_number: 20,
             release_node!: nil)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([foo_subject, bar_subject, other_subject])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "includes all methods in the targeted class" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(foo_subject, **planning_options).and_return([mutation])
      expect(registry).to receive(:mutations_for).with(bar_subject, **planning_options).and_return([mutation])
      expect(registry).not_to receive(:mutations_for).with(other_subject, **planning_options)

      runner.call
    end

    it "matches namespaced classes" do
      namespaced_subject = double("Subject",
                                  name: "Foo::Bar#method1",
                                  file_path: "lib/example.rb",
                                  line_number: 5,
                                  release_node!: nil)

      parser = Evilution::AST::Parser.new
      allow(parser).to receive(:call).with("lib/example.rb").and_return([namespaced_subject, other_subject])

      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Foo::Bar",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(namespaced_subject, **planning_options).and_return([mutation])
      expect(registry).not_to receive(:mutations_for).with(other_subject, **planning_options)

      runner.call
    end

    it "raises an error when no subjects match the class target" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Nonexistent",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      expect { runner.call }.to raise_error(Evilution::Error, /no subject matched 'Nonexistent'/)
    end
  end

  describe "#call with descendants target" do
    let(:base_subject) do
      double("Subject", name: "Base#run", file_path: "lib/base.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:child_subject) do
      double("Subject", name: "Child#run", file_path: "lib/child.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:unrelated_subject) do
      double("Subject", name: "Other#work", file_path: "lib/other.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/base.rb", "lib/child.rb", "lib/other.rb"],
        target: "descendants:Base",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/base.rb").and_return([base_subject])
      allow(parser).to receive(:call).with("lib/child.rb").and_return([child_subject])
      allow(parser).to receive(:call).with("lib/other.rb").and_return([unrelated_subject])

      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with("lib/base.rb").and_return("class Base\n  def run; end\nend\n")
      allow(File).to receive(:read).with("lib/child.rb").and_return("class Child < Base\n  def run; end\nend\n")
      allow(File).to receive(:read).with("lib/other.rb").and_return("class Other\n  def work; end\nend\n")
      allow(File).to receive(:read).with("lib/example.rb").and_return("class Example\n  def foo; end\nend\n")

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "includes subjects from the base class and its descendants" do
      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(base_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(child_subject, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(unrelated_subject, **planning_options)

      runner.call
    end

    it "includes class methods of descendant classes" do
      class_method_subject = double("Subject", name: "Base.create",
                                               file_path: "lib/base.rb",
                                               line_number: 5, release_node!: nil)
      parser = Evilution::AST::Parser.new
      allow(parser).to receive(:call).with("lib/base.rb").and_return([base_subject, class_method_subject])

      registry = Evilution::Mutator::Registry.default
      expect(registry).to receive(:mutations_for).with(base_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(class_method_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(child_subject, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(unrelated_subject, **planning_options)

      runner.call
    end

    it "raises an error when no classes match the descendant target" do
      no_match_config = Evilution::Config.new(
        target_files: ["lib/other.rb"],
        target: "descendants:Nonexistent",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      no_match_runner = described_class.new(config: no_match_config)

      expect { no_match_runner.call }.to raise_error(
        Evilution::Error, /no classes found matching 'descendants:Nonexistent'/
      )
    end
  end

  describe "#call with source glob target" do
    before do
      allow(Dir).to receive(:glob).with("lib/models/**/*.rb").and_return(
        ["lib/models/user.rb", "lib/models/account.rb"]
      )

      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      user_subject = double("Subject", name: "User#save",
                                       file_path: "lib/models/user.rb", line_number: 3, release_node!: nil)
      account_subject = double("Subject", name: "Account#balance",
                                          file_path: "lib/models/account.rb", line_number: 5, release_node!: nil)
      allow(parser).to receive(:call).with("lib/models/user.rb").and_return([user_subject])
      allow(parser).to receive(:call).with("lib/models/account.rb").and_return([account_subject])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "resolves source: prefix as a file glob" do
      config = Evilution::Config.new(
        target: "source:lib/models/**/*.rb",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      parser = Evilution::AST::Parser.new
      expect(parser).to receive(:call).with("lib/models/user.rb")
      expect(parser).to receive(:call).with("lib/models/account.rb")

      runner.call
    end

    it "raises an error when source glob matches no files" do
      allow(Dir).to receive(:glob).with("lib/nonexistent/**/*.rb").and_return([])

      config = Evilution::Config.new(
        target: "source:lib/nonexistent/**/*.rb",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      expect { runner.call }.to raise_error(Evilution::Error, %r{no files found matching 'lib/nonexistent/\*\*/\*\.rb'})
    end

    it "ignores target_files when source glob is used" do
      config = Evilution::Config.new(
        target_files: ["lib/other.rb"],
        target: "source:lib/models/**/*.rb",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      parser = Evilution::AST::Parser.new
      expect(parser).not_to receive(:call).with("lib/other.rb")
      expect(parser).to receive(:call).with("lib/models/user.rb")
      expect(parser).to receive(:call).with("lib/models/account.rb")

      runner.call
    end
  end

  describe "#call with multiple positional target_files" do
    let(:user_subject) do
      double("Subject", name: "User#save", file_path: "lib/models/user.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:account_subject) do
      double("Subject", name: "Account#balance", file_path: "lib/models/account.rb",
                        line_number: 5, release_node!: nil)
    end

    def build_mutation_for(subject_obj)
      double(
        "Mutation",
        subject: subject_obj,
        operator_name: "comparison_replacement",
        original_source: "a >= b",
        mutated_source: "a > b",
        file_path: subject_obj.file_path,
        line: subject_obj.line_number,
        changed_lines: subject_obj.line_number..subject_obj.line_number,
        column: 4,
        diff: "- a >= b\n+ a > b",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    def build_result_for(mutation_obj)
      Evilution::Result::MutationResult.new(mutation: mutation_obj, status: :killed, duration: 0.1)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/models/user.rb").and_return([user_subject])
      allow(parser).to receive(:call).with("lib/models/account.rb").and_return([account_subject])

      user_mutation = build_mutation_for(user_subject)
      account_mutation = build_mutation_for(account_subject)
      @mutations_by_file = {
        "lib/models/user.rb" => user_mutation,
        "lib/models/account.rb" => account_mutation
      }

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:for_profile).and_return(registry)
      allow(registry).to receive(:mutations_for) do |subject_arg|
        [@mutations_by_file.fetch(subject_arg.file_path)]
      end

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call) { |mutation:, **| build_result_for(mutation) }
    end

    it "parses every positional file path in a single Runner invocation" do
      config = Evilution::Config.new(
        target_files: ["lib/models/user.rb", "lib/models/account.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      parser = Evilution::AST::Parser.new
      expect(parser).to receive(:call).with("lib/models/user.rb").and_return([user_subject])
      expect(parser).to receive(:call).with("lib/models/account.rb").and_return([account_subject])

      summary = runner.call
      expect(summary.results.length).to eq(2)
    end

    it "aggregates per-file mutation paths into one summary" do
      config = Evilution::Config.new(
        target_files: ["lib/models/user.rb", "lib/models/account.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )

      summary = described_class.new(config: config).call

      file_paths = summary.results.map { |r| r.mutation.file_path }
      expect(file_paths).to contain_exactly("lib/models/user.rb", "lib/models/account.rb")
      expect(summary.total).to eq(2)
      expect(summary.killed).to eq(2)
    end
  end

  describe "#call with namespace wildcard target" do
    # The parser is stubbed over files that do not exist on disk.
    before { allow(Evilution::AST::UncoveredCode).to receive(:call).and_return([]) }

    let(:bar_subject) do
      double("Subject", name: "Foo::Bar#run", file_path: "lib/foo/bar.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:bar_baz_subject) do
      double("Subject", name: "Foo::BarBaz#execute", file_path: "lib/foo/bar_baz.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:bar_nested_subject) do
      double("Subject", name: "Foo::Bar::Qux#call", file_path: "lib/foo/bar/qux.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:bar_class_method) do
      double("Subject", name: "Foo::Bar.create", file_path: "lib/foo/bar.rb",
                        line_number: 10, release_node!: nil)
    end

    let(:unrelated_subject) do
      double("Subject", name: "Other#work", file_path: "lib/other.rb",
                        line_number: 3, release_node!: nil)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return(
        [bar_subject, bar_baz_subject, bar_nested_subject, bar_class_method, unrelated_subject]
      )

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "matches all classes under the namespace prefix" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Foo::Bar*",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(bar_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(bar_baz_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(bar_nested_subject, **planning_options)
      expect(registry).to receive(:mutations_for).with(bar_class_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(unrelated_subject, **planning_options)

      runner.call
    end

    it "raises an error when no subjects match the wildcard" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Nonexistent::*",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)

      expect { runner.call }.to raise_error(Evilution::Error, /no subject matched/)
    end
  end

  describe "#call with method-type selector Foo#" do
    let(:instance_method) do
      double("Subject", name: "Example#foo", file_path: "lib/example.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:class_method) do
      double("Subject", name: "Example.bar", file_path: "lib/example.rb",
                        line_number: 10, release_node!: nil)
    end

    let(:other_subject) do
      double("Subject", name: "Other#baz", file_path: "lib/example.rb",
                        line_number: 20, release_node!: nil)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return(
        [instance_method, class_method, other_subject]
      )

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "selects only instance methods of the class" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example#",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(instance_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(class_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(other_subject, **planning_options)

      runner.call
    end
  end

  describe "#call with method-type selector Foo." do
    let(:instance_method) do
      double("Subject", name: "Example#foo", file_path: "lib/example.rb",
                        line_number: 3, release_node!: nil)
    end

    let(:class_method) do
      double("Subject", name: "Example.bar", file_path: "lib/example.rb",
                        line_number: 10, release_node!: nil)
    end

    let(:other_class_method) do
      double("Subject", name: "Other.qux", file_path: "lib/example.rb",
                        line_number: 20, release_node!: nil)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return(
        [instance_method, class_method, other_class_method]
      )

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "selects only class methods of the class" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example.",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(class_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(instance_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(other_class_method, **planning_options)

      runner.call
    end

    it "matches exact class method with Foo.bar" do
      config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        target: "Example.bar",
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      runner = described_class.new(config: config)
      registry = Evilution::Mutator::Registry.default

      expect(registry).to receive(:mutations_for).with(class_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(instance_method, **planning_options)
      expect(registry).not_to receive(:mutations_for).with(other_class_method, **planning_options)

      runner.call
    end
  end

  describe "#call with spec_files" do
    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        spec_files: ["spec/example_spec.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "passes spec_files to the RSpec integration" do
      expect(Evilution::Integration::RSpec).to receive(:new)
        .with(test_files: ["spec/example_spec.rb"], hooks: nil, fallback_to_full_suite: anything,
              related_specs_heuristic: anything, spec_selector: anything, example_filter: anything,
              known_failures: anything, stop_on_kill: true, killer_first: false,
              example_durations: anything)
        .and_call_original

      runner.call
    end

    it "passes nil test_files when spec_files is empty" do
      empty_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      empty_runner = described_class.new(config: empty_config)

      expect(Evilution::Integration::RSpec).to receive(:new)
        .with(test_files: nil, hooks: nil, fallback_to_full_suite: anything,
              related_specs_heuristic: anything, spec_selector: anything, example_filter: anything,
              known_failures: anything, stop_on_kill: true, killer_first: false,
              example_durations: anything)
        .and_call_original

      empty_runner.call
    end
  end

  describe "#call with minitest integration" do
    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        integration: :minitest,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "dispatches to Integration::Minitest" do
      expect(Evilution::Integration::Minitest).to receive(:new)
        .with(test_files: nil, hooks: nil, fallback_to_full_suite: anything, spec_selector: anything,
              known_failures: [], stop_on_kill: true).and_call_original

      runner.call
    end

    it "passes spec_files to Integration::Minitest" do
      minitest_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        spec_files: ["test/example_test.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        integration: :minitest,
        skip_config_file: true
      )
      minitest_runner = described_class.new(config: minitest_config)

      expect(Evilution::Integration::Minitest).to receive(:new)
        .with(test_files: ["test/example_test.rb"], hooks: nil, fallback_to_full_suite: anything,
              spec_selector: anything, known_failures: [], stop_on_kill: true).and_call_original

      minitest_runner.call
    end
  end

  describe "#call with baseline and integration" do
    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: true,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "passes integration baseline_runner to Baseline" do
      expect(Evilution::Baseline).to receive(:new).with(
        hash_including(runner: an_instance_of(Evilution::Integration::RSpec::BaselineRunner))
      ).and_call_original

      runner.call
    end

    it "passes minitest baseline options for minitest integration" do
      minitest_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: true,
        isolation: :fork,
        integration: :minitest,
        skip_config_file: true
      )
      minitest_runner = described_class.new(config: minitest_config)

      expect(Evilution::Baseline).to receive(:new).with(
        hash_including(
          runner: an_instance_of(Proc),
          fallback_dir: "test"
        )
      ).and_call_original

      minitest_runner.call
    end
  end

  describe "#call with fail_fast" do
    let(:survived_result) do
      Evilution::Result::MutationResult.new(
        mutation: mutation,
        status: :survived,
        duration: 0.1
      )
    end

    let(:mutation2) do
      double(
        "Mutation",
        subject: subject_obj,
        operator_name: "nil_replacement",
        original_source: "x",
        mutated_source: "nil",
        file_path: "lib/example.rb",
        line: 5,
        changed_lines: 5..5,
        column: 0,
        diff: "- x\n+ nil",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:mutation3) do
      double(
        "Mutation",
        subject: subject_obj,
        operator_name: "boolean_literal_replacement",
        original_source: "true",
        mutated_source: "false",
        file_path: "lib/example.rb",
        line: 7,
        changed_lines: 7..7,
        column: 0,
        diff: "- true\n+ false",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        fail_fast: 1,
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation, mutation2, mutation3])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(survived_result)
    end

    it "stops after reaching the survivor threshold" do
      isolator = Evilution::Isolation::Fork.new
      expect(isolator).to receive(:call).once.and_return(survived_result)

      result = runner.call

      expect(result.total).to eq(1)
    end

    it "marks the summary as truncated" do
      result = runner.call

      expect(result).to be_truncated
    end

    it "marks as truncated even when threshold reached on last mutation" do
      one_mutation_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        fail_fast: 1,
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      one_mutation_runner = described_class.new(config: one_mutation_config)

      registry = Evilution::Mutator::Registry.default
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived_result)

      result = one_mutation_runner.call

      expect(result.total).to eq(1)
      expect(result).to be_truncated
    end

    it "does not truncate when survivors are below threshold" do
      fail_fast_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        fail_fast: 5,
        baseline: false,
        format: :json,
        timeout: 5,
        quiet: true,
        isolation: :fork,
        skip_config_file: true
      )
      fail_fast_runner = described_class.new(config: fail_fast_config)

      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived_result)

      result = fail_fast_runner.call

      expect(result.total).to eq(3)
      expect(result).not_to be_truncated
    end
  end

  describe "#call with no mutations" do
    # The parser is stubbed over files that do not exist on disk.
    before { allow(Evilution::AST::UncoveredCode).to receive(:call).and_return([]) }

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).and_return([])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
    end

    it "returns an empty summary" do
      result = runner.call

      expect(result.total).to eq(0)
      expect(result.score).to eq(0.0)
    end
  end

  describe "#call with unknown integration" do
    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        integration: :minitest,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      stub_const("Evilution::Runner::INTEGRATIONS", {})
    end

    it "raises an error" do
      expect { runner.call }.to raise_error(Evilution::Error, /unknown integration/)
    end
  end

  describe "#call with auto-detected files" do
    let(:config) do
      Evilution::Config.new(
        target_files: [],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      changed_files = instance_double(Evilution::Git::ChangedFiles)
      allow(Evilution::Git::ChangedFiles).to receive(:new).and_return(changed_files)
      allow(changed_files).to receive(:call).and_return(["lib/example.rb"])

      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "uses git changed files when no target_files provided" do
      result = runner.call

      expect(result.total).to eq(1)
    end

    it "does not use git detection when target_files are provided" do
      explicit_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      explicit_runner = described_class.new(config: explicit_config)

      expect(Evilution::Git::ChangedFiles).not_to receive(:new)

      explicit_runner.call
    end

    it "propagates errors from git changed files detection" do
      changed_files = instance_double(Evilution::Git::ChangedFiles)
      allow(Evilution::Git::ChangedFiles).to receive(:new).and_return(changed_files)
      allow(changed_files).to receive(:call).and_raise(
        Evilution::Error, "no changed Ruby files found since merge base with main"
      )

      no_files_config = Evilution::Config.new(
        target_files: [],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      no_files_runner = described_class.new(config: no_files_config)

      expect { no_files_runner.call }.to raise_error(Evilution::Error, /no changed Ruby files/)
    end
  end

  describe "#call with baseline detection" do
    let(:config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        isolation: :fork,
        skip_config_file: true
      )
    end

    let(:survived_result) do
      Evilution::Result::MutationResult.new(
        mutation: mutation,
        status: :survived,
        duration: 0.1
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(survived_result)
    end

    # A run in which only examples the baseline already saw failing failed.
    let(:discounted_kill) do
      Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 0.1,
                                            known_failures_only: true)
    end

    def stub_red_baseline(failures: [])
      baseline_result = Evilution::Baseline::Result.new(
        failed_spec_files: Set["spec/example_spec.rb"], duration: 0.5, failures: failures
      )
      allow(Evilution::Baseline).to receive(:new).and_return(instance_double(Evilution::Baseline, call: baseline_result))
      stub_resolved_spec
    end

    def stub_resolved_spec
      spec_resolver = instance_double(Evilution::SpecResolver)
      allow(Evilution::SpecResolver).to receive(:new).and_return(spec_resolver)
      allow(spec_resolver).to receive(:call).with("lib/example.rb", any_args).and_return("spec/example_spec.rb")
    end

    it "keeps a survivor a survivor when the baseline spec fails" do
      stub_red_baseline

      result = runner.call

      expect(result.results.first.status).to eq(:survived)
      expect(result.survived).to eq(1)
      expect(result.neutral).to eq(0)
    end

    it "reclassifies a kill as neutral when only already-failing examples failed" do
      stub_red_baseline
      isolator = instance_double(Evilution::Isolation::Fork, call: discounted_kill)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)

      result = runner.call

      expect(result.results.first.status).to eq(:neutral)
      expect(result.killed).to eq(0)
      expect(result.neutral).to eq(1)
    end

    it "hands the baseline's per-file durations to the summary" do
      baseline_result = Evilution::Baseline::Result.new(
        failed_spec_files: Set.new, duration: 0.5, spec_file_durations: { "spec/example_spec.rb" => 0.4 }
      )
      allow(Evilution::Baseline).to receive(:new).and_return(instance_double(Evilution::Baseline, call: baseline_result))
      stub_resolved_spec

      expect(runner.call.timings.baseline_spec_files).to eq("spec/example_spec.rb" => 0.4)
    end

    it "hands the baseline's failure detail to the summary" do
      failure = Evilution::Baseline::SpecFailure.new(spec_file: "spec/example_spec.rb", error: "boom")
      stub_red_baseline(failures: [failure])
      isolator = instance_double(Evilution::Isolation::Fork, call: discounted_kill)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)

      summary = runner.call

      expect(summary.baseline_failures).to eq([failure])
      expect(summary.baseline_neutralizations).to eq(
        [Evilution::Result::BaselineNeutralization.new(spec_file: "spec/example_spec.rb", count: 1, failures: [failure])]
      )
    end

    it "keeps survived mutations when baseline spec passes" do
      baseline_result = Evilution::Baseline::Result.new(
        failed_spec_files: Set.new,
        duration: 0.5
      )
      baseline = instance_double(Evilution::Baseline)
      allow(Evilution::Baseline).to receive(:new).and_return(baseline)
      allow(baseline).to receive(:call).and_return(baseline_result)

      result = runner.call

      expect(result.results.first.status).to eq(:survived)
      expect(result.survived).to eq(1)
      expect(result.neutral).to eq(0)
    end

    it "does not reclassify killed mutations" do
      killed = Evilution::Result::MutationResult.new(
        mutation: mutation, status: :killed, duration: 0.1
      )
      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(killed)

      baseline_result = Evilution::Baseline::Result.new(
        failed_spec_files: Set["spec/example_spec.rb"],
        duration: 0.5
      )
      baseline = instance_double(Evilution::Baseline)
      allow(Evilution::Baseline).to receive(:new).and_return(baseline)
      allow(baseline).to receive(:call).and_return(baseline_result)

      spec_resolver = instance_double(Evilution::SpecResolver)
      allow(Evilution::SpecResolver).to receive(:new).and_return(spec_resolver)
      allow(spec_resolver).to receive(:call).with("lib/example.rb", any_args).and_return("spec/example_spec.rb")

      result = runner.call

      expect(result.results.first.status).to eq(:killed)
    end

    context "with minitest integration" do
      let(:minitest_config) do
        Evilution::Config.new(
          target_files: ["lib/example.rb"],
          format: :json,
          timeout: 5,
          quiet: true,
          isolation: :fork,
          integration: :minitest,
          skip_config_file: true
        )
      end
      let(:minitest_runner) { described_class.new(config: minitest_config) }

      before do
        parser = instance_double(Evilution::AST::Parser)
        allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
        allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

        registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
        allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
        allow(registry).to receive(:mutations_for).and_return([mutation])

        isolator = instance_double(Evilution::Isolation::Fork)
        allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
        allow(isolator).to receive(:call).and_return(survived_result)
      end

      let(:discounted_test_kill) do
        Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 0.1,
                                              known_failures_only: true)
      end

      before do
        isolator = instance_double(Evilution::Isolation::Fork, call: discounted_test_kill)
        allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      end

      it "names the red test file through the minitest resolver" do
        baseline_result = Evilution::Baseline::Result.new(
          failed_spec_files: Set["test/example_test.rb"],
          duration: 0.5
        )
        baseline = instance_double(Evilution::Baseline)
        allow(Evilution::Baseline).to receive(:new).and_return(baseline)
        allow(baseline).to receive(:call).and_return(baseline_result)

        neutralize_resolver = instance_double(Evilution::SpecResolver)
        allow(Evilution::SpecResolver).to receive(:new)
          .with(test_dir: "test", test_suffix: "_test.rb", request_dir: "integration")
          .and_return(neutralize_resolver)
        allow(neutralize_resolver).to receive(:call).with("lib/example.rb", any_args).and_return("test/example_test.rb")

        result = minitest_runner.call

        expect(result.results.first.status).to eq(:neutral)
        expect(result.results.first.neutral_reason.detail).to eq("test/example_test.rb")
      end

      # A baseline in which the whole test/ directory failed.
      def stub_failed_test_dir_baseline
        baseline_result = Evilution::Baseline::Result.new(failed_spec_files: Set["test"], duration: 0.5)
        allow(Evilution::Baseline).to receive(:new).and_return(instance_double(Evilution::Baseline, call: baseline_result))
      end

      # A minitest resolver that finds no test for lib/example.rb.
      def stub_unresolving_minitest_resolver
        resolver = instance_double(Evilution::SpecResolver)
        allow(resolver).to receive(:call).with("lib/example.rb", any_args).and_return(nil)
        allow(Evilution::SpecResolver).to receive(:new)
          .with(test_dir: "test", test_suffix: "_test.rb", request_dir: "integration")
          .and_return(resolver)
      end

      def run_with_failed_test_dir(fallback_to_full_suite:)
        stub_failed_test_dir_baseline
        stub_unresolving_minitest_resolver
        cfg = Evilution::Config.new(
          target_files: ["lib/example.rb"], format: :json, timeout: 5, quiet: true, isolation: :fork,
          integration: :minitest, skip_config_file: true, fallback_to_full_suite: fallback_to_full_suite
        )
        described_class.new(config: cfg).call
      end

      it "names the minitest fallback dir when the resolver returns nil and the run falls back" do
        result = run_with_failed_test_dir(fallback_to_full_suite: true)

        expect(result.results.first.neutral_reason.detail).to eq("test")
      end

      # without the fallback the baseline never ran test/, so a
      # failing "test" entry says nothing about this unresolved source.
      it "does not name the fallback dir for an unresolved source when the run does not fall back" do
        result = run_with_failed_test_dir(fallback_to_full_suite: false)

        expect(result.results.first.neutral_reason.detail).to be_nil
      end
    end

    # A survivor is a survivor whatever the baseline did, so it stops a
    # fail-fast run like any other.
    it "counts survivors under a red baseline toward fail_fast" do
      mutation2 = double(
        "Mutation2",
        subject: subject_obj,
        operator_name: "nil_replacement",
        original_source: "x",
        mutated_source: "nil",
        file_path: "lib/example.rb",
        line: 5,
        changed_lines: 5..5,
        column: 0,
        diff: "- x\n+ nil",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
      survived2 = Evilution::Result::MutationResult.new(
        mutation: mutation2, status: :survived, duration: 0.1
      )

      registry = Evilution::Mutator::Registry.default
      allow(registry).to receive(:mutations_for).and_return([mutation, mutation2])

      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived_result, survived2)

      baseline_result = Evilution::Baseline::Result.new(
        failed_spec_files: Set["spec/example_spec.rb"],
        duration: 0.5
      )
      baseline = instance_double(Evilution::Baseline)
      allow(Evilution::Baseline).to receive(:new).and_return(baseline)
      allow(baseline).to receive(:call).and_return(baseline_result)

      spec_resolver = instance_double(Evilution::SpecResolver)
      allow(Evilution::SpecResolver).to receive(:new).and_return(spec_resolver)
      allow(spec_resolver).to receive(:call).with("lib/example.rb", any_args).and_return("spec/example_spec.rb")

      ff_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        fail_fast: 1,
        format: :json,
        timeout: 5,
        quiet: true,
        isolation: :fork,
        skip_config_file: true
      )
      ff_runner = described_class.new(config: ff_config)

      result = ff_runner.call

      expect(result.total).to eq(1)
      expect(result).to be_truncated
    end

    context "with --no-baseline" do
      let(:no_baseline_config) do
        Evilution::Config.new(
          target_files: ["lib/example.rb"],
          format: :json,
          timeout: 5,
          quiet: true,
          baseline: false,
          isolation: :fork,
          skip_config_file: true
        )
      end

      it "skips baseline when disabled" do
        no_baseline_runner = described_class.new(config: no_baseline_config)

        expect(Evilution::Baseline).not_to receive(:new)

        result = no_baseline_runner.call

        expect(result.results.first.status).to eq(:survived)
      end
    end
  end

  describe "progress indicator" do
    let(:text_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: false,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    let(:quiet_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    let(:json_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: false,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    def capture_stderr_with_tty(tty: true)
      io = StringIO.new
      allow(io).to receive(:tty?).and_return(tty)
      original = $stderr
      $stderr = io
      yield
      io.string
    ensure
      $stderr = original
    end

    it "prints progress to stderr in text mode when TTY" do
      text_runner = described_class.new(config: text_config)
      output = capture_stderr_with_tty { text_runner.call }
      expect(output).to match(/mutation 1 killed/)
    end

    it "does not print progress in quiet mode" do
      quiet_runner = described_class.new(config: quiet_config)
      output = capture_stderr_with_tty { quiet_runner.call }
      expect(output).not_to include("mutation")
    end

    it "does not print progress in json mode" do
      json_runner = described_class.new(config: json_config)
      output = capture_stderr_with_tty { json_runner.call }
      expect(output).not_to include("mutation")
    end

    it "does not print progress when stderr is not a TTY" do
      text_runner = described_class.new(config: text_config)
      output = capture_stderr_with_tty(tty: false) { text_runner.call }
      expect(output).not_to include("mutation")
    end

    it "includes the mutation status in progress output" do
      survived_result = Evilution::Result::MutationResult.new(
        mutation: mutation, status: :survived, duration: 0.1
      )
      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived_result)

      text_runner = described_class.new(config: text_config)
      output = capture_stderr_with_tty { text_runner.call }
      expect(output).to match(/mutation 1 survived/)
    end
  end

  describe "parallel execution" do
    let(:mutation2) do
      double(
        "Mutation2",
        subject: subject_obj,
        operator_name: "boolean_literal_replacement",
        original_source: "true",
        mutated_source: "false",
        file_path: "lib/example.rb",
        line: 5,
        changed_lines: 5..5,
        column: 4,
        diff: "- true\n+ false",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:mutation_result2) do
      Evilution::Result::MutationResult.new(
        mutation: mutation2,
        status: :survived,
        duration: 0.2
      )
    end

    let(:parallel_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        jobs: 2,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation, mutation2])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result, mutation_result2)
    end

    it "returns all results when using parallel execution" do
      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).with(size: 2, hooks: nil, item_timeout: 10, worker_max_items: nil,
                                                             copy_worker_databases: true).and_return(pool)
      compact = [
        { status: :killed, duration: 0.1, child_rss_kb: nil, memory_delta_kb: nil },
        { status: :survived, duration: 0.2, child_rss_kb: nil, memory_delta_kb: nil }
      ]
      allow(pool).to receive(:map) { |_items, on_result: nil, **| StreamingPool.replay(compact, on_result) }
      allow(pool).to receive(:worker_stats).and_return([])

      parallel_runner = described_class.new(config: parallel_config)
      result = parallel_runner.call

      expect(result.total).to eq(2)
    end

    it "hands each worker's figures to the summary" do
      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).and_return(pool)
      allow(pool).to receive(:map) do |_items, on_result: nil, **|
        StreamingPool.replay([{ status: :killed, duration: 0.1 }, { status: :survived, duration: 0.2 }], on_result)
      end
      stat = Evilution::Parallel::WorkQueue::WorkerStat.new(42, 2, 0.3, 0.4)
      allow(pool).to receive(:worker_stats).and_return([stat])

      workers = described_class.new(config: parallel_config).call.timings.workers

      expect(workers.map(&:to_a)).to eq([[42, 2, 0.3, 0.4]])
    end

    it "uses sequential execution when jobs is 1" do
      sequential_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        jobs: 1,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      sequential_runner = described_class.new(config: sequential_config)

      expect(Evilution::Parallel::Pool).not_to receive(:new)

      sequential_runner.call
    end

    it "uses Parallel::Pool when jobs > 1" do
      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).with(size: 2, hooks: nil, item_timeout: 10, worker_max_items: nil,
                                                             copy_worker_databases: true).and_return(pool)
      compact = [
        { status: :killed, duration: 0.1, child_rss_kb: nil, memory_delta_kb: nil },
        { status: :survived, duration: 0.2, child_rss_kb: nil, memory_delta_kb: nil }
      ]
      allow(pool).to receive(:map) { |_items, on_result: nil, **| StreamingPool.replay(compact, on_result) }
      allow(pool).to receive(:worker_stats).and_return([])

      parallel_runner = described_class.new(config: parallel_config)
      parallel_runner.call

      expect(Evilution::Parallel::Pool).to have_received(:new).with(size: 2, hooks: nil, item_timeout: 10, worker_max_items: nil,
                                                                    copy_worker_databases: true)
    end

    it "strips source strings from mutations in parallel path" do
      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).with(size: 2, hooks: nil, item_timeout: 10, worker_max_items: nil,
                                                             copy_worker_databases: true).and_return(pool)
      compact = [
        { status: :killed, duration: 0.1, child_rss_kb: nil, memory_delta_kb: nil },
        { status: :survived, duration: 0.2, child_rss_kb: nil, memory_delta_kb: nil }
      ]
      allow(pool).to receive(:map) { |_items, on_result: nil, **| StreamingPool.replay(compact, on_result) }
      allow(pool).to receive(:worker_stats).and_return([])

      expect(mutation).to receive(:strip_sources!)
      expect(mutation2).to receive(:strip_sources!)

      parallel_runner = described_class.new(config: parallel_config)
      parallel_runner.call
    end

    it "sends compact hashes through the pool instead of full MutationResults" do
      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).with(size: 2, hooks: nil, item_timeout: 10, worker_max_items: nil,
                                                             copy_worker_databases: true).and_return(pool)

      captured_block = nil
      allow(pool).to receive(:map) do |batch, on_result: nil, **, &block|
        captured_block = block
        StreamingPool.replay(Array.new(batch.length) { |i| block.call(batch[i]) }, on_result)
      end
      allow(pool).to receive(:worker_stats).and_return([])

      worker_isolator = instance_double(Evilution::Isolation::InProcess)
      allow(Evilution::Isolation::InProcess).to receive(:new).and_return(worker_isolator)
      allow(worker_isolator).to receive(:call).and_return(mutation_result, mutation_result2)

      parallel_runner = described_class.new(config: parallel_config)
      parallel_runner.call

      # Verify block returns a hash, not a MutationResult
      allow(worker_isolator).to receive(:call).and_return(mutation_result)
      result = captured_block.call([mutation, []])
      expect(result).to be_a(Hash)
      expect(result).to have_key(:status)
      expect(result).not_to have_key(:mutation)
    end

    it "respects fail_fast and truncates early" do
      mutation3 = double(
        "Mutation3",
        subject: subject_obj,
        operator_name: "nil_replacement",
        original_source: "nil",
        mutated_source: "0",
        file_path: "lib/example.rb",
        line: 7,
        changed_lines: 7..7,
        column: 4,
        diff: "- nil\n+ 0",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )

      registry = Evilution::Mutator::Registry.default
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation, mutation2, mutation3])

      ff_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        jobs: 1,
        fail_fast: 1,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )

      survived = Evilution::Result::MutationResult.new(
        mutation: mutation, status: :survived, duration: 0.1
      )
      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived)

      ff_runner = described_class.new(config: ff_config)
      result = ff_runner.call

      expect(result.truncated?).to be true
      expect(result.total).to be < 3
    end
  end

  describe "isolation selection" do
    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])
    end

    # The :auto path picks :fork for Rails apps and packaged gems;
    # these examples exercise the in_process default for a plain non-Rails,
    # non-gem project, so stub both detectors to "not detected".
    before do
      allow(Evilution::RailsDetector).to receive(:rails_root_for_any).and_return(nil)
      allow(Evilution::GemDetector).to receive(:gem_root_for_any).and_return(nil)
    end

    it "uses InProcess when isolation is :auto and jobs=1" do
      auto_config = Evilution::Config.new(
        target_files: ["lib/example.rb"], jobs: 1, quiet: true,
        baseline: false, skip_config_file: true
      )

      isolator = instance_double(Evilution::Isolation::InProcess)
      allow(Evilution::Isolation::InProcess).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)

      described_class.new(config: auto_config).call

      expect(Evilution::Isolation::InProcess).to have_received(:new)
    end

    it "uses InProcess inside pool workers when isolation is :auto and jobs>1" do
      auto_config = Evilution::Config.new(
        target_files: ["lib/example.rb"], jobs: 2, quiet: true,
        baseline: false, skip_config_file: true
      )

      in_process_isolator = instance_double(Evilution::Isolation::InProcess)
      allow(Evilution::Isolation::InProcess).to receive(:new).and_return(in_process_isolator)
      allow(in_process_isolator).to receive(:call).and_return(mutation_result)
      allow(Evilution::Isolation::Fork).to receive(:new)

      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).and_return(pool)
      allow(pool).to receive(:map) do |batch, on_result: nil, **, &block|
        StreamingPool.replay(Array.new(batch.length) { |i| block.call(batch[i]) }, on_result)
      end
      allow(pool).to receive(:worker_stats).and_return([])

      described_class.new(config: auto_config).call

      expect(in_process_isolator).to have_received(:call)
      expect(Evilution::Isolation::Fork).not_to have_received(:new)
    end

    it "uses Fork inside pool workers when isolation is :fork and jobs>1" do
      fork_config = Evilution::Config.new(
        target_files: ["lib/example.rb"], isolation: :fork, jobs: 2, quiet: true,
        baseline: false, skip_config_file: true
      )

      fork_isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(fork_isolator)
      allow(fork_isolator).to receive(:call).and_return(mutation_result)

      allow(Evilution::Isolation::InProcess).to receive(:new)

      pool = instance_double(Evilution::Parallel::Pool)
      allow(Evilution::Parallel::Pool).to receive(:new).and_return(pool)
      allow(pool).to receive(:map) do |batch, on_result: nil, **, &block|
        StreamingPool.replay(Array.new(batch.length) { |i| block.call(batch[i]) }, on_result)
      end
      allow(pool).to receive(:worker_stats).and_return([])

      described_class.new(config: fork_config).call

      expect(fork_isolator).to have_received(:call)
      expect(Evilution::Isolation::InProcess).not_to have_received(:new)
    end

    it "uses Fork when isolation is :fork and jobs=1" do
      fork_config = Evilution::Config.new(
        target_files: ["lib/example.rb"], isolation: :fork, quiet: true,
        baseline: false, skip_config_file: true
      )

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)

      described_class.new(config: fork_config).call

      expect(Evilution::Isolation::Fork).to have_received(:new)
    end

    it "uses InProcess when isolation is :in_process" do
      ip_config = Evilution::Config.new(
        target_files: ["lib/example.rb"], isolation: :in_process, quiet: true,
        baseline: false, skip_config_file: true
      )

      isolator = instance_double(Evilution::Isolation::InProcess)
      allow(Evilution::Isolation::InProcess).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)

      described_class.new(config: ip_config).call

      expect(Evilution::Isolation::InProcess).to have_received(:new)
    end
  end

  describe "lazy mutation generation" do
    let(:lazy_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json, timeout: 5, quiet: true,
        baseline: false, isolation: :fork,
        skip_config_file: true
      )
    end

    let(:subject_a) { double("SubjectA", name: "A#foo", file_path: "lib/example.rb", line_number: 1, release_node!: nil) }
    let(:subject_b) { double("SubjectB", name: "B#bar", file_path: "lib/example.rb", line_number: 10, release_node!: nil) }

    let(:mutation_a) do
      double("MutationA",
             subject: subject_a, operator_name: "op_a",
             original_source: "a", mutated_source: "b",
             file_path: "lib/example.rb", line: 1, column: 0, changed_lines: 1..1,
             diff: "- a\n+ b", strip_sources!: nil, unparseable?: false, unified_diff: nil)
    end

    let(:mutation_b) do
      double("MutationB",
             subject: subject_b, operator_name: "op_b",
             original_source: "c", mutated_source: "d",
             file_path: "lib/example.rb", line: 10, column: 0, changed_lines: 10..10,
             diff: "- c\n+ d", strip_sources!: nil, unparseable?: false, unified_diff: nil)
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_a, subject_b])
    end

    it "generates mutations lazily per-subject during execution" do
      generation_order = []

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for) do |subject, **|
        generation_order << subject.name
        subject == subject_a ? [mutation_a] : [mutation_b]
      end

      execution_order = []
      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call) do |mutation:, **|
        execution_order << mutation.subject.name
        Evilution::Result::MutationResult.new(
          mutation: mutation, status: :killed, duration: 0.1
        )
      end

      result = described_class.new(config: lazy_config).call

      expect(result.total).to eq(2)
      # Subject A's mutations are generated and executed before subject B's are generated
      expect(generation_order).to eq(%w[A#foo B#bar])
      expect(execution_order).to eq(%w[A#foo B#bar])
    end

    it "runs baseline before generating any mutations" do
      call_sequence = []

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for) do |_subject, **|
        call_sequence << :mutations_for
        [mutation_a]
      end

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(
        Evilution::Result::MutationResult.new(mutation: mutation_a, status: :killed, duration: 0.1)
      )

      baseline_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json, timeout: 5, quiet: true,
        isolation: :fork, skip_config_file: true
      )

      baseline = instance_double(Evilution::Baseline)
      allow(Evilution::Baseline).to receive(:new).and_return(baseline)
      allow(baseline).to receive(:call) do |_subjects|
        call_sequence << :baseline
        Evilution::Baseline::Result.new(failed_spec_files: Set.new, duration: 0.1)
      end

      described_class.new(config: baseline_config).call

      # Baseline runs before any mutations_for calls
      baseline_index = call_sequence.index(:baseline)
      first_mutation_index = call_sequence.index(:mutations_for)
      expect(baseline_index).to be < first_mutation_index
    end
  end

  describe "#call with incremental mode" do
    let(:cache_dir) { Dir.mktmpdir("evilution_cache_test") }

    let(:incremental_config) do
      Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        incremental: true,
        spec_files: ["spec/spec_helper.rb"],
        skip_config_file: true
      )
    end

    let(:incremental_runner) { described_class.new(config: incremental_config) }

    before do
      allow(Evilution::Cache).to receive(:new).and_wrap_original do |original, **kwargs|
        original.call(cache_dir: cache_dir, **kwargs)
      end
      allow(subject_obj).to receive_messages(source: "def foo\n  a >= b\nend", byte_range: nil, kind: :method)
      allow(mutation).to receive_messages(original_slice: "  a >= b\n", mutated_slice: "  a > b\n")

      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    after do
      FileUtils.rm_rf(cache_dir)
    end

    it "uses the isolator on first run" do
      isolator = Evilution::Isolation::Fork.new
      expect(isolator).to receive(:call).and_return(mutation_result)

      incremental_runner.call
    end

    it "uses cached result on second run and skips isolator" do
      isolator = Evilution::Isolation::Fork.new

      # First run: isolator is called
      expect(isolator).to receive(:call).once.and_return(mutation_result)
      incremental_runner.call

      # Second run: isolator should not be called
      second_runner = described_class.new(config: incremental_config)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      expect(isolator).not_to receive(:call)
      second_runner.call
    end

    it "caches survived results and reports them as survivors" do
      survived_result = Evilution::Result::MutationResult.new(
        mutation: mutation,
        status: :survived,
        duration: 0.1
      )
      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).and_return(survived_result)

      incremental_runner.call

      second_runner = described_class.new(config: incremental_config)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      expect(isolator).not_to receive(:call)
      summary = second_runner.call

      expect(summary.results.map(&:status)).to eq([:survived])
      expect(summary.score).to eq(0.0)
    end

    it "re-runs a cached verdict once the spec files change" do
      isolator = Evilution::Isolation::Fork.new
      incremental_runner.call

      changed = Evilution::Config.new(
        target_files: ["lib/example.rb"], format: :json, timeout: 5, quiet: true, baseline: false,
        isolation: :fork, incremental: true, spec_files: ["spec/evilution/cache_spec.rb"], skip_config_file: true
      )
      expect(isolator).to receive(:call).and_return(mutation_result)
      described_class.new(config: changed).call
    end

    it "keys the subjects of every target file, including those the target filters out" do
      cache = instance_double(Evilution::Cache, index: nil, fetch: nil, store: nil, flush: nil)
      allow(Evilution::Cache).to receive(:new).and_return(cache)

      incremental_runner.call

      expect(cache).to have_received(:index).with([subject_obj])
    end

    it "runs a survivor that shares operator, line and column with a killed sibling on an empty cache" do
      sibling = double(
        "Mutation",
        subject: subject_obj,
        operator_name: mutation.operator_name,
        original_source: mutation.original_source,
        mutated_source: "a < b",
        file_path: mutation.file_path,
        line: mutation.line,
        changed_lines: mutation.changed_lines,
        column: mutation.column,
        diff: "- a >= b\n+ a < b",
        original_slice: "  a >= b\n",
        mutated_slice: "  a < b\n",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
      survived_result = Evilution::Result::MutationResult.new(mutation: sibling, status: :survived, duration: 0.1)
      registry = Evilution::Mutator::Registry.default
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options)
                                                .and_return([mutation, sibling])
      isolator = Evilution::Isolation::Fork.new
      allow(isolator).to receive(:call).with(hash_including(mutation: mutation)).and_return(mutation_result)
      expect(isolator).to receive(:call).with(hash_including(mutation: sibling)).and_return(survived_result)

      summary = incremental_runner.call

      expect(summary.results.map(&:status)).to eq(%i[killed survived])
    end

    it "returns correct results from cache" do
      incremental_runner.call

      second_runner = described_class.new(config: incremental_config)
      summary = second_runner.call

      expect(summary.results.length).to eq(1)
      expect(summary.results.first.status).to eq(:killed)
    end

    context "with parallel execution (jobs > 1)" do
      let(:parallel_incremental_config) do
        Evilution::Config.new(
          target_files: ["lib/example.rb"],
          format: :json,
          timeout: 5,
          quiet: true,
          baseline: false,
          isolation: :fork,
          incremental: true,
          jobs: 2,
          spec_files: ["spec/spec_helper.rb"],
          skip_config_file: true
        )
      end

      it "stores cache without TypeError when strip_sources! nils original_source (regression EV-owgh)" do
        allow(mutation).to receive(:strip_sources!) do
          allow(mutation).to receive(:original_source).and_return(nil)
          allow(mutation).to receive(:mutated_source).and_return(nil)
        end

        pool = instance_double(Evilution::Parallel::Pool)
        allow(Evilution::Parallel::Pool).to receive(:new).and_return(pool)
        compact = [{ status: :killed, duration: 0.1, child_rss_kb: nil, memory_delta_kb: nil }]
        allow(pool).to receive(:map) { |_items, on_result: nil, **| StreamingPool.replay(compact, on_result) }
        allow(pool).to receive(:worker_stats).and_return([])

        runner = described_class.new(config: parallel_incremental_config)
        expect { runner.call }.not_to raise_error

        cache_files = Dir.glob(File.join(cache_dir, "**", "*.json"))
        expect(cache_files).not_to be_empty
      end
    end
  end

  describe "progress bar integration" do
    let(:progress_bar) { instance_double(Evilution::Reporter::ProgressBar, tick: nil, finish: nil) }

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "creates and ticks the progress bar when output is TTY and not quiet" do
      tty_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: false,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      allow(Evilution::Reporter::ProgressBar).to receive(:new).and_return(progress_bar)
      allow($stderr).to receive(:tty?).and_return(true)

      described_class.new(config: tty_config).call

      expect(progress_bar).to have_received(:tick).with(status: :killed)
      expect(progress_bar).to have_received(:finish)
    end

    it "does not create a progress bar when quiet" do
      quiet_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      allow(Evilution::Reporter::ProgressBar).to receive(:new).and_return(progress_bar)

      described_class.new(config: quiet_config).call

      expect(Evilution::Reporter::ProgressBar).not_to have_received(:new)
    end

    it "does not create a progress bar when verbose" do
      verbose_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: false,
        verbose: true,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      allow(Evilution::Reporter::ProgressBar).to receive(:new).and_return(progress_bar)
      allow($stderr).to receive(:tty?).and_return(true)

      described_class.new(config: verbose_config).call

      expect(Evilution::Reporter::ProgressBar).not_to have_received(:new)
    end

    it "does not create a progress bar when progress is disabled" do
      no_progress_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: false,
        progress: false,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      allow(Evilution::Reporter::ProgressBar).to receive(:new).and_return(progress_bar)
      allow($stderr).to receive(:tty?).and_return(true)

      described_class.new(config: no_progress_config).call

      expect(Evilution::Reporter::ProgressBar).not_to have_received(:new)
    end

    it "does not create a progress bar when output is not TTY" do
      text_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :text,
        timeout: 5,
        quiet: false,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      allow(Evilution::Reporter::ProgressBar).to receive(:new).and_return(progress_bar)
      allow($stderr).to receive(:tty?).and_return(false)

      described_class.new(config: text_config).call

      expect(Evilution::Reporter::ProgressBar).not_to have_received(:new)
    end
  end

  describe "disable comment filtering" do
    let(:disabled_mutation) do
      double(
        "DisabledMutation",
        subject: subject_obj,
        operator_name: "comparison_replacement",
        original_source: "a >= b",
        mutated_source: "a > b",
        file_path: "lib/example.rb",
        line: 5,
        changed_lines: 5..5,
        column: 4,
        diff: "- a >= b\n+ a > b",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:enabled_mutation) do
      double(
        "EnabledMutation",
        subject: subject_obj,
        operator_name: "boolean_literal_replacement",
        original_source: "true",
        mutated_source: "false",
        file_path: "lib/example.rb",
        line: 10,
        changed_lines: 10..10,
        column: 4,
        diff: "- true\n+ false",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:enabled_result) do
      Evilution::Result::MutationResult.new(
        mutation: enabled_mutation,
        status: :killed,
        duration: 0.1
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options)
                                                .and_return([disabled_mutation, enabled_mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(enabled_result)

      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with("lib/example.rb").and_return("# source with disable\n")

      detector = instance_double(Evilution::DisableComment)
      allow(Evilution::DisableComment).to receive(:new).and_return(detector)
      allow(detector).to receive(:call).and_return([3..7])
    end

    it "filters mutations in disabled ranges" do
      result = runner.call

      expect(result.total).to eq(1)
    end

    it "counts disabled mutations as skipped" do
      result = runner.call

      expect(result.skipped).to eq(1)
    end

    it "does not run disabled mutations" do
      isolator = Evilution::Isolation::Fork.new
      runner.call

      expect(isolator).not_to have_received(:call).with(hash_including(mutation: disabled_mutation))
    end

    context "with show_disabled enabled" do
      let(:show_disabled_config) do
        Evilution::Config.new(
          target_files: ["lib/example.rb"],
          format: :json,
          timeout: 5,
          quiet: true,
          baseline: false,
          isolation: :fork,
          show_disabled: true,
          skip_config_file: true
        )
      end

      let(:show_disabled_runner) { described_class.new(config: show_disabled_config) }

      it "includes disabled mutations in summary" do
        result = show_disabled_runner.call

        expect(result.disabled_mutations).to eq([disabled_mutation])
      end
    end

    context "with show_disabled not enabled" do
      it "does not include disabled mutations in summary" do
        result = runner.call

        expect(result.disabled_mutations).to eq([])
      end
    end
  end

  describe "sig block filtering" do
    let(:sig_mutation) do
      double(
        "SigMutation",
        subject: subject_obj,
        operator_name: "boolean_literal_replacement",
        original_source: "true",
        mutated_source: "false",
        file_path: "lib/example.rb",
        line: 4,
        changed_lines: 4..4,
        column: 4,
        diff: "- true\n+ false",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:normal_mutation) do
      double(
        "NormalMutation",
        subject: subject_obj,
        operator_name: "comparison_replacement",
        original_source: "a >= b",
        mutated_source: "a > b",
        file_path: "lib/example.rb",
        line: 10,
        changed_lines: 10..10,
        column: 4,
        diff: "- a >= b\n+ a > b",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
    end

    let(:normal_result) do
      Evilution::Result::MutationResult.new(
        mutation: normal_mutation,
        status: :killed,
        duration: 0.1
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options)
                                                .and_return([sig_mutation, normal_mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(normal_result)

      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with("lib/example.rb").and_return(
        "class Foo\n  extend T::Sig\n\n  sig { returns(T::Boolean) }\n  def bar\n    true\n  end\n\n  def baz\n    a >= b\n  end\nend\n"
      )

      sig_detector = instance_double(Evilution::AST::SorbetSigDetector)
      allow(Evilution::AST::SorbetSigDetector).to receive(:new).and_return(sig_detector)
      allow(sig_detector).to receive(:line_ranges).and_return([4..4])
    end

    it "filters mutations inside sig blocks" do
      result = runner.call

      expect(result.total).to eq(1)
    end

    it "counts sig block mutations as skipped" do
      result = runner.call

      expect(result.skipped).to eq(1)
    end

    it "does not run mutations inside sig blocks" do
      isolator = Evilution::Isolation::Fork.new
      runner.call

      expect(isolator).not_to have_received(:call).with(hash_including(mutation: sig_mutation))
    end
  end

  describe "on_result callback" do
    let(:survived_result) do
      Evilution::Result::MutationResult.new(
        mutation: mutation,
        status: :survived,
        duration: 0.1
      )
    end

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(survived_result)
    end

    it "calls on_result after each mutation in sequential mode" do
      results_received = []
      callback = ->(result) { results_received << result }
      callback_runner = described_class.new(config: config, on_result: callback)

      callback_runner.call

      expect(results_received.length).to eq(1)
      expect(results_received.first.status).to eq(:survived)
    end

    it "does not fail when on_result is nil" do
      runner_without_callback = described_class.new(config: config)

      expect { runner_without_callback.call }.not_to raise_error
    end
  end

  describe "hooks wiring" do
    let(:hooks) { Evilution::Hooks::Registry.new }

    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])
    end

    it "passes hooks to Isolation::Fork" do
      isolator = instance_double(Evilution::Isolation::Fork)
      allow(isolator).to receive(:call).and_return(mutation_result)

      expect(Evilution::Isolation::Fork).to receive(:new).with(hooks: hooks).and_return(isolator)

      hooked_runner = described_class.new(config: config, hooks: hooks)
      hooked_runner.call
    end

    it "passes hooks to Integration::RSpec" do
      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)

      expect(Evilution::Integration::RSpec).to receive(:new)
        .with(test_files: nil, hooks: hooks, fallback_to_full_suite: anything,
              related_specs_heuristic: anything, spec_selector: anything, example_filter: anything,
              known_failures: anything, stop_on_kill: true, killer_first: false,
              example_durations: anything)
        .and_call_original

      hooked_runner = described_class.new(
        config: Evilution::Config.new(
          target_files: ["lib/example.rb"],
          format: :json,
          timeout: 5,
          quiet: true,
          baseline: false,
          isolation: :fork,
          skip_config_file: true
        ),
        hooks: hooks
      )
      hooked_runner.call
    end

    it "passes hooks to Parallel::Pool" do
      mutation2 = double(
        "Mutation2",
        subject: subject_obj,
        operator_name: "boolean_literal_replacement",
        original_source: "true",
        mutated_source: "false",
        file_path: "lib/example.rb",
        line: 5,
        changed_lines: 5..5,
        column: 4,
        diff: "- true\n+ false",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation, mutation2])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)

      pool = instance_double(Evilution::Parallel::Pool)
      compact = [
        { status: :killed, duration: 0.1, child_rss_kb: nil, memory_delta_kb: nil },
        { status: :survived, duration: 0.2, child_rss_kb: nil, memory_delta_kb: nil }
      ]
      allow(pool).to receive(:map) { |_items, on_result: nil, **| StreamingPool.replay(compact, on_result) }
      allow(pool).to receive(:worker_stats).and_return([])

      expect(Evilution::Parallel::Pool).to receive(:new).with(size: 2, hooks: hooks, item_timeout: 10, worker_max_items: nil,
                                                              copy_worker_databases: true).and_return(pool)

      parallel_config = Evilution::Config.new(
        target_files: ["lib/example.rb"],
        format: :json,
        timeout: 5,
        quiet: true,
        jobs: 2,
        baseline: false,
        isolation: :fork,
        skip_config_file: true
      )
      hooked_runner = described_class.new(config: parallel_config, hooks: hooks)
      hooked_runner.call
    end

    it "passes nil hooks by default" do
      isolator = instance_double(Evilution::Isolation::Fork)
      allow(isolator).to receive(:call).and_return(mutation_result)

      expect(Evilution::Isolation::Fork).to receive(:new).with(hooks: nil).and_return(isolator)

      default_runner = described_class.new(config: config)
      default_runner.call
    end
  end

  describe "proof-of-life canary" do
    let(:config) { Evilution::Config.new(skip_config_file: true) }

    it "runs the canary before baseline when config.canary? is true" do
      runner = described_class.new(config: config)
      allow(runner).to receive(:isolator).and_return(instance_double(Evilution::Isolation::InProcess))
      allow(runner).to receive(:baseline_runner).and_return(
        instance_double(Evilution::Runner::BaselineRunner, integration_class: Evilution::Integration::RSpec)
      )
      canary = instance_double(Evilution::Runner::Canary, call: nil)
      allow(Evilution::Runner::Canary).to receive(:new).and_return(canary)

      runner.send(:run_canary)

      expect(canary).to have_received(:call)
    end

    it "skips the canary when config.canary? is false" do
      cfg = Evilution::Config.new(canary: false, skip_config_file: true)
      runner = described_class.new(config: cfg)
      allow(Evilution::Runner::Canary).to receive(:new)

      runner.send(:run_canary)

      expect(Evilution::Runner::Canary).not_to have_received(:new)
    end
  end

  describe "private helper delegation" do
    let(:config) { Evilution::Config.new(skip_config_file: true, baseline: false) }

    describe "#initialize default config" do
      it "builds a usable Config instance by default (not the Config class)" do
        default_runner = described_class.new

        expect(default_runner.config).to be_a(Evilution::Config)
      end
    end

    describe "#parse_and_filter_subjects" do
      it "returns the subjects produced by the subject pipeline" do
        pipeline = instance_double(Evilution::Runner::SubjectPipeline)
        allow(Evilution::Runner::SubjectPipeline).to receive(:new).and_return(pipeline)
        allow(pipeline).to receive(:call).and_return([subject_obj])

        expect(runner.parse_and_filter_subjects).to eq([subject_obj])
      end
    end

    describe "#rails_root_detected?" do
      it "returns the value from the isolation resolver" do
        resolver = instance_double(Evilution::Runner::IsolationResolver, rails_root_detected?: true)
        allow(Evilution::Runner::IsolationResolver).to receive(:new).and_return(resolver)

        expect(runner.send(:rails_root_detected?)).to be(true)
      end
    end

    describe "#perform_preload" do
      it "delegates to the isolation resolver" do
        resolver = instance_double(Evilution::Runner::IsolationResolver)
        allow(Evilution::Runner::IsolationResolver).to receive(:new).and_return(resolver)
        allow(resolver).to receive(:perform_preload)

        runner.send(:perform_preload)

        expect(resolver).to have_received(:perform_preload)
      end

      # The coverage map is built in a child forked after the preload; it needs
      # the preloaded files counted, and what ran while they loaded.
      # The resolver yields just before it requires the preload file.
      define_method(:stub_preloading_resolver) do |order, fork_isolation|
        resolver = instance_double(Evilution::Runner::IsolationResolver, fork_isolation?: fork_isolation)
        allow(Evilution::Runner::IsolationResolver).to receive(:new).and_return(resolver)
        allow(resolver).to receive(:perform_preload) do |&before_load|
          before_load.call
          order << :preload
        end
      end

      define_method(:stub_tracker) do |order|
        tracker = instance_double(Evilution::Coverage::LoadTracker)
        allow(tracker).to receive(:start) { order << :start }
        allow(tracker).to receive(:pause) { order << :pause }
        allow(Evilution::Coverage::LoadTracker).to receive(:new).and_return(tracker)
      end

      define_method(:preload_with) do |cfg, fork_isolation: true|
        order = []
        stub_preloading_resolver(order, fork_isolation)
        stub_tracker(order)

        described_class.new(config: cfg).send(:perform_preload)
        order
      end

      it "counts the lines the preload runs when coverage targeting is on, and pauses after" do
        cfg = Evilution::Config.new(example_targeting_strategy: :coverage, skip_config_file: true, quiet: true)

        expect(preload_with(cfg)).to eq(%i[start preload pause])
      end

      it "counts nothing without coverage targeting" do
        expect(preload_with(Evilution::Config.new(skip_config_file: true, quiet: true))).to eq(%i[preload pause])
      end

      # The counting is handed back in every forked child that runs tests; a
      # test run in this process would find it paused and could not start it.
      it "counts nothing when the tests run in this process" do
        cfg = Evilution::Config.new(example_targeting_strategy: :coverage, skip_config_file: true, quiet: true)

        expect(preload_with(cfg, fork_isolation: false)).to eq(%i[preload pause])
      end
    end

    describe "#clear_operator_caches" do
      it "clears the mutator base parse cache" do
        allow(Evilution::Mutator::Base).to receive(:clear_parse_cache!)

        runner.send(:clear_operator_caches)

        expect(Evilution::Mutator::Base).to have_received(:clear_parse_cache!)
      end
    end

    describe "#emit_parallel_db_warning" do
      it "forwards the config to ParallelDbWarning.warn_if_sqlite_parallel" do
        allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel)

        runner.send(:emit_parallel_db_warning)

        expect(Evilution::ParallelDbWarning).to have_received(:warn_if_sqlite_parallel).with(config)
      end

      it "stays quiet when the workers will copy the database of a booted app" do
        allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel)
        allow(Evilution::WorkerDatabase).to receive(:copies_cover?).and_return(true)

        runner.send(:emit_parallel_db_warning)

        expect(Evilution::ParallelDbWarning).not_to have_received(:warn_if_sqlite_parallel)
      end

      it "warns when the copies would not cover the preloaded database" do
        allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel)
        allow(Evilution::WorkerDatabase).to receive(:copies_cover?).and_return(false)

        runner.send(:emit_parallel_db_warning)

        expect(Evilution::ParallelDbWarning).to have_received(:warn_if_sqlite_parallel).with(config)
      end

      it "warns about a booted app when worker database copies are off" do
        cfg = Evilution::Config.new(skip_config_file: true, baseline: false, copy_worker_databases: false)
        allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel)
        allow(Evilution::WorkerDatabase).to receive(:copies_cover?).and_return(true)

        described_class.new(config: cfg).send(:emit_parallel_db_warning)

        expect(Evilution::ParallelDbWarning).to have_received(:warn_if_sqlite_parallel).with(cfg)
        expect(Evilution::WorkerDatabase).not_to have_received(:copies_cover?)
      end
    end

    describe "#equivalent_results" do
      it "returns one equivalent MutationResult per mutation" do
        m1 = instance_double(Evilution::Mutation, strip_sources!: nil)
        m2 = instance_double(Evilution::Mutation, strip_sources!: nil)

        results = runner.send(:equivalent_results, [m1, m2])

        expect(results.map(&:status)).to eq(%i[equivalent equivalent])
        expect(results.map(&:mutation)).to eq([m1, m2])
        expect(results.map(&:duration)).to eq([0.0, 0.0])
      end

      it "strips sources from each equivalent mutation" do
        m1 = instance_double(Evilution::Mutation, strip_sources!: nil)

        runner.send(:equivalent_results, [m1])

        expect(m1).to have_received(:strip_sources!)
      end

      it "returns an empty array when there are no equivalent mutations" do
        expect(runner.send(:equivalent_results, [])).to eq([])
      end
    end

    describe "#release_subject_nodes" do
      it "releases the AST node of every subject" do
        s1 = double("Subject1", release_node!: nil)
        s2 = double("Subject2", release_node!: nil)

        runner.send(:release_subject_nodes, [s1, s2])

        expect(s1).to have_received(:release_node!)
        expect(s2).to have_received(:release_node!)
      end
    end

    describe "#output_report" do
      it "publishes the summary through the report publisher" do
        publisher = instance_double(Evilution::Runner::ReportPublisher)
        allow(Evilution::Runner::ReportPublisher).to receive(:new).and_return(publisher)
        allow(publisher).to receive(:publish)
        summary = double("Summary")

        runner.send(:output_report, summary)

        expect(publisher).to have_received(:publish).with(summary)
      end
    end

    describe "#save_session" do
      it "saves the session through the report publisher" do
        publisher = instance_double(Evilution::Runner::ReportPublisher)
        allow(Evilution::Runner::ReportPublisher).to receive(:new).and_return(publisher)
        allow(publisher).to receive(:save_session)
        summary = double("Summary")

        runner.send(:save_session, summary)

        expect(publisher).to have_received(:save_session).with(summary)
      end
    end

    describe "#log_memory" do
      it "delegates phase and context to diagnostics" do
        diag = instance_double(Evilution::Runner::Diagnostics)
        allow(Evilution::Runner::Diagnostics).to receive(:new).and_return(diag)
        allow(diag).to receive(:log_memory)

        runner.send(:log_memory, "phase-x", "context-y")

        expect(diag).to have_received(:log_memory).with("phase-x", "context-y")
      end
    end

    describe "#install_signal_handlers" do
      it "installs a handler for both INT and TERM" do
        installed = []
        allow(runner).to receive(:install_signal_handler) { |sig| installed << sig }

        runner.send(:install_signal_handlers)

        expect(installed).to contain_exactly("INT", "TERM")
      end
    end

    describe "#install_signal_handler" do
      around do |example|
        prev_int = Signal.trap("INT", "DEFAULT")
        example.run
        Signal.trap("INT", prev_int)
      end

      it "traps the signal and runs temp dir cleanup when fired" do
        chained = false
        Signal.trap("INT") { chained = true }

        runner.send(:install_signal_handler, "INT")

        allow(Evilution::TempDirTracker).to receive(:cleanup_all)
        handler = Signal.trap("INT", "DEFAULT")
        handler.call

        expect(Evilution::TempDirTracker).to have_received(:cleanup_all)
        expect(chained).to be(true)
      end

      it "forwards the signal to live worker process groups when fired" do
        Signal.trap("INT") { nil }

        runner.send(:install_signal_handler, "INT")

        allow(Evilution::TempDirTracker).to receive(:cleanup_all)
        allow(Evilution::ProcessSupervisor).to receive(:signal_all)
        handler = Signal.trap("INT", "DEFAULT")
        handler.call

        expect(Evilution::ProcessSupervisor).to have_received(:signal_all).with("INT")
      end

      it "re-raises the signal with the default disposition when there was no prior Ruby handler" do
        require "timeout"
        reader, writer = IO.pipe

        pid = fork do
          reader.close
          Signal.trap("TERM", "DEFAULT")
          Evilution::Runner.new(config: Evilution::Config.new(skip_config_file: true))
                           .send(:install_signal_handler, "TERM")
          writer.puts("ready")
          writer.close
          sleep 5
        end

        writer.close
        expect(reader.gets).to eq("ready\n")
        reader.close

        Process.kill("TERM", pid)
        status =
          begin
            Timeout.timeout(3) { Process.wait2(pid).last }
          rescue Timeout::Error
            Process.kill("KILL", pid)
            Process.wait2(pid).last
          end

        expect(status.signaled?).to be(true)
        expect(status.termsig).to eq(Signal.list.fetch("TERM"))
      end
    end
  end

  describe "#call observable side effects" do
    before do
      parser = instance_double(Evilution::AST::Parser)
      allow(Evilution::AST::Parser).to receive(:new).and_return(parser)
      allow(parser).to receive(:call).with("lib/example.rb").and_return([subject_obj])

      registry = instance_double(Evilution::Mutator::Registry, accepts?: true)
      allow(Evilution::Mutator::Registry).to receive(:default).and_return(registry)
      allow(registry).to receive(:mutations_for).with(subject_obj, **planning_options).and_return([mutation])

      isolator = instance_double(Evilution::Isolation::Fork)
      allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
      allow(isolator).to receive(:call).and_return(mutation_result)
    end

    it "installs signal handlers during the run" do
      expect(runner).to receive(:install_signal_handlers).and_call_original

      runner.call
    end

    it "configures child output during the run" do
      expect(runner).to receive(:configure_child_output)

      runner.call
    end

    it "emits the parallel DB warning during the run" do
      allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel)

      runner.call

      expect(Evilution::ParallelDbWarning).to have_received(:warn_if_sqlite_parallel).with(config)
    end

    it "emits the parallel DB warning after the preload, which decides whether the workers copy" do
      order = []
      allow(runner).to receive(:perform_preload) { order << :preload }
      allow(Evilution::ParallelDbWarning).to receive(:warn_if_sqlite_parallel) { order << :warning }

      runner.call

      expect(order).to eq(%i[preload warning])
    end

    it "clears operator parse caches during the run" do
      allow(Evilution::Mutator::Base).to receive(:clear_parse_cache!).and_call_original

      runner.call

      expect(Evilution::Mutator::Base).to have_received(:clear_parse_cache!)
    end

    it "publishes the report and saves the session" do
      publisher = instance_double(Evilution::Runner::ReportPublisher)
      allow(Evilution::Runner::ReportPublisher).to receive(:new).and_return(publisher)
      allow(publisher).to receive(:publish)
      allow(publisher).to receive(:save_session)

      summary = runner.call

      expect(publisher).to have_received(:publish).with(summary)
      expect(publisher).to have_received(:save_session).with(summary)
    end

    it "records a small elapsed duration, not an absolute monotonic timestamp" do
      result = runner.call

      expect(result.duration).to be < 60
    end

    it "performs preload during the run" do
      expect(runner).to receive(:perform_preload).and_call_original

      runner.call
    end

    it "runs the canary during the run" do
      expect(runner).to receive(:run_canary).and_call_original

      runner.call
    end

    it "logs memory phases with subject and result counts" do
      phases = []
      allow(runner).to receive(:log_memory) { |phase, context| phases << [phase, context] }

      runner.call

      expect(phases).to include(["after parse_subjects", "1 subjects"])
      expect(phases).to include(["after run_mutations", "1 results"])
    end

    it "logs the after-preload phase when a Rails root is detected" do
      allow(runner).to receive(:rails_root_detected?).and_return(true)
      phases = []
      allow(runner).to receive(:log_memory) { |phase, _context| phases << phase }

      runner.call

      expect(phases).to include("after preload")
    end

    it "does not log the after-preload phase when no Rails root is detected" do
      allow(runner).to receive(:rails_root_detected?).and_return(false)
      phases = []
      allow(runner).to receive(:log_memory) { |phase, _context| phases << phase }

      runner.call

      expect(phases).not_to include("after preload")
    end

    it "includes equivalent results in the summary" do
      equivalent_mutation = double(
        "EquivalentMutation",
        subject: subject_obj,
        operator_name: "comparison_replacement",
        original_source: "a",
        mutated_source: "a",
        file_path: "lib/example.rb",
        line: 7,
        changed_lines: 7..7,
        column: 0,
        diff: "",
        strip_sources!: nil,
        unparseable?: false,
        unified_diff: nil
      )
      plan = Evilution::Runner::MutationPlanner::Plan.new(
        enabled: [mutation],
        equivalent: [equivalent_mutation],
        skipped_count: 0,
        skipped_sites: {},
        disabled_mutations: [],
        mutated_lines: {}
      )
      planner = instance_double(Evilution::Runner::MutationPlanner)
      allow(Evilution::Runner::MutationPlanner).to receive(:new).and_return(planner)
      allow(planner).to receive(:call).and_return(plan)

      result = runner.call

      expect(result.total).to eq(2)
      expect(result.equivalent).to eq(1)
    end

    it "reports the skips of the plan per preset" do
      plan = Evilution::Runner::MutationPlanner::Plan.new(
        enabled: [mutation], equivalent: [], skipped_count: 3, skipped_sites: { logging: 2 },
        disabled_mutations: [], mutated_lines: {}
      )
      planner = instance_double(Evilution::Runner::MutationPlanner, call: plan)
      allow(Evilution::Runner::MutationPlanner).to receive(:new).and_return(planner)

      result = runner.call

      expect(result.skipped).to eq(3)
      expect(result.skipped_sites).to eq(logging: 2)
    end
  end

  describe "#call over a range holding class-body code" do
    it "reports the lines no mutation was generated for, after planning" do
      Dir.mktmpdir do |dir|
        file = File.join(dir, "order.rb")
        File.write(file, <<~RUBY)
          require "set"

          class Order
            has_many :items
            alias_method :sum, :total

            def total
              1
            end
          end
        RUBY
        isolator = instance_double(Evilution::Isolation::Fork)
        allow(Evilution::Isolation::Fork).to receive(:new).and_return(isolator)
        allow(isolator).to receive(:call) do |mutation:, **|
          Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 0.1)
        end
        config = Evilution::Config.new(
          target_files: [file], line_ranges: { file => (1..10) }, format: :json, quiet: true,
          baseline: false, isolation: :fork, skip_config_file: true
        )

        summary = nil
        expect { summary = described_class.new(config: config).call }
          .to output(/#{Regexp.escape(file)}:4 holds code outside every subject/).to_stderr

        expect(summary.results.map { |result| result.mutation.operator_name }).to include("alias_removal")
        expect(summary.uncovered_code).to eq([{ file: file, lines: ["4"] }])
      end
    end
  end

  describe "#configure_child_output" do
    after { Evilution::ChildOutput.log_dir = nil }

    def cco_config(**overrides)
      Evilution::Config.new(quiet: true, baseline: false, skip_config_file: true, **overrides)
    end

    def cco_runner(**overrides)
      described_class.new(config: cco_config(**overrides))
    end

    context "when quiet_children is false" do
      it "resets ChildOutput.log_dir to nil" do
        Evilution::ChildOutput.log_dir = "/tmp/stale-from-prior-run"

        cco_runner(quiet_children: false).send(:configure_child_output)

        expect(Evilution::ChildOutput.log_dir).to be_nil
      end

      it "does not create the quiet_children_dir on disk" do
        Dir.mktmpdir do |parent|
          dir = File.join(parent, "child-output")

          cco_runner(quiet_children: false, quiet_children_dir: dir).send(:configure_child_output)

          expect(File.directory?(dir)).to be(false)
        end
      end
    end

    context "when quiet_children is true" do
      it "sets ChildOutput.log_dir to the quiet_children_dir" do
        Dir.mktmpdir do |parent|
          dir = File.join(parent, "child-output")

          cco_runner(quiet_children: true, quiet_children_dir: dir).send(:configure_child_output)

          expect(Evilution::ChildOutput.log_dir).to eq(dir)
        end
      end

      it "creates the quiet_children_dir on disk" do
        Dir.mktmpdir do |parent|
          dir = File.join(parent, "child-output")

          cco_runner(quiet_children: true, quiet_children_dir: dir).send(:configure_child_output)

          expect(File.directory?(dir)).to be(true)
        end
      end

      it "removes stale files left in the dir by a prior run" do
        Dir.mktmpdir do |dir|
          stale = File.join(dir, "999.err")
          File.write(stale, "from previous run")

          cco_runner(quiet_children: true, quiet_children_dir: dir).send(:configure_child_output)

          expect(File.exist?(stale)).to be(false)
        end
      end

      # Regression for EV-8tmc / GH #1291: fork children chdir into a per-
      # mutation sandbox (EV-wqxu / GH #1278) before suppress_child_output
      # runs. A relative quiet_children_dir would then reopen $stdout/$stderr
      # at <sandbox>/<log_dir>/<pid>.{out,err} — which does not exist — and
      # the child dies silently with Errno::ENOENT before any result can
      # marshal back. log_dir must be absolute so the reopen survives chdir.
      it "stores quiet_children_dir as an absolute path even when passed a relative one" do
        Dir.mktmpdir do |parent|
          Dir.chdir(parent) do
            cco_runner(quiet_children: true, quiet_children_dir: "rel/log").send(:configure_child_output)

            expect(Evilution::ChildOutput.log_dir).to start_with("/")
            expect(Evilution::ChildOutput.log_dir).to eq(File.expand_path("rel/log", parent))
          end
        end
      end
    end

    context "when the quiet_children_dir is not writable" do
      let(:bad_dir) { "/nonexistent_root/cannot_write/here" }

      it "raises a ConfigError pointing at --quiet-children-dir" do
        expect do
          cco_runner(quiet_children: true, quiet_children_dir: bad_dir).send(:configure_child_output)
        end.to raise_error(Evilution::ConfigError, /quiet_children_dir.*not writable.*--quiet-children-dir/)
      end

      it "quotes the offending directory path in the error message" do
        expect do
          cco_runner(quiet_children: true, quiet_children_dir: bad_dir).send(:configure_child_output)
        end.to raise_error(Evilution::ConfigError, /#{Regexp.escape(bad_dir.inspect)}/)
      end

      it "names the underlying system error class in the error message" do
        expect do
          cco_runner(quiet_children: true, quiet_children_dir: bad_dir).send(:configure_child_output)
        end.to raise_error(Evilution::ConfigError, /not writable: Errno::/)
      end
    end
  end
end
