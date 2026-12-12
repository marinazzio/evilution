# frozen_string_literal: true

RSpec.describe Evilution::Mutator::Registry do
  let(:registry) { described_class.new }

  describe ".default" do
    it "returns a registry pre-loaded with all operators" do
      default_registry = described_class.default

      expect(default_registry).to be_a(described_class)
      expect(default_registry.operator_count).to eq(155)
    end

    it "registers the expected operator classes in order" do
      default_registry = described_class.default
      operators = default_registry.operators

      expected_operators = [
        Evilution::Mutator::Modules::Comparable::ComparisonReplacement,
        Evilution::Mutator::Classes::Numeric::ArithmeticReplacement,
        Evilution::Mutator::Syntax::Logical::BooleanOperatorReplacement,
        Evilution::Mutator::Syntax::Logical::BooleanOperandPromotion,
        Evilution::Mutator::Syntax::Logical::BooleanExpressionToNil,
        Evilution::Mutator::Syntax::Logical::BooleanLiteralReplacement,
        Evilution::Mutator::Classes::NilClass::NilReplacement,
        Evilution::Mutator::Classes::Integer::IntegerLiteral,
        Evilution::Mutator::Classes::Float::FloatLiteral,
        Evilution::Mutator::Classes::Complex::ComplexLiteral,
        Evilution::Mutator::Classes::Rational::RationalLiteral,
        Evilution::Mutator::Classes::String::StringLiteral,
        Evilution::Mutator::Classes::Array::ArrayLiteral,
        Evilution::Mutator::Classes::Hash::HashLiteral,
        Evilution::Mutator::Classes::Symbol::SymbolLiteral,
        Evilution::Mutator::Syntax::If::ConditionalNegation,
        Evilution::Mutator::Syntax::If::ConditionalBranch,
        Evilution::Mutator::Syntax::If::IfBranchSwap,
        Evilution::Mutator::Syntax::Statement::LastExpressionRemoval,
        Evilution::Mutator::Syntax::Statement::StatementDeletion,
        Evilution::Mutator::Syntax::Def::MethodBodyReplacement,
        Evilution::Mutator::Syntax::Logical::NegationInsertion,
        Evilution::Mutator::Syntax::Return::ReturnValueRemoval,
        Evilution::Mutator::Modules::Enumerable::CollectionReplacement,
        Evilution::Mutator::Syntax::Call::ArgumentMethodCallReplacement,
        Evilution::Mutator::Syntax::Call::MethodCallRemoval,
        Evilution::Mutator::Syntax::Call::ArgumentRemoval,
        Evilution::Mutator::Syntax::Block::BlockRemoval,
        Evilution::Mutator::Syntax::Block::BlockPassRemoval,
        Evilution::Mutator::Syntax::If::ConditionalFlip,
        Evilution::Mutator::Classes::Range::RangeReplacement,
        Evilution::Mutator::Classes::Regexp::RegexpMutation,
        Evilution::Mutator::Classes::Regexp::RegexSimplification,
        Evilution::Mutator::Syntax::Call::ReceiverReplacement,
        Evilution::Mutator::Classes::Object::SendMutation,
        Evilution::Mutator::Syntax::Call::ArgumentNilSubstitution,
        Evilution::Mutator::Syntax::Assignment::CompoundAssignment,
        Evilution::Mutator::Classes::Module::MixinRemoval,
        Evilution::Mutator::Classes::Class::SuperclassRemoval,
        Evilution::Mutator::Syntax::Variable::LocalVariableAssignment,
        Evilution::Mutator::Syntax::Variable::InstanceVariableWrite,
        Evilution::Mutator::Syntax::Variable::ClassVariableWrite,
        Evilution::Mutator::Syntax::Variable::GlobalVariableWrite,
        Evilution::Mutator::Classes::Exception::RescueRemoval,
        Evilution::Mutator::Classes::Exception::RescueBodyReplacement,
        Evilution::Mutator::Classes::Exception::InlineRescue,
        Evilution::Mutator::Classes::Exception::EnsureRemoval,
        Evilution::Mutator::Syntax::Control::BreakStatement,
        Evilution::Mutator::Syntax::Control::NextStatement,
        Evilution::Mutator::Syntax::Control::RedoStatement,
        Evilution::Mutator::Syntax::Call::BangMethod,
        Evilution::Mutator::Classes::Integer::BitwiseReplacement,
        Evilution::Mutator::Classes::Integer::BitwiseComplement,
        Evilution::Mutator::Syntax::Super::ZsuperRemoval,
        Evilution::Mutator::Syntax::Super::ExplicitSuperMutation,
        Evilution::Mutator::Syntax::Index::IndexToAt,
        Evilution::Mutator::Syntax::Index::IndexToFetch,
        Evilution::Mutator::Syntax::Index::IndexToDig,
        Evilution::Mutator::Syntax::Index::IndexAssignmentRemoval,
        Evilution::Mutator::Syntax::Pattern::PatternMatchingGuard,
        Evilution::Mutator::Syntax::Pattern::PatternMatchingAlternative,
        Evilution::Mutator::Syntax::Pattern::PatternMatchingArray,
        Evilution::Mutator::Syntax::Def::CollectionReturn,
        Evilution::Mutator::Syntax::Def::ScalarReturn,
        Evilution::Mutator::Syntax::Def::KeywordArgument,
        Evilution::Mutator::Syntax::Assignment::MultipleAssignment,
        Evilution::Mutator::Syntax::Block::YieldStatement,
        Evilution::Mutator::Syntax::Splat::SplatOperator,
        Evilution::Mutator::Syntax::Defined::DefinedCheck,
        Evilution::Mutator::Classes::Regexp::RegexCapture,
        Evilution::Mutator::Syntax::While::LoopFlip,
        Evilution::Mutator::Syntax::While::LoopBodyToRaise,
        Evilution::Mutator::Syntax::Def::MethodBodyToRaise,
        Evilution::Mutator::Syntax::Def::MethodBodyToSuper,
        Evilution::Mutator::Syntax::Def::TypedDefaultReturn,
        Evilution::Mutator::Syntax::Block::BlockParameterDrop,
        Evilution::Mutator::Syntax::Def::OptionalParameterToRequired,
        Evilution::Mutator::Syntax::Def::OptionalDefaultInjection,
        Evilution::Mutator::Syntax::Block::BlockDestructuringExpansion,
        Evilution::Mutator::Syntax::Super::ForwardingSuperToExplicit,
        Evilution::Mutator::Classes::String::StringInterpolation,
        Evilution::Mutator::Classes::Exception::RetryRemoval,
        Evilution::Mutator::Syntax::Case::CaseWhen,
        Evilution::Mutator::Syntax::Case::CaseIn,
        Evilution::Mutator::Syntax::Pattern::PatternPredicate,
        Evilution::Mutator::Syntax::Logical::PredicateReplacement,
        Evilution::Mutator::Modules::Comparable::EqualityToIdentity,
        Evilution::Mutator::Classes::Proc::LambdaBody,
        Evilution::Mutator::Syntax::Begin::BeginUnwrap,
        Evilution::Mutator::Syntax::Block::BlockParamRemoval,
        Evilution::Mutator::Syntax::Call::CallToNil,
        Evilution::Mutator::Syntax::Call::SafeNavigationRemoval,
        Evilution::Mutator::Syntax::Call::AttributeWriteToRead,
        Evilution::Mutator::Syntax::Call::ArgumentPropagation,
        Evilution::Mutator::Syntax::Call::ArgumentListRemoval,
        Evilution::Mutator::Classes::Symbol::SymbolToProcReplacement,
        Evilution::Mutator::Classes::Object::DynamicDispatchResolution,
        Evilution::Mutator::Syntax::Call::KeywordArgumentRemoval,
        Evilution::Mutator::Syntax::Logical::DoubleNegationRemoval,
        Evilution::Mutator::Classes::Regexp::RegexpAnchorToPredicate,
        Evilution::Mutator::Modules::Enumerable::ReduceToSum,
        Evilution::Mutator::Classes::Array::ArrayCoercionToLiteral,
        Evilution::Mutator::Classes::Integer::ToIToInteger,
        Evilution::Mutator::Syntax::Call::CoercionEmptying,
        Evilution::Mutator::Classes::Module::ConstGetToConstantPath,
        Evilution::Mutator::Classes::Proc::ProcToLambda,
        Evilution::Mutator::Classes::Hash::DigToFetchChain,
        Evilution::Mutator::Modules::Comparable::InequalityToNegatedIdentity,
        Evilution::Mutator::Syntax::Call::BinaryOperandPromotion,
        Evilution::Mutator::Classes::Object::ReceiverConstructorSwap,
        Evilution::Mutator::Syntax::Block::BlockBodyToNil,
        Evilution::Mutator::Syntax::Block::BlockBodyToRaise,
        Evilution::Mutator::Syntax::Block::BlockBodyPromotion,
        Evilution::Mutator::Classes::Data::DataStructMember,
        Evilution::Mutator::Syntax::Pattern::PinOperatorRemoval,
        Evilution::Mutator::Syntax::Pattern::RightwardAssignment,
        Evilution::Mutator::Syntax::Block::NumberedParameterSwap,
        Evilution::Mutator::Syntax::Call::ForwardedArgumentDrop,
        Evilution::Mutator::Syntax::Pattern::PatternWildcardWidening,
        Evilution::Mutator::Syntax::Case::NoMatchingPatternElse,
        Evilution::Mutator::Syntax::Call::ArgumentOrderPermutation,
        Evilution::Mutator::Syntax::Call::KeywordValueSwap,
        Evilution::Mutator::Modules::Comparable::ComparisonOperandSwap,
        Evilution::Mutator::Classes::Integer::IntegerDivisionToFdiv,
        Evilution::Mutator::Classes::Numeric::RoundHalfModeSwap,
        Evilution::Mutator::Classes::Numeric::OffByOneBoundary,
        Evilution::Mutator::Classes::String::FormatSpecifierSwap,
        Evilution::Mutator::Classes::Module::AliasRemoval,
        Evilution::Mutator::Classes::Regexp::RegexpCharacterTypeComplement,
        Evilution::Mutator::Classes::Regexp::RegexpAnchorPromotion,
        Evilution::Mutator::Classes::Regexp::RegexpAlternationBranchDeletion,
        Evilution::Mutator::Classes::Regexp::RegexpQuantifierMinimumSwap,
        Evilution::Mutator::Classes::Regexp::RegexpCaptureToPassive,
        Evilution::Mutator::Classes::Regexp::RegexpNamedGroupRename,
        Evilution::Mutator::Classes::Regexp::RegexpOptionRemoval,
        Evilution::Mutator::Classes::Exception::RescueHandlerPromotion,
        Evilution::Mutator::Classes::Exception::RescueHandlerConcatenation,
        Evilution::Mutator::Classes::Exception::RescueElseConcatenation,
        Evilution::Mutator::Syntax::Return::ReturnKeywordRemoval,
        Evilution::Mutator::Syntax::Assignment::MemoizationBreak,
        Evilution::Mutator::Syntax::Logical::ShortCircuitToEager,
        Evilution::Mutator::Classes::Object::FreezeRemoval,
        Evilution::Mutator::Classes::Exception::RescueClassWidening,
        Evilution::Mutator::Classes::Module::VisibilityRemoval,
        Evilution::Mutator::Classes::Module::AttrAccessorSwap,
        Evilution::Mutator::Modules::Kernel::SleepToZero,
        Evilution::Mutator::Syntax::Index::IndexReceiverToSelf,
        Evilution::Mutator::Syntax::Index::IndexToKeyPredicate,
        Evilution::Mutator::Classes::Range::IndexRangeToDrop,
        Evilution::Mutator::Syntax::Index::IndexWriteToValue,
        Evilution::Mutator::Syntax::Constant::ConstantReadToNil,
        Evilution::Mutator::Syntax::Constant::ConstantNamespaceStrip,
        Evilution::Mutator::Syntax::Constant::ConstantWriteToNil,
        Evilution::Mutator::Syntax::Variable::VariableReadToNil,
        Evilution::Mutator::Syntax::Assignment::OperatorWriteReceiverPromotion
      ]

      expect(operators).to eq(expected_operators)
    end
  end

  describe ".for_profile" do
    let(:strict_only_operators) do
      [
        Evilution::Mutator::Syntax::Logical::PredicateToNil,
        Evilution::Mutator::Classes::Exception::ExceptionSwallow,
        Evilution::Mutator::Syntax::Statement::StatementReorder,
        Evilution::Mutator::Syntax::Call::SafeNavigationInsertion
      ]
    end

    it "returns the default operator set for :default" do
      registry = described_class.for_profile(:default)

      expect(registry.operator_count).to eq(described_class.default.operator_count)
    end

    it "appends the aggressive operators in order for :strict" do
      default_operators = described_class.default.operators
      strict_operators = described_class.for_profile(:strict).operators

      expect(strict_operators).to eq(default_operators + strict_only_operators)
    end

    it "keeps the aggressive operators out of :default" do
      expect(described_class.default.operators).not_to include(*strict_only_operators)
    end

    it "raises ArgumentError on unknown profile" do
      expect { described_class.for_profile(:bogus) }.to raise_error(ArgumentError, /unknown profile/)
    end

    it "inspects the unknown symbol profile in the message (keeps the leading colon)" do
      expect { described_class.for_profile(:bogus) }.to(
        raise_error(ArgumentError, "unknown profile: :bogus (expected :default or :strict)")
      )
    end

    it "raises ArgumentError on nil" do
      expect { described_class.for_profile(nil) }.to raise_error(ArgumentError, /unknown profile/)
    end

    it "inspects nil in the message for a nil profile (not a blank to_s)" do
      # nil.inspect => "nil" but nil.to_s => "" — the message must show "nil".
      expect { described_class.for_profile(nil) }.to(
        raise_error(ArgumentError, "unknown profile: nil (expected :default or :strict)")
      )
    end

    it "raises ArgumentError on Integer (not NoMethodError)" do
      expect { described_class.for_profile(1) }.to raise_error(ArgumentError, /unknown profile/)
    end

    it "accepts string profile names" do
      expect(described_class.for_profile("strict").operator_count).to(
        eq(described_class.default.operator_count + 4)
      )
    end
  end

  describe "#register" do
    it "adds an operator class" do
      dummy_operator = Class.new(Evilution::Mutator::Base)
      registry.register(dummy_operator)

      expect(registry.operator_count).to eq(1)
    end

    it "returns self for chaining" do
      dummy_operator = Class.new(Evilution::Mutator::Base)
      result = registry.register(dummy_operator)

      expect(result).to eq(registry)
    end
  end

  describe "#mutations_for" do
    it "collects mutations from all registered operators" do
      operator_class = Class.new(Evilution::Mutator::Base) do
        def visit_def_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: 3,
            replacement: "DEF",
            node: node
          )
        end
      end

      registry.register(operator_class)

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      source = File.read(fixture_path)
      tree = Prism.parse(source).value
      first_def = nil
      tree.statements.body.first.body.body.each do |node|
        if node.is_a?(Prism::DefNode)
          first_def = node
          break
        end
      end

      subject_obj = double("Subject",
                           name: "User#initialize",
                           file_path: fixture_path,
                           node: first_def,
                           kind: :method, concern_hook?: false)

      mutations = registry.mutations_for(subject_obj)

      expect(mutations).not_to be_empty
      expect(mutations.first).to be_a(Evilution::Mutation)
    end

    context "with the file of the subject" do
      let(:fixture_path) { File.expand_path("../../support/fixtures/simple_class.rb", __dir__) }
      let!(:adult_def) { Evilution::AST::Parser.new.call(fixture_path).find { |s| s.name == "User#adult?" }.node }
      let(:subject_obj) do
        double("Subject", name: "User#adult?", file_path: fixture_path, node: adult_def, kind: :method,
                          concern_hook?: false)
      end

      before do
        2.times do
          registry.register(Class.new(Evilution::Mutator::Base) do
            def visit_integer_node(node)
              add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0",
                           node: node)
            end
          end)
        end
        allow(File).to receive(:read).and_call_original
      end

      it "reads the file once for all the operators" do
        registry.mutations_for(subject_obj)

        expect(File).to have_received(:read).with(fixture_path).once
      end

      it "mutates the file source it is handed instead of reading the file" do
        source = File.read(fixture_path)

        mutations = registry.mutations_for(subject_obj, file_sources: { fixture_path => source })

        expect(File).to have_received(:read).with(fixture_path).once
        expect(mutations.map(&:original_source)).to all(equal(source))
      end
    end

    it "takes the file source from the sources it is handed, which read it on first use" do
      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      adult = Evilution::AST::Parser.new.call(fixture_path).find { |s| s.name == "User#adult?" }
      registry.register(Class.new(Evilution::Mutator::Base) do
        def visit_integer_node(node)
          add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "0", node: node)
        end
      end)
      sources = Hash.new { |cache, path| cache[path] = File.read(path) }

      mutations = registry.mutations_for(adult, file_sources: sources)

      expect(mutations.map(&:original_source)).to all(equal(sources[fixture_path]))
    end

    it "reads no file for a subject no operator takes" do
      subject_obj = double("Subject", file_path: "/no/such/file.rb", kind: :method,
                                      node: Prism.parse("def foo; end").value.statements.body.first)

      expect(registry.mutations_for(subject_obj)).to eq([])
    end

    it "returns empty array when no operators registered" do
      subject_obj = double("Subject",
                           file_path: File.expand_path("../../support/fixtures/simple_class.rb", __dir__),
                           node: Prism.parse("def foo; end").value.statements.body.first)

      expect(registry.mutations_for(subject_obj)).to eq([])
    end

    it "passes filter to operators and skips matching mutations" do
      operator_class = Class.new(Evilution::Mutator::Base) do
        def visit_call_node(node)
          add_mutation(
            offset: node.location.start_offset,
            length: node.location.end_offset - node.location.start_offset,
            replacement: "nil",
            node: node
          )
        end
      end

      registry.register(operator_class)

      fixture_path = File.expand_path("../../support/fixtures/simple_class.rb", __dir__)
      code = "log()"
      tree = Prism.parse(code).value
      node = tree.statements.body.first
      subject_obj = double("Subject", name: "Test#m", file_path: fixture_path, node: node, kind: :method, concern_hook?: false)

      filter = Evilution::AST::Pattern::Filter.new(["call{name=log}"])
      mutations = registry.mutations_for(subject_obj, filter: filter)

      expect(mutations).to be_empty
      expect(filter.skipped_count).to eq(1)
    end

    context "with subjects of different kinds" do
      let(:fixture_path) { File.expand_path("../../support/fixtures/simple_class.rb", __dir__) }
      let(:node) { Prism.parse("Point = Data.define(:x, :y)").value.statements.body.first.value }

      def nil_out(subject_kinds)
        Class.new(Evilution::Mutator::Base) do
          define_singleton_method(:subject_kinds) { subject_kinds } if subject_kinds

          def visit_call_node(node)
            add_mutation(offset: node.location.start_offset, length: node.location.length, replacement: "nil", node: node)
          end
        end
      end

      def subject_of(kind)
        Evilution::Subject.new(name: "Point", file_path: fixture_path, line_number: 1, source: node.slice,
                               node: node, kind: kind)
      end

      it "runs operators on callback subjects by default" do
        registry.register(nil_out(nil))

        expect(registry.mutations_for(subject_of(:callback)).length).to eq(1)
      end

      it "runs operators on method, scope and aasm subjects by default" do
        registry.register(nil_out(nil))

        expect(registry.mutations_for(subject_of(:method)).length).to eq(1)
        expect(registry.mutations_for(subject_of(:scope)).length).to eq(1)
        expect(registry.mutations_for(subject_of(:aasm)).length).to eq(1)
        expect(registry.mutations_for(subject_of(:constant))).to be_empty
      end

      it "runs an operator on the kinds of subject it accepts" do
        registry.register(nil_out(%i[method constant]))

        expect(registry.mutations_for(subject_of(:constant)).length).to eq(1)
      end

      it "keeps going past an operator that skips the subject" do
        registry.register(nil_out(nil))
        registry.register(nil_out(%i[constant]))

        expect(registry.mutations_for(subject_of(:constant)).length).to eq(1)
      end

      it "accepts a subject of a kind some registered operator mutates" do
        registry.register(nil_out(nil))
        registry.register(nil_out(%i[constant]))

        expect(registry.accepts?(subject_of(:method))).to be(true)
        expect(registry.accepts?(subject_of(:constant))).to be(true)
      end

      it "does not accept a subject of a kind no registered operator mutates" do
        registry.register(nil_out(nil))

        expect(registry.accepts?(subject_of(:constant))).to be(false)
      end

      it "accepts no subject when empty" do
        expect(registry.accepts?(subject_of(:method))).to be(false)
      end

      it "mutates constant-write subjects with the nil operator, the literal operators, compound assignment, " \
         "freeze removal and the receiver simplifications" do
        operators = described_class.for_profile(:strict).operators.select { |op| op.subject_kinds.include?(:constant_write) }

        expect(operators).to contain_exactly(
          Evilution::Mutator::Syntax::Constant::ConstantWriteToNil,
          Evilution::Mutator::Syntax::Logical::BooleanLiteralReplacement,
          Evilution::Mutator::Classes::NilClass::NilReplacement,
          Evilution::Mutator::Classes::Integer::IntegerLiteral,
          Evilution::Mutator::Classes::Float::FloatLiteral,
          Evilution::Mutator::Classes::Complex::ComplexLiteral,
          Evilution::Mutator::Classes::Rational::RationalLiteral,
          Evilution::Mutator::Classes::String::StringLiteral,
          Evilution::Mutator::Classes::Symbol::SymbolLiteral,
          Evilution::Mutator::Classes::Array::ArrayLiteral,
          Evilution::Mutator::Classes::Hash::HashLiteral,
          Evilution::Mutator::Classes::Range::RangeReplacement,
          Evilution::Mutator::Syntax::Assignment::CompoundAssignment,
          Evilution::Mutator::Syntax::Call::ArgumentMethodCallReplacement,
          Evilution::Mutator::Syntax::Call::MethodCallRemoval,
          Evilution::Mutator::Classes::Object::FreezeRemoval
        )
      end

      it "keeps the literal operators on the subjects every operator mutates" do
        expect(Evilution::Mutator::Classes::Integer::IntegerLiteral.subject_kinds)
          .to eq(%i[method scope aasm callback constant_write])
      end

      it "generates value mutations for a constant assignment" do
        source_path = File.expand_path("../../support/fixtures/constant_write_to_nil.rb", __dir__)
        limit = Evilution::AST::Parser.new.call(source_path).find { |s| s.name.end_with?("::LIMIT") }

        mutations = described_class.default.mutations_for(limit)

        expect(mutations.map { |m| [m.operator_name, m.mutated_slice.strip] }).to include(
          ["integer_literal", "LIMIT = 0"], ["constant_write_to_nil", "LIMIT = nil"]
        )
      end

      it "leaves a method defined in a constant's value to the method's subject" do
        Tempfile.create(["constant_value_method", ".rb"]) do |file|
          file.write("class C\n  H = Class.new do\n    def go(a) = a.to_i + 7\n  end\nend\n")
          file.flush
          handler, go = Evilution::AST::Parser.new.call(file.path)

          expect(described_class.default.mutations_for(handler).map { |m| m.mutated_slice.strip })
            .to contain_exactly("H = nil", "H = Class")
          expect(described_class.default.mutations_for(go).map(&:operator_name)).to include("integer_literal", "method_call_removal")
        end
      end

      it "accepts only method subjects in every built-in operator but DataStructMember" do
        constant_operators = described_class.default.operators.select { |op| op.subject_kinds.include?(:constant) }

        expect(constant_operators).to eq([Evilution::Mutator::Classes::Data::DataStructMember])
      end
    end
  end

  describe "#operators" do
    it "returns a copy of registered operators" do
      dummy = Class.new(Evilution::Mutator::Base)
      registry.register(dummy)

      operators = registry.operators
      operators.clear

      expect(registry.operator_count).to eq(1)
    end
  end
end
