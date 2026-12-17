# frozen_string_literal: true

require_relative "../return" unless defined?(Evilution::Mutator::Syntax::Return)

class Evilution::Mutator::Syntax::Return::ReturnValueRemoval < Evilution::Mutator::Base
  def visit_return_node(node)
    if node.arguments
      add_mutation(
        offset: node.location.start_offset,
        length: node.location.length,
        replacement: "return",
        node: node
      )
    end

    super
  end
end
