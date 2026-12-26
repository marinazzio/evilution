# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Hash
end

require_relative "hash/dig_to_fetch_chain"
require_relative "hash/hash_literal"
