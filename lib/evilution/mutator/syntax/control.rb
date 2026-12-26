# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Control
end

require_relative "control/break_statement"
require_relative "control/next_statement"
require_relative "control/redo_statement"
