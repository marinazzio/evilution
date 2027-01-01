# frozen_string_literal: true

require "prism"
require_relative "../loading"
require_relative "../../ast/aasm_declaration"
require_relative "../../ast/included_block"
require_relative "../../ast/callback_declaration"
require_relative "callback_redeclaration"
require_relative "concern_redeclaration"
require_relative "neutralization"

# Strip non-idempotent class/module-body side-effect calls from a mutated
# source before re-eval. Such calls (e.g. dry-monads `register_mixin`, plugin
# registries) raise on second invocation because they assume single-eval
# semantics. The first invocation already ran in the parent process during
# preload — the child fork inherits the resulting state, so re-running them
# is wasted work that aborts the eval before the mutated method takes effect.
#
# Strategy: walk Prism tree, find CallNodes that sit directly under a class
# or module body (not inside a def). Calls on a small allowlist of patterns
# known to be idempotent (`include`, `attr_*`, visibility modifiers, etc.)
# are preserved. Other candidate calls normally have their source range
# replaced with `()`.
# A call spanning several lines leaves its line breaks behind, so the source
# keeps its line count. Calls whose heredocs are interleaved with other
# statements are skipped without removing their heredoc syntax.
# Edits are applied from the end of the source backwards to keep earlier
# offsets valid.
class Evilution::Integration::Loading::BodyCallNeutralizer
  IDEMPOTENT_CALLS = %i[
    include extend prepend using
    attr_reader attr_writer attr_accessor
    private public protected module_function private_class_method public_class_method
    alias_method
    define_method define_singleton_method
    delegate
    require require_relative autoload
  ].to_set.freeze

  # `()` rather than `nil`: under -w Ruby flags a bare `nil` statement as
  # "possibly useless use of nil in void context", which a project raising on
  # warnings turns into an error for every mutation of the file. `()` evaluates
  # to nil without the warning on every supported Ruby (`(nil)` still warns on 3.3).
  REPLACEMENT = "()"
  SKIP_CALL_START = "if false; "
  SKIP_CALL_END = "; end"
  private_constant :SKIP_CALL_START, :SKIP_CALL_END

  REDECLARATION = "::Evilution::Integration::Loading::ConcernRedeclaration"
  GUARD = "#{REDECLARATION}.skipping? or ".freeze
  REDECLARE = "; #{REDECLARATION}.call(self)".freeze
  REDECLARE_PREPENDED = "; #{REDECLARATION}.call(self, :prepended)".freeze
  CALLBACKS = "::Evilution::Integration::Loading::CallbackRedeclaration"

  class << self
    attr_writer :preloaded_features

    # Snapshot of `$LOADED_FEATURES` captured at parent preload-end (or lazily
    # initialised on first access). Forks inherit this set via copy-on-write,
    # so worker processes see the same membership the parent saw when it
    # finished its preload phase. Frozen so in-place mutation cannot silently
    # change neutralization semantics or force child forks to copy the page.
    def preloaded_features
      @preloaded_features ||= $LOADED_FEATURES.to_set.freeze
    end

    def reset_preload_snapshot!
      @preloaded_features = nil
    end
  end

  # `file_path` (optional) lets callers gate neutralization on whether the
  # target file was actually preloaded into the parent. The neutralizer's
  # premise — "this body has already run once, re-running it would double-
  # register" — only holds when the parent loaded the file. Lazy-loaded
  # plugin files (e.g. roda's `lib/roda/plugins/typecast_params.rb`, which
  # the gem only requires when the user opts in via `plugin :typecast_params`)
  # are first-loaded inside the child fork, so neutralizing their DSL calls
  # strips method definitions that subsequent sibling statements (alias, etc.)
  # depend on, producing cascading NameError. Callers that don't pass a path
  # get the legacy always-neutralize behavior.
  #
  # `keep_offset` (optional) spares the one class-body call whose source
  # contains that byte offset: a mutation inside a scope body only takes
  # effect if the mutated file re-runs that `scope` call to replace it.
  # When that call is an `aasm` machine, only the `event` or `state` holding
  # the offset is spared inside its block: re-running one declaration replaces
  # it, while re-running the whole machine would register its
  # `after_all_transitions`-style callbacks a second time.
  # A concern's `included` block is never blanked, whether or not it holds
  # the offset: classes that include the concern later run all of it. Neither
  # is its `prepended` block, for the classes that prepend it later.
  # When it does hold the offset, every other call in
  # it is guarded and the block is followed by a ConcernRedeclaration call,
  # which re-declares the spared statement alone on the classes that include
  # the concern already. Both are added on existing lines, so no line moves.
  # An `aasm` machine inside such a block is treated the same way one level
  # down: its other declarations are guarded, not blanked.
  # When it is a callback declaration (`validate ... if: -> { }`), it is
  # wrapped in a CallbackRedeclaration call, which puts what the re-run
  # registers in the place of what the declaration registered before.
  # `keep_lines` is where that was: the declaration's lines in the file as it
  # was loaded, and `keep_source` the declaration as written there, which
  # CallbackRedeclaration runs first, in the class body's own binding, to
  # find what the load registered.
  # A mutation that drops the end of a declaration -- its last option -- is
  # made at the very end of what is left, and still keeps it.
  def call(source, file_path: nil, keep_offset: nil, keep_lines: nil, keep_source: nil)
    return source if file_path && !preloaded?(file_path)

    result = Prism.parse(source)
    return source if result.failure?

    edits = collect_edits(source, result.value, Kept.new(keep_offset, keep_lines, keep_source))
    return source if edits.empty?

    apply_edits(source, edits)
  end

  # The source neutralized as #call neutralizes it, keeping nothing, with
  # the edits that make it: a mutation made away from them is then carried
  # into it (see Neutralization#carry) rather than its file neutralized anew.
  def neutralization(source, file_path: nil)
    return Evilution::Integration::Loading::Neutralization.new(source: source, edits: []) if file_path && !preloaded?(file_path)

    result = Prism.parse(source)
    return Evilution::Integration::Loading::Neutralization.new(source: source, edits: nil) if result.failure?

    edits = collect_edits(source, result.value, Kept.new(nil, nil, nil))
    neutralized = edits.empty? ? source : apply_edits(source, edits)
    Evilution::Integration::Loading::Neutralization.new(source: neutralized, edits: edits.freeze)
  end

  # Whether the node holds nothing this neutralizes: only the bodies of
  # classes, modules and singleton classes are looked into. Each opens with
  # its keyword, so text without either keyword needs no walk.
  def blanks_nothing_in?(node)
    return true unless node.slice.match?(SCOPE_KEYWORD)

    node.breadth_first_search { |child| SCOPES.any? { |scope| child.is_a?(scope) } }.nil?
  end

  private

  SCOPES = [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze
  SCOPE_KEYWORD = /class|module/
  private_constant :SCOPES, :SCOPE_KEYWORD

  def preloaded?(file_path)
    self.class.preloaded_features.include?(File.expand_path(file_path))
  end

  # What the call keeps, and how a kept callback declaration is wrapped.
  Kept = Data.define(:offset, :lines, :source)
  private_constant :Kept

  def collect_edits(source, tree, kept)
    edits = []
    heredocs = source.include?("<<") ? HeredocCollector.collect(tree) : {}
    walker = Walker.new(source, edits, kept, heredocs)
    walker.visit(tree)
    edits.sort_by!(&:first)
  end

  def apply_edits(source, edits)
    bytes = source.b
    edits.reverse_each do |start_offset, end_offset, replacement|
      bytes[start_offset, end_offset - start_offset] = replacement.b
    end
    bytes.force_encoding(source.encoding)
  end

  class Walker < Prism::Visitor
    CONSTANT_WRITES = [
      Prism::ConstantWriteNode, Prism::ConstantPathWriteNode,
      Prism::ConstantOperatorWriteNode, Prism::ConstantPathOperatorWriteNode,
      Prism::ConstantOrWriteNode, Prism::ConstantPathOrWriteNode,
      Prism::ConstantAndWriteNode, Prism::ConstantPathAndWriteNode
    ].freeze

    def initialize(source, edits, kept, heredocs)
      super()
      @source = source
      @edits = edits
      @keep_offset = kept.offset
      @keep_lines = kept.lines
      @keep_source = kept.source
      @heredocs = heredocs
    end

    def visit_class_node(node)
      scan_body(node.body)
      super
    end

    def visit_module_node(node)
      scan_body(node.body)
      super
    end

    def visit_singleton_class_node(node)
      scan_body(node.body)
      super
    end

    private

    # Examine top-level statements in a class/module body. Only direct-child
    # CallNodes are candidates for neutralization. Calls nested inside any
    # other expression (constant assignments, conditionals, etc.) are left
    # alone — neutralizing them would break the surrounding expression.
    # Nested class/module bodies are walked through the normal visitor.
    def scan_body(body_node)
      return unless body_node.is_a?(Prism::StatementsNode)

      body_node.body.each do |stmt|
        next unless neutralizable?(stmt)

        heredocs = heredocs_in(stmt)
        if kept?(stmt, heredocs)
          scan_kept(stmt)
        elsif !registration_only?(stmt)
          neutralize(stmt, heredocs)
        end
      end
    end

    # A concern's `included do ... end` runs nothing where it is written: it
    # hands the block over for the classes that include the concern from then
    # on. Blanked, it would leave the concern without one -- ConcernStateCleaner
    # has just dropped the block it had -- and a class including the concern
    # during the run would get none of its declarations. Left as written, it
    # registers the same block again. `prepended do ... end` is the same hook
    # for the classes that prepend the concern.
    def registration_only?(stmt)
      block = Evilution::AST::IncludedBlock.of(stmt) || Evilution::AST::IncludedBlock.prepended(stmt)
      !block.nil?
    end

    def scan_kept(stmt)
      scan_machine(stmt)
      scan_included(stmt)
      wrap_callbacks(stmt)
    end

    # A kept callback declaration runs inside a block handed to
    # CallbackRedeclaration, opened and closed on the declaration's own lines.
    def wrap_callbacks(stmt)
      return unless @keep_lines && Evilution::AST::CallbackDeclaration.match?(stmt)

      start_offset = stmt.start_offset
      end_offset = stmt.end_offset
      arguments = ["self", "__FILE__", "#{@keep_lines.first}..#{@keep_lines.last}"]
      arguments.push(@keep_source.dump, "binding") if @keep_source
      @edits << [start_offset, start_offset, "#{CALLBACKS}.call(#{arguments.join(", ")}) { "]
      @edits << [end_offset, end_offset, " }"]
    end

    # A kept `included` block stays whole. Its other calls are guarded rather
    # than blanked, and what follows it re-declares the spared one on the
    # classes that include the concern already. A kept `prepended` block is
    # treated the same, for the classes that prepend it.
    def scan_included(stmt)
      redeclare_hook(stmt, Evilution::AST::IncludedBlock.of(stmt), REDECLARE)
      redeclare_hook(stmt, Evilution::AST::IncludedBlock.prepended(stmt), REDECLARE_PREPENDED)
    end

    def redeclare_hook(stmt, block, redeclare)
      return unless block && block.body.is_a?(Prism::StatementsNode)

      guard_others(block)
      end_offset = stmt.end_offset
      @edits << [end_offset, end_offset, redeclare]
    end

    # Guards every call of a block but the one holding the offset. When that
    # one is an `aasm` machine, its own declarations are guarded the same way
    # rather than blanked: a class that includes the concern later needs the
    # whole machine, and one that includes it already only the mutated event.
    # When it is a callback declaration, it is wrapped as it would be in a
    # class body: the block runs as the including class, so that is whose
    # chains CallbackRedeclaration rebuilds.
    # A method defined in the block is guarded like a call, unless it holds
    # the offset: defined again on a class that includes the concern already,
    # it would replace what that class has since defined under the same name.
    # So is a constant assigned there, which would lose what it has gathered
    # since. A local variable is assigned again: the rest of the block reads it.
    def guard_others(block)
      block.body.body.each do |statement|
        case statement
        when Prism::CallNode then guard_call(statement)
        when Prism::DefNode, *CONSTANT_WRITES then guard(statement) unless holds_offset?(statement)
        end
      end
    end

    def guard_call(call)
      return guard(call) unless holds_offset?(call)

      machine = Evilution::AST::AasmDeclaration.machine_block(call)
      guard_others(machine) if machine && machine.body.is_a?(Prism::StatementsNode)
      wrap_callbacks(call)
    end

    def guard(statement)
      start_offset = statement.start_offset
      @edits << [start_offset, start_offset, GUARD]
    end

    def holds_offset?(node)
      kept?(node, heredocs_in(node))
    end

    def neutralizable?(stmt)
      return false unless stmt.is_a?(Prism::CallNode)
      return false if IDEMPOTENT_CALLS.include?(stmt.name)

      stmt.receiver.nil? || stmt.receiver.is_a?(Prism::SelfNode)
    end

    # Inside a kept `aasm` block every call is a declaration of the machine,
    # so all of them but the one holding the offset go.
    def scan_machine(stmt)
      block = Evilution::AST::AasmDeclaration.machine_block(stmt)
      return unless block && block.body.is_a?(Prism::StatementsNode)

      block.body.body.grep(Prism::CallNode).each do |declaration|
        heredocs = heredocs_in(declaration)
        neutralize(declaration, heredocs) unless kept?(declaration, heredocs)
      end
    end

    # Skip subtree walks when the file-wide check finds no heredocs.
    def heredocs_in(node)
      @heredocs.empty? ? @heredocs : HeredocCollector.collect(node)
    end

    def kept?(node, heredocs)
      return false unless @keep_offset
      return true if heredocs.any? { |_, body| body.cover?(@keep_offset) }
      return false unless @keep_offset.between?(node.start_offset, node.end_offset)

      !foreign_heredoc?(node, heredocs, offset: @keep_offset)
    end

    # A later call's node can span an earlier sibling's heredoc body.
    # Bodies that begin before this node may enclose it in an interpolation.
    def foreign_heredoc?(node, heredocs, offset: nil)
      @heredocs.any? do |anchor, body|
        next false unless body.begin > node.start_offset && body.begin < node.end_offset
        next false if heredocs.key?(anchor)

        offset.nil? || body.cover?(offset)
      end
    end

    # Keep the original text of an interleaved call while skipping its
    # execution. Removing its opener and leaving blank lines would put those
    # lines inside the next heredoc's body.
    def neutralize(node, heredocs)
      start_offset = node.start_offset
      end_offset = node.end_offset

      if interleaved_heredocs?(node, heredocs)
        return @edits.push(
          [start_offset, start_offset, SKIP_CALL_START],
          [end_offset, end_offset, SKIP_CALL_END]
        )
      end

      end_offset = extended_end_offset(end_offset, heredocs)
      # The lines a blanked call took up are kept as empty lines: everything
      # after it then sits on the line it has in the file, which is where a proc
      # created by this source says it was written.
      line_breaks = @source.byteslice(start_offset...end_offset).count("\n")
      @edits << [start_offset, end_offset, REPLACEMENT + ("\n" * line_breaks)]
    end

    def interleaved_heredocs?(node, heredocs)
      return true if foreign_heredoc?(node, heredocs)

      covered_end = node.end_offset
      heredocs.values.sort_by(&:begin).each do |body|
        if covered_end < body.begin
          gap = @source.byteslice(covered_end...body.begin)
          return true if gap.b.match?(/\S/)
        end

        covered_end = [covered_end, body.end].max
      end
      false
    end

    # Preserve the terminator's newline so later code stays on its line.
    # For a terminator at EOF without a newline, the enclosing syntax before
    # the heredoc body causes the call to be wrapped in `if false`.
    def extended_end_offset(end_offset, heredocs)
      last_body = heredocs.values.map(&:end).max
      return end_offset unless last_body && last_body > end_offset

      last_body - 1
    end
  end
  private_constant :Walker

  class HeredocCollector < Prism::Visitor
    attr_reader :bodies

    def self.collect(node)
      collector = new
      collector.visit(node)
      collector.bodies
    end

    def initialize
      super
      @bodies = {}
    end

    def visit_string_node(node)
      record_if_heredoc(node)
    end

    def visit_interpolated_string_node(node)
      record_if_heredoc(node)
      super
    end

    def visit_interpolated_x_string_node(node)
      record_if_heredoc(node)
      super
    end

    def visit_x_string_node(node)
      record_if_heredoc(node)
    end

    private

    def record_if_heredoc(node)
      return unless node.heredoc?

      closing = node.closing_loc
      return unless closing

      @bodies[node.opening_loc.start_offset] = (body_start(node)...closing.end_offset)
    end

    def body_start(node)
      content = node.respond_to?(:content_loc) ? node.content_loc : node.parts.first

      content.start_offset - content.start_column
    end
  end
  private_constant :HeredocCollector
end
