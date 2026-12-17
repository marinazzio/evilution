# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Constant
end

require_relative "constant/constant_namespace_strip"
require_relative "constant/constant_read_to_nil"
require_relative "constant/constant_write_to_nil"
