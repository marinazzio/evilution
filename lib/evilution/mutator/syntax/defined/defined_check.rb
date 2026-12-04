# frozen_string_literal: true

require_relative "../defined" unless defined?(Evilution::Mutator::Syntax::Defined)

class Evilution::Mutator::Syntax::Defined::DefinedCheck < Evilution::Mutator::Base
  def visit_defined_node(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "true",
      node: node
    )

    super
  end
end
