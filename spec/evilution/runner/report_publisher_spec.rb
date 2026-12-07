# frozen_string_literal: true

require "tmpdir"
require "evilution/config"
require "evilution/runner/report_publisher"

RSpec.describe Evilution::Runner::ReportPublisher do
  def config(**overrides)
    Evilution::Config.new(quiet: false, baseline: false, skip_config_file: true, **overrides)
  end

  let(:summary) { double("Summary") }

  describe "#publish" do
    it "does nothing when no reporter matches the format" do
      cfg = Evilution::Config.allocate
      cfg.instance_variable_set(:@format, :bogus)
      cfg.instance_variable_set(:@quiet, false)
      publisher = described_class.new(cfg)
      expect { publisher.publish(summary) }.not_to output.to_stdout
    end

    it "writes text output to stdout when format is :text" do
      cfg = config(format: :text)
      reporter = instance_double(Evilution::Reporter::CLI, call: "txt-output")
      allow(Evilution::Reporter::CLI).to receive(:new).and_return(reporter)

      publisher = described_class.new(cfg)
      expect { publisher.publish(summary) }.to output("txt-output\n").to_stdout
    end

    # EV-39t1 / GH #1604: the printed verdict and the exit code have to share
    # one threshold, which is the one the run was configured with.
    it "builds the text reporter with the configured min_score" do
      cfg = config(format: :text, min_score: 0.9)
      reporter = instance_double(Evilution::Reporter::CLI, call: "txt-output")
      allow(Evilution::Reporter::CLI).to receive(:new).and_return(reporter)

      described_class.new(cfg).publish(summary)

      expect(Evilution::Reporter::CLI).to have_received(:new).with(min_score: 0.9, since: nil)
    end

    it "builds the text reporter with the --since ref" do
      cfg = config(format: :text, since: "main")
      reporter = instance_double(Evilution::Reporter::CLI, call: "txt-output")
      allow(Evilution::Reporter::CLI).to receive(:new).and_return(reporter)

      described_class.new(cfg).publish(summary)

      expect(Evilution::Reporter::CLI).to have_received(:new).with(min_score: 0.0, since: "main")
    end

    # EV-g8ya / GH #1608: a preloaded spec helper's at_exit hook (SimpleCov's
    # prints its report) would otherwise append text after the JSON document
    # and leave stdout unparseable.
    it "hands stdout over to stderr after writing the JSON document" do
      cfg = config(format: :json)
      reporter = instance_double(Evilution::Reporter::JSON, call: "{}")
      allow(Evilution::Reporter::JSON).to receive(:new).and_return(reporter)
      stdout = StringIO.new
      allow(stdout).to receive(:reopen)

      described_class.new(cfg).publish(summary, stdout: stdout)

      expect(stdout).to have_received(:reopen).with($stderr)
    end

    it "leaves stdout alone for a text report" do
      cfg = config(format: :text)
      reporter = instance_double(Evilution::Reporter::CLI, call: "txt")
      allow(Evilution::Reporter::CLI).to receive(:new).and_return(reporter)
      stdout = StringIO.new
      allow(stdout).to receive(:reopen)

      described_class.new(cfg).publish(summary, stdout: stdout)

      expect(stdout).not_to have_received(:reopen)
    end

    it "writes the report to the file named by --output" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "report.json")
        cfg = config(format: :json, output: path)
        reporter = instance_double(Evilution::Reporter::JSON, call: '{"score":1.0}')
        allow(Evilution::Reporter::JSON).to receive(:new).and_return(reporter)

        expect { described_class.new(cfg).publish(summary) }.not_to output.to_stdout
        expect(File.read(path)).to eq('{"score":1.0}')
      end
    end

    it "does not touch stdout when the report went to a file" do
      Dir.mktmpdir do |dir|
        cfg = config(format: :json, output: File.join(dir, "report.json"))
        reporter = instance_double(Evilution::Reporter::JSON, call: "{}")
        allow(Evilution::Reporter::JSON).to receive(:new).and_return(reporter)
        stdout = StringIO.new
        allow(stdout).to receive(:reopen)

        described_class.new(cfg).publish(summary, stdout: stdout)

        expect(stdout).not_to have_received(:reopen)
      end
    end

    it "writes HTML to a file when format is :html" do
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          cfg = config(format: :html)
          reporter = instance_double(Evilution::Reporter::HTML, call: "<html>x</html>")
          allow(Evilution::Reporter::HTML).to receive(:new).and_return(reporter)

          publisher = described_class.new(cfg)
          expect { publisher.publish(summary) }
            .to output(/HTML report written to evilution-report\.html/).to_stderr
          expect(File.read("evilution-report.html")).to eq("<html>x</html>")
        end
      end
    end

    it "suppresses stdout when config.quiet" do
      cfg = config(format: :text, quiet: true)
      reporter = instance_double(Evilution::Reporter::CLI, call: "txt")
      allow(Evilution::Reporter::CLI).to receive(:new).and_return(reporter)

      publisher = described_class.new(cfg)
      expect { publisher.publish(summary) }.not_to output.to_stdout
    end

    it "builds JSON reporter when format is :json" do
      cfg = config(format: :json, integration: :rspec)
      expect(Evilution::Reporter::JSON).to receive(:new)
        .with(integration: :rspec)
        .and_return(instance_double(Evilution::Reporter::JSON, call: "{}"))
      described_class.new(cfg).publish(summary)
    end

    it "loads baseline session for HTML reporter when configured" do
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          cfg = config(format: :html, baseline_session: "session.jsonl")
          store = instance_double(Evilution::Session::Store)
          allow(Evilution::Session::Store).to receive(:new).and_return(store)
          expect(store).to receive(:load).with("session.jsonl").and_return(:baseline)
          expect(Evilution::Reporter::HTML).to receive(:new)
            .with(baseline: :baseline, integration: :rspec)
            .and_return(instance_double(Evilution::Reporter::HTML, call: "<html/>"))

          described_class.new(cfg).publish(summary)
        end
      end
    end
  end

  describe "feedback footer suppression (Surface 1)" do
    require "evilution/feedback"

    # Summary fake covering both the friction signals (Detector reads errors/
    # unparseable/unresolved) and every method Reporter::CLI invokes when it
    # renders a real text report. Fresh name avoids collisions with structs
    # defined in other reporter specs (Summary, FrictionSummary, TrailerFrictionSummary).
    unless defined?(PublisherFrictionSummary)
      PublisherFrictionSummary = Struct.new(
        :errors, :unparseable, :unresolved,
        :results, :total, :killed, :survived, :timed_out, :neutral, :equivalent,
        :duration, :killtime, :efficiency, :mutations_per_second, :peak_memory_mb,
        :score, :score_denominator, :skipped, :disabled_mutations,
        :survived_results, :killed_results, :neutral_results, :equivalent_results,
        :unresolved_results, :unparseable_results, :uncovered, :implied, :uncovered_results, :coverage_gaps,
        :survived_gaps,
        :unresolved_target_files, :target_file_count, :infra_retried, :subject_scores,
        :baseline_neutralizations, :baseline_neutralized, :baseline_failures,
        :timings, :mutation_timing_totals,
        keyword_init: true
      ) do
        def initialize(errors: 0, unparseable: 0, unresolved: 0)
          super(
            errors: errors, unparseable: unparseable, unresolved: unresolved,
            results: [], total: 0, killed: 0, survived: 0, timed_out: 0,
            neutral: 0, equivalent: 0, duration: 0.0, killtime: 0.0,
            efficiency: 0.0, mutations_per_second: 0.0, peak_memory_mb: nil,
            score: 0.0, score_denominator: 0, skipped: 0,
            disabled_mutations: [], survived_results: [], killed_results: [],
            neutral_results: [], equivalent_results: [], unresolved_results: [],
            unparseable_results: [], uncovered: 0, implied: 0, uncovered_results: [], coverage_gaps: [],
            survived_gaps: [],
            unresolved_target_files: [], target_file_count: 0, infra_retried: 0,
            subject_scores: [],
            baseline_neutralizations: [], baseline_neutralized: 0, baseline_failures: [],
            timings: Evilution::Result::RunTimings.new,
            mutation_timing_totals: { apply: 0.0, test_run: 0.0, confirmation: 0.0, queue_wait: 0.0 }
          )
        end

        def truncated?
          false
        end

        def unresolved_targets?
          !unresolved_target_files.empty?
        end

        def uncovered_code?
          false
        end

        def test_like_targets?
          false
        end

        def subjects_needing_attention_by_file
          []
        end

        def neutral_results_by_reason
          []
        end

        def skipped_sites
          {}
        end

        def success?(min_score:)
          score >= min_score
        end
      end
    end

    let(:friction_summary) { PublisherFrictionSummary.new(errors: 1) }

    it "does NOT emit feedback URL when format=json" do
      cfg = config(format: :json)
      expect { described_class.new(cfg).publish(friction_summary) }
        .not_to output(/#{Regexp.escape(Evilution::Feedback::DISCUSSION_URL)}/).to_stdout
    end

    it "does NOT emit feedback URL when quiet=true and format=text" do
      cfg = config(format: :text, quiet: true)
      expect { described_class.new(cfg).publish(friction_summary) }
        .not_to output(/#{Regexp.escape(Evilution::Feedback::DISCUSSION_URL)}/).to_stdout
    end

    it "does NOT emit feedback URL via stdout when format=html" do
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          cfg = config(format: :html)
          expect { described_class.new(cfg).publish(friction_summary) }
            .not_to output(/#{Regexp.escape(Evilution::Feedback::DISCUSSION_URL)}/).to_stdout
        end
      end
    end

    it "DOES emit feedback URL when format=text and not quiet" do
      cfg = config(format: :text)
      expect { described_class.new(cfg).publish(friction_summary) }
        .to output(/#{Regexp.escape(Evilution::Feedback::DISCUSSION_URL)}/).to_stdout
    end
  end

  describe "#save_session" do
    it "is a no-op when save_session is disabled" do
      publisher = described_class.new(config(save_session: false))
      expect(Evilution::Session::Store).not_to receive(:new)
      publisher.save_session(summary)
    end

    it "delegates to Session::Store when enabled" do
      publisher = described_class.new(config(save_session: true))
      store = instance_double(Evilution::Session::Store)
      expect(Evilution::Session::Store).to receive(:new).and_return(store)
      expect(store).to receive(:save).with(summary)
      publisher.save_session(summary)
    end

    it "warns when save fails and is not quiet" do
      publisher = described_class.new(config(save_session: true))
      store = instance_double(Evilution::Session::Store)
      allow(Evilution::Session::Store).to receive(:new).and_return(store)
      allow(store).to receive(:save).and_raise(StandardError, "disk full")

      expect { publisher.save_session(summary) }.to output(/failed to save session: disk full/).to_stderr
    end
  end
end
