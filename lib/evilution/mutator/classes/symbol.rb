# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Symbol
end

require_relative "symbol/symbol_literal"
require_relative "symbol/symbol_to_proc_replacement"
