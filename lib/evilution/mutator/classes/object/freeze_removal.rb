# frozen_string_literal: true

require "prism"

require_relative "../object" unless defined?(Evilution::Mutator::Classes::Object)
require_relative "../../../ast/class_body"

# Drop the `freeze` of a constant defined in a class or module body:
# `LIST = %w[a b].freeze` becomes `LIST = %w[a b]`.
#
# A survivor means no example tries to change the shared value, so nothing
# shows that it has to stay as it is.
#
# A constant is defined in the class body, outside every method, where no
# method subject reaches it. The mutation is attributed to the method
# anchoring the enclosing body (see Evilution::AST::ClassBody). A body with no
# anchor -- a class whose only methods are in a `Data.define` block -- has
# its constants mutated under their own constant-assignment subjects instead,
# which hold the line. A top-level constant has no body and is left alone. A
# `freeze` inside a method is left to the generic call operators, which
# already drop it.
class Evilution::Mutator::Classes::Object::FreezeRemoval < Evilution::Mutator::Base
  CONSTANT_WRITES = [Prism::ConstantWriteNode, Prism::ConstantPathWriteNode, Prism::ConstantOrWriteNode].freeze

  # Values that are frozen whether or not `freeze` is called.
  ALWAYS_FROZEN = [
    Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode,
    Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RangeNode, Prism::RegularExpressionNode
  ].freeze

  # The comments a file opens with, where the magic comment has to be.
  LEADING_COMMENTS = /\A(?:[ \t]*(?:#.*)?\n)*/
  FROZEN_STRING_LITERALS = /^[ \t]*#.*frozen[_-]string[_-]literal:[ \t]*true/i
  private_constant :CONSTANT_WRITES, :ALWAYS_FROZEN, :LEADING_COMMENTS, :FROZEN_STRING_LITERALS

  def self.subject_kinds
    super + %i[constant_write]
  end

  def call(subject, filter: nil, file_source: nil)
    prepare(subject, filter: filter, file_source: file_source)

    constant_writes_for(subject).each { |write| freezes_in(write).each { |freeze_call| remove(freeze_call) } }
    @mutations
  end

  private

  def remove(freeze_call)
    add_mutation(
      offset: freeze_call.location.start_offset,
      length: freeze_call.location.length,
      replacement: freeze_call.receiver.slice,
      node: freeze_call
    )
  end

  def constant_writes_for(subject)
    tree = self.class.parsed_tree_for(subject.file_path, @file_source)
    return unanchored_writes(tree, subject.node) if subject.kind == :constant_write

    Evilution::AST::ClassBody.anchored_at(tree, subject.line_number).flat_map do |body|
      body.declarations { |node| CONSTANT_WRITES.include?(node.class) }
    end
  end

  # The subject's own assignment, when it is written in a body no method
  # anchors; under an anchor it is that method's to mutate.
  def unanchored_writes(tree, write)
    offset = write.location.start_offset

    Evilution::AST::ClassBody.unanchored_in(tree).flat_map do |body|
      body.declarations { |node| CONSTANT_WRITES.include?(node.class) && node.location.start_offset == offset }
    end
  end

  # Every `freeze` call under the node, outermost first. What a method or a
  # nested scope holds (the block of `Data.define`) is not the node's own.
  def freezes_in(node)
    nested = node.compact_child_nodes.flat_map do |child|
      Evilution::AST::ClassBody.opaque?(node, child) ? [] : freezes_in(child)
    end
    removable_freeze?(node) ? [node, *nested] : nested
  end

  def removable_freeze?(node)
    return false unless node.is_a?(Prism::CallNode) && node.name == :freeze
    return false if node.receiver.nil? || node.arguments

    !frozen_anyway?(node.receiver)
  end

  # A group has the value of its last expression: `(1..2)`.
  def frozen_anyway?(receiver)
    receiver = receiver.body.body.last while receiver.is_a?(Prism::ParenthesesNode) && receiver.body
    return true if ALWAYS_FROZEN.include?(receiver.class)

    receiver.is_a?(Prism::StringNode) && frozen_string_literals?
  end

  def frozen_string_literals?
    @file_source[LEADING_COMMENTS].match?(FROZEN_STRING_LITERALS)
  end
end
