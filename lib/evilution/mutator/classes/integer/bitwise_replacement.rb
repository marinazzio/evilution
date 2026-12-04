# frozen_string_literal: true

require_relative "../integer" unless defined?(Evilution::Mutator::Classes::Integer)

class Evilution::Mutator::Classes::Integer::BitwiseReplacement < Evilution::Mutator::Base
  REPLACEMENTS = {
    :& => %i[| ^],
    :| => %i[& ^],
    :^ => %i[& |]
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
