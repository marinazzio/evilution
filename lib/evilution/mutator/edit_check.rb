# frozen_string_literal: true

require_relative "../mutator"
require_relative "../ast/def_region"
require_relative "../ast/regexp_literals"
require_relative "../ast/source_surgeon"

# Checks whether a subject's file is still Ruby once an edit is made in it.
#
# An edit inside the subject's method is checked by parsing the method alone
# when that settles it (see AST::DefRegion); the whole file is parsed
# otherwise. Neither parse compiles a regexp, so an edit inside a regexp
# literal, the code interpolated into it included, is compiled first (see
# AST::RegexpLiterals). That goes by the literals of the file as it was: an
# operator that writes a regexp where there was none compiles it itself.
class Evilution::Mutator::EditCheck
  def initialize(subject, file_source)
    @regexp_literals = Evilution::AST::RegexpLiterals.of(subject.file_path, file_source)
    @def_region = Evilution::AST::DefRegion.new(file_source, subject.node)
  end

  # mutated: the file with the edit made; edit: its offset, length and
  # replacement.
  def call(mutated, edit)
    return Evilution::AST::SourceSurgeon.refuse(mutated) unless @regexp_literals.compile_with?(**edit)

    Evilution::AST::SourceSurgeon.check(mutated) { @def_region.parse(**edit) }
  end
end
