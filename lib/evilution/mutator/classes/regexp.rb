# frozen_string_literal: true

require_relative "../classes" unless defined?(Evilution::Mutator::Classes)
require_relative "../base"

module Evilution::Mutator::Classes::Regexp
end

require_relative "regexp/regex_capture"
require_relative "regexp/regex_simplification"
require_relative "regexp/regexp_alternation_branch_deletion"
require_relative "regexp/regexp_anchor_promotion"
require_relative "regexp/regexp_anchor_to_predicate"
require_relative "regexp/regexp_capture_to_passive"
require_relative "regexp/regexp_character_type_complement"
require_relative "regexp/regexp_mutation"
require_relative "regexp/regexp_named_group_rename"
require_relative "regexp/regexp_option_removal"
require_relative "regexp/regexp_quantifier_minimum_swap"
