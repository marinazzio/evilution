# frozen_string_literal: true

RSpec.describe Evilution::AST::SourceSurgeon do
  describe ".splice" do
    it "returns the source with the bytes replaced, without checking it" do
      expect(described_class.splice("age >= 18", offset: 4, length: 2, replacement: "(")).to eq("age ( 18")
    end

    it "splices at byte offsets in the source's encoding" do
      mutated = described_class.splice("\"é\" + 1", offset: 5, length: 1, replacement: "-")

      expect(mutated).to eq("\"é\" - 1")
      expect(mutated.encoding).to eq(Encoding::UTF_8)
    end

    it "splices a replacement with multibyte characters" do
      expect(described_class.splice("\"é\" + 1", offset: 1, length: 2, replacement: "ü")).to eq("\"ü\" + 1")
    end

    it "leaves the source as it was" do
      source = +"x > y"
      described_class.splice(source, offset: 2, length: 1, replacement: "<")

      expect(source).to eq("x > y")
    end
  end

  describe ".check" do
    it "is ok for a source that parses" do
      result = described_class.check("x > y")

      expect(result).to have_attributes(source: "x > y", status: :ok)
      expect(result).to be_frozen
    end

    it "is unparseable for a source that does not parse" do
      expect(described_class.check("x > ")).to be_unparseable
    end

    it "has no region when it parsed the whole source" do
      expect(described_class.check("x > y").region).to be_nil
    end

    context "with a region that proves the source parses" do
      it "is ok, keeping the region, without parsing the source" do
        allow(Evilution::AST::SyntaxCheck).to receive(:valid?)

        result = described_class.check("x > y") { :region }

        expect(result).to have_attributes(source: "x > y", status: :ok, region: :region)
        expect(result).to be_frozen
        expect(Evilution::AST::SyntaxCheck).not_to have_received(:valid?)
      end
    end

    context "with a region that proves nothing" do
      it "parses the whole source" do
        expect(described_class.check("x > ") { nil }).to have_attributes(status: :unparseable, region: nil)
        expect(described_class.check("x > y") { nil }).to have_attributes(status: :ok, region: nil)
      end
    end
  end

  describe ".refuse" do
    it "is unparseable without checking the source" do
      allow(Evilution::AST::SyntaxCheck).to receive(:valid?)

      result = described_class.refuse("x > y")

      expect(result).to have_attributes(source: "x > y", status: :unparseable, region: nil)
      expect(result).to be_frozen
      expect(Evilution::AST::SyntaxCheck).not_to have_received(:valid?)
    end
  end

  describe ".apply" do
    it "replaces text at the given byte offset" do
      source = "age >= 18"
      result = described_class.apply(source, offset: 4, length: 2, replacement: ">")

      expect(result.source).to eq("age > 18")
    end

    it "handles replacement shorter than original" do
      source = "x == y"
      result = described_class.apply(source, offset: 2, length: 2, replacement: ">")

      expect(result.source).to eq("x > y")
    end

    it "handles replacement longer than original" do
      source = "x > y"
      result = described_class.apply(source, offset: 2, length: 1, replacement: ">=")

      expect(result.source).to eq("x >= y")
    end

    it "handles replacement at start of string" do
      source = "true && false"
      result = described_class.apply(source, offset: 0, length: 4, replacement: "false")

      expect(result.source).to eq("false && false")
    end

    it "handles replacement at end of string" do
      source = "x + 42"
      result = described_class.apply(source, offset: 4, length: 2, replacement: "0")

      expect(result.source).to eq("x + 0")
    end

    it "does not mutate the original string" do
      source = "age >= 18"
      described_class.apply(source, offset: 4, length: 2, replacement: ">")

      expect(source).to eq("age >= 18")
    end

    it "handles multi-line source" do
      source = "def foo\n  x >= 10\nend"
      result = described_class.apply(source, offset: 12, length: 2, replacement: ">")

      expect(result.source).to eq("def foo\n  x > 10\nend")
    end

    it "handles replacing with empty string" do
      source = "return 42"
      result = described_class.apply(source, offset: 6, length: 3, replacement: "")

      expect(result.source).to eq("return")
    end

    describe "parse status" do
      it "returns :ok when mutated source parses successfully" do
        source = "age >= 18"
        result = described_class.apply(source, offset: 4, length: 2, replacement: ">")

        expect(result.status).to eq(:ok)
      end

      it "returns :unparseable when mutated source has syntax error" do
        source = "config[:font_size]"
        result = described_class.apply(source, offset: 17, length: 1, replacement: "")

        expect(result.status).to eq(:unparseable)
        expect(result.source).to eq("config[:font_size")
      end

      it "returns :unparseable when mutation introduces unbalanced braces" do
        source = "{ a: 1 }"
        result = described_class.apply(source, offset: 7, length: 1, replacement: "")

        expect(result.status).to eq(:unparseable)
      end

      it "reports #ok? as a strict boolean for a successful mutation" do
        result = described_class.apply("age >= 18", offset: 4, length: 2, replacement: ">")

        expect(result.ok?).to be(true)
        expect(result.unparseable?).to be(false)
      end

      it "reports #unparseable? as a strict boolean for a failed mutation" do
        result = described_class.apply("config[:font_size]", offset: 17, length: 1, replacement: "")

        expect(result.unparseable?).to be(true)
        expect(result.ok?).to be(false)
      end
    end

    it "returns a frozen Result" do
      result = described_class.apply("age >= 18", offset: 4, length: 2, replacement: ">")

      expect(result).to be_frozen
    end

    context "with multi-byte UTF-8 characters" do
      it "replaces at correct byte offset after Cyrillic characters" do
        source = 'name = "Подкаст"'
        # "Подкаст" is 7 chars but 14 bytes; byte offset of closing quote is 22
        # Byte layout: name = " (8 bytes) + Подкаст (14 bytes) + " (1 byte) = 23 bytes
        # Replace the whole string literal including quotes (byte offset 7, length 16)
        result = described_class.apply(source, offset: 7, length: 16, replacement: '"replaced"')

        expect(result.source).to eq('name = "replaced"')
      end

      it "replaces operator after Cyrillic string literal" do
        source = "x = \"Привет\"\ny = 1 + 2"
        # "Привет" = 6 chars, 12 bytes
        # Line 2: y = 1 + 2 → the + is at byte offset 25
        result = described_class.apply(source, offset: 25, length: 1, replacement: "-")

        expect(result.source).to eq("x = \"Привет\"\ny = 1 - 2")
      end

      it "handles emoji characters in source" do
        source = "label = \"🎉🎊\"\ncount = 42"
        # 🎉 and 🎊 are 4 bytes each
        # count = 42 → "42" starts at byte offset 27
        result = described_class.apply(source, offset: 27, length: 2, replacement: "0")

        expect(result.source).to eq("label = \"🎉🎊\"\ncount = 0")
      end

      it "handles CJK characters in source" do
        source = "msg = \"日本語\"\nx >= 10"
        # 日本語 = 3 chars, 9 bytes
        # msg = " (7 bytes) + 日本語 (9 bytes) + " (1 byte) + \n (1 byte) = 18 bytes
        # x >= 10 → >= starts at byte offset 20
        result = described_class.apply(source, offset: 20, length: 2, replacement: ">")

        expect(result.source).to eq("msg = \"日本語\"\nx > 10")
      end

      it "preserves original encoding" do
        source = "x = \"Тест\"\ny = 1 + 2"
        result = described_class.apply(source, offset: 0, length: 1, replacement: "z")

        expect(result.source.encoding).to eq(source.encoding)
      end

      it "works with Prism byte offsets end-to-end" do
        source = "def foo\n  title = \"Подкаст клуба\"\n  x = 1 + 2\nend"
        tree = Prism.parse(source).value

        # Find the + operator node
        call_nodes = []
        visitor = Class.new(Prism::Visitor) do
          define_method(:visit_call_node) do |node|
            call_nodes << node if node.name == :+
            super(node)
          end
        end
        visitor.new.visit(tree)

        plus_node = call_nodes.first
        loc = plus_node.message_loc
        result = described_class.apply(source, offset: loc.start_offset, length: loc.length, replacement: "-")

        expect(result.source).to include("x = 1 - 2")
        expect(result.source).to include("Подкаст клуба")
        expect(Prism.parse(result.source).errors).to be_empty
      end
    end
  end
end
