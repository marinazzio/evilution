# frozen_string_literal: true

require "prism"

require_relative "../ast"
require_relative "parse_cache"
require_relative "source_surgeon"
require_relative "syntax_check"

# The regexp literals of a file, to answer whether those an edit is made in
# still compile.
#
# Prism reads a regexp without compiling its pattern, so it takes patterns
# Ruby refuses, such as `/\p{Foo}/` or `/(?<=a+)b/`. The interpreter is asked
# instead, about the edited literal alone: that costs microseconds, and an
# edit made anywhere else costs no more than looking the literals over.
#
# A regexp with a value interpolated is known only at run time, and compiles.
# One with nothing but string literals interpolated (`/(?<!#{"a+"})c/`) is
# folded and compiled with the file; which ones are differs between Ruby
# versions, so that is left to the interpreter as well. Code edited inside an
# interpolation can turn the one into the other, so every literal around an
# edit is asked about, one regexp interpolated into another included.
#
# Only a literal Prism takes and Ruby refuses is turned down. Where Prism does
# not take it alone either, the file may hold more than the literal -- the edit
# `/li/nux/` ends it early, and the code after it reads on -- so the answer is
# true and the verdict is left to the parse of the file. It is true as well
# for an edit that reaches outside the literal, the body of a heredoc opened
# in it included.
#
# One case is let through: Ruby 3.4 folds an interpolated regexp with the `o`
# option only as a condition or among nothing but constants in an array or
# hash, which the literal alone does not show.
class Evilution::AST::RegexpLiterals
  # A regexp standing alone as a condition is a node type of its own.
  NODES = [
    Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode,
    Prism::MatchLastLineNode, Prism::InterpolatedMatchLastLineNode
  ].freeze
  private_constant :NODES

  # source: the literal as written, in the encoding the file names, which
  # decides what the pattern may hold.
  Literal = Data.define(:start_offset, :source) do
    def cover?(offset, length)
      offset >= start_offset && offset + length <= start_offset + source.bytesize
    end

    def with_edit(offset, length, replacement)
      Evilution::AST::SourceSurgeon.splice(source, offset: offset - start_offset, length: length, replacement: replacement)
    end
  end
  private_constant :Literal

  # Every operator of every subject of a file asks for the file's literals,
  # so those of the last source are kept until another is asked about or
  # .clear! is called. The source is known by the object itself: comparing
  # its text each time would cost more than the lookup saves.
  def self.of(file_path, file_source)
    return @literals if @file_source.equal?(file_source)

    @literals = new(Evilution::AST::ParseCache.tree_for(file_path, file_source))
    @file_source = file_source
    @literals
  end

  def self.clear!
    @file_source = nil
    @literals = nil
  end

  def initialize(tree)
    @literals = literals_in(tree)
  end

  # Whether the literals around the edit compile once it is made. offset and
  # length: the bytes of the file it replaces.
  def compile_with?(offset:, length:, replacement:)
    @literals.all? do |literal|
      !literal.cover?(offset, length) || accepted?(literal.with_edit(offset, length, replacement))
    end
  end

  private

  def accepted?(literal)
    Evilution::AST::SyntaxCheck.compiles?(literal) || !Prism.parse_success?(literal)
  end

  def literals_in(tree)
    literals = []
    queue = [tree]
    while (node = queue.pop)
      literals << Literal.new(start_offset: node.start_offset, source: node.slice) if NODES.include?(node.class)
      queue.concat(node.compact_child_nodes)
    end
    literals
  end
end
