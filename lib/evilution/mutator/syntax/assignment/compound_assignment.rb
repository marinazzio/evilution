# frozen_string_literal: true

require_relative "../assignment" unless defined?(Evilution::Mutator::Syntax::Assignment)

class Evilution::Mutator::Syntax::Assignment::CompoundAssignment < Evilution::Mutator::Base
  extend Evilution::Mutator::ConstantValueSubjects

  REPLACEMENTS = {
    :+ => %i[- *],
    :- => [:+],
    :* => [:/],
    :/ => [:*],
    :% => [:*],
    :** => [:*],
    :& => %i[| ^],
    :| => [:&],
    :^ => [:&],
    :<< => [:>>],
    :>> => [:<<]
  }.freeze

  def visit_local_variable_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  def visit_instance_variable_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  def visit_class_variable_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  def visit_global_variable_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  # `obj.count += 1`: the target is read through `count` and written
  # through `count=`.
  def visit_call_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  # `counts[key] += 1`: read through `[]` and written through `[]=`.
  def visit_index_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  # `TOTAL += 1` is written outside any method and is a constant-write
  # subject of its own, like the assignment `TOTAL = 1` before it.
  def visit_constant_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  def visit_constant_path_operator_write_node(node)
    mutate_operator_write(node)
    super
  end

  def visit_call_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_call_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  def visit_index_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_index_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  def visit_local_variable_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_local_variable_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  def visit_instance_variable_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_instance_variable_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  def visit_class_variable_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_class_variable_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  def visit_global_variable_and_write_node(node)
    mutate_logical_write(node, "||=")
    super
  end

  def visit_global_variable_or_write_node(node)
    mutate_logical_write(node, "&&=")
    super
  end

  private

  def mutate_logical_write(node, replacement)
    loc = node.operator_loc
    add_mutation(
      offset: loc.start_offset,
      length: loc.length,
      replacement: replacement,
      node: node
    )
    remove_statement(node)
  end

  def mutate_operator_write(node)
    replacements = REPLACEMENTS[node.binary_operator]
    return unless replacements

    loc = node.binary_operator_loc

    replacements.each do |replacement|
      replacement_str = "#{replacement}="
      add_mutation(
        offset: loc.start_offset,
        length: loc.length,
        replacement: replacement_str,
        node: node
      )
    end
    remove_statement(node)
  end

  def remove_statement(node)
    add_mutation(
      offset: node.location.start_offset,
      length: node.location.length,
      replacement: "nil",
      node: node
    )
  end
end
