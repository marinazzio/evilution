# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Variable
end

require_relative "variable/class_variable_write"
require_relative "variable/global_variable_write"
require_relative "variable/instance_variable_write"
require_relative "variable/local_variable_assignment"
require_relative "variable/variable_read_to_nil"
