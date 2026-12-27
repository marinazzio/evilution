# frozen_string_literal: true

require "open3"
require "rbconfig"
require "evilution/ast/syntax_check"

RSpec.describe Evilution::AST::SyntaxCheck do
  let(:valid_source) { "def f(v); @limit ||= v; end\n" }
  let(:invalid_source) { "def f(\n" }

  # Prism releases keep closing the gaps between it and parse.y, so no source
  # is sure to be one only Prism parses. Where an example needs one, parse.y's
  # refusal is stubbed instead.
  describe ".valid?" do
    context "when the interpreter compiles with Prism" do
      it "accepts source Prism parses" do
        expect(described_class.valid?(valid_source, prism_interpreter: true)).to be(true)
      end

      it "rejects source Prism does not parse" do
        expect(described_class.valid?(invalid_source, prism_interpreter: true)).to be(false)
      end

      context "when only Prism parses the source" do
        before do
          allow(RubyVM::AbstractSyntaxTree).to receive(:parse).and_raise(SyntaxError, "rejected by parse.y")
        end

        it "accepts it, the interpreter being Prism" do
          expect(described_class.valid?(valid_source, prism_interpreter: true)).to be(true)
        end
      end

      it "builds no syntax tree to answer" do
        allow(Prism).to receive(:parse).and_call_original

        described_class.valid?(valid_source, prism_interpreter: true)

        expect(Prism).not_to have_received(:parse)
      end

      it "does not ask parse.y" do
        allow(RubyVM::AbstractSyntaxTree).to receive(:parse)

        described_class.valid?(valid_source, prism_interpreter: true)

        expect(RubyVM::AbstractSyntaxTree).not_to have_received(:parse)
      end
    end

    context "when the interpreter compiles with parse.y" do
      it "accepts source both parsers accept" do
        expect(described_class.valid?(valid_source, prism_interpreter: false)).to be(true)
      end

      it "rejects source Prism does not parse, without asking parse.y" do
        allow(RubyVM::AbstractSyntaxTree).to receive(:parse)

        expect(described_class.valid?(invalid_source, prism_interpreter: false)).to be(false)
        expect(RubyVM::AbstractSyntaxTree).not_to have_received(:parse)
      end

      context "when only Prism parses the source" do
        before do
          allow(RubyVM::AbstractSyntaxTree).to receive(:parse).and_raise(SyntaxError, "rejected by parse.y")
        end

        it "rejects it" do
          expect(described_class.valid?(valid_source, prism_interpreter: false)).to be(false)
        end

        it "restores $VERBOSE" do
          previous = $VERBOSE
          $VERBOSE = true
          described_class.valid?(valid_source, prism_interpreter: false)

          expect($VERBOSE).to be(true)
        ensure
          $VERBOSE = previous
        end
      end

      it "keeps the warnings parse.y has about the source to itself" do
        source = "def f(v)\n  v == 1\n  2\nend\n"
        check = lambda do
          previous = $VERBOSE
          $VERBOSE = true
          described_class.valid?(source, prism_interpreter: false)
        ensure
          $VERBOSE = previous
        end

        expect(&check).not_to output.to_stderr
      end

      it "leaves $VERBOSE as it found it" do
        previous = $VERBOSE
        $VERBOSE = true
        described_class.valid?(valid_source, prism_interpreter: false)

        expect($VERBOSE).to be(true)
      ensure
        $VERBOSE = previous
      end

      it "trusts Prism on a Ruby that has no parse.y to ask" do
        hide_const("RubyVM::AbstractSyntaxTree")

        expect(described_class.valid?(valid_source, prism_interpreter: false)).to be(true)
      end

      it "does not reach for parse.y where there is none" do
        hide_const("RubyVM::AbstractSyntaxTree")
        allow(described_class).to receive(:without_warnings).and_call_original

        described_class.valid?(valid_source, prism_interpreter: false)

        expect(described_class).not_to have_received(:without_warnings)
      end

      it "trusts Prism when parse.y fails for a reason other than syntax" do
        allow(RubyVM::AbstractSyntaxTree).to receive(:parse).and_raise(ArgumentError, "invalid byte sequence")

        expect(described_class.valid?(valid_source, prism_interpreter: false)).to be(true)
      end
    end

    context "when not told which parser the interpreter compiles with" do
      before do
        allow(RubyVM::AbstractSyntaxTree).to receive(:parse).and_raise(SyntaxError, "rejected by parse.y")
      end

      it "takes it from RUBY_DESCRIPTION" do
        expect(described_class::PRISM_INTERPRETER).to eq(RUBY_DESCRIPTION.include?("+PRISM"))
        expect(described_class.valid?(valid_source)).to eq(described_class::PRISM_INTERPRETER)
      end
    end
  end

  describe ".compiles?" do
    it "accepts source the interpreter compiles" do
      expect(described_class.compiles?("/\\p{Alpha}/")).to be(true)
    end

    it "rejects a regexp the interpreter refuses" do
      expect(described_class.compiles?("/\\p{Foo}/")).to be(false)
    end

    it "keeps the warnings the compiler has about the source to itself" do
      check = lambda do
        previous = $VERBOSE
        $VERBOSE = true
        described_class.compiles?("/[aa]/")
      ensure
        $VERBOSE = previous
      end

      expect(&check).to output("").to_stderr
    end

    it "leaves no entry in a running coverage" do
      allow(RubyVM::InstructionSequence).to receive(:compile)

      described_class.compiles?("/a/")

      expect(RubyVM::InstructionSequence).to have_received(:compile).with("/a/", coverage_enabled: false)
    end

    it "accepts the source when compiling fails for a reason other than syntax" do
      allow(RubyVM::InstructionSequence).to receive(:compile).and_raise(ArgumentError, "invalid byte sequence")

      expect(described_class.compiles?("/a/")).to be(true)
    end

    it "accepts the source on a Ruby that has no compiler to ask" do
      hide_const("RubyVM::InstructionSequence")

      expect(described_class.compiles?("/\\p{Foo}/")).to be(true)
    end

    it "does not reach for the compiler where there is none" do
      hide_const("RubyVM::InstructionSequence")
      allow(described_class).to receive(:without_warnings).and_call_original

      expect(described_class.compiles?("/a/")).to be(true)
      expect(described_class).not_to have_received(:without_warnings)
    end
  end

  # The check as a parse.y interpreter runs it. Ruby 3.3 compiles with
  # parse.y unless told otherwise; later versions take a flag for it.
  describe "under an interpreter that compiles with parse.y" do
    let(:root) { File.expand_path("../../..", __dir__) }
    let(:parser_flag) { Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.4") ? ["--parser=parse.y"] : [] }

    let(:script_output) do
      out, err, status = Open3.capture3(RbConfig.ruby, *parser_flag, "-I", File.join(root, "lib"), "-e", script)
      raise "ruby failed: #{err}" unless status.success?

      out.strip
    end

    context "when a mutation leaves source only Prism parses" do
      let(:script) do
        <<~RUBY
          require "evilution/ast/source_surgeon"
          source = "def f(v); A::LIMIT ||= v; end\\n"
          result = Evilution::AST::SourceSurgeon.apply(source, offset: 10, length: 3, replacement: "")
          puts [Evilution::AST::SyntaxCheck::PRISM_INTERPRETER, result.source.strip, result.status].inspect
        RUBY
      end

      it "marks it as unparseable" do
        expect(script_output).to eq('[false, "def f(v); LIMIT ||= v; end", :unparseable]')
      end
    end

    context "when asked to apply source only Prism parses" do
      let(:script) do
        <<~RUBY
          require "evilution/integration/loading/syntax_validator"
          result = Evilution::Integration::Loading::SyntaxValidator.new.call("def f(v); LIMIT ||= v; end\\n")
          puts result.fetch(:error_class)
        RUBY
      end

      it "refuses" do
        expect(script_output).to eq("SyntaxError")
      end
    end
  end
end
