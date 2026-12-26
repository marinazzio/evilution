# frozen_string_literal: true

require_relative "../modules" unless defined?(Evilution::Mutator::Modules)
require_relative "../base"

module Evilution::Mutator::Modules::Enumerable
end

require_relative "enumerable/collection_replacement"
require_relative "enumerable/reduce_to_sum"
