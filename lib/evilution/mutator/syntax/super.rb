# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Super
end

require_relative "super/explicit_super_mutation"
require_relative "super/forwarding_super_to_explicit"
require_relative "super/zsuper_removal"
