# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Assignment
end

require_relative "assignment/compound_assignment"
require_relative "assignment/memoization_break"
require_relative "assignment/multiple_assignment"
require_relative "assignment/operator_write_receiver_promotion"
