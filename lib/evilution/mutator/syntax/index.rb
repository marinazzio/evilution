# frozen_string_literal: true

require_relative "../syntax" unless defined?(Evilution::Mutator::Syntax)
require_relative "../base"

module Evilution::Mutator::Syntax::Index
end

require_relative "index/index_assignment_removal"
require_relative "index/index_receiver_to_self"
require_relative "index/index_to_at"
require_relative "index/index_to_dig"
require_relative "index/index_to_fetch"
require_relative "index/index_to_key_predicate"
require_relative "index/index_write_to_value"
