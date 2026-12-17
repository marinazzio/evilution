# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Case
end

require_relative "case/case_in"
require_relative "case/case_when"
require_relative "case/no_matching_pattern_else"
