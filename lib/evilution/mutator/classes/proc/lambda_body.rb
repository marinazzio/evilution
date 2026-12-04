# frozen_string_literal: true

require_relative "../proc" unless defined?(Evilution::Mutator::Classes::Proc)

class Evilution::Mutator::Classes::Proc::LambdaBody < Evilution::Mutator::Base
  def visit_lambda_node(node)
    if node.body
      add_mutation(
        offset: node.body.location.start_offset,
        length: node.body.location.length,
        replacement: "nil",
        node: node
      )
    end

    super
  end
end
