# frozen_string_literal: true

require_relative "../modules" unless defined?(Evilution::Mutator::Modules)
require_relative "../base"

module Evilution::Mutator::Modules::Comparable
end

require_relative "comparable/comparison_operand_swap"
require_relative "comparable/comparison_replacement"
require_relative "comparable/equality_to_identity"
require_relative "comparable/inequality_to_negated_identity"
