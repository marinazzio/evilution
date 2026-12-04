# frozen_string_literal: true

require "evilution/ast/parser"
require "evilution/mutator/syntax/pattern/pattern_matching_array"

RSpec.describe Evilution::Mutator::Syntax::Pattern::PatternMatchingArray do
  let(:parser) { Evilution::AST::Parser.new }
  let(:fixture_path) { File.expand_path("../../../../support/fixtures/pattern_matching_array.rb", __dir__) }
  let(:subjects) { parser.call(fixture_path) }

  def mutations_for(method_name)
    subject_obj = subjects.find { |s| s.name.include?(method_name) }
    raise "Subject not found: #{method_name}" unless subject_obj

    described_class.new.call(subject_obj)
  end

  describe "#call" do
    context "with array patterns" do
      it "removes each element from a multi-element array pattern" do
        mutations = mutations_for("typed_array")

        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[String, Symbol\]/),
          a_string_matching(/in \[Integer, Symbol\]/),
          a_string_matching(/in \[Integer, String\]/)
        )
      end

      it "replaces each element with wildcard" do
        mutations = mutations_for("typed_array")

        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[_, String, Symbol\]/),
          a_string_matching(/in \[Integer, _, Symbol\]/),
          a_string_matching(/in \[Integer, String, _\]/)
        )
      end

      it "produces 6 mutations for a 3-element array pattern" do
        mutations = mutations_for("typed_array")

        expect(mutations.length).to eq(6)
      end

      it "handles array with rest element" do
        mutations = mutations_for("array_with_rest")

        expect(mutations.length).to eq(4)
        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[2, \*rest\]/),
          a_string_matching(/in \[1, \*rest\]/)
        )
      end

      it "handles array with post elements" do
        mutations = mutations_for("array_with_posts")

        expect(mutations.length).to eq(4)
        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[\*rest, String\]/),
          a_string_matching(/in \[\*rest, Integer\]/)
        )
      end

      it "only produces wildcard replacement for single-element array" do
        mutations = mutations_for("single_element_array")

        expect(mutations.length).to eq(1)
        expect(mutations.first.mutated_source).to match(/in \[_\]/)
      end
    end

    context "with find patterns" do
      it "replaces required element with wildcard" do
        mutations = mutations_for("find_pattern")

        expect(mutations.length).to eq(1)
        expect(mutations.first.mutated_source).to match(/in \[\*, _, \*\]/)
      end

      it "does not produce removal for single-required find pattern" do
        mutations = mutations_for("find_pattern")

        expect(mutations.length).to eq(1)
      end

      it "removes and wildcards elements in multi-required find pattern" do
        mutations = mutations_for("find_pattern_multiple")

        expect(mutations.length).to eq(4)
      end

      it "keeps the trailing rest splat when removing a find-pattern element" do
        mutations = mutations_for("find_pattern_multiple")

        # Removal of one required must preserve both bounding splats and the
        # other required element.
        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[\*, String => b, \*\]/),
          a_string_matching(/in \[\*, Integer => a, \*\]/)
        )
      end

      it "wildcards exactly one element per mutation in a multi-required find pattern" do
        mutations = mutations_for("find_pattern_multiple")

        # Each wildcard mutation must replace a single element, not all of them.
        expect(mutations.map(&:mutated_source)).to include(
          a_string_matching(/in \[\*, _, String => b, \*\]/),
          a_string_matching(/in \[\*, Integer => a, _, \*\]/)
        )
        expect(mutations.map(&:mutated_source)).not_to include(
          a_string_matching(/in \[\*, _, _, \*\]/)
        )
      end
    end

    def mutations_from_source(src)
      tmpfile = Tempfile.new(["pma_nested", ".rb"])
      tmpfile.write(src)
      tmpfile.close
      nested_subjects = parser.call(tmpfile.path)
      nested_subjects.flat_map { |s| described_class.new.call(s) }
    ensure
      tmpfile.unlink if tmpfile
    end

    {
      "Point(x, y)" => ["Point(y)", "Point(_, y)", "Point(x)", "Point(x, _)"],
      "Point[x, y]" => ["Point[y]", "Point[_, y]", "Point[x]", "Point[x, _]"],
      "::Geometry::Point[x, y]" => ["::Geometry::Point[y]", "::Geometry::Point[_, y]", "::Geometry::Point[x]", "::Geometry::Point[x, _]"],
      "Point[x, *rest, y]" => ["Point[*rest, y]", "Point[_, *rest, y]", "Point[x, *rest]", "Point[x, *rest, _]"],
      "Point[*, x, *]" => ["Point[*, _, *]"]
    }.each do |pattern, expected|
      it "preserves the constant and delimiters in #{pattern}" do
        mutations = mutations_from_source("def m(v)\n  case v\n  in #{pattern}\n    1\n  end\nend\n")

        expect(mutations.map { |mutation| mutation.mutated_source.lines.find { |line| line.include?("in ") }.strip }).to match_array(
          expected.map { |replacement| "in #{replacement}" }
        )
        mutations.each { |mutation| expect(Prism.parse(mutation.mutated_source).errors).to be_empty }
      end
    end

    # A pattern written without brackets has no delimiters of its own to keep,
    # so the mutant gets square brackets.
    it "brackets a pattern written without delimiters" do
      mutations = mutations_from_source("def m(v)\n  case v\n  in Integer, String\n    1\n  end\nend\n")

      expect(mutations.map { |mutation| mutation.mutated_source.lines.find { |line| line.include?("in ") }.strip }).to match_array(
        ["in [String]", "in [_, String]", "in [Integer]", "in [Integer, _]"]
      )
      mutations.each { |mutation| expect(Prism.parse(mutation.mutated_source).errors).to be_empty }
    end

    it "preserves constants while descending into a nested deconstruct pattern" do
      mutations = mutations_from_source("def m(v)\n  case v\n  in Outer[Point(x, y), z]\n    1\n  end\nend\n")

      expect(mutations.map(&:mutated_source)).to include(
        a_string_matching(/in Outer\[Point\(_, y\), z\]/),
        a_string_matching(/in Outer\[Point\(x, _\), z\]/)
      )
      mutations.each { |mutation| expect(Prism.parse(mutation.mutated_source).errors).to be_empty }
    end

    it "keeps the type check when wildcarding a deconstruct element" do
      mutations = mutations_from_source("def m(v)\n  case v\n  in Point[x, y]\n    1\n  end\nend\n")
      mutation = mutations.find { |candidate| candidate.mutated_source.include?("_, y") }
      namespace = Module.new
      point_class = Class.new { define_method(:deconstruct) { [1, 2] } }
      namespace.const_set(:Point, point_class)
      namespace.module_eval(mutation.mutated_source)
      receiver = Class.new { include namespace }.new

      expect(receiver.m(point_class.new)).to eq(1)
      expect { receiver.m([1, 2]) }.to raise_error(NoMatchingPatternError)
    end

    it "descends into an array pattern nested inside another array pattern" do
      mutations = mutations_from_source(
        "def m(v)\n  case v\n  in [[Integer, String], Symbol]\n    1\n  end\nend\n"
      )

      # The inner [Integer, String] pattern is only reachable via recursion.
      expect(mutations.map(&:mutated_source)).to include(
        a_string_matching(/in \[\[_, String\], Symbol\]/),
        a_string_matching(/in \[\[Integer, _\], Symbol\]/)
      )
    end

    it "descends into an array pattern nested inside a find pattern element" do
      mutations = mutations_from_source(
        "def m(v)\n  case v\n  in [*, [Integer, String] => x, *]\n    1\n  end\nend\n"
      )

      # The inner [Integer, String] pattern is only reachable via recursion
      # through the find-pattern visitor.
      expect(mutations.map(&:mutated_source)).to include(
        a_string_matching(/\[_, String\] => x/),
        a_string_matching(/\[Integer, _\] => x/)
      )
    end

    it "produces no mutations for non-array patterns" do
      mutations = mutations_for("no_array_pattern")

      expect(mutations).to be_empty
    end

    it "produces valid Ruby for all mutations" do
      subjects.each do |subject_obj|
        mutations = described_class.new.call(subject_obj)
        mutations.each do |mutation|
          result = Prism.parse(mutation.mutated_source)
          expect(result.errors).to be_empty,
                                   "Invalid Ruby from #{subject_obj.name}: #{mutation.mutated_source}"
        end
      end
    end

    it "sets correct operator_name" do
      mutations = mutations_for("typed_array")

      expect(mutations.first.operator_name).to eq("pattern_matching_array")
    end
  end
end
