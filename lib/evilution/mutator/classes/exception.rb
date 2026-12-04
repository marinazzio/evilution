# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Exception
end

require_relative "exception/ensure_removal"
require_relative "exception/exception_swallow"
require_relative "exception/inline_rescue"
require_relative "exception/rescue_body_replacement"
require_relative "exception/rescue_class_widening"
require_relative "exception/rescue_else_concatenation"
require_relative "exception/rescue_handler_concatenation"
require_relative "exception/rescue_handler_promotion"
require_relative "exception/rescue_removal"
require_relative "exception/retry_removal"
