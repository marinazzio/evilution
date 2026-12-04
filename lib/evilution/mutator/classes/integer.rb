# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Integer
end

require_relative "integer/bitwise_complement"
require_relative "integer/bitwise_replacement"
require_relative "integer/integer_division_to_fdiv"
require_relative "integer/integer_literal"
require_relative "integer/to_i_to_integer"
