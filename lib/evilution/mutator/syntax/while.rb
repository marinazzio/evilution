# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::While
end

require_relative "while/loop_body_to_raise"
require_relative "while/loop_flip"
