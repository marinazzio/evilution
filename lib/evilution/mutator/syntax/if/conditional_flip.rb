# frozen_string_literal: true

require_relative "../if" unless defined?(Evilution::Mutator::Syntax::If)

class Evilution::Mutator::Syntax::If::ConditionalFlip < Evilution::Mutator::Base
  def visit_if_node(node)
    if node.if_keyword == "if" && !elsif?(node)
      add_mutation(
        offset: node.if_keyword_loc.start_offset,
        length: node.if_keyword_loc.length,
        replacement: "unless",
        node: node
      )
    end

    super
  end

  def visit_unless_node(node)
    add_mutation(
      offset: node.keyword_loc.start_offset,
      length: node.keyword_loc.length,
      replacement: "if",
      node: node
    )

    super
  end

  private

  def elsif?(node)
    node.subsequent.is_a?(Prism::IfNode)
  end
end
