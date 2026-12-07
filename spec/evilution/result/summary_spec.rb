# frozen_string_literal: true

require "evilution/baseline"

RSpec.describe Evilution::Result::Summary do
  let(:mutation) { double("Mutation") }

  def make_result(status)
    Evilution::Result::MutationResult.new(mutation: mutation, status: status)
  end

  let(:results) do
    [
      make_result(:killed),
      make_result(:killed),
      make_result(:killed),
      make_result(:survived),
      make_result(:timeout)
    ]
  end

  subject(:summary) { described_class.new(results: results, duration: 5.2) }

  describe "baseline neutralization" do
    def neutralized(spec_file)
      Evilution::Result::MutationResult.new(
        mutation: mutation, status: :neutral,
        neutral_reason: Evilution::Result::NeutralReason.baseline_failure(spec_file)
      )
    end

    def infra_neutral
      Evilution::Result::MutationResult.new(
        mutation: mutation, status: :neutral,
        neutral_reason: Evilution::Result::NeutralReason.infra_error("SQLite3::BusyException")
      )
    end

    let(:failure_a) { Evilution::Baseline::SpecFailure.new(spec_file: "spec/a_spec.rb", error: "boom") }
    let(:failure_b) { Evilution::Baseline::SpecFailure.new(spec_file: "spec/b_spec.rb", error: "bang") }

    def summary_of(results, failures = [failure_a, failure_b])
      described_class.new(results: results, baseline_failures: failures)
    end

    it "has no baseline failures unless given some" do
      expect(summary.baseline_failures).to eq([])
      expect(summary.baseline_failures).to be_frozen
    end

    it "exposes the baseline failures it was given" do
      expect(summary_of([]).baseline_failures).to eq([failure_a, failure_b])
    end

    it "reports nothing when no survivor was neutralized by the baseline" do
      neutral_summary = summary_of([make_result(:killed), make_result(:neutral), infra_neutral])

      expect(neutral_summary.baseline_neutralizations).to eq([])
      expect(neutral_summary.baseline_neutralized).to eq(0)
    end

    it "groups neutralized survivors by the spec file that was red, with its failure" do
      neutral_summary = summary_of(
        [neutralized("spec/a_spec.rb"), neutralized("spec/b_spec.rb"), neutralized("spec/a_spec.rb"), infra_neutral]
      )

      expect(neutral_summary.baseline_neutralizations).to eq(
        [
          Evilution::Result::BaselineNeutralization.new(spec_file: "spec/a_spec.rb", count: 2, failures: [failure_a]),
          Evilution::Result::BaselineNeutralization.new(spec_file: "spec/b_spec.rb", count: 1, failures: [failure_b])
        ]
      )
    end

    it "counts every survivor the baseline neutralized" do
      neutral_summary = summary_of([neutralized("spec/a_spec.rb"), neutralized("spec/b_spec.rb"), infra_neutral])

      expect(neutral_summary.baseline_neutralized).to eq(2)
    end

    it "attaches every baseline failure when the survivor names no spec file" do
      neutral_summary = summary_of([neutralized(nil)])

      expect(neutral_summary.baseline_neutralizations).to eq(
        [Evilution::Result::BaselineNeutralization.new(spec_file: nil, count: 1, failures: [failure_a, failure_b])]
      )
    end

    it "keeps a neutralization whose spec file has no recorded failure" do
      neutral_summary = summary_of([neutralized("spec/a_spec.rb")], [])

      expect(neutral_summary.baseline_neutralizations).to eq(
        [Evilution::Result::BaselineNeutralization.new(spec_file: "spec/a_spec.rb", count: 1, failures: [])]
      )
    end
  end

  describe "#timings" do
    it "is empty when the run measured nothing" do
      expect(summary.timings.phases).to eq({})
    end

    it "is what the run measured" do
      timings = Evilution::Result::RunTimings.new(phases: { baseline: 1.0 })

      expect(described_class.new(results: [], timings: timings).timings).to be(timings)
    end
  end

  describe "#mutation_timing_totals" do
    def timed(**phases)
      Evilution::Result::MutationResult.new(mutation: mutation, status: :killed,
                                            timings: Evilution::Result::MutationTimings.new(**phases))
    end

    it "sums each phase over the mutations that measured it" do
      summary = described_class.new(results: [
                                      timed(apply: 0.1, test_run: 1.0),
                                      timed(apply: 0.2, test_run: 2.0, confirmation: 3.0, queue_wait: 0.5),
                                      timed(test_run: 4.0, adaptive_timeout: 10.0),
                                      make_result(:killed)
                                    ])

      totals = summary.mutation_timing_totals

      expect(totals.keys).to eq(%i[apply test_run confirmation queue_wait adaptive_timeout])
      expect(totals.transform_values { |v| v.round(4) })
        .to eq(apply: 0.3, test_run: 7.0, confirmation: 3.0, queue_wait: 0.5, adaptive_timeout: 10.0)
    end

    it "is zero for every phase when no mutation measured anything" do
      expect(summary.mutation_timing_totals)
        .to eq(apply: 0.0, test_run: 0.0, confirmation: 0.0, queue_wait: 0.0, adaptive_timeout: 0.0)
    end
  end

  describe "#total" do
    it "returns the total number of results" do
      expect(summary.total).to eq(5)
    end
  end

  describe "#killed" do
    it "counts killed mutations" do
      expect(summary.killed).to eq(3)
    end
  end

  describe "#survived" do
    it "counts survived mutations" do
      expect(summary.survived).to eq(1)
    end
  end

  describe "#timed_out" do
    it "counts timed out mutations" do
      expect(summary.timed_out).to eq(1)
    end
  end

  describe "#errors" do
    it "counts error mutations" do
      expect(summary.errors).to eq(0)
    end
  end

  describe "#neutral" do
    it "counts neutral mutations" do
      results_with_neutral = [
        make_result(:killed),
        make_result(:neutral),
        make_result(:neutral)
      ]
      s = described_class.new(results: results_with_neutral)

      expect(s.neutral).to eq(2)
    end

    it "returns zero when no neutral mutations" do
      expect(summary.neutral).to eq(0)
    end
  end

  describe "#neutral_results" do
    it "returns only neutral results" do
      neutral_result = make_result(:neutral)
      results_with_neutral = [make_result(:killed), neutral_result]
      s = described_class.new(results: results_with_neutral)

      expect(s.neutral_results).to eq([neutral_result])
    end
  end

  describe "#equivalent" do
    it "counts equivalent mutations" do
      results_with_equivalent = [
        make_result(:killed),
        make_result(:equivalent),
        make_result(:equivalent)
      ]
      s = described_class.new(results: results_with_equivalent)

      expect(s.equivalent).to eq(2)
    end
  end

  describe "#equivalent_results" do
    it "returns only equivalent results" do
      equiv = make_result(:equivalent)
      s = described_class.new(results: [make_result(:killed), equiv])

      expect(s.equivalent_results).to eq([equiv])
    end
  end

  describe "#uncovered" do
    it "counts mutations on lines no test executes" do
      s = described_class.new(results: [make_result(:killed), make_result(:uncovered), make_result(:uncovered)])

      expect(s.uncovered).to eq(2)
      expect(s.survived).to eq(0)
    end
  end

  describe "#implied" do
    it "counts the survivors a probe-first sentinel implied, which did not run" do
      implied = Evilution::Result::MutationResult.new(mutation: mutation, status: :survived,
                                                      implied_by: "method_body_to_raise")
      s = described_class.new(results: [make_result(:survived), implied, make_result(:killed)])

      expect([s.implied, s.survived]).to eq([1, 2])
    end
  end

  describe "#uncovered_results" do
    it "returns only uncovered results" do
      unc = make_result(:uncovered)
      s = described_class.new(results: [make_result(:killed), make_result(:survived), unc])

      expect(s.uncovered_results).to eq([unc])
    end
  end

  describe "#unparseable" do
    it "counts unparseable mutations" do
      s = described_class.new(results: [make_result(:killed), make_result(:unparseable), make_result(:unparseable)])

      expect(s.unparseable).to eq(2)
    end

    it "returns zero when no unparseable mutations" do
      expect(summary.unparseable).to eq(0)
    end
  end

  describe "#unparseable_results" do
    it "returns only unparseable results" do
      unp = make_result(:unparseable)
      s = described_class.new(results: [make_result(:killed), unp])

      expect(s.unparseable_results).to eq([unp])
    end
  end

  describe "#unresolved" do
    it "counts unresolved mutations" do
      s = described_class.new(results: [make_result(:killed), make_result(:unresolved), make_result(:unresolved)])

      expect(s.unresolved).to eq(2)
    end

    it "returns zero when no unresolved mutations" do
      expect(summary.unresolved).to eq(0)
    end
  end

  describe "#unresolved_results" do
    it "returns only unresolved results" do
      unresolved = make_result(:unresolved)
      s = described_class.new(results: [make_result(:killed), unresolved])

      expect(s.unresolved_results).to eq([unresolved])
    end
  end

  describe "#score_denominator" do
    it "excludes errors, neutrals, equivalents, unresolved, and unparseable" do
      mixed = [
        make_result(:killed),
        make_result(:survived),
        make_result(:error),
        make_result(:neutral),
        make_result(:equivalent),
        make_result(:unresolved),
        make_result(:unparseable)
      ]
      s = described_class.new(results: mixed)

      expect(s.score_denominator).to eq(2)
    end

    it "returns total when all mutations are scorable" do
      s = described_class.new(results: [make_result(:killed), make_result(:survived)])

      expect(s.score_denominator).to eq(2)
    end
  end

  describe "#score" do
    it "calculates killed / (total - errors)" do
      expect(summary.score).to eq(3.0 / 5)
    end

    it "returns 0.0 when no mutations" do
      empty = described_class.new(results: [])

      expect(empty.score).to eq(0.0)
    end

    it "excludes errors from denominator" do
      results_with_error = [
        make_result(:killed),
        make_result(:survived),
        make_result(:error)
      ]
      s = described_class.new(results: results_with_error)

      expect(s.score).to eq(1.0 / 2)
    end

    it "excludes neutrals from denominator" do
      results_with_neutral = [
        make_result(:killed),
        make_result(:survived),
        make_result(:neutral)
      ]
      s = described_class.new(results: results_with_neutral)

      expect(s.score).to eq(1.0 / 2)
    end

    it "excludes both errors and neutrals from denominator" do
      mixed = [
        make_result(:killed),
        make_result(:survived),
        make_result(:error),
        make_result(:neutral)
      ]
      s = described_class.new(results: mixed)

      expect(s.score).to eq(1.0 / 2)
    end

    it "excludes equivalents from denominator" do
      results_with_equivalent = [
        make_result(:killed),
        make_result(:survived),
        make_result(:equivalent)
      ]
      s = described_class.new(results: results_with_equivalent)

      expect(s.score).to eq(1.0 / 2)
    end

    it "excludes unresolved from denominator" do
      results_with_unresolved = [
        make_result(:killed),
        make_result(:survived),
        make_result(:unresolved)
      ]
      s = described_class.new(results: results_with_unresolved)

      expect(s.score).to eq(1.0 / 2)
    end

    # A line no test executes is untested code: it scores as a survivor would.
    it "counts uncovered in the denominator, like a survivor" do
      s = described_class.new(results: [make_result(:killed), make_result(:uncovered)])

      expect(s.score).to eq(1.0 / 2)
      expect(s.success?(min_score: 0.6)).to be(false)
    end

    it "excludes unparseable from denominator" do
      results_with_unparseable = [
        make_result(:killed),
        make_result(:survived),
        make_result(:unparseable)
      ]
      s = described_class.new(results: results_with_unparseable)

      expect(s.score).to eq(1.0 / 2)
    end

    it "returns 0.0 when all mutations are errors (avoids NaN)" do
      all_errors = [make_result(:error), make_result(:error)]
      s = described_class.new(results: all_errors)

      expect(s.score).to eq(0.0)
    end

    it "returns 0.0 when all mutations are neutral" do
      all_neutral = [make_result(:neutral), make_result(:neutral)]
      s = described_class.new(results: all_neutral)

      expect(s.score).to eq(0.0)
    end
  end

  describe "subject scores" do
    def subject_result(status, subject_name)
      subject_obj = instance_double(Evilution::Subject, name: subject_name)
      mut = instance_double(Evilution::Mutation, subject: subject_obj, file_path: "lib/helper.rb")
      Evilution::Result::MutationResult.new(mutation: mut, status: status, duration: 0.01)
    end

    let(:mixed) do
      described_class.new(
        results: [
          subject_result(:killed, "Helper#covered"),
          subject_result(:survived, "Helper#partly"),
          subject_result(:killed, "Helper#partly"),
          subject_result(:unresolved, "Helper#unreached")
        ]
      )
    end

    it "scores every subject" do
      expect(mixed.subject_scores.map(&:name)).to eq(["Helper#covered", "Helper#partly", "Helper#unreached"])
    end

    # A file's score speaks for the file; these are the methods it does not
    # speak for (EV-nlx1 / GH #1605).
    it "singles out the subjects that are not fully verified" do
      expect(mixed.subjects_needing_attention.map(&:name)).to eq(["Helper#partly", "Helper#unreached"])
    end

    it "has nothing to single out when every subject is fully verified" do
      clean = described_class.new(results: [subject_result(:killed, "Helper#covered")])

      expect(clean.subjects_needing_attention).to be_empty
    end
  end

  describe "#unresolved_target_files" do
    it "defaults to an empty list" do
      expect(summary.unresolved_target_files).to eq([])
    end

    it "reports the files it was given" do
      s = described_class.new(results: results, unresolved_target_files: ["lib/untested.rb"])

      expect(s.unresolved_target_files).to eq(["lib/untested.rb"])
    end

    it "answers unresolved_targets? accordingly" do
      s = described_class.new(results: results, unresolved_target_files: ["lib/untested.rb"])

      expect([summary.unresolved_targets?, s.unresolved_targets?]).to eq([false, true])
    end
  end

  describe "#uncovered_code" do
    it "defaults to an empty list" do
      expect([summary.uncovered_code, summary.uncovered_code?]).to eq([[], false])
    end

    it "reports the entries it was given" do
      entries = [{ file: "app/models/order.rb", lines: ["2-4"] }]
      s = described_class.new(results: results, uncovered_code: entries)

      expect([s.uncovered_code, s.uncovered_code?]).to eq([entries, true])
    end
  end

  describe "#test_like_target_files" do
    it "defaults to an empty list" do
      expect([summary.test_like_target_files, summary.test_like_targets?]).to eq([[], false])
    end

    it "reports the files it was given" do
      s = described_class.new(results: results, test_like_target_files: ["spec/bar_spec.rb"])

      expect([s.test_like_target_files, s.test_like_targets?]).to eq([["spec/bar_spec.rb"], true])
    end
  end

  describe "#success?" do
    it "returns true when score meets threshold" do
      all_killed = described_class.new(results: [make_result(:killed)])

      expect(all_killed.success?).to be true
    end

    # A file evilution was pointed at and never tested is a failed run whatever
    # the mutations it did measure scored.
    it "returns false when a target file resolved to no spec" do
      all_killed = described_class.new(results: [make_result(:killed)],
                                       unresolved_target_files: ["lib/untested.rb"])

      expect(all_killed.success?).to be false
    end

    it "returns false for an unresolved target even with min_score zero" do
      all_killed = described_class.new(results: [make_result(:killed)],
                                       unresolved_target_files: ["lib/untested.rb"])

      expect(all_killed.success?(min_score: 0.0)).to be false
    end

    it "returns false when score below threshold" do
      expect(summary.success?).to be false
    end

    it "accepts custom min_score" do
      expect(summary.success?(min_score: 0.5)).to be true
    end
  end

  describe "#survived_results" do
    it "returns only survived results" do
      expect(summary.survived_results.length).to eq(1)
      expect(summary.survived_results.first).to be_survived
    end
  end

  describe "#killed_results" do
    it "returns only killed results" do
      expect(summary.killed_results.length).to eq(3)
    end
  end

  it "stores duration" do
    expect(summary.duration).to eq(5.2)
  end

  it "is frozen" do
    expect(summary).to be_frozen
  end

  describe "#truncated?" do
    it "defaults to false" do
      expect(summary).not_to be_truncated
    end

    it "returns true when truncated" do
      truncated_summary = described_class.new(results: results, duration: 1.0, truncated: true)

      expect(truncated_summary).to be_truncated
    end
  end

  describe "#skipped" do
    it "defaults to zero" do
      expect(summary.skipped).to eq(0)
    end

    it "returns the skipped count" do
      s = described_class.new(results: results, duration: 1.0, skipped: 5)

      expect(s.skipped).to eq(5)
    end
  end

  describe "#skipped_sites" do
    it "defaults to none" do
      expect(summary.skipped_sites).to eq({})
    end

    it "returns the skips per preset, frozen" do
      s = described_class.new(results: results, duration: 1.0, skipped: 5, skipped_sites: { logging: 2 })

      expect(s.skipped_sites).to eq(logging: 2)
      expect(s.skipped_sites).to be_frozen
    end
  end

  describe "#killtime" do
    it "sums individual mutation durations" do
      r1 = Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 1.5)
      r2 = Evilution::Result::MutationResult.new(mutation: mutation, status: :survived, duration: 2.3)
      s = described_class.new(results: [r1, r2], duration: 10.0)

      expect(s.killtime).to be_within(0.001).of(3.8)
    end

    it "returns 0.0 for empty results" do
      s = described_class.new(results: [])

      expect(s.killtime).to eq(0.0)
    end
  end

  describe "#efficiency" do
    it "calculates killtime / duration as a ratio" do
      r1 = Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 3.0)
      r2 = Evilution::Result::MutationResult.new(mutation: mutation, status: :survived, duration: 2.0)
      s = described_class.new(results: [r1, r2], duration: 10.0)

      expect(s.efficiency).to be_within(0.001).of(0.5)
    end

    it "returns 0.0 when duration is zero" do
      s = described_class.new(results: [make_result(:killed)], duration: 0.0)

      expect(s.efficiency).to eq(0.0)
    end
  end

  describe "#mutations_per_second" do
    it "calculates total / duration" do
      r1 = Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, duration: 1.0)
      r2 = Evilution::Result::MutationResult.new(mutation: mutation, status: :survived, duration: 1.0)
      s = described_class.new(results: [r1, r2], duration: 4.0)

      expect(s.mutations_per_second).to be_within(0.001).of(0.5)
    end

    it "returns 0.0 when duration is zero" do
      s = described_class.new(results: [make_result(:killed)], duration: 0.0)

      expect(s.mutations_per_second).to eq(0.0)
    end

    it "uses float division even when total and duration are integers" do
      s = described_class.new(results: [make_result(:killed), make_result(:killed), make_result(:killed)], duration: 2)

      expect(s.mutations_per_second).to be_within(0.001).of(1.5)
    end
  end

  describe "#peak_memory_mb" do
    def result_with_child_rss(kb)
      memory = Evilution::Result::MemoryStats.new(child_rss_kb: kb)
      Evilution::Result::MutationResult.new(mutation: mutation, status: :killed, memory: memory)
    end

    it "returns the highest child_rss_kb converted to megabytes" do
      s = described_class.new(results: [result_with_child_rss(1024), result_with_child_rss(4096)])

      expect(s.peak_memory_mb).to be_within(0.001).of(4.0)
    end

    it "finds the maximum regardless of result order" do
      s = described_class.new(results: [result_with_child_rss(4096), result_with_child_rss(1024)])

      expect(s.peak_memory_mb).to be_within(0.001).of(4.0)
    end

    it "ignores results without child_rss_kb" do
      # The no-memory result is placed AFTER a result that already set the
      # running max, so a dropped `next unless kb` would compare nil > Integer.
      s = described_class.new(results: [result_with_child_rss(2048), make_result(:killed)])

      expect(s.peak_memory_mb).to be_within(0.001).of(2.0)
    end

    it "returns nil when no result reports child memory" do
      s = described_class.new(results: [make_result(:killed), make_result(:survived)])

      expect(s.peak_memory_mb).to be_nil
    end

    it "returns nil for empty results" do
      s = described_class.new(results: [])

      expect(s.peak_memory_mb).to be_nil
    end
  end

  describe "#coverage_gaps" do
    it "groups survived results into coverage gaps" do
      subj = double("Subject", name: "User#check")
      m1 = double("Mutation", operator_name: "op1", file_path: "lib/user.rb", line: 9, diff: "- a\n+ b", subject: subj)
      m2 = double("Mutation", operator_name: "op2", file_path: "lib/user.rb", line: 9, diff: "- a\n+ c", subject: subj)
      r1 = Evilution::Result::MutationResult.new(mutation: m1, status: :survived, duration: 0.1)
      r2 = Evilution::Result::MutationResult.new(mutation: m2, status: :survived, duration: 0.1)
      s = described_class.new(results: [r1, r2, make_result(:killed)], duration: 1.0)

      gaps = s.coverage_gaps

      expect(gaps.length).to eq(1)
      expect(gaps.first.mutation_results).to contain_exactly(r1, r2)
    end

    it "returns empty array when no survivors" do
      s = described_class.new(results: [make_result(:killed)], duration: 1.0)

      expect(s.coverage_gaps).to eq([])
    end

    # A mutation no test executes is the plainest gap there is.
    it "groups the uncovered results with the survivors" do
      subj = double("Subject", name: "User#check")
      survivor = double("Mutation", operator_name: "op1", file_path: "lib/user.rb", line: 9, diff: "", subject: subj)
      unrun = double("Mutation", operator_name: "op2", file_path: "lib/user.rb", line: 12, diff: "", subject: subj)
      survived = Evilution::Result::MutationResult.new(mutation: survivor, status: :survived, duration: 0.1)
      uncovered = Evilution::Result::MutationResult.new(mutation: unrun, status: :uncovered)
      s = described_class.new(results: [survived, uncovered, make_result(:killed)], duration: 1.0)

      expect(s.coverage_gaps.map(&:mutation_results)).to eq([[survived], [uncovered]])
    end
  end

  # The text report lists the uncovered mutations under a heading of their own.
  describe "#survived_gaps" do
    it "groups only the survivors" do
      subj = double("Subject", name: "User#check")
      survivor = double("Mutation", operator_name: "op1", file_path: "lib/user.rb", line: 9, diff: "", subject: subj)
      unrun = double("Mutation", operator_name: "op2", file_path: "lib/user.rb", line: 12, diff: "", subject: subj)
      survived = Evilution::Result::MutationResult.new(mutation: survivor, status: :survived, duration: 0.1)
      uncovered = Evilution::Result::MutationResult.new(mutation: unrun, status: :uncovered)
      s = described_class.new(results: [survived, uncovered], duration: 1.0)

      expect(s.survived_gaps.map(&:mutation_results)).to eq([[survived]])
    end
  end

  describe "#disabled_mutations" do
    it "returns empty array by default" do
      expect(summary.disabled_mutations).to eq([])
    end

    it "returns disabled mutations when provided" do
      disabled = [double("Mutation1"), double("Mutation2")]
      s = described_class.new(results: results, duration: 1.0, disabled_mutations: disabled)

      expect(s.disabled_mutations).to eq(disabled)
    end
  end
end
