# frozen_string_literal: true

require_relative "../exception" unless defined?(Evilution::Mutator::Classes::Exception)

class Evilution::Mutator::Classes::Exception::RetryRemoval < Evilution::Mutator::Base
  def visit_retry_node(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "nil",
      node: node
    )

    super
  end
end
