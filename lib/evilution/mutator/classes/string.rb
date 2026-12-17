# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::String
end

require_relative "string/format_specifier_swap"
require_relative "string/string_interpolation"
require_relative "string/string_literal"
