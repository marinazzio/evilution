# frozen_string_literal: true

RSpec.describe Evilution::Mutator::Syntax::If::ConditionalBranch do
  let(:fixture_path) { File.expand_path("../../../../support/fixtures/conditional_branch.rb", __dir__) }
  let(:source) { File.read(fixture_path) }
  let(:tree) { Prism.parse(source).value }

  def subjects_from_fixture
    finder = Evilution::AST::SubjectFinder.new(source, fixture_path)
    finder.visit(tree)
    finder.subjects
  end

  def mutations_for(method_name)
    subject = subjects_from_fixture.find { |s| s.name.end_with?("##{method_name}") }
    described_class.new.call(subject)
  end

  describe "#call" do
    it "generates 2 mutations for if/else (nil-ify each branch)" do
      muts = mutations_for("with_else")

      expect(muts.length).to eq(2)
    end

    it "nil-ifies the if-branch body for if/else" do
      muts = mutations_for("with_else")

      mutated_sources = muts.map(&:mutated_source)
      expect(mutated_sources).to include(a_string_matching(/if x > 0\s+nil\s+else/))
    end

    it "nil-ifies the else-branch body for if/else" do
      muts = mutations_for("with_else")

      mutated_sources = muts.map(&:mutated_source)
      expect(mutated_sources).to include(a_string_matching(/else\s+nil\s+end/))
    end

    it "generates 1 mutation for if without else (nil-ify the if-body)" do
      muts = mutations_for("without_else")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to match(/if x > 0\s+nil\s+end/)
    end

    it "generates 3 mutations for if/elsif/else (one per branch body, no duplicates)" do
      muts = mutations_for("with_elsif")

      expect(muts.length).to eq(3)
      expect(muts.map(&:mutated_source).uniq.length).to eq(3)
    end

    it "nil-ifies each branch body in if/elsif/else" do
      muts = mutations_for("with_elsif")
      sources = muts.map(&:mutated_source)

      expect(sources).to include(a_string_matching(/if x > 0\s+nil\s+elsif/))
      expect(sources).to include(a_string_matching(/elsif x < 0\s+nil\s+else/))
      expect(sources).to include(a_string_matching(/else\s+nil\s+end/))
    end

    def mutations_from_source(method_name, src)
      tmpfile = Tempfile.new(["conditional_branch", ".rb"])
      tmpfile.write(src)
      tmpfile.close
      subj = Evilution::AST::Parser.new.call(tmpfile.path)
                                   .find { |s| s.name.end_with?("##{method_name}") }
      described_class.new.call(subj)
    ensure
      tmpfile.unlink if tmpfile
    end

    it "produces no mutations for an if with an empty body" do
      muts = mutations_from_source(
        "empty_if", "class C\n  def empty_if(x)\n    if x\n    end\n  end\nend\n"
      )

      expect(muts).to be_empty
    end

    it "skips the else branch when the else body is empty" do
      muts = mutations_from_source(
        "empty_else",
        "class C\n  def empty_else(x)\n    if x\n      1\n    else\n    end\n  end\nend\n"
      )

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to match(/if x\s+nil\s+else/)
    end

    context "unless nodes" do
      it "replaces the body of an unless with nil" do
        muts = mutations_for("unless_without_else")

        expect(muts.length).to eq(1)
        expect(muts.first.mutated_source).to match(/unless x > 0\s+nil\s+end/)
      end

      it "replaces both branches of an unless/else, one at a time" do
        muts = mutations_for("unless_with_else")

        expect(muts.length).to eq(2)
        expect(muts.map(&:mutated_source)).to include(
          a_string_matching(/unless x > 0\s+nil\s+else/),
          a_string_matching(/else\s+nil\s+end/)
        )
      end

      # An empty else body has nothing to blank out, matching how the if
      # branch of this operator already behaves.
      it "emits only the body mutation when the else is empty" do
        muts = mutations_for("unless_with_empty_else")

        expect(muts.length).to eq(1)
      end

      it "replaces the body of a modifier unless" do
        muts = mutations_for("unless_modifier")

        expect(muts.map { |m| m.mutated_slice.strip }).to eq(["nil unless x > 0"])
      end

      # Only an unless inside an unless exercises this operator's own descent
      # into unless nodes; an unless inside an if rides on visit_if_node.
      it "reaches an unless nested inside another unless" do
        muts = mutations_for("unless_nested_in_unless")

        expect(muts.length).to eq(2)
      end

      it "reaches an unless nested inside an if" do
        muts = mutations_for("unless_nested_in_if")

        expect(muts.map { |m| m.mutated_slice.strip }).to include("nil")
        expect(muts.length).to eq(2)
      end
    end

    it "produces valid Ruby for all mutations" do
      subjects_from_fixture.each do |subj|
        muts = described_class.new.call(subj)
        muts.each do |mutation|
          expect { Prism.parse(mutation.mutated_source) }.not_to raise_error,
                                                                 "Invalid Ruby produced for #{mutation}"
        end
      end
    end

    it "sets correct operator_name" do
      muts = mutations_for("with_else")

      muts.each do |mutation|
        expect(mutation.operator_name).to eq("conditional_branch")
      end
    end
  end
end
