# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Proc
end

require_relative "proc/lambda_body"
require_relative "proc/proc_to_lambda"
