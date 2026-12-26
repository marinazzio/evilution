# frozen_string_literal: true

RSpec.describe Evilution::Mutator::Syntax::Def::MethodBodyReplacement do
  let(:fixture_path) { File.expand_path("../../../../support/fixtures/method_body.rb", __dir__) }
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

  def outer_subject_mutations(inline_source)
    tmpfile = Tempfile.new(["method_body", ".rb"])
    tmpfile.write(inline_source)
    tmpfile.flush
    subjects = Evilution::AST::Parser.new.call(tmpfile.path)
    outermost = subjects.min_by(&:line_number)
    described_class.new.call(outermost)
  ensure
    tmpfile.close
    tmpfile.unlink
  end

  describe "#call" do
    it "generates 2 mutations for a method without super in body (nil + self only)" do
      muts = mutations_for("with_body")

      expect(muts.length).to eq(2)
    end

    it "replaces body with nil" do
      muts = mutations_for("with_body")

      nil_mut = muts.find { |m| m.mutated_source.match?(/def with_body\s+nil\s+end/) }
      expect(nil_mut).not_to be_nil
    end

    it "replaces body with self" do
      muts = mutations_for("with_body")

      self_mut = muts.find { |m| m.mutated_source.match?(/def with_body\s+self\s+end/) }
      expect(self_mut).not_to be_nil
    end

    it "does not emit a super-replacement when body lacks super (avoids NoMethodError at runtime)" do
      muts = mutations_for("with_body")

      super_mut = muts.find { |m| m.mutated_source.match?(/def with_body\s+super\s+end/) }
      expect(super_mut).to be_nil
    end

    it "emits a super-replacement when body already calls super (heuristic: super target presumed intended)" do
      muts = mutations_for("with_super_in_body")

      expect(muts.length).to eq(3)
      super_mut = muts.find { |m| m.mutated_source.match?(/def with_super_in_body\s+super\s+end/) }
      expect(super_mut).not_to be_nil
    end

    # EV-vk1f / GH #1625: a nested def opens its own method scope, so its super
    # says nothing about whether the enclosing method has a parent to call.
    # Emitting one anyway produces a mutant that raises NoMethodError on
    # contact — a kill that proves nothing.
    it "does not emit a super-replacement when only a nested def calls super" do
      muts = outer_subject_mutations(
        "class Plain\n  def outer(value)\n    def inner\n      super\n    end\n    value\n  end\nend\n"
      )

      expect(muts.map(&:mutated_source)).to all(satisfy { |src| !src.match?(/def outer\(value\)\s+super\s+end/) })
    end

    # Visiting the outer subject also mutates the def nested in its body, which
    # does call super and keeps all three replacements. Only the outer body
    # loses the super one.
    it "still emits the nil and self replacements for that method" do
      muts = outer_subject_mutations(
        "class Plain\n  def outer(value)\n    def inner\n      super\n    end\n    value\n  end\nend\n"
      )

      outer_bodies = muts.filter_map { |m| m.mutated_source[/def outer\(value\)\n    (\w+)\n  end/, 1] }

      expect(outer_bodies).to eq(%w[nil self])
    end

    # A block shares the method's scope, so a super written in one does belong
    # to the enclosing method.
    it "emits a super-replacement when super is called inside a block" do
      muts = outer_subject_mutations(
        "class Child < Base\n  def outer(values)\n    values.each { super }\n  end\nend\n"
      )

      expect(muts.length).to eq(3)
    end

    it "emits a super-replacement when body calls forwarding super" do
      muts = mutations_for("with_forwarding_super")

      expect(muts.length).to eq(3)
    end

    it "generates 0 mutations for an empty method" do
      muts = mutations_for("empty_method")

      expect(muts.length).to eq(0)
    end

    it "recurses into a nested def so the inner method body is also replaced" do
      muts = outer_subject_mutations("class C\n  def m\n    def inner\n      42\n    end\n  end\nend\n")

      # 2 mutations (nil/self) for the outer def + 2 for the nested inner def
      expect(muts.length).to eq(4)
    end

    it "replaces only the statements (not the def framing) for a method-level rescue" do
      muts = mutations_for("with_method_rescue")

      expect(muts.length).to eq(2)
      muts.each do |mutation|
        expect(mutation.mutated_source).to match(/rescue StandardError => e/)
        result = Prism.parse(mutation.mutated_source)
        expect(result.errors).to be_empty
      end
    end

    it "emits a parseable super-replacement for a method-level rescue whose body calls super" do
      muts = mutations_for("with_super_and_method_rescue")

      expect(muts.length).to eq(3)
      super_mut = muts.find { |m| m.mutated_source.match?(/^\s*super\n\s*rescue StandardError => e/) }
      expect(super_mut).not_to be_nil
      expect(Prism.parse(super_mut.mutated_source).errors).to be_empty
    end

    it "replaces only the statements for a method-level ensure" do
      muts = mutations_for("with_method_ensure")

      expect(muts.length).to eq(2)
      muts.each do |mutation|
        expect(mutation.mutated_source).to match(/ensure\n\s+cleanup/)
        expect(Prism.parse(mutation.mutated_source).errors).to be_empty
      end
    end

    it "emits a super-replacement when super lives only in the rescue clause" do
      muts = mutations_for("with_super_only_in_rescue")

      expect(muts.length).to eq(3)
      super_mut = muts.find { |m| m.mutated_source.match?(/^\s*super\n\s*rescue StandardError/) }
      expect(super_mut).not_to be_nil
      expect(Prism.parse(super_mut.mutated_source).errors).to be_empty
    end

    it "generates 0 mutations for a method-level rescue with no body statements" do
      muts = mutations_for("only_rescue_no_body")

      expect(muts.length).to eq(0)
    end

    # An endless def has no `end` keyword, but its body is still a
    # StatementsNode holding the single expression, so the replacement lands
    # after the `=` and leaves the signature intact.
    it "replaces the expression of an endless method with nil and self" do
      muts = outer_subject_mutations("class C\n  def total(value) = compute(value) + 2\nend\n")

      expect(muts.map { |m| m.mutated_source[/  def total.*$/] }).to eq(
        ["  def total(value) = nil", "  def total(value) = self"]
      )
    end

    it "replaces the expression of an endless singleton method" do
      muts = outer_subject_mutations("class C\n  def self.total = compute + 2\nend\n")

      expect(muts.map { |m| m.mutated_source[/  def self\.total.*$/] }).to eq(
        ["  def self.total = nil", "  def self.total = self"]
      )
    end

    # The rescue modifier belongs to the body expression, not to the def, so it
    # is replaced along with the expression it guards.
    it "replaces an endless method body together with its rescue modifier" do
      muts = outer_subject_mutations("class C\n  def total(value) = value.compute rescue 0\nend\n")

      expect(muts.map { |m| m.mutated_source[/  def total.*$/] }).to eq(
        ["  def total(value) = nil", "  def total(value) = self"]
      )
    end

    it "emits a super-replacement for an endless method whose expression calls super" do
      muts = outer_subject_mutations("class Child < Base\n  def total(value) = super + 1\nend\n")

      expect(muts.map { |m| m.mutated_source[/  def total.*$/] }).to eq(
        ["  def total(value) = nil", "  def total(value) = self", "  def total(value) = super"]
      )
    end

    it "produces parseable mutations for endless methods" do
      muts = outer_subject_mutations("class Child < Base\n  def total(value) = super + 1\nend\n") +
             outer_subject_mutations("class C\n  def self.count = compute rescue 0\nend\n")

      expect(muts.length).to eq(5)
      expect(muts.map(&:parse_status).uniq).to eq([:ok])
    end

    it "produces valid Ruby for all mutations" do
      subjects_from_fixture.each do |subj|
        muts = described_class.new.call(subj)
        muts.each do |mutation|
          result = Prism.parse(mutation.mutated_source)
          expect(result.errors).to be_empty,
                                   "Invalid Ruby produced for #{mutation}: #{result.errors.map(&:message)}"
        end
      end
    end

    it "sets correct operator_name" do
      muts = mutations_for("with_body")

      muts.each do |mutation|
        expect(mutation.operator_name).to eq("method_body_replacement")
      end
    end
  end
end
