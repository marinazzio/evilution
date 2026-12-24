# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Logical
end

require_relative "logical/boolean_expression_to_nil"
require_relative "logical/boolean_literal_replacement"
require_relative "logical/boolean_operand_promotion"
require_relative "logical/boolean_operator_replacement"
require_relative "logical/double_negation_removal"
require_relative "logical/negation_insertion"
require_relative "logical/predicate_replacement"
require_relative "logical/predicate_to_nil"
require_relative "logical/short_circuit_to_eager"
