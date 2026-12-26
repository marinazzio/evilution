# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Range
end

require_relative "range/index_range_to_drop"
require_relative "range/range_replacement"
