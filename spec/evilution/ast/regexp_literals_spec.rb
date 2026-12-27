# frozen_string_literal: true

require "evilution/ast/regexp_literals"

RSpec.describe Evilution::AST::RegexpLiterals do
  after { described_class.clear! }

  describe "#compile_with?" do
    subject(:compile) do
      described_class.new(Prism.parse(source).value)
                     .compile_with?(offset: offset, length: edited.bytesize, replacement: replacement)
    end

    let(:offset) { source.b.index(edited.b) }
    let(:source) { "/\\p{Alpha}+/" }
    let(:edited) { "Alpha" }
    let(:replacement) { "Digit" }

    it "is true for an edit Ruby compiles" do
      expect(compile).to be(true)
    end

    context "when the edit names an unknown character property" do
      let(:replacement) { "Foo" }

      it "is false" do
        expect(compile).to be(false)
      end
    end

    context "when the edit makes a look-behind of variable length" do
      let(:source) { "/(?<=ab)c/" }
      let(:edited) { "b" }
      let(:replacement) { "b+" }

      it "is false" do
        expect(compile).to be(false)
      end
    end

    context "when the regexp stands after multibyte characters" do
      let(:source) { "\"é\"; /é\\p{Alpha}/" }
      let(:replacement) { "Foo" }

      it "reads the edit at its byte offset" do
        expect(compile).to be(false)
      end
    end

    context "when the edit reaches the end of the literal" do
      let(:source) { "/a#(?<=b+)/x" }
      let(:edited) { "x" }
      let(:replacement) { "" }

      it "compiles the pattern with the options the edit leaves" do
        expect(compile).to be(false)
      end
    end

    context "when the regexp is a condition" do
      let(:source) { "1 if /\\p{Alpha}/" }
      let(:replacement) { "Foo" }

      it "is false for a pattern Ruby refuses" do
        expect(compile).to be(false)
      end
    end

    context "when the file names an encoding the pattern needs" do
      let(:source) { "# encoding: ascii-8bit\n/\\xff+/" }
      let(:edited) { "+" }
      let(:replacement) { "*" }

      it "compiles the pattern in that encoding" do
        expect(compile).to be(true)
      end
    end

    # Ruby folds a string literal interpolated into a regexp and compiles the
    # whole pattern with the file.
    context "when the edit leaves only string literals interpolated" do
      let(:source) { "/(?<!\#{x && \"a+\"})c/" }
      let(:edited) { "x && \"a+\"" }
      let(:replacement) { "\"a+\"" }

      it "is false for a pattern Ruby refuses" do
        expect(compile).to be(false)
      end

      context "with a pattern Ruby compiles" do
        let(:replacement) { "\"a\"" }

        it "is true" do
          expect(compile).to be(true)
        end
      end

      context "with the regexp standing as a condition" do
        let(:source) { "1 if /(?<!\#{x && \"a+\"})c/" }

        it "is false for a pattern Ruby refuses" do
          expect(compile).to be(false)
        end
      end
    end

    context "when a value stays interpolated" do
      let(:source) { "/\\p{Alpha}\#{x}/" }
      let(:replacement) { "Foo" }

      it "is true, the pattern being known only at run time" do
        expect(compile).to be(true)
      end
    end

    context "when the regexp is interpolated into another" do
      let(:source) { "/a\#{v[/\\p{Alpha}/]}/" }
      let(:replacement) { "Foo" }

      it "is false for a pattern Ruby refuses" do
        expect(compile).to be(false)
      end

      context "with the outer literal not standing alone" do
        let(:source) { "/\#{yield}\#{v[/\\p{Alpha}/]}/" }

        it "is false for a pattern Ruby refuses" do
          expect(compile).to be(false)
        end
      end
    end

    context "when a heredoc is opened inside the regexp" do
      let(:source) { "/\\p{Alpha}\#{<<A}/\nb\nA\n" }
      let(:replacement) { "Foo" }

      it "is true, the literal alone lacking the heredoc's body" do
        expect(compile).to be(true)
      end
    end

    context "when the edit ends the literal early, the code after it reading on" do
      let(:source) { "/linux/\n2" }
      let(:edited) { "li" }
      let(:replacement) { "li/" }

      it "is true, the literal alone not being what the file holds" do
        expect(compile).to be(true)
      end
    end

    context "when the edit puts code into the pattern that needs its method" do
      let(:replacement) { "\#{yield}" }

      it "is true, the literal alone not being what the file holds" do
        expect(compile).to be(true)
      end
    end

    context "when the edit replaces the whole literal with one Ruby refuses" do
      let(:edited) { source }
      let(:replacement) { "/\\p{Foo}/" }

      it "is false" do
        expect(compile).to be(false)
      end
    end

    context "when the edit replaces the whole literal with other code" do
      let(:edited) { source }
      let(:replacement) { "nil" }

      it "is true" do
        expect(compile).to be(true)
      end
    end

    # What is left of the literal says nothing about such an edit, so a
    # refusal of it must not count.
    context "when the edit reaches outside the literal" do
      before { allow(Evilution::AST::SyntaxCheck).to receive(:compiles?).and_return(false) }

      let(:source) { "b(/a/, 1)" }

      context "with code after it" do
        let(:edited) { "/, 1" }
        let(:replacement) { "/" }

        it "is true" do
          expect(compile).to be(true)
        end
      end

      context "with code before it" do
        let(:edited) { "(" }
        let(:replacement) { "/" }

        it "is true" do
          expect(compile).to be(true)
        end
      end
    end

    context "when the file holds no regexp" do
      let(:source) { "\"Alpha\"" }

      it "is true without compiling anything" do
        allow(Evilution::AST::SyntaxCheck).to receive(:compiles?).and_return(false)

        expect(compile).to be(true)
        expect(Evilution::AST::SyntaxCheck).not_to have_received(:compiles?)
      end
    end
  end

  describe ".of" do
    let(:source) { "/\\p{Alpha}/" }
    let(:edit) { { offset: 4, length: 5, replacement: "Foo" } }

    it "finds the literals of the file's source" do
      expect(described_class.of("a.rb", source).compile_with?(**edit)).to be(false)
    end

    it "reads them from the tree already parsed for the file" do
      allow(Evilution::AST::ParseCache).to receive(:tree_for).and_call_original

      expect(described_class.of("a.rb", source)).to be_a(described_class)
      expect(Evilution::AST::ParseCache).to have_received(:tree_for).with("a.rb", source)
    end

    it "walks a file once while its source is asked about" do
      expect(described_class.of("a.rb", source)).to equal(described_class.of("a.rb", source))
    end

    it "walks another source anew" do
      described_class.of("a.rb", source)

      expect(described_class.of("a.rb", "/\\p{Digit}x/ || 1").compile_with?(**edit)).to be(false)
      expect(described_class.of("a.rb", "\"p{Alpha}\"").compile_with?(**edit)).to be(true)
    end
  end

  describe ".clear!" do
    it "forgets the literals kept" do
      source = "/a/"
      kept = described_class.of("a.rb", source)
      described_class.clear!

      expect(described_class.of("a.rb", source)).not_to equal(kept)
      expect(described_class.of("a.rb", source)).to be_a(described_class)
    end
  end
end
