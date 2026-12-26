# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Block
end

require_relative "block/block_body_promotion"
require_relative "block/block_body_to_nil"
require_relative "block/block_body_to_raise"
require_relative "block/block_destructuring_expansion"
require_relative "block/block_param_removal"
require_relative "block/block_parameter_drop"
require_relative "block/block_pass_removal"
require_relative "block/block_removal"
require_relative "block/numbered_parameter_swap"
require_relative "block/yield_statement"
