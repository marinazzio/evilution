# frozen_string_literal: true

require_relative "../nil_class" unless defined?(Evilution::Mutator::Classes::NilClass)

class Evilution::Mutator::Classes::NilClass::NilReplacement < Evilution::Mutator::Base
  extend Evilution::Mutator::ConstantValueSubjects

  REPLACEMENTS = %w[true false 0 ""].freeze

  def visit_nil_node(node)
    REPLACEMENTS.each do |replacement|
      add_mutation(
        offset: node.location.start_offset,
        length: node.location.length,
        replacement: replacement,
        node: node
      )
    end

    super
  end
end
