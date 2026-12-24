# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::If
end

require_relative "if/conditional_branch"
require_relative "if/conditional_flip"
require_relative "if/conditional_negation"
require_relative "if/if_branch_swap"
