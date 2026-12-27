# frozen_string_literal: true

require "evilution/mutator/edit_check"

RSpec.describe Evilution::Mutator::EditCheck do
  subject(:result) { described_class.new(mutated_subject, source).call(mutated, edit) }

  let(:source) { "LIMIT = 1\ndef word?(v)\n  v.match?(/\\p{Alpha}/)\nend\n" }
  let(:mutated_subject) do
    node = Prism.parse(source).value.statements.body.last
    Evilution::Subject.new(name: "#word?", file_path: "word.rb", line_number: 2, source: node.slice, node: node)
  end
  let(:edit) { { offset: source.index(edited), length: edited.length, replacement: replacement } }
  let(:mutated) { Evilution::AST::SourceSurgeon.splice(source, **edit) }
  let(:edited) { "Alpha" }
  let(:replacement) { "Digit" }

  after { Evilution::AST::RegexpLiterals.clear! }

  it "is ok, by the method alone, for an edit inside it" do
    expect(result).to have_attributes(source: mutated, status: :ok, region: be_a(Evilution::AST::DefRegion::Region))
  end

  it "looks the regexps up under the subject's file" do
    allow(Evilution::AST::RegexpLiterals).to receive(:of).and_call_original

    expect(result).to be_ok
    expect(Evilution::AST::RegexpLiterals).to have_received(:of).with("word.rb", source)
  end

  context "when Ruby refuses the edited regexp" do
    let(:replacement) { "Foo" }

    it "is unparseable" do
      expect(result).to have_attributes(source: mutated, status: :unparseable, region: nil)
    end
  end

  context "when the edit is made outside the method" do
    let(:edited) { "1" }

    context "with a file that parses" do
      let(:replacement) { "2" }

      it "is ok, by the whole file" do
        expect(result).to have_attributes(source: mutated, status: :ok, region: nil)
      end
    end

    context "with a file that does not parse" do
      let(:replacement) { ")" }

      it "is unparseable" do
        expect(result).to have_attributes(source: mutated, status: :unparseable, region: nil)
      end
    end
  end
end
