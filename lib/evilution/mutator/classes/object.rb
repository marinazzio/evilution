# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Object
end

require_relative "object/dynamic_dispatch_resolution"
require_relative "object/freeze_removal"
require_relative "object/receiver_constructor_swap"
require_relative "object/send_mutation"
