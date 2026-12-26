# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Pattern
end

require_relative "pattern/pattern_matching_alternative"
require_relative "pattern/pattern_matching_array"
require_relative "pattern/pattern_matching_guard"
require_relative "pattern/pattern_predicate"
require_relative "pattern/pattern_wildcard_widening"
require_relative "pattern/pin_operator_removal"
require_relative "pattern/rightward_assignment"
