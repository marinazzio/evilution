# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Def
end

require_relative "def/collection_return"
require_relative "def/keyword_argument"
require_relative "def/method_body_replacement"
require_relative "def/method_body_to_raise"
require_relative "def/method_body_to_super"
require_relative "def/optional_default_injection"
require_relative "def/optional_parameter_to_required"
require_relative "def/scalar_return"
require_relative "def/typed_default_return"
