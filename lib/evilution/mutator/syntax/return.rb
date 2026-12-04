# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Return
end

require_relative "return/return_keyword_removal"
require_relative "return/return_value_removal"
