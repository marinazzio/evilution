# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Statement
end

require_relative "statement/last_expression_removal"
require_relative "statement/statement_deletion"
require_relative "statement/statement_reorder"
