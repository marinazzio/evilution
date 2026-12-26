# frozen_string_literal: true

require_relative "../call" unless defined?(Evilution::Mutator::Syntax::Call)
require_relative "../../../ast/value_object_definition"

class Evilution::Mutator::Syntax::Call::ArgumentRemoval < Evilution::Mutator::Base
  SKIP_TYPES = [
    Prism::SplatNode,
    Prism::KeywordHashNode,
    Prism::BlockArgumentNode,
    Prism::ForwardingArgumentsNode
  ].freeze

  def visit_call_node(node)
    args = argument_nodes(node)
    args.each_index { |i| emit_argument_removal(node, args, i) } if mutable?(node, args)

    super
  end

  private

  def emit_argument_removal(node, args, i)
    remaining = args.each_with_index.filter_map { |a, j| a.slice if j != i }
    add_mutation(
      offset: node.arguments.location.start_offset,
      length: node.arguments.location.length,
      replacement: remaining.join(", "),
      node: node
    )
  end

  def mutable?(node, args)
    args.length >= 2 && positional_only?(args) && node.name != :[]= && !member_list?(node)
  end

  # DataStructMember owns the member list of `Data.define` / `Struct.new` and
  # drops each member itself; removing an argument here would emit the same
  # mutant a second time.
  def member_list?(node)
    Evilution::AST::ValueObjectDefinition.match?(node)
  end

  def positional_only?(args)
    args.none? { |arg| SKIP_TYPES.any? { |type| arg.is_a?(type) } }
  end
end
