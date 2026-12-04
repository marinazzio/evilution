# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "evilution/integration/loading/mutation_applier"

RSpec.describe Evilution::Integration::Loading::MutationApplier do
  subject(:applier) { described_class.new }

  let(:project_dir) { Dir.mktmpdir("evilution_applier") }
  let(:lib_dir) { File.join(project_dir, "lib") }
  let(:source_path) { File.join(lib_dir, "widget.rb") }
  let(:part_path) { File.join(lib_dir, "widget", "part.rb") }

  let(:original_source) do
    <<~RUBY
      class EkaxClobberWidget
        def self.value
          1
        end
      end
      require_relative "widget/part"
    RUBY
  end

  let(:mutated_source) { original_source.sub("    1", "    2") }

  let(:mutation) do
    double(
      "Mutation",
      file_path: source_path,
      original_source: original_source,
      mutated_source: mutated_source
    )
  end

  before do
    FileUtils.mkdir_p(File.join(lib_dir, "widget"))
    File.write(source_path, original_source)
    # Sibling that requires the parent file back — the pattern that triggers
    # the self-clobber: a lazy-loaded file whose own body re-`require`s itself
    # transitively through a sibling.
    File.write(part_path, %(require_relative "../widget"\n))
  end

  after do
    FileUtils.rm_rf(project_dir)
    Object.send(:remove_const, :EkaxClobberWidget) if Object.const_defined?(:EkaxClobberWidget)
    [source_path, part_path].each do |p|
      real = File.realpath(File.expand_path(p))
      $LOADED_FEATURES.delete(real)
    rescue Errno::ENOENT
      nil
    end
  end

  it "applies the mutation even when the file's own require_relative chain " \
     "loops back to it before it is registered in $LOADED_FEATURES" do
    applier.call(mutation)

    expect(EkaxClobberWidget.value).to eq(2)
  end

  describe "#call with a mutation of a constant-write subject" do
    let(:limits_path) { File.join(lib_dir, "limits.rb") }
    let(:limits_source) do
      <<~RUBY
        module Ev8v7dLimits
          LIMIT = 10

          def self.limit
            LIMIT
          end

          def self.step
            1
          end
        end
      RUBY
    end

    let(:value_to_nil) do
      Class.new(Evilution::Mutator::Base) do
        def self.subject_kinds = %i[constant_write]

        def visit_constant_write_node(node)
          mutate_to_nil(node, target: node.value)
        end
      end
    end

    let(:subjects) { Evilution::AST::Parser.new.call(limits_path) }
    let(:constant_mutation) { value_to_nil.new.call(subjects.find { |s| s.kind == :constant_write }).first }
    let(:method_mutation) do
      step = subjects.find { |s| s.name == "Ev8v7dLimits.step" }
      Evilution::Mutator::Classes::Integer::IntegerLiteral.new.call(step).first
    end

    before do
      File.write(limits_path, limits_source)
      load limits_path
    end

    after do
      Object.send(:remove_const, :Ev8v7dLimits) if Object.const_defined?(:Ev8v7dLimits)
      $LOADED_FEATURES.delete(File.realpath(limits_path)) if File.exist?(limits_path)
    end

    def verbosely
      previous = $VERBOSE
      $VERBOSE = true
      yield
    ensure
      $VERBOSE = previous
    end

    it "assigns the constant its mutated value, seen by code reading it when called" do
      expect(applier.call(constant_mutation)).to be_nil

      expect(constant_mutation.mutated_slice.strip).to eq("LIMIT = nil")
      expect(Ev8v7dLimits.limit).to be_nil
    end

    it "puts the original value back when the next mutation of the file is applied" do
      applier.call(constant_mutation)
      applier.call(method_mutation)

      expect(Ev8v7dLimits.limit).to eq(10)
      expect(Ev8v7dLimits.step).not_to eq(1)
    end

    it "keeps the reassignment warnings of the mechanism to itself" do
      reapply = lambda do
        verbosely do
          applier.call(constant_mutation)
          applier.call(method_mutation)
        end
      end

      expect(&reapply).not_to output(/already initialized constant|previous definition of/).to_stderr
    end
  end

  describe "#warm" do
    it "warms the concern state cleaner" do
      cleaner = instance_double(Evilution::Integration::Loading::ConcernStateCleaner, warm: nil)

      result = described_class.new(concern_state_cleaner: cleaner).warm

      expect(cleaner).to have_received(:warm)
      expect(result).to be_nil
    end
  end

  describe "#call with injected collaborators" do
    let(:validator) { instance_double("validator", call: nil) }
    let(:pinner) { instance_double("pinner", call: []) }
    let(:cleaner) { instance_double("cleaner", call: nil) }
    let(:evaluator) { instance_double("evaluator", call: nil) }
    let(:recovery) { ->(_src, **, &blk) { blk.call } }

    let(:injected_applier) do
      described_class.new(
        syntax_validator: validator,
        constant_pinner: pinner,
        concern_state_cleaner: cleaner,
        source_evaluator: evaluator,
        redefinition_recovery: recovery
      )
    end

    let(:injected_mutation) do
      double(
        "Mutation",
        file_path: "/tmp/evilution_applier_nonexistent.rb",
        original_source: "class Foo; end\n",
        mutated_source: "class Bar; end\n",
        eval_source: "class Baz; end\n"
      )
    end

    it "returns nil on a successful apply" do
      expect(injected_applier.call(injected_mutation)).to be_nil
    end

    it "returns nil on success even when the evaluator returns a truthy value" do
      noisy_evaluator = instance_double("evaluator", call: "evaluator return value")

      result = described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: noisy_evaluator,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(result).to be_nil
    end

    it "returns the validator's error result and skips applying when source is invalid" do
      error = { passed: false, error: "mutated source has syntax errors" }
      allow(validator).to receive(:call).and_return(error)

      expect(pinner).not_to receive(:call)
      expect(cleaner).not_to receive(:call)
      expect(evaluator).not_to receive(:call)

      expect(injected_applier.call(injected_mutation)).to eq(error)
    end

    it "evaluates mutation.eval_source when the mutation responds to it" do
      seen = nil
      tracking_evaluator = Object.new
      tracking_evaluator.define_singleton_method(:call) { |src, _fp| seen = src }

      described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: tracking_evaluator,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(seen).to eq("class Baz; end\n")
    end

    it "evaluates mutation.mutated_source when the mutation has no eval_source" do
      no_eval = double(
        "Mutation",
        file_path: "/tmp/evilution_applier_nonexistent.rb",
        original_source: "class Foo; end\n",
        mutated_source: "class Bar; end\n"
      )
      seen = nil
      tracking_evaluator = Object.new
      tracking_evaluator.define_singleton_method(:call) { |src, _fp| seen = src }

      described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: tracking_evaluator,
        redefinition_recovery: recovery
      ).call(no_eval)

      expect(seen).to eq("class Bar; end\n")
    end

    it "passes the eval target itself, not the mutation object, to the evaluator" do
      seen = :unset
      tracking_evaluator = Object.new
      tracking_evaluator.define_singleton_method(:call) { |src, _fp| seen = src }

      described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: tracking_evaluator,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(seen).to be_a(String)
    end

    it "pins constants from the mutation's original_source" do
      expect(pinner).to receive(:call).with("class Foo; end\n")

      injected_applier.call(injected_mutation)
    end

    it "cleans concern state for the mutation's file_path" do
      expect(cleaner).to receive(:call).with("/tmp/evilution_applier_nonexistent.rb")

      injected_applier.call(injected_mutation)
    end

    it "wraps a SyntaxError into a failure result with its message" do
      failing = Object.new
      failing.define_singleton_method(:call) do |_src, _fp|
        raise SyntaxError, "unexpected token"
      end

      result = described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: failing,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(result).to include(passed: false, error_class: "SyntaxError")
      expect(result[:error]).to eq("syntax error in mutated source: unexpected token")
    end

    it "wraps a StandardError prefixing the error class name" do
      failing = Object.new
      failing.define_singleton_method(:call) { |_src, _fp| raise ArgumentError, "nope" }

      result = described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: failing,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(result[:error]).to eq("ArgumentError: nope")
      expect(result[:error_class]).to eq("ArgumentError")
    end

    it "builds a failure result hash with passed, error, class and backtrace keys" do
      failing = Object.new
      failing.define_singleton_method(:call) { |_src, _fp| raise ArgumentError, "boom" }

      result = described_class.new(
        syntax_validator: validator, constant_pinner: pinner,
        concern_state_cleaner: cleaner, source_evaluator: failing,
        redefinition_recovery: recovery
      ).call(injected_mutation)

      expect(result).to be_a(Hash)
      expect(result.keys).to contain_exactly(
        :passed, :error, :error_class, :error_backtrace
      )
      expect(result[:passed]).to be(false)
      expect(result[:error_backtrace]).to be_an(Array)
    end

    describe "a mutant that raises while its file loads" do
      let(:restorable_mutation) do
        double(
          "Mutation",
          file_path: "/tmp/evilution_applier_nonexistent.rb",
          original_source: "class Foo; end\n",
          mutated_source: "class Bar; end\n",
          eval_source: "MUTATED\n",
          restore_source: "ORIGINAL\n"
        )
      end

      # Raises the given error for each source named in `failures`.
      def evaluator_failing_on(failures, evaluated = [])
        failing = Object.new
        failing.define_singleton_method(:call) do |source, _fp|
          evaluated << source
          raise failures.fetch(source) if failures.key?(source)
        end
        failing
      end

      def applier_with(failing)
        described_class.new(
          syntax_validator: validator, constant_pinner: pinner,
          concern_state_cleaner: cleaner, source_evaluator: failing,
          redefinition_recovery: recovery
        )
      end

      it "marks the failure as a crash of the load when the original still loads" do
        failing = evaluator_failing_on("MUTATED\n" => NoMethodError.new("undefined method 'map' for nil"))

        result = applier_with(failing).call(restorable_mutation)

        expect(result).to include(passed: false, load_crashed: true, error_class: "NoMethodError")
        expect(result[:error]).to eq("load failed: NoMethodError: undefined method 'map' for nil")
      end

      it "still checks the original when pinning the file's constants raises" do
        evaluated = []
        allow(pinner).to receive(:call).and_raise(LoadError, "cannot load such file -- autoloaded")

        applier_with(evaluator_failing_on({}, evaluated)).call(restorable_mutation)

        expect(evaluated).to eq(["ORIGINAL\n"])
      end

      it "marks a LoadError the same way" do
        failing = evaluator_failing_on("MUTATED\n" => LoadError.new("cannot load such file -- nope"))

        result = applier_with(failing).call(restorable_mutation)

        expect(result).to include(load_crashed: true, error_class: "LoadError")
      end

      it "evaluates the original after the mutated source to find out" do
        evaluated = []
        failing = evaluator_failing_on({ "MUTATED\n" => ArgumentError.new("nope") }, evaluated)

        applier_with(failing).call(restorable_mutation)

        expect(evaluated).to eq(%W[MUTATED\n ORIGINAL\n])
      end

      it "clears concern state before evaluating the original" do
        failing = evaluator_failing_on("MUTATED\n" => ArgumentError.new("nope"))

        applier_with(failing).call(restorable_mutation)

        expect(cleaner).to have_received(:call).with("/tmp/evilution_applier_nonexistent.rb").twice
      end

      it "leaves the failure an error when the original fails to load as well" do
        failing = evaluator_failing_on("MUTATED\n" => ArgumentError.new("nope"),
                                       "ORIGINAL\n" => ArgumentError.new("nope either"))

        result = applier_with(failing).call(restorable_mutation)

        expect(result).not_to have_key(:load_crashed)
        expect(result[:error]).to eq("ArgumentError: nope")
      end

      # A registry that rejects a second registration stops the original's
      # class body there, so what follows it was never evaluated: the
      # original is not known to load.
      context "when the original stops at a registry that rejects a second registration" do
        let(:recovery) { Evilution::Integration::Loading::RedefinitionRecovery.new }

        let(:failing) do
          evaluator_failing_on("MUTATED\n" => NoMethodError.new("undefined method 'map' for nil"),
                               "ORIGINAL\n" => ArgumentError.new("plugin already registered"))
        end

        it "leaves the failure an error" do
          result = nil
          expect { result = applier_with(failing).call(restorable_mutation) }.not_to output.to_stderr

          expect(result).not_to have_key(:load_crashed)
          expect(result[:error]).to eq("NoMethodError: undefined method 'map' for nil")
        end

        it "still restores the original past the registry, as before" do
          expect { applier_with(failing).restore(restorable_mutation) }
            .to output(/swallowed idempotency violation on re-eval: ArgumentError: plugin already registered/)
            .to_stderr
        end
      end

      it "leaves the failure an error when the original no longer parses" do
        failing = evaluator_failing_on("MUTATED\n" => ArgumentError.new("nope"),
                                       "ORIGINAL\n" => SyntaxError.new("unexpected end"))

        result = applier_with(failing).call(restorable_mutation)

        expect(result).not_to have_key(:load_crashed)
      end

      it "leaves the failure an error when there is no original to compare with" do
        failing = evaluator_failing_on("MUTATED\n" => ArgumentError.new("nope"))
        unrestorable = double("Mutation", file_path: "/tmp/evilution_applier_nonexistent.rb",
                                          original_source: "class Foo; end\n", mutated_source: "MUTATED\n",
                                          restore_source: nil)

        result = applier_with(failing).call(unrestorable)

        expect(result).not_to have_key(:load_crashed)
        expect(result[:error]).to eq("ArgumentError: nope")
      end

      it "leaves a syntax error raised by the load an error, without evaluating the original" do
        evaluated = []
        failing = evaluator_failing_on({ "MUTATED\n" => SyntaxError.new("unexpected token") }, evaluated)

        result = applier_with(failing).call(restorable_mutation)

        expect(result).not_to have_key(:load_crashed)
        expect(result[:error]).to eq("syntax error in mutated source: unexpected token")
        expect(evaluated).to eq(["MUTATED\n"])
      end

      it "leaves a source the validator rejects an error, without evaluating anything" do
        evaluated = []
        allow(validator).to receive(:call).and_return({ passed: false, error: "bad", error_class: "SyntaxError" })

        result = applier_with(evaluator_failing_on({}, evaluated)).call(restorable_mutation)

        expect(result).not_to have_key(:load_crashed)
        expect(evaluated).to be_empty
      end
    end

    # Regression for EV-vlbh / GH #1191: mark_feature_loaded anchors relative
    # file_path expansion at PROJECT_ROOT only when in_isolated_worker? is set
    # (EV-wqxu / GH #1278 sandbox). The flag's two branches resolve to
    # observably different absolute paths.
    describe "isolated-worker anchoring of $LOADED_FEATURES" do
      around do |example|
        previous = Evilution.instance_variable_get(:@in_isolated_worker)
        features_before = $LOADED_FEATURES.dup
        example.run
      ensure
        Evilution.instance_variable_set(:@in_isolated_worker, previous)
        $LOADED_FEATURES.replace(features_before)
      end

      let(:relative_mutation) do
        double("Mutation",
               file_path: "relative_target.rb",
               original_source: "class Foo; end\n",
               mutated_source: "class Bar; end\n",
               eval_source: "class Baz; end\n")
      end

      it "registers PROJECT_ROOT-relative absolute path when the flag is set" do
        Evilution.in_isolated_worker!
        expected = File.join(Evilution::PROJECT_ROOT, "relative_target.rb")
        allow(File).to receive(:realpath).and_call_original
        allow(File).to receive(:realpath).with(expected).and_return(expected)

        injected_applier.call(relative_mutation)

        expect($LOADED_FEATURES).to include(expected)
      end

      it "registers Dir.pwd-relative absolute path when the flag is unset" do
        Dir.mktmpdir do |sandbox|
          Dir.chdir(sandbox) do
            expected = File.join(sandbox, "relative_target.rb")
            allow(File).to receive(:realpath).and_call_original
            allow(File).to receive(:realpath).with(expected).and_return(expected)

            injected_applier.call(relative_mutation)

            expect($LOADED_FEATURES).to include(expected)
          end
        end
      end

      # Kills conditional_negation on mutation_applier.rb:83
      # (`unless $LOADED_FEATURES.include?(absolute)` -> `unless false`). The
      # mutated guard appends on every invocation, so a second call duplicates
      # the entry.
      it "does not duplicate $LOADED_FEATURES entries across repeat calls" do
        Evilution.in_isolated_worker!
        expected = File.join(Evilution::PROJECT_ROOT, "relative_target.rb")
        allow(File).to receive(:realpath).and_call_original
        allow(File).to receive(:realpath).with(expected).and_return(expected)

        injected_applier.call(relative_mutation)
        injected_applier.call(relative_mutation)

        expect($LOADED_FEATURES.count(expected)).to eq(1)
      end
    end
  end

  # ActiveRecord's `enum` checks its values before it defines anything, and
  # raises when a label's methods are defined already: evaluating a model's
  # class body a second time conflicts with the first.
  describe "a class whose enum rejects being declared twice" do
    let(:enum_macro) do
      Module.new do
        def enum(name, values)
          raise ArgumentError, "Enum values #{values} must not contain a blank name." if values.key?("")

          values.each_key do |label|
            if method_defined?(:"#{label}?")
              raise ArgumentError, "You tried to define an enum named \"#{name}\" on the model \"#{self.name}\", but " \
                                   "this will generate an instance method \"#{label}?\", which is already defined " \
                                   "by another enum."
            end

            define_method(:"#{label}?") { true }
          end
        end
      end
    end

    let(:model_source) do
      <<~RUBY
        class EkaxEnumModel
          extend EkaxEnumMacro
          STATUSES = { "pending" => 0 }.freeze
          enum :status, STATUSES
        end
      RUBY
    end

    let(:blank_label) do
      mutated = model_source.sub('"pending"', '""')
      double("Mutation", file_path: "/tmp/evilution_applier_nonexistent.rb", original_source: model_source,
                         mutated_source: mutated, eval_source: mutated, restore_source: model_source)
    end

    before do
      stub_const("EkaxEnumMacro", enum_macro)
      eval(model_source, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
    end

    after do
      Object.send(:remove_const, :EkaxEnumModel) if Object.const_defined?(:EkaxEnumModel)
    end

    it "counts a mutant whose enum raises as a crash of the load, the original loading again" do
      result = applier.call(blank_label)

      expect(result).to include(passed: false, load_crashed: true, error_class: "ArgumentError")
      # Hash#inspect spaces `=>` from Ruby 3.4 on.
      expect(result[:error]).to match(/\Aload failed: ArgumentError: Enum values \{"" ?=> ?0\} must not contain a blank name\.\z/)
      expect(EkaxEnumModel.new).to be_pending
    end

    it "restores the original over the loaded class" do
      expect { applier.restore(blank_label) }.not_to output.to_stderr
      expect(EkaxEnumModel.new).to be_pending
    end
  end

  # A mutant that freezes the class its file declares makes the rest of the
  # class body raise, and the original evaluated after it reopens the same
  # frozen class.
  describe "a mutant that freezes its own class while the file loads" do
    let(:bag_source) do
      <<~RUBY
        class EkaxFrozenBag
          def initialize(items)
            @items = items
          end

          EMPTY = EkaxFrozenBag.new([].freeze).freeze

          def size
            @items.size
          end
        end
      RUBY
    end

    let(:freezing) do
      mutated = bag_source.sub("EkaxFrozenBag.new([].freeze).freeze", "EkaxFrozenBag.freeze")
      double("Mutation", file_path: "/tmp/evilution_applier_nonexistent.rb", original_source: bag_source,
                         mutated_source: mutated, eval_source: mutated, restore_source: bag_source)
    end

    let(:resizing) do
      mutated = bag_source.sub("@items.size", "0")
      double("Mutation", file_path: "/tmp/evilution_applier_nonexistent.rb", original_source: bag_source,
                         mutated_source: mutated, eval_source: mutated, restore_source: bag_source)
    end

    before { eval(bag_source, TOPLEVEL_BINDING) } # rubocop:disable Security/Eval

    after do
      Object.send(:remove_const, :EkaxFrozenBag) if Object.const_defined?(:EkaxFrozenBag)
    end

    it "counts it as a crash of the load, the original loading in place of the frozen class" do
      result = applier.call(freezing)

      expect(result).to include(passed: false, load_crashed: true, error_class: "FrozenError")
      # Ruby versions word the frozen receiver differently.
      expect(result[:error]).to match(/\Aload failed: FrozenError: can't modify frozen ([Cc]lass|#<Class:EkaxFrozenBag>): EkaxFrozenBag\z/)
    end

    # Other files may hold the class, include the module or have added methods
    # to it; a class the original defines afresh would have none of that.
    it "puts the class the mutant froze back once the original has been checked" do
      bag = EkaxFrozenBag

      applier.call(freezing)

      expect(Object.const_get(:EkaxFrozenBag, false)).to equal(bag)
      expect(bag.frozen?).to be(true)
      expect(EkaxFrozenBag.new([1, 2]).size).to eq(2)
    end

    # The class cannot be thawed, so in the same process the next mutant of
    # the file hits it as the freezing one left it, and cannot be judged.
    it "leaves the next mutant of the file an error" do
      applier.call(freezing)

      result = applier.call(resizing)

      expect(result).to include(passed: false, error_class: "FrozenError")
      expect(result.key?(:load_crashed)).to be(false)
    end

    it "leaves the failure an error when the class was frozen before the mutant" do
      frozen = EkaxFrozenBag.freeze

      result = applier.call(resizing)

      expect(result).to include(passed: false, error_class: "FrozenError")
      expect(result[:error]).to match(/\AFrozenError: can't modify frozen ([Cc]lass|#<Class:EkaxFrozenBag>): EkaxFrozenBag\z/)
      expect(result.key?(:load_crashed)).to be(false)
      expect(Object.const_get(:EkaxFrozenBag, false)).to equal(frozen)
    end
  end

  describe "#restore" do
    after do
      Object.send(:remove_const, :EkaxRestoredScopes) if Object.const_defined?(:EkaxRestoredScopes)
    end

    it "evaluates the mutation's restore source" do
      restoring = double("Mutation", file_path: source_path,
                                     restore_source: "module EkaxRestoredScopes; def self.value = :original; end\n")

      applier.restore(restoring)

      expect(EkaxRestoredScopes.value).to eq(:original)
    end

    # A concern ignores an `included` block it is handed twice from the same
    # place, so the one the mutation registered has to be cleared first.
    it "clears concern state for the file before evaluating the restore source" do
      order = []
      cleaner = instance_double(Evilution::Integration::Loading::ConcernStateCleaner)
      evaluator = instance_double(Evilution::Integration::Loading::SourceEvaluator)
      allow(cleaner).to receive(:call) { |path| order << [:clean, path] }
      allow(evaluator).to receive(:call) { |_source, path| order << [:eval, path] }
      restoring = double("Mutation", file_path: source_path, restore_source: "1\n")

      described_class.new(concern_state_cleaner: cleaner, source_evaluator: evaluator).restore(restoring)

      expect(order).to eq([[:clean, source_path], [:eval, source_path]])
    end

    it "leaves concern state alone for a mutation without a restore source" do
      cleaner = instance_double(Evilution::Integration::Loading::ConcernStateCleaner)
      allow(cleaner).to receive(:call)

      described_class.new(concern_state_cleaner: cleaner)
                     .restore(double("Mutation", file_path: source_path, restore_source: nil))

      expect(cleaner).not_to have_received(:call)
    end

    it "does nothing for a mutation without a restore source" do
      expect { applier.restore(double("Mutation", file_path: source_path, restore_source: nil)) }
        .not_to output.to_stderr
      expect { applier.restore(mutation) }.not_to raise_error
    end

    it "warns instead of raising when the restore source fails to evaluate" do
      broken = double("Mutation", file_path: source_path, restore_source: "raise ArgumentError, 'nope'\n")

      expect { applier.restore(broken) }
        .to output(/\[evilution\] could not restore #{Regexp.escape(source_path)}: ArgumentError: nope/).to_stderr
    end
  end
end
