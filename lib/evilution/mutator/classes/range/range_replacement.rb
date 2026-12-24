# frozen_string_literal: true

require_relative "../range" unless defined?(Evilution::Mutator::Classes::Range)

class Evilution::Mutator::Classes::Range::RangeReplacement < Evilution::Mutator::Base
  extend Evilution::Mutator::ConstantValueSubjects

  def visit_range_node(node)
    replacement = node.operator == ".." ? "..." : ".."

    add_mutation(
      offset: node.operator_loc.start_offset,
      length: node.operator_loc.length,
      replacement: replacement,
      node: node
    )

    super
  end
end
