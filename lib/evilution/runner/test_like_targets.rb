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
# A _spec.rb or _test.rb name marks a test file wherever it lies; a directory
# alone does not, since a helper under spec/support is often mutated on
# purpose. A test_ prefix is the Minitest convention only inside a test
# directory: elsewhere it names ordinary code, such as a TestResult model.
# test_helper.rb is the exception: like spec_helper.rb, it sets up the suite
# rather than holding tests.
class Evilution::Runner::TestLikeTargets
  TEST_FILE_SUFFIX = /(?:_spec|_test)\.rb\z/
  TEST_FILE_PREFIX = /\Atest_.*\.rb\z/
  TEST_DIR = "test"
  TEST_HELPER = "test_helper.rb"

  # root: the project directory; the test directory rule looks only at the
  # part of a path below it, so a checkout that itself lives under a "test"
  # directory does not make every test_-prefixed file a test.
  def initialize(stream: $stderr, root: Dir.pwd)
    @stream = stream
    @root_prefix = File.join(File.expand_path(root), "")
  end

  def call(file_paths)
    files = file_paths.uniq.sort.select { |path| test_like?(path) }
    warn_about(files) unless files.empty?
    files
  end

  private

  def test_like?(path)
    name = File.basename(path)
    return true if TEST_FILE_SUFFIX.match?(name)
    return false if name == TEST_HELPER

    TEST_FILE_PREFIX.match?(name) && under_test_dir?(path)
  end

  def under_test_dir?(path)
    File.dirname(project_relative(path)).split(File::SEPARATOR).include?(TEST_DIR)
  end

  # A path outside the project is kept as given.
  def project_relative(path)
    absolute = File.expand_path(path)
    absolute.start_with?(@root_prefix) ? absolute.delete_prefix(@root_prefix) : path
  end

  # A repeated --spec adds to the list, so the suggestion names only these
  # files: repeating every spec already passed (all of a --spec-dir, say)
  # would bury the ones that matter.
  def warn_about(files)
    Evilution::Diagnostic.warn(
      "[evilution] #{files.join(", ")} #{description(files.size)}. #{suggestion(files)}",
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

  def suggestion(files)
    run_as, add = files.size == 1 ? ["it as a spec", "it"] : ["them as specs", "them"]
    "To run #{run_as} instead, add --spec #{files.join(",")} (MCP: add #{add} to the spec array)."
  end
end
