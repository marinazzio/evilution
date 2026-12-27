# frozen_string_literal: true

RSpec.describe Evilution::Mutator::Base do
  describe ".operator_name" do
    it "converts class name to snake_case" do
      stub_const("Evilution::Mutator::Operator::ComparisonReplacement", Class.new(described_class))

      expect(Evilution::Mutator::Operator::ComparisonReplacement.operator_name).to eq("comparison_replacement")
    end
  end

  describe "#initialize" do
    it "accepts the operator options other operators take alongside the line ranges" do
      expect { described_class.new(skip_heredoc_literals: true, line_ranges: {}) }.not_to raise_error
    end
  end

  describe "#call" do
    it "returns an empty array when no mutations are generated" do
      subject_obj = double("Subject",
                           file_path: File.expand_path("../../support/fixtures/simple_class.rb", __dir__),
                           node: Prism.parse("def foo\n  42\nend").value.statements.body.first)

      base = described_class.new
      result = base.call(subject_obj)

      expect(result).to eq([])
    end

    it "skips mutations when filter matches the node" do
      operator_class = Class.new(described_class) do
        def visit_call_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "nil",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      code = "log()"
      tree = Prism.parse(code).value
      node = tree.statements.body.first
      subject_obj = double("Subject", name: "Test#m", file_path: fixture_path, node: node, kind: :method, concern_hook?: false)

      filter = Evilution::AST::Pattern::Filter.new(["call{name=log}"])
      operator = operator_class.new
      result = operator.call(subject_obj, filter: filter)

      expect(result).to be_empty
      expect(filter.skipped_count).to eq(1)
    end

    it "hands the filter the code the mutation puts in" do
      operator_class = Class.new(described_class) do
        def visit_call_node(node)
          add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "raise", node: node)
        end
      end
      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      node = Prism.parse("log()").value.statements.body.first
      subject_obj = double("Subject", name: "Test#m", file_path: fixture_path, node: node, kind: :method, concern_hook?: false)
      filter = double("Filter", skip?: true)

      operator_class.new.call(subject_obj, filter: filter, file_source: "log()")

      expect(filter).to have_received(:skip?).with(node, file_path: fixture_path, source: "log()", mutated_source: "raise",
                                                         replacement: "raise")
    end

    it "skips mutations when filter matches an ancestor of the node" do
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0", node: node)
        end
      end

      Dir.mktmpdir do |dir|
        path = File.join(dir, "logging.rb")
        File.write(path, "def m\n  log(1 + 2)\n  3\nend\n")
        node = Prism.parse(File.read(path)).value.statements.body.first
        subject_obj = double("Subject", name: "Object#m", file_path: path, node: node, kind: :method, concern_hook?: false)

        filter = Evilution::AST::Pattern::Filter.new(["call{name=log}"])
        result = operator_class.new.call(subject_obj, filter: filter)

        expect(result.map { |m| m.location.line }).to eq([3])
        expect(filter.skipped_count).to eq(2)
      end
    end

    it "does not count as ignored a mutation that would vanish for not parsing" do
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: replacement_for(node),
                       node: node, skip_unparseable: true)
        end

        def replacement_for(node)
          node.value == 1 ? "(" : "0"
        end
      end

      Dir.mktmpdir do |dir|
        path = File.join(dir, "logging.rb")
        File.write(path, "def m\n  log(1 + 2)\n  3\nend\n")
        node = Prism.parse(File.read(path)).value.statements.body.first
        subject_obj = double("Subject", name: "Object#m", file_path: path, node: node, kind: :method, concern_hook?: false)

        filter = Evilution::AST::Pattern::Filter.new(["call{name=log}"])
        result = operator_class.new.call(subject_obj, filter: filter)

        expect(result.map(&:mutated_slice)).to eq(["  0\n"])
        expect(filter.skipped_count).to eq(1)
      end
    end

    it "mutates the file source it is handed rather than the file" do
      path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      handed = File.read(path).sub("@age >= 18", "@age >= 21")
      node = Evilution::AST::Parser.new.call(path).find { |s| s.name == "User#adult?" }.node
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0", node: node)
        end
      end
      subject_obj = double("Subject", name: "User#adult?", file_path: path, node: node, kind: :method,
                                      concern_hook?: false)

      mutation = operator_class.new.call(subject_obj, file_source: handed).first

      expect(mutation.original_source).to equal(handed)
      expect(mutation.mutated_slice).to eq("    @age >= 0\n")
    end

    context "with a filter, checking the mutated source" do
      def operator_class(skip_unparseable:, times: 1)
        Class.new(described_class) do
          define_method(:visit_integer_node) do |node|
            times.times do
              add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0",
                           node: node, skip_unparseable: skip_unparseable)
            end
          end
        end
      end

      def run(operator, filter)
        Dir.mktmpdir do |dir|
          path = File.join(dir, "logging.rb")
          File.write(path, "def m\n  log(1)\n  3\nend\n")
          node = Prism.parse(File.read(path)).value.statements.body.first
          subject_obj = double("Subject", name: "Object#m", file_path: path, node: node, kind: :method, concern_hook?: false)
          operator.new.call(subject_obj, filter: filter)
        end
      end

      let(:filter) { Evilution::AST::Pattern::Filter.new(["call{name=log}"]) }

      before { allow(Evilution::AST::SourceSurgeon).to receive(:check).and_call_original }

      it "does not check an ignored mutation that need not parse" do
        run(operator_class(skip_unparseable: false), filter)

        expect(Evilution::AST::SourceSurgeon).to have_received(:check).once
      end

      it "checks a mutation that has to parse once" do
        run(operator_class(skip_unparseable: true), filter)

        expect(Evilution::AST::SourceSurgeon).to have_received(:check).twice
      end

      it "counts an ignored mutation made twice once" do
        run(operator_class(skip_unparseable: false, times: 2), filter)

        expect(filter.skipped_count).to eq(1)
      end
    end

    it "populates original_slice and mutated_slice from affected line range" do
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "0",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      file_source = File.read(fixture_path)
      tree = Prism.parse(file_source).value
      subject_obj = double("Subject", name: "User#adult?", file_path: fixture_path, node: tree, kind: :method, concern_hook?: false)

      result = operator_class.new.call(subject_obj)
      age_check = result.find { |m| m.line == 10 }

      expect(age_check).not_to be_nil
      expect(age_check.original_slice).to eq("    @age >= 18\n")
      expect(age_check.mutated_slice).to eq("    @age >= 0\n")
    end

    it "marks mutation parse_status :unparseable when Prism cannot parse mutated source" do
      operator_class = Class.new(described_class) do
        def visit_call_node(node)
          add_mutation(
            offset: node.location.end_offset - 1,
            length: 1,
            replacement: "",
            node: node
          )
        end
      end

      code = "config[:font_size]\n"
      tree = Prism.parse(code).value
      node = tree.statements.body.first
      subject_obj = double("Subject", name: "Test#m", file_path: "x.rb", node: node, kind: :method, concern_hook?: false)

      operator = operator_class.new
      operator.instance_variable_set(:@file_source, code)
      operator.instance_variable_set(:@filter, nil)
      operator.instance_variable_set(:@subject, subject_obj)
      operator.send(:add_mutation, offset: 17, length: 1, replacement: "", node: node)

      mutation = operator.mutations.first
      expect(mutation.parse_status).to eq(:unparseable)
      expect(mutation).to be_unparseable
    end

    it "marks parseable mutations with parse_status :ok" do
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "0",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      tree = Prism.parse(File.read(fixture_path)).value
      subject_obj = double("Subject", name: "User#adult?", file_path: fixture_path, node: tree, kind: :method, concern_hook?: false)

      result = operator_class.new.call(subject_obj)

      expect(result).not_to be_empty
      expect(result.map(&:parse_status).uniq).to eq([:ok])
    end

    it "populates slices spanning multi-line mutations" do
      operator_class = Class.new(described_class) do
        def visit_def_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "nil",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      file_source = File.read(fixture_path)
      tree = Prism.parse(file_source).value
      subject_obj = double("Subject", name: "User#initialize", file_path: fixture_path, node: tree, kind: :method, concern_hook?: false)

      result = operator_class.new.call(subject_obj)
      init_def = result.find { |m| m.line == 4 }

      expect(init_def).not_to be_nil
      expected_original = "  def initialize(name, age)\n    @name = name\n    @age = age\n  end\n"
      expect(init_def.original_slice).to eq(expected_original)
      expect(init_def.mutated_slice).to eq("  nil\n")
    end

    describe "changed_lines" do
      let(:fixture_path) { File.expand_path("../../support/fixtures/simple_class.rb", __dir__) }
      let(:tree) { Prism.parse(File.read(fixture_path)).value }

      def mutations_of(operator_class)
        subject_obj = double("Subject", name: "User#initialize", file_path: fixture_path, node: tree,
                                        kind: :method, concern_hook?: false)
        operator_class.new.call(subject_obj)
      end

      it "spans every original line the replaced bytes sit on" do
        operator_class = Class.new(described_class) do
          def visit_def_node(node)
            add_mutation(offset: node.location.start_offset,
                         length: node.location.end_offset - node.location.start_offset,
                         replacement: "nil", node: node)
          end
        end

        expect(mutations_of(operator_class).map(&:changed_lines)).to eq([4..7, 9..11, 13..15, 19..21])
      end

      it "starts at the line of the replaced bytes, not of the node the mutation is reported at" do
        operator_class = Class.new(described_class) do
          def visit_def_node(node)
            body = node.body.location
            add_mutation(offset: body.start_offset, length: body.end_offset - body.start_offset,
                         replacement: "nil", node: node)
          end
        end

        init = mutations_of(operator_class).find { |m| m.line == 4 }

        expect(init.changed_lines).to eq(5..6)
      end

      it "ends on the line of the last replaced byte when the bytes take the line break with them" do
        operator_class = Class.new(described_class) do
          def visit_def_node(node)
            body = node.body.location
            add_mutation(offset: body.start_offset, length: body.end_offset - body.start_offset + 1,
                         replacement: "", node: node)
          end
        end

        init = mutations_of(operator_class).find { |m| m.line == 4 }

        expect(init.changed_lines).to eq(5..6)
      end

      it "is the insertion line for an insertion" do
        operator_class = Class.new(described_class) do
          def visit_def_node(node)
            add_mutation(offset: node.body.location.start_offset, length: 0, replacement: "nil; ", node: node)
          end
        end

        init = mutations_of(operator_class).find { |m| m.line == 4 }

        expect(init.changed_lines).to eq(5..5)
      end

      it "is the insertion line for an insertion at the end of a line" do
        operator_class = Class.new(described_class) do
          def visit_instance_variable_write_node(node)
            add_mutation(offset: node.location.end_offset, length: 0, replacement: "; nil", node: node)
          end
        end

        expect(mutations_of(operator_class).map(&:changed_lines)).to eq([5..5, 6..6])
      end

      it "counts lines back from the node when the replaced bytes start before it" do
        operator_class = Class.new(described_class) do
          def visit_instance_variable_write_node(node)
            def_start = node.location.start_offset - "  def initialize(name, age)\n    ".bytesize
            return unless node.location.start_line == 5

            add_mutation(offset: def_start, length: node.location.start_offset - def_start,
                         replacement: "  def initialize(name, age)\n    ", node: node)
          end
        end

        mutation = mutations_of(operator_class).first

        expect(mutation.line).to eq(5)
        expect(mutation.changed_lines).to eq(4..5)
      end

      context "with non-ASCII source" do
        let(:fixture_path) { File.expand_path("../../support/fixtures/multibyte_changed_lines.rb", __dir__) }

        it "spans the lines of replaced bytes that end in a multibyte character" do
          operator_class = Class.new(described_class) do
            def visit_def_node(node)
              body = node.body.location
              add_mutation(offset: body.start_offset, length: body.end_offset - body.start_offset,
                           replacement: "nil", node: node)
            end
          end

          expect(mutations_of(operator_class).map(&:changed_lines)).to eq([5..6])
        end

        it "is the line of a one-line span that ends in a multibyte character" do
          operator_class = Class.new(described_class) do
            def visit_call_node(node)
              return unless node.name == :é

              add_mutation(offset: node.location.start_offset,
                           length: node.location.end_offset - node.location.start_offset,
                           replacement: "x", node: node)
            end
          end

          expect(mutations_of(operator_class).map(&:changed_lines)).to eq([6..6])
        end
      end

      context "with a line range for the file" do
        let(:def_removal) do
          Class.new(described_class) do
            def visit_def_node(node)
              add_mutation(offset: node.location.start_offset,
                           length: node.location.end_offset - node.location.start_offset,
                           replacement: "nil", node: node)
            end
          end
        end

        def mutations_in(line_ranges)
          subject_obj = double("Subject", name: "User#initialize", file_path: fixture_path, node: tree,
                                          kind: :method, concern_hook?: false)
          def_removal.new(line_ranges: line_ranges).call(subject_obj)
        end

        it "builds only the mutations that change a line of the range" do
          expect(mutations_in(fixture_path => 10..10).map(&:changed_lines)).to eq([9..11])
        end

        it "builds a mutation that starts above the range and reaches into it" do
          expect(mutations_in(fixture_path => 11..12).map(&:changed_lines)).to eq([9..11])
        end

        it "does not operate on the source for the mutations it leaves out" do
          allow(Evilution::AST::SourceSurgeon).to receive(:splice).and_call_original

          mutations_in(fixture_path => 10..10)

          expect(Evilution::AST::SourceSurgeon).to have_received(:splice).once
        end

        it "builds every mutation when the range is for another file" do
          expect(mutations_in("lib/other.rb" => 10..10).length).to eq(4)
        end

        it "returns nil from add_mutation for a mutation it leaves out" do
          operator = described_class.new(line_ranges: { "x.rb" => 2..2 })
          operator.instance_variable_set(:@file_source, "a = 1\nb = 2\n")
          operator.instance_variable_set(:@subject, double("Subject", file_path: "x.rb", kind: :method, concern_hook?: false))
          node = Prism.parse("a = 1\nb = 2\n").value.statements.body.first

          expect(operator.send(:add_mutation, offset: 4, length: 1, replacement: "0", node: node)).to be_nil
          expect(operator.mutations).to be_empty
        end
      end

      context "when offsets do not fall on character boundaries" do
        def changed_lines_in(source, node, offset, length)
          operator = described_class.new
          operator.instance_variable_set(:@file_source, source)
          operator.send(:changed_lines, node, offset, length)
        end

        let(:source) { "a = \"é\"\r\nb = \"é\"\r\nc = 1\r\n" }
        let(:statements) { Prism.parse(source).value.statements.body }
        let(:second_e) { source.byteindex("é", source.byteindex("b")) }

        it "counts lines forward from the node up to an edit inside a multibyte character" do
          expect(changed_lines_in(source, statements[0], second_e + 1, 0)).to eq(2..2)
        end

        it "counts lines back from the node past an edit inside a multibyte character" do
          expect(changed_lines_in(source, statements[2], second_e + 1, 0)).to eq(2..2)
        end

        it "spans CRLF lines up to a span whose last character is multibyte" do
          expect(changed_lines_in(source, statements[0], 0, second_e + 2)).to eq(1..2)
        end
      end
    end

    it "allows mutations when filter does not match" do
      operator_class = Class.new(described_class) do
        def visit_call_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "nil",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      code = "info()"
      tree = Prism.parse(code).value
      node = tree.statements.body.first
      subject_obj = double("Subject", name: "Test#m", file_path: fixture_path, node: node, kind: :method, concern_hook?: false)

      filter = Evilution::AST::Pattern::Filter.new(["call{name=log}"])
      operator = operator_class.new
      result = operator.call(subject_obj, filter: filter)

      expect(result.length).to eq(1)
      expect(filter.skipped_count).to eq(0)
    end

    it "resets the mutations list between successive calls on the same subject" do
      operator_class = Class.new(described_class) do
        def visit_integer_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "0",
            node: node
          )
        end
      end

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      tree = Prism.parse(File.read(fixture_path)).value
      subject_obj = double("Subject", name: "User#adult?", file_path: fixture_path, node: tree, kind: :method, concern_hook?: false)

      operator = operator_class.new
      first = operator.call(subject_obj).length
      second = operator.call(subject_obj).length

      expect(first).to be_positive
      expect(second).to eq(first)
    end
  end

  describe "#add_mutation heredoc handling" do
    let(:heredoc_source) { "<<~MSG\n  body line\nMSG\n" }
    let(:heredoc_node) { Prism.parse(heredoc_source).value.statements.body.first }

    def build_operator(file_source)
      operator = described_class.new
      operator.instance_variable_set(:@file_source, file_source)
      operator.instance_variable_set(:@filter, nil)
      operator.instance_variable_set(:@subject, double("Subject", file_path: "x.rb", node: nil, kind: :method,
                                                                  concern_hook?: false))
      operator
    end

    it "skips a mutation whose extended range and replacement both reference a heredoc anchor" do
      operator = build_operator(heredoc_source)

      operator.send(:add_mutation, offset: 0, length: 6, replacement: "<<~MSG\n  x\nMSG", node: heredoc_node)

      expect(operator.mutations).to be_empty
    end

    it "emits a mutation when the replacement references an anchor but the range needs no extension" do
      plain_source = "a = 1\n"
      node = Prism.parse(plain_source).value.statements.body.first.value
      operator = build_operator(plain_source)

      operator.send(:add_mutation, offset: 4, length: 1, replacement: "<<~MSG", node: node)

      expect(operator.mutations.length).to eq(1)
    end

    it "emits a mutation when the range needs extension but the replacement has no anchor" do
      operator = build_operator(heredoc_source)

      operator.send(:add_mutation, offset: 0, length: 6, replacement: "nil", node: heredoc_node)

      expect(operator.mutations.length).to eq(1)
    end

    it "extends the mutated range to sweep the orphaned heredoc body and terminator" do
      operator = build_operator(heredoc_source)

      operator.send(:add_mutation, offset: 0, length: 6, replacement: "nil", node: heredoc_node)

      expect(operator.mutations.first.mutated_source).to eq("nil\n")
    end
  end

  describe "#add_mutation skip_unparseable" do
    let(:source) { "def foo(a)\n  a\nend\n" }
    let(:node) { Prism.parse(source).value.statements.body.first }

    def build_operator
      operator = described_class.new
      operator.instance_variable_set(:@file_source, source)
      operator.instance_variable_set(:@filter, nil)
      operator.instance_variable_set(:@subject, double("Subject", file_path: "x.rb", node: node, kind: :method,
                                                                  concern_hook?: false))
      operator
    end

    it "keeps an unparseable mutation by default" do
      operator = build_operator

      operator.send(:add_mutation, offset: 8, length: 1, replacement: "nil", node: node)

      expect(operator.mutations.map(&:parse_status)).to eq([:unparseable])
    end

    it "drops an unparseable mutation when skip_unparseable is true" do
      operator = build_operator

      operator.send(:add_mutation, offset: 8, length: 1, replacement: "nil", node: node,
                                   skip_unparseable: true)

      expect(operator.mutations).to be_empty
    end

    it "keeps a parseable mutation when skip_unparseable is true" do
      operator = build_operator

      operator.send(:add_mutation, offset: 13, length: 1, replacement: "nil", node: node,
                                   skip_unparseable: true)

      expect(operator.mutations.map(&:parse_status)).to eq([:ok])
    end

    it "returns the mutation it recorded" do
      operator = build_operator

      result = operator.send(:add_mutation, offset: 13, length: 1, replacement: "nil", node: node)

      expect(result).to eq(operator.mutations.first)
    end

    it "returns nil when the mutation is skipped" do
      operator = build_operator

      result = operator.send(:add_mutation, offset: 8, length: 1, replacement: "nil", node: node,
                                            skip_unparseable: true)

      expect(result).to be_nil
    end
  end

  # Prism takes some patterns Ruby does not compile, and which ones changes
  # between its releases; the verdict is Ruby's either way.
  describe "a mutation inside a regexp literal" do
    let(:tmpfile) do
      file = Tempfile.new(["regexp", ".rb"])
      file.write(source)
      file.close
      file
    end
    let(:operator_class) do
      Class.new(described_class) do
        def visit_regular_expression_node(node)
          offset = node.location.start_offset + node.slice.index("Alpha")
          add_mutation(offset: offset, length: 5, replacement: "Digit", node: node)
          add_mutation(offset: offset, length: 5, replacement: "Foo", node: node)
          add_mutation(offset: offset, length: 5, replacement: "Bar", node: node, skip_unparseable: true)
        end
      end
    end
    let(:outcomes) do
      subject = Evilution::AST::Parser.new.call(tmpfile.path).first
      operator_class.new.call(subject).map { |mutation| [mutation.mutated_source[/\{(\w+)\}/, 1], mutation.parse_status] }
    end

    after { tmpfile.unlink }

    context "when the method alone proves the file parses" do
      let(:source) { "def word?(v)\n  v.match?(/\\p{Alpha}/)\nend\n" }

      it "is unparseable when Ruby refuses the pattern" do
        expect(outcomes).to eq([["Digit", :ok], ["Foo", :unparseable]])
      end
    end

    context "when the whole file is parsed" do
      let(:source) { "def word?(v) = v.match?(/\\p{Alpha}/)\n" }

      it "is unparseable when Ruby refuses the pattern" do
        expect(outcomes).to eq([["Digit", :ok], ["Foo", :unparseable]])
      end
    end

    context "when an operator is at work inside an interpolation" do
      let(:outcomes) do
        subject = Evilution::AST::Parser.new.call(tmpfile.path).first
        operator_class.new.call(subject).map { |mutation| [mutation.mutated_source[%r{/.+/}], mutation.parse_status] }
      end

      context "with an operator that drops what does not parse" do
        let(:operator_class) { Evilution::Mutator::Operator::BooleanOperandPromotion }
        let(:source) { "def word?(v, x)\n  v.match?(/(?<!\#{x && \"a+\"})c/)\nend\n" }

        it "keeps only the mutation Ruby compiles" do
          expect(outcomes).to eq([["/(?<!\#{x})c/", :ok]])
        end
      end

      context "with an operator that reports what does not parse" do
        let(:operator_class) { Evilution::Mutator::Operator::StringLiteral }
        let(:source) { "def word?(v)\n  v.match?(/\\p{\#{\"Al\"}pha}/)\nend\n" }

        it "is unparseable when Ruby refuses the pattern" do
          expect(outcomes).to eq([["/\\p{\#{\"\"}pha}/", :unparseable], ["/\\p{\#{nil}pha}/", :ok]])
        end
      end
    end
  end

  describe "#build_eval_source" do
    let(:operator) do
      op = described_class.new
      op.instance_variable_set(:@subject, double("Subject", file_path: "x.rb", kind: :method, concern_hook?: false))
      op
    end

    it "returns the raw mutated source for unparseable surgery" do
      surgery = Evilution::AST::SourceSurgeon.apply("a = 1\n", offset: 0, length: 1, replacement: "@")

      expect(surgery).not_to be_ok
      expect(operator.send(:build_eval_source, surgery, 0)).to eq(surgery.source)
    end

    it "returns a neutralized String for parseable surgery" do
      surgery = Evilution::AST::SourceSurgeon.apply("a = 1\n", offset: 4, length: 1, replacement: "2")

      result = operator.send(:build_eval_source, surgery, 4)

      expect(result).to be_a(String)
      expect(result).to eq("a = 2\n")
    end

    context "with a preloaded file of methods" do
      let(:source) do
        <<~RUBY
          class Order
            has_many :lines
            memoize def tax
              1
            end

            def total(items)
              items.sum { |item| item * 2 }
            end

            def report
              class << self
                helper 4
              end
              3
            end

            def self.label = 5
            validates :total, message: <<~TXT
              6
            TXT
          end
        RUBY
      end
      let(:tmpfile) do
        file = Tempfile.new(["methods", ".rb"])
        file.write(source)
        file.close
        file
      end
      let(:operator_class) do
        Class.new(described_class) do
          def visit_integer_node(node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0",
                         node: node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0)",
                         node: node)
            super
          end
        end
      end
      let(:subjects) { Evilution::AST::Parser.new.call(tmpfile.path) }
      let(:mutations) { subjects.flat_map { |subject| operator_class.new.call(subject) } }
      let(:neutralizer) { Evilution::Integration::Loading::BodyCallNeutralizer.new }

      before do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set[File.expand_path(tmpfile.path)]
        described_class.clear_parse_cache!
      end

      after do
        Evilution::Integration::Loading::BodyCallNeutralizer.reset_preload_snapshot!
        described_class.clear_parse_cache!
        tmpfile.unlink
      end

      it "gives every mutation the status and eval source the whole mutated file gives" do
        expect(mutations.length).to eq(10)
        mutations.each do |mutation|
          parses = Evilution::AST::SyntaxCheck.valid?(mutation.mutated_source)
          expected = parses ? neutralizer.call(mutation.mutated_source, file_path: tmpfile.path) : mutation.mutated_source

          expect([mutation.parse_status, mutation.eval_source]).to eq([parses ? :ok : :unparseable, expected]),
                                                                   "#{mutation.subject.name}: #{mutation.mutated_slice}"
        end
      end

      it "parses neither the mutated file nor its neutralization for a mutation inside a method" do
        subject = subjects.find { |s| s.name == "Order#total" }
        allow(Evilution::AST::SyntaxCheck).to receive(:valid?).and_call_original
        allow(Evilution::Integration::Loading::BodyCallNeutralizer).to receive(:new).and_return(neutralizer)
        allow(neutralizer).to receive(:call).and_call_original

        mutation = operator_class.new.call(subject).first

        expect(mutation.eval_source).to include("items.sum { |item| item * 0 }")
        expect(Evilution::AST::SyntaxCheck).not_to have_received(:valid?).with(mutation.mutated_source)
        expect(neutralizer).not_to have_received(:call)
      end

      it "parses the whole mutated file when the method does not parse alone" do
        subject = subjects.find { |s| s.name == "Order#total" }
        allow(Evilution::AST::SyntaxCheck).to receive(:valid?).and_call_original

        unparseable = operator_class.new.call(subject).find(&:unparseable?)

        expect(unparseable.mutated_slice).to include("item * 0)")
        expect(Evilution::AST::SyntaxCheck).to have_received(:valid?).with(unparseable.mutated_source)
      end

      it "neutralizes the mutated file when a class-body call holds the method" do
        subject = subjects.find { |s| s.name == "Order#tax" }
        allow(Evilution::Integration::Loading::BodyCallNeutralizer).to receive(:new).and_return(neutralizer)
        allow(neutralizer).to receive(:call).and_call_original

        mutation = operator_class.new.call(subject).first

        expect(mutation).to have_attributes(parse_status: :ok)
        expect(neutralizer).to have_received(:call).with(mutation.mutated_source, file_path: tmpfile.path)
      end

      it "neutralizes the mutated file when the method holds a class body" do
        subject = subjects.find { |s| s.name == "Order#report" }
        allow(Evilution::Integration::Loading::BodyCallNeutralizer).to receive(:new).and_return(neutralizer)
        allow(neutralizer).to receive(:call).and_call_original

        mutation = operator_class.new.call(subject).first

        expect(neutralizer).to have_received(:call).with(mutation.mutated_source, file_path: tmpfile.path)
        expect(mutation.eval_source).to include("    ()\n")
      end
    end

    context "with a preloaded file of scope declarations" do
      let(:source) do
        <<~RUBY
          class Order
            scope :paid, -> { where(paid: true) }
            scope :open, -> { where(open: nil) }
          end
        RUBY
      end
      let(:tmpfile) do
        file = Tempfile.new(["scopes", ".rb"])
        file.write(source)
        file.close
        file
      end
      let(:operator_class) do
        Class.new(described_class) do
          def visit_nil_node(node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "true",
                         node: node)
          end
        end
      end

      before do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set[File.expand_path(tmpfile.path)]
      end

      after do
        Evilution::Integration::Loading::BodyCallNeutralizer.reset_preload_snapshot!
        tmpfile.unlink
      end

      let(:lambda_node) { Prism.parse(source).value.statements.body.first.body.body.last.arguments.arguments.last }

      def mutation_for(kind, concern_hook: false)
        subject = Evilution::Subject.new(name: "Order.open", file_path: tmpfile.path, line_number: 3,
                                         source: "", node: lambda_node, kind: kind, concern_hook: concern_hook)
        operator_class.new.call(subject).first
      end

      def eval_source_for(kind)
        mutation_for(kind).eval_source
      end

      it "builds each subject's sources for that subject when one operator mutates several" do
        operator = operator_class.new
        subject_of = lambda do |kind|
          Evilution::Subject.new(name: "Order.open", file_path: tmpfile.path, line_number: 3,
                                 source: "", node: lambda_node, kind: kind)
        end
        operator.call(subject_of.call(:method))

        expect(operator.call(subject_of.call(:scope)).first.eval_source).to eq(eval_source_for(:scope))
      end

      it "keeps the scope declaration a scope subject's mutation is in" do
        expect(eval_source_for(:scope))
          .to eq("class Order\n  ()\n  scope :open, -> { where(open: true) }\nend\n")
      end

      it "neutralizes every class-body call for a method subject" do
        expect(eval_source_for(:method)).to eq("class Order\n  ()\n  ()\nend\n")
      end

      it "keeps what a subject written in a concern's hook block is in, whatever its kind" do
        mutation = mutation_for(:method, concern_hook: true)

        expect(mutation.eval_source).to eq(eval_source_for(:scope))
        expect(mutation.restore_source).to eq(mutation_for(:scope).restore_source)
      end

      it "gives a scope subject's mutation the original declaration to restore" do
        expect(mutation_for(:scope).restore_source)
          .to eq("class Order\n  ()\n  scope :open, -> { where(open: nil) }\nend\n")
      end

      it "gives a method subject's mutation the original file to restore, class-body calls neutralized" do
        expect(mutation_for(:method).restore_source).to eq("class Order\n  ()\n  ()\nend\n")
      end

      it "shares one restore source between the mutations of a file" do
        expect(mutation_for(:method).restore_source).to equal(mutation_for(:method).restore_source)
      end

      it "freezes the shared restore source" do
        expect(mutation_for(:method).restore_source).to be_frozen
      end

      it "leaves a method subject's restore source whole for a file the parent never loaded" do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set.new
        described_class.clear_parse_cache!

        expect(mutation_for(:method).restore_source).to eq(source)
      end

      it "builds the restore source anew when the file has changed" do
        mutation_for(:method)
        changed = source.sub("scope :paid, -> { where(paid: true) }", "scope :sent, -> { where(sent: true) }")
        File.write(tmpfile.path, changed)
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set.new

        expect(mutation_for(:method).restore_source).to eq(changed)
      end

      it "neutralizes the file again once the caches are cleared" do
        first = mutation_for(:method).restore_source
        described_class.clear_parse_cache!

        expect(mutation_for(:method).restore_source).to eq(first)
        expect(mutation_for(:method).restore_source).not_to equal(first)
      end

      it "leaves both sources whole for a file the parent never loaded" do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set.new
        mutation = mutation_for(:scope)

        expect([mutation.eval_source, mutation.restore_source])
          .to eq([source.sub("open: nil", "open: true"), source])
      end
    end

    context "with a preloaded file holding a callback declaration" do
      let(:source) do
        <<~RUBY
          class Order
            before_save :first
            validate :credit_limit,
                     if: -> { nil }
          end
        RUBY
      end
      let(:tmpfile) do
        file = Tempfile.new(["callbacks", ".rb"])
        file.write(source)
        file.close
        file
      end
      let(:operator_class) do
        Class.new(described_class) do
          def visit_nil_node(node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "true",
                         node: node)
          end
        end
      end
      let(:declaration) { Prism.parse(source).value.statements.body.first.body.body.last }
      let(:mutation) do
        subject = Evilution::Subject.new(
          name: "Order.validate(:credit_limit)", file_path: tmpfile.path, line_number: 3,
          source: declaration.slice, node: declaration.arguments.arguments.last.elements.first.value, kind: :callback
        )
        operator_class.new.call(subject).first
      end
      let(:helper) do
        "::Evilution::Integration::Loading::CallbackRedeclaration.call(self, __FILE__, 3..4, #{declaration.slice.dump}, binding)"
      end

      before do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set[File.expand_path(tmpfile.path)]
      end

      after do
        Evilution::Integration::Loading::BodyCallNeutralizer.reset_preload_snapshot!
        tmpfile.unlink
      end

      it "re-declares the mutated declaration in place, over the lines it was loaded from" do
        expect(mutation.eval_source).to eq(<<~RUBY)
          class Order
            ()
            #{helper} { validate :credit_limit,
                     if: -> { true } }
          end
        RUBY
      end

      it "restores the original declaration the same way" do
        expect(mutation.restore_source).to eq(<<~RUBY)
          class Order
            ()
            #{helper} { validate :credit_limit,
                     if: -> { nil } }
          end
        RUBY
      end
    end

    context "with a preloaded file holding an aasm machine" do
      let(:source) do
        <<~RUBY
          class Order
            aasm do
              state :paid
              event :ship, guard: -> { nil } do
                transitions from: :paid, to: :paid
              end
            end
          end
        RUBY
      end
      let(:tmpfile) do
        file = Tempfile.new(["machine", ".rb"])
        file.write(source)
        file.close
        file
      end
      let(:operator_class) do
        Class.new(described_class) do
          def visit_nil_node(node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "true",
                         node: node)
          end
        end
      end
      let(:guard_node) do
        event = Prism.parse(source).value.statements.body.first.body.body.first.block.body.body.last
        event.arguments.arguments.last.elements.first.value
      end
      let(:mutation) do
        subject = Evilution::Subject.new(name: "Order#ship", file_path: tmpfile.path, line_number: 4,
                                         source: "", node: guard_node, kind: :aasm)
        operator_class.new.call(subject).first
      end

      before do
        Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set[File.expand_path(tmpfile.path)]
      end

      after do
        Evilution::Integration::Loading::BodyCallNeutralizer.reset_preload_snapshot!
        tmpfile.unlink
      end

      it "re-runs only the mutated event" do
        expect(mutation.eval_source).to eq(<<~RUBY)
          class Order
            aasm do
              ()
              event :ship, guard: -> { true } do
                transitions from: :paid, to: :paid
              end
            end
          end
        RUBY
      end

      it "restores the original event" do
        expect(mutation.restore_source).to eq(source.sub("state :paid", "()"))
      end
    end
  end

  describe "#byteslice_source" do
    it "returns the requested byte range of the file source" do
      operator = described_class.new
      operator.instance_variable_set(:@file_source, "abcdefgh")

      expect(operator.send(:byteslice_source, 2, 3)).to eq("cde")
    end
  end

  describe "#slice_affected_lines" do
    def slice_for(file_source, mutated_source:, offset:, length:, replacement_bytesize:)
      operator = described_class.new
      operator.instance_variable_set(:@file_source, file_source)
      operator.send(
        :slice_affected_lines,
        mutated_source: mutated_source,
        offset: offset,
        length: length,
        replacement_bytesize: replacement_bytesize
      )
    end

    it "extends the mutated slice across a multi-line replacement" do
      slices = slice_for(
        "p 1\n",
        mutated_source: "p (\nA\n)\n",
        offset: 2,
        length: 1,
        replacement_bytesize: 5
      )

      expect(slices.original).to eq("p 1\n")
      expect(slices.mutated).to eq("p (\nA\n)\n")
    end

    it "slices a single line that has no trailing newline" do
      slices = slice_for(
        "value = 42",
        mutated_source: "value = 0",
        offset: 8,
        length: 2,
        replacement_bytesize: 1
      )

      expect(slices.original).to eq("value = 42")
      expect(slices.mutated).to eq("value = 0")
    end
  end

  describe ".operator_name with consecutive capitals" do
    it "splits an acronym prefix from the following word" do
      stub_const("Evilution::Mutator::Operator::ASTReplacement", Class.new(described_class))

      expect(Evilution::Mutator::Operator::ASTReplacement.operator_name).to eq("ast_replacement")
    end
  end

  describe ".parsed_tree_for" do
    around do |example|
      Evilution::AST::ParseCache.clear!
      example.run
      Evilution::AST::ParseCache.clear!
    end

    it "returns a parsed Prism program node" do
      tree = described_class.parsed_tree_for("a.rb", "x = 1\n")

      expect(tree).to be_a(Prism::ProgramNode)
    end

    it "returns the same cached tree object for an unchanged source" do
      first = described_class.parsed_tree_for("a.rb", "x = 1\n")
      second = described_class.parsed_tree_for("a.rb", "x = 1\n")

      expect(second).to equal(first)
    end

    it "shares the tree with the parse cache, by path" do
      tree = described_class.parsed_tree_for("a.rb", "x = 1\n")

      expect(Evilution::AST::ParseCache.tree_for("a.rb", "x = 1\n")).to equal(tree)
    end

    it "re-parses when the source for a path changes" do
      first = described_class.parsed_tree_for("a.rb", "x = 1\n")
      second = described_class.parsed_tree_for("a.rb", "y = 2\n")

      expect(second).not_to equal(first)
      expect(second).to be_a(Prism::ProgramNode)
    end
  end

  describe ".clear_parse_cache!" do
    around do |example|
      Evilution::AST::ParseCache.clear!
      example.run
      Evilution::AST::ParseCache.clear!
    end

    it "empties the cache so the next parse produces a fresh tree" do
      first = described_class.parsed_tree_for("a.rb", "x = 1\n")
      described_class.clear_parse_cache!
      second = described_class.parsed_tree_for("a.rb", "x = 1\n")

      expect(second).not_to equal(first)
    end

    it "forgets the regexp literals listed" do
      source = "/a/"
      listed = Evilution::AST::RegexpLiterals.of("a.rb", source)
      described_class.clear_parse_cache!

      expect(Evilution::AST::RegexpLiterals.of("a.rb", source)).not_to equal(listed)
      expect(Evilution::AST::RegexpLiterals.of("a.rb", source)).to be_a(Evilution::AST::RegexpLiterals)
    end

    it "forgets the class bodies walked, so no tree is kept past the run" do
      allow(Evilution::AST::ClassBody).to receive(:clear!).and_call_original

      described_class.clear_parse_cache!

      expect(Evilution::AST::ClassBody).to have_received(:clear!)
    end
  end
end
