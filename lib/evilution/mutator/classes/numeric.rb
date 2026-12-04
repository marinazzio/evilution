# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Numeric
end

require_relative "numeric/arithmetic_replacement"
require_relative "numeric/off_by_one_boundary"
require_relative "numeric/round_half_mode_swap"
