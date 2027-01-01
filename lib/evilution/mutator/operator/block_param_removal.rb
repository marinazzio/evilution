# frozen_string_literal: true

require_relative "../operator"

class Evilution::Mutator::Operator::BlockParamRemoval < Evilution::Mutator::Base
  def visit_def_node(node)
    return super unless node.parameters
    return super unless node.parameters.block
    return super if anonymous_block_forwarded?(node)

    if only_block_param?(node.parameters)
      remove_entire_params(node)
    else
      remove_block_param(node)
    end

    super
  end

  private

  def only_block_param?(params)
    params.requireds.empty? &&
      params.optionals.empty? &&
      params.keywords.empty? &&
      params.rest.nil? &&
      params.keyword_rest.nil?
  end

  # Skip the mutation when the def declares an anonymous `&` block parameter
  # AND the body uses `&` to forward it. Ruby parses `def f(&) = g(&)` only
  # because the signature declares the anonymous block; stripping `&` from the
  # signature leaves the body's `&` orphaned and produces a parse error.
  # Named block params (`&block`) are not affected here — removing those leaves
  # body references like `block.call` as NameError at runtime, still parseable
  # and still a useful (kill-able) mutation.
  def anonymous_block_forwarded?(node)
    return false unless node.parameters.block.name.nil?
    return false if node.body.nil?

    body_contains_anonymous_forward?(node.body)
  end

  def body_contains_anonymous_forward?(body)
    queue = [body]
    until queue.empty?
      current = queue.shift
      return true if current.is_a?(Prism::BlockArgumentNode) && current.expression.nil?

      # A nested def introduces a fresh method scope, so any `&` inside it
      # forwards the inner method's own block parameter, not ours. Stop
      # descent. Blocks and lambdas inherit the enclosing method scope, so
      # we keep walking through them.
      next if current.is_a?(Prism::DefNode)

      queue.concat(current.compact_child_nodes)
    end
    false
  end

  def remove_entire_params(node)
    start_offset, end_pos = entire_params_range(node)
    add_mutation(
      offset: start_offset,
      length: end_pos - start_offset,
      replacement: "",
      node: node
    )
  end

  def entire_params_range(node)
    return [node.lparen_loc.start_offset, end_offset(node.rparen_loc)] if node.lparen_loc

    [node.name_loc.end_offset, end_offset(node.parameters.location)]
  end

  def remove_block_param(node)
    remove_start, remove_end = block_param_removal_range(node)

    add_mutation(
      offset: remove_start,
      length: remove_end - remove_start,
      replacement: heredoc_bodies_before_block(node, remove_start),
      node: node
    )
  end

  # The lines from the separator to the block parameter when they hold the body
  # of a heredoc opened by an earlier parameter, which has to stay.
  def heredoc_bodies_before_block(node, separator_start)
    params = node.parameters
    start = params.location.start_offset
    block_start = params.block.location.start_offset
    bodies_end = start + Evilution::AST::HeredocSpan.extend_length(node: params, offset: start, length: separator_start - start)
    return "" unless bodies_end > separator_start && bodies_end < block_start

    byteslice_source(separator_start, block_start - separator_start)[/\n.*/m]
  end

  # Range covering ", &block". It starts where the parameter before the block
  # ends, so the separator goes together with any comment that follows it.
  # Prism lists the parameters in source order, with the block last.
  def block_param_removal_range(node)
    *, preceding, block = node.parameters.compact_child_nodes

    [end_offset(preceding.location), end_offset(block.location)]
  end

  def end_offset(loc)
    loc.start_offset + loc.length
  end
end
