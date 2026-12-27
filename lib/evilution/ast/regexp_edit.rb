# frozen_string_literal: true

require "prism"

require_relative "../ast"
require_relative "source_surgeon"
require_relative "syntax_check"

# Answers whether a regexp literal still compiles once an edit is made in it.
#
# Prism reads a regexp without compiling its pattern, so it takes patterns
# Ruby refuses, such as `/\p{Foo}/` or `/(?<=a+)b/`. The interpreter is asked
# instead, about the edited literal alone: that costs microseconds, and
# nothing for an edit made anywhere else.
#
# Only a literal Prism takes and Ruby refuses is turned down. Where Prism does
# not take it alone either, the file may hold more than the literal -- the edit
# `/li/nux/` ends it early, and the code after it reads on -- so the answer is
# true and the verdict is left to the parse of the file. It is true as well
# for an edit that reaches outside the literal. A pattern with a value
# interpolated is known only at run time, and compiles.
module Evilution::AST::RegexpEdit
  # A regexp standing alone as a condition is a node type of its own.
  LITERALS = [Prism::RegularExpressionNode, Prism::MatchLastLineNode].freeze
  private_constant :LITERALS

  # node: the node the edit was made for; offset and length: the bytes of the
  # file it replaces.
  def self.compiles?(node, offset:, length:, replacement:)
    return true unless LITERALS.include?(node.class) && inside?(node, offset, length)

    edited = edited_literal(node, offset, length, replacement)
    Evilution::AST::SyntaxCheck.compiles?(edited) || !Prism.parse_success?(edited)
  end

  def self.inside?(node, offset, length)
    offset >= node.start_offset && offset + length <= node.end_offset
  end

  # Prism hands the slice over in the encoding the file names, which decides
  # what the pattern may hold.
  def self.edited_literal(node, offset, length, replacement)
    Evilution::AST::SourceSurgeon.splice(node.slice, offset: offset - node.start_offset, length: length,
                                                     replacement: replacement)
  end

  private_class_method :inside?, :edited_literal
end
