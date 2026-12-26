# frozen_string_literal: true

RSpec.describe "Redeclaring scopes that share a heredoc opener line" do
  let(:path) { File.join(Dir.tmpdir, "heredoc_scope_pair.rb") }
  let(:namespace) { Module.new.tap { |mod| mod.module_eval(source, path) } }
  let(:scopes) { namespace.const_get(:ScopePair, false) }

  before do
    Evilution::Integration::Loading::BodyCallNeutralizer.preloaded_features = Set[path]
  end

  after do
    Evilution::Integration::Loading::BodyCallNeutralizer.reset_preload_snapshot!
  end

  let(:scope_subjects) do
    finder = Evilution::AST::SubjectFinder.new(source, path)
    finder.visit(Prism.parse(source).value)
    finder.subjects
  end

  def mutation_for(name)
    subject = scope_subjects.find { |entry| entry.name == "ScopePair.#{name}" }
    operator = Evilution::Mutator::Operator::IntegerLiteral.new
    operator.call(subject, file_source: source).find { |mutation| mutation.mutated_slice.include?("\#{0}") }
  end

  def scope_source(declarations)
    <<~RUBY + declarations + "end\n"
      class ScopePair
        def self.scope(name, handler)
          registrations << name
          define_singleton_method(name, handler)
        end

        def self.registrations
          @registrations ||= []
        end
    RUBY
  end

  shared_examples "isolated scope redeclaration" do
    { first: %W[0\n 42\n], second: %W[41\n 0\n] }.each do |name, expected|
      it "applies and restores only the #{name} scope" do
        mutation = mutation_for(name)
        expect([scopes.first, scopes.second]).to eq(%W[41\n 42\n])

        namespace.module_eval(mutation.eval_source, path)
        expect([scopes.first, scopes.second]).to eq(expected)
        expect(scopes.registrations).to eq([:first, :second, name])

        namespace.module_eval(mutation.restore_source, path)
        expect([scopes.first, scopes.second]).to eq(%W[41\n 42\n])
        expect(scopes.registrations).to eq([:first, :second, name, name])
      end
    end
  end

  context "when both calls end before their heredoc bodies" do
    let(:source) do
      scope_source(<<~'RUBY')
        scope :first, -> { String(<<~FIRST) }; scope :second, -> { String(<<~SECOND) }
          #{41}
        FIRST
          #{42}
        SECOND
      RUBY
    end

    include_examples "isolated scope redeclaration"

    it "neutralizes both scopes when neither is kept" do
      neutralized = Evilution::Integration::Loading::BodyCallNeutralizer.new.neutralization(source, file_path: path)
      namespace.module_eval(neutralized.source, path)

      expect(scopes.registrations).to eq(%i[first second])
      expect(neutralized.source.lines.size).to eq(source.lines.size)
    end
  end

  context "when the second call continues after the heredoc bodies" do
    let(:source) do
      scope_source(<<~'RUBY')
        scope :first, -> { String(<<~FIRST) }; scope(:second, -> { String(<<~SECOND) }
          #{41}
        FIRST
          #{42}
        SECOND
        )
      RUBY
    end

    include_examples "isolated scope redeclaration"
  end

  context "when a call with no heredoc continues after its sibling's heredoc" do
    let(:source) do
      scope_source(<<~'RUBY')
        scope :first, -> { String(<<~FIRST) }; scope(:second, -> { "#{42}\n" }
          #{41}
        FIRST
        )
      RUBY
    end

    include_examples "isolated scope redeclaration"
  end
end
