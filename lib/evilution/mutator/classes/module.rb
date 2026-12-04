# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Module
end

require_relative "module/alias_removal"
require_relative "module/attr_accessor_swap"
require_relative "module/const_get_to_constant_path"
require_relative "module/mixin_removal"
require_relative "module/visibility_removal"
