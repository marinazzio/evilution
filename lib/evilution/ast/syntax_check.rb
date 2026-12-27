# frozen_string_literal: true

require "prism"

require_relative "../ast"

# Answers whether mutated source is Ruby the running interpreter will accept.
#
# Mutations are built and screened with Prism, but Prism and the older
# parse.y parser do not agree on everything: Prism takes a regexp naming an
# unknown character property (`/\p{Foo}/`), before 2.2 also a `nil[...]`
# pattern, and before 2.0 a bare constant operator write inside a method
# (`def f; LIMIT ||= 1; end`), all of which parse.y rejects. An interpreter
# that compiles with parse.y -- Ruby 3.3 by default, any later one started
# with `--parser=parse.y` -- would be handed a mutant marked parseable and
# raise SyntaxError evaluating it.
#
# So Prism decides first, and where the interpreter does not compile with
# Prism, parse.y is asked as well. That second parse costs about what the
# first does and is only paid on those interpreters.
#
# On an interpreter that compiles with Prism, .valid? therefore still takes a
# regexp Ruby refuses to compile: Prism reads the literal, and the compiler
# rejects the pattern later. Compiling every mutant whole to find out would
# cost far more than the parse, so only an edit made inside a regexp literal
# is compiled, and only that literal (see AST::RegexpLiterals, asked
# by Mutator::EditCheck).
module Evilution::AST::SyntaxCheck
  # How the interpreter says it compiles: `ruby 3.4.1 (...) +PRISM [...]`.
  PRISM_INTERPRETER = RUBY_DESCRIPTION.include?("+PRISM")

  # Prism is only asked whether the source parses, which builds no syntax
  # tree: the answer is the same, without the tree a mutant has no use for.
  def self.valid?(source, prism_interpreter: PRISM_INTERPRETER)
    return false unless Prism.parse_success?(source)

    prism_interpreter || parse_y_accepts?(source)
  end

  # RubyVM::AbstractSyntaxTree is built on parse.y whatever the interpreter
  # compiles with. It is CRuby's own: another implementation has no parse.y
  # to ask, and there Prism's answer stands, as it does after a failure that
  # is not about syntax.
  def self.parse_y_accepts?(source)
    return true unless defined?(RubyVM::AbstractSyntaxTree)

    without_warnings { RubyVM::AbstractSyntaxTree.parse(source) }
    true
  rescue SyntaxError
    false
  rescue StandardError
    true
  end

  # Whether the running interpreter compiles the source, whichever parser it
  # uses. Meant for a fragment: compiling costs more than parsing. The
  # fragment is no file of the project, so it is kept out of a running
  # Coverage. As with parse.y, where there is no compiler to ask, or it fails
  # for a reason other than syntax, the source is accepted.
  def self.compiles?(source)
    return true unless defined?(RubyVM::InstructionSequence)

    without_warnings { RubyVM::InstructionSequence.compile(source, coverage_enabled: false) }
    true
  rescue SyntaxError
    false
  rescue StandardError
    true
  end

  # parse.y warns as it parses ("possibly useless use of == in void
  # context"), which a mutant earns far more often than written code does. So
  # does the regexp compiler ("character class has duplicated range").
  def self.without_warnings
    verbose = $VERBOSE
    $VERBOSE = nil
    yield
  ensure
    $VERBOSE = verbose
  end

  private_class_method :without_warnings
end
