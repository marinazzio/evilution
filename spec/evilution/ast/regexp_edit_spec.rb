# frozen_string_literal: true

require "evilution/ast/regexp_edit"

RSpec.describe Evilution::AST::RegexpEdit do
  describe ".compiles?" do
    subject(:compiles) { described_class.compiles?(node, offset: offset, length: edited.bytesize, replacement: replacement) }

    let(:node) { Prism.parse(source).value.statements.body.first }
    let(:offset) { source.b.index(edited.b) }
    let(:source) { "/\\p{Alpha}+/" }
    let(:edited) { "Alpha" }
    let(:replacement) { "Digit" }

    it "is true for an edit Ruby compiles" do
      expect(compiles).to be(true)
    end

    context "when the edit names an unknown character property" do
      let(:replacement) { "Foo" }

      it "is false" do
        expect(compiles).to be(false)
      end
    end

    context "when the edit makes a look-behind of variable length" do
      let(:source) { "/(?<=ab)c/" }
      let(:edited) { "b" }
      let(:replacement) { "b+" }

      it "is false" do
        expect(compiles).to be(false)
      end
    end

    context "when the regexp stands after multibyte characters" do
      let(:source) { "\"é\"; /é\\p{Alpha}/" }
      let(:node) { Prism.parse(source).value.statements.body.last }
      let(:replacement) { "Foo" }

      it "reads the edit at its byte offset" do
        expect(compiles).to be(false)
      end
    end

    context "when the edit reaches the end of the literal" do
      let(:source) { "/a#(?<=b+)/x" }
      let(:edited) { "x" }
      let(:replacement) { "" }

      it "compiles the pattern with the options the edit leaves" do
        expect(compiles).to be(false)
      end
    end

    context "when the regexp is a condition" do
      let(:source) { "1 if /\\p{Alpha}/" }
      let(:node) { Prism.parse(source).value.statements.body.first.predicate }
      let(:replacement) { "Foo" }

      it "is false for a pattern Ruby refuses" do
        expect(compiles).to be(false)
      end
    end

    context "when the file names an encoding the pattern needs" do
      let(:source) { "# encoding: ascii-8bit\n/\\xff+/" }
      let(:edited) { "+" }
      let(:replacement) { "*" }

      it "compiles the pattern in that encoding" do
        expect(compiles).to be(true)
      end
    end

    context "when the edit ends the literal early, the code after it reading on" do
      let(:source) { "/linux/\n2" }
      let(:edited) { "li" }
      let(:replacement) { "li/" }

      it "is true, the literal alone not being what the file holds" do
        expect(compiles).to be(true)
      end
    end

    context "when the edit puts code into the pattern that needs its method" do
      let(:replacement) { "\#{yield}" }

      it "is true, the literal alone not being what the file holds" do
        expect(compiles).to be(true)
      end
    end

    context "when the edit replaces the whole literal with one Ruby refuses" do
      let(:edited) { source }
      let(:replacement) { "/\\p{Foo}/" }

      it "is false" do
        expect(compiles).to be(false)
      end
    end

    context "when the edit replaces the whole literal with other code" do
      let(:edited) { source }
      let(:replacement) { "nil" }

      it "is true" do
        expect(compiles).to be(true)
      end
    end

    # What is left of the literal says nothing about such an edit, so a
    # refusal of it must not count.
    context "when the edit reaches outside the literal" do
      before { allow(Evilution::AST::SyntaxCheck).to receive(:compiles?).and_return(false) }

      let(:source) { "b(/a/, 1)" }
      let(:node) { Prism.parse(source).value.statements.body.first.arguments.arguments.first }

      context "with code after it" do
        let(:edited) { "/, 1" }
        let(:replacement) { "/" }

        it "is true" do
          expect(compiles).to be(true)
        end
      end

      context "with code before it" do
        let(:edited) { "(" }
        let(:replacement) { "/" }

        it "is true" do
          expect(compiles).to be(true)
        end
      end
    end

    context "when the node is not a regexp literal" do
      before { allow(Evilution::AST::SyntaxCheck).to receive(:compiles?).and_return(false) }

      let(:source) { "\"Alpha\"" }

      it "is true without compiling anything" do
        expect(compiles).to be(true)
        expect(Evilution::AST::SyntaxCheck).not_to have_received(:compiles?)
      end
    end
  end
end
