# frozen_string_literal: true

RSpec.describe Evilution::Mutator::Classes::Object::SendMutation do
  let(:fixture_path) { File.expand_path("../../../../support/fixtures/send_mutation.rb", __dir__) }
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
    it "replaces flat_map with map" do
      muts = mutations_for("using_flat_map")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include("[1, 2, 3].map {")
    end

    it "replaces map with flat_map" do
      muts = mutations_for("using_map")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".flat_map {")
    end

    it "replaces public_send with send" do
      muts = mutations_for("using_public_send")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".send(")
    end

    it "replaces send with public_send" do
      muts = mutations_for("using_send")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".public_send(")
    end

    it "replaces gsub with sub" do
      muts = mutations_for("using_gsub")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include('"hello world".sub(')
    end

    it "replaces sub with gsub" do
      muts = mutations_for("using_sub")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".gsub(")
    end

    it "replaces detect with find" do
      muts = mutations_for("using_detect")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".find {")
    end

    it "replaces find with detect" do
      muts = mutations_for("using_find")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".detect {")
    end

    it "replaces collect with map" do
      muts = mutations_for("using_collect")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".map {")
    end

    it "replaces each_with_object with inject" do
      muts = mutations_for("using_each_with_object")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".inject(")
    end

    it "replaces reverse_each with each" do
      muts = mutations_for("using_reverse_each")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".each {")
    end

    it "replaces length with size" do
      muts = mutations_for("using_length")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".size")
    end

    it "replaces size with length" do
      muts = mutations_for("using_size")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".length")
    end

    it "replaces values_at with fetch_values" do
      muts = mutations_for("using_values_at")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".fetch_values(")
    end

    it "replaces fetch_values with values_at" do
      muts = mutations_for("using_fetch_values")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".values_at(")
    end

    it "replaces sum with inject" do
      muts = mutations_for("using_sum")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".inject")
    end

    it "replaces inject with sum" do
      muts = mutations_for("using_inject")
      sum_mut = muts.find { |m| m.mutated_source.include?(".sum(") }

      expect(sum_mut).not_to be_nil
    end

    it "replaces count with size" do
      muts = mutations_for("using_count")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".size")
    end

    it "replaces select with filter" do
      muts = mutations_for("using_select")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".filter {")
    end

    it "replaces filter with select" do
      muts = mutations_for("using_filter")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".select {")
    end

    it "replaces to_s with to_i and to_str" do
      muts = mutations_for("using_to_s")

      expect(muts.map { |m| m.mutated_slice[/\.(to_\w+)/, 1] }).to contain_exactly("to_i", "to_str")
    end

    it "replaces to_i with to_s and to_int" do
      muts = mutations_for("using_to_i")

      expect(muts.map { |m| m.mutated_slice[/\.(to_\w+)/, 1] }).to contain_exactly("to_s", "to_int")
    end

    it "replaces to_f with to_i" do
      muts = mutations_for("using_to_f")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".to_i")
    end

    it "replaces to_a with to_h and to_ary" do
      muts = mutations_for("using_to_a")

      expect(muts.map { |m| m.mutated_slice[/\.(to_\w+)/, 1] }).to contain_exactly("to_h", "to_ary")
    end

    it "replaces to_h with to_a and to_hash" do
      muts = mutations_for("using_to_h")

      expect(muts.map { |m| m.mutated_slice[/\.(to_\w+)/, 1] }).to contain_exactly("to_a", "to_hash")
    end

    it "replaces downcase with upcase" do
      muts = mutations_for("using_downcase")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".upcase")
    end

    it "replaces upcase with downcase" do
      muts = mutations_for("using_upcase")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".downcase")
    end

    it "replaces strip with lstrip and rstrip" do
      muts = mutations_for("using_strip")

      expect(muts.length).to eq(2)
      replacements = muts.map(&:mutated_source)
      expect(replacements).to include(a_string_including(".lstrip"))
      expect(replacements).to include(a_string_including(".rstrip"))
    end

    it "replaces lstrip with strip" do
      muts = mutations_for("using_lstrip")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".strip")
    end

    it "replaces rstrip with strip" do
      muts = mutations_for("using_rstrip")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".strip")
    end

    it "replaces chomp with chop" do
      muts = mutations_for("using_chomp")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".chop")
    end

    it "replaces chop with chomp" do
      muts = mutations_for("using_chop")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include(".chomp")
    end

    it "handles nested calls with multiple replaceable methods" do
      muts = mutations_for("using_flat_map_and_map")

      expect(muts.length).to eq(2)
      replacements = muts.map(&:mutated_source)
      expect(replacements).to include(
        a_string_including(".map { |x|"),
        a_string_including(".flat_map { |y|")
      )
    end

    def mutated_selectors(src)
      tmpfile = Tempfile.new(["send_mutation", ".rb"])
      tmpfile.write("def t(x)\n  #{src}\nend\n")
      tmpfile.flush
      subjects = Evilution::AST::Parser.new.call(tmpfile.path)
      subjects.flat_map { |s| described_class.new.call(s) }.map { |m| m.mutated_slice.strip }
    ensure
      tmpfile.close
      tmpfile.unlink
    end

    # String handling and coercion boundaries (EV-tsi4.26), predicate and
    # numeric pairs (EV-tsi4.23).
    {
      bytes: %w[chars], chars: %w[bytes],
      start_with?: %w[end_with?], end_with?: %w[start_with?],
      ceil: %w[floor], floor: %w[ceil],
      round: %w[floor ceil], truncate: %w[floor],
      transform_keys: %w[transform_values], transform_values: %w[transform_keys],
      append: %w[prepend], prepend: %w[append],
      reverse_merge: %w[merge],
      to_s: %w[to_i to_str], to_i: %w[to_s to_int],
      to_a: %w[to_h to_ary], to_h: %w[to_a to_hash],
      even?: %w[odd?], odd?: %w[even?], zero?: %w[nonzero?],
      negative?: %w[positive?], positive?: %w[negative?],
      pred: %w[succ], succ: %w[pred],
      is_a?: %w[instance_of?], kind_of?: %w[instance_of?]
    }.each do |selector, replacements|
      it "replaces #{selector} with #{replacements.join(" and ")}" do
        expect(mutated_selectors("x.#{selector}")).to match_array(replacements.map { |r| "x.#{r}" })
      end
    end

    # Rounding mode is what money and precision code most often leaves
    # unasserted; truncate and floor part only for negative numbers.
    it "keeps the precision argument when swapping a rounding mode" do
      expect(mutated_selectors("x.round(2)")).to match_array(["x.floor(2)", "x.ceil(2)"])
      expect(mutated_selectors("x.truncate(1)")).to eq(["x.floor(1)"])
    end

    it "replaces method with public_method when called with a method name" do
      expect(mutated_selectors("x.method(:save)")).to eq(["x.public_method(:save)"])
    end

    # `request.method` is an HTTP-verb accessor, not Object#method.
    it "leaves a zero-argument method call alone" do
      expect(mutated_selectors("request.method")).to be_empty
    end

    it "leaves method with more than one argument alone" do
      expect(mutated_selectors("x.method(:a, :b)")).to be_empty
    end

    it "keeps method out of the table symbol block-passes read, where it is always called without arguments" do
      expect(described_class::REPLACEMENTS).not_to have_key(:method)
    end

    it "skips bare method calls without receiver" do
      muts = mutations_for("bare_method_call")

      expect(muts).to be_empty
    end

    it "still visits a replaceable call nested inside a receiverless call" do
      # `puts items.map { ... }`: `puts` has no receiver so the operator
      # bails on it, but it must keep traversing so the nested `items.map`
      # call is still mutated to `flat_map`.
      muts = mutations_for("receiverless_wrapping_call")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include("puts items.flat_map {")
    end

    it "still visits a nested call when a replaceable-named call has no receiver" do
      # `flat_map { items.flat_map { ... } }`: the outer `flat_map` has a
      # replaceable name but no receiver, so the operator bails on it — yet it
      # must keep traversing so the nested `items.flat_map` is still mutated.
      muts = mutations_for("receiverless_named_call_wrapping")

      expect(muts.length).to eq(1)
      expect(muts.first.mutated_source).to include("flat_map { items.map {")
    end

    it "produces valid Ruby for all mutations" do
      subjects_from_fixture.each do |subj|
        muts = described_class.new.call(subj)
        muts.each do |mutation|
          result = Prism.parse(mutation.mutated_source)
          expect(result.errors).to be_empty,
                                   "Invalid Ruby produced for #{subj.name}: #{result.errors.map(&:message)}"
        end
      end
    end

    it "sets correct operator_name" do
      muts = mutations_for("using_flat_map")

      muts.each do |mutation|
        expect(mutation.operator_name).to eq("send_mutation")
      end
    end
  end
end
