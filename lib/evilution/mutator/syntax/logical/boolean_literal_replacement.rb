# frozen_string_literal: true

require_relative "../logical" unless defined?(Evilution::Mutator::Syntax::Logical)

class Evilution::Mutator::Syntax::Logical::BooleanLiteralReplacement < Evilution::Mutator::Base
  extend Evilution::Mutator::ConstantValueSubjects

  def visit_true_node(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "false",
      node: node
    )

    add_nil_mutation(node)

    super
  end

  def visit_false_node(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "true",
      node: node
    )

    add_nil_mutation(node)

    super
  end

  private

  def add_nil_mutation(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "nil",
      node: node
    )
  end
end
