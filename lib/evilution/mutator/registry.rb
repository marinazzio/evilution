# frozen_string_literal: true

require_relative "../mutator"

class Evilution::Mutator::Registry
  STRICT_EXTRA_OPERATORS = [
    Evilution::Mutator::Syntax::Logical::PredicateToNil,
    Evilution::Mutator::Classes::Exception::ExceptionSwallow,
    Evilution::Mutator::Syntax::Statement::StatementReorder,
    Evilution::Mutator::Syntax::Call::SafeNavigationInsertion
  ].freeze

  def self.for_profile(profile)
    unless profile.is_a?(Symbol) || profile.is_a?(String)
      raise ArgumentError, "unknown profile: #{profile.inspect} (expected :default or :strict)"
    end

    case profile.to_sym
    when :default then default
    when :strict
      registry = default
      STRICT_EXTRA_OPERATORS.each { |op| registry.register(op) }
      registry
    else
      raise ArgumentError, "unknown profile: #{profile.inspect} (expected :default or :strict)"
    end
  end

  def self.default
    registry = new
    [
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
    ].each { |op| registry.register(op) }
    registry
  end

  def initialize
    @operators = []
  end

  def register(operator_class)
    @operators << operator_class
    self
  end

  # file_sources: the run's file sources by path, which a caller mutating
  # several subjects of a file hands over so the file is read once (a Hash
  # that reads a path on first lookup); without it the subject's file is
  # read here, once for all the operators.
  def mutations_for(subject, filter: nil, operator_options: {}, file_sources: nil)
    operators = @operators.select { |operator_class| operator_class.subject_kinds.include?(subject.kind) }
    return [] if operators.empty?

    path = subject.file_path
    file_source = file_sources ? file_sources[path] : File.read(path)
    operators.flat_map do |operator_class|
      build_operator(operator_class, operator_options).call(subject, filter: filter, file_source: file_source)
    end
  end

  # Whether any registered operator mutates subjects of this one's kind. A
  # subject none does would only ever be listed with no mutations to its
  # name.
  def accepts?(subject)
    @operators.any? { |operator_class| operator_class.subject_kinds.include?(subject.kind) }
  end

  def operator_count
    @operators.length
  end

  def operators
    @operators.dup
  end

  private

  def build_operator(operator_class, options)
    operator_class.new(**options)
  end
end
