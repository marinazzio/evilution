# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Array
end

require_relative "array/array_coercion_to_literal"
require_relative "array/array_literal"
