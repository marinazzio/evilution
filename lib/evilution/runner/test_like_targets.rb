# frozen_string_literal: true

require_relative "../runner"
require_relative "../diagnostic"

# Answers which of the files evilution was pointed at are named like test
# files, and warns once about them.
#
# --spec takes one comma-separated value. Written with a space instead
# (`--spec a_spec.rb b_spec.rb`), the second spec file lands among the files
# to mutate: the run goes ahead against the first spec only, and the
# survivors the second one would kill read as genuine. Mutating a test file on
# purpose is legitimate, so this is a warning, never an error.
#
# Only the file name counts. A helper under spec/support is often mutated on
# purpose, and a directory name says little about what a file holds.
class Evilution::Runner::TestLikeTargets
  TEST_FILE_NAME = /(?:_spec|_test)\.rb\z|\Atest_.*\.rb\z/

  def initialize(spec_files:, stream: $stderr)
    @spec_files = spec_files
    @stream = stream
  end

  def call(file_paths)
    files = file_paths.uniq.sort.select { |path| TEST_FILE_NAME.match?(File.basename(path)) }
    warn_about(files) unless files.empty?
    files
  end

  private

  def warn_about(files)
    Evilution::Diagnostic.warn(
      "[evilution] #{files.join(", ")} #{description(files.size)}. To run several spec files, pass them to " \
      "--spec comma-separated: --spec #{(@spec_files + files).uniq.join(",")}",
      stream: @stream
    )
  end

  def description(count)
    if count == 1
      "looks like a test file but was given as a file to mutate, so evilution mutates it as code"
    else
      "look like test files but were given as files to mutate, so evilution mutates them as code"
    end
  end
end
