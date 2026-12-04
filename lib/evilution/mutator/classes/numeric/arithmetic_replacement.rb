# frozen_string_literal: true

require_relative "../numeric" unless defined?(Evilution::Mutator::Classes::Numeric)

class Evilution::Mutator::Classes::Numeric::ArithmeticReplacement < Evilution::Mutator::Base
  REPLACEMENTS = {
    :+ => [:-],
    :- => [:+],
    :* => [:/],
    :/ => [:*],
    :% => [:*],
    :** => [:*],
    :<< => [:>>],
    :>> => [:<<]
  }.freeze

  def visit_call_node(node)
    replacements = REPLACEMENTS[node.name]
    return super unless replacements

    loc = node.message_loc
    return super unless loc

    replacements.each do |replacement|
      add_mutation(
        offset: loc.start_offset,
        length: loc.length,
        replacement: replacement.to_s,
        node: node
      )
    end

    super
  end
end
