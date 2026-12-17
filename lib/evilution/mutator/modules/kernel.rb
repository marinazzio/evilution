# frozen_string_literal: true

require_relative "../modules" unless defined?(Evilution::Mutator::Modules)
require_relative "../base"

module Evilution::Mutator::Modules::Kernel
end

require_relative "kernel/sleep_to_zero"
