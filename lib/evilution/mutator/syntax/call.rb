# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Call
end

require_relative "call/argument_list_removal"
require_relative "call/argument_method_call_replacement"
require_relative "call/argument_nil_substitution"
require_relative "call/argument_order_permutation"
require_relative "call/argument_propagation"
require_relative "call/argument_removal"
require_relative "call/attribute_write_to_read"
require_relative "call/bang_method"
require_relative "call/binary_operand_promotion"
require_relative "call/call_to_nil"
require_relative "call/coercion_emptying"
require_relative "call/forwarded_argument_drop"
require_relative "call/keyword_argument_removal"
require_relative "call/keyword_value_swap"
require_relative "call/method_call_removal"
require_relative "call/receiver_replacement"
require_relative "call/safe_navigation_insertion"
require_relative "call/safe_navigation_removal"
