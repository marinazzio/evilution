# frozen_string_literal: true

require "evilution/baseline"

require "json"
require "evilution/reporter/json"
require "evilution/result/mutation_result"
require "evilution/result/summary"

RSpec.describe Evilution::Reporter::JSON do
  subject(:reporter) { described_class.new }

  let(:survived_subject) { double("Subject", name: "User#check") }

  let(:survived_unified_diff) do
    "--- a/lib/user.rb\n+++ b/lib/user.rb\n@@ -9,1 +9,1 @@\n-x >= 10\n+x > 10"
  end

  let(:survived_mutation) do
    double(
      "Mutation",
      operator_name: "comparison_replacement",
      file_path: "lib/user.rb",
      line: 9,
      diff: "- x >= 10\n+ x > 10",
      unified_diff: survived_unified_diff,
      subject: survived_subject
    )
  end

  let(:killed_mutation) do
    double(
      "Mutation",
      operator_name: "comparison_replacement",
      file_path: "lib/user.rb",
      line: 5,
      diff: "- x == 10\n+ x != 10",
      unified_diff: nil,
      subject: double("Subject", name: "User#check")
    )
  end

  let(:survived_result) do
    Evilution::Result::MutationResult.new(
      mutation: survived_mutation,
      status: :survived,
      duration: 0.123
    )
  end

  let(:killed_result) do
    Evilution::Result::MutationResult.new(
      mutation: killed_mutation,
      status: :killed,
      duration: 0.456
    )
  end

  let(:summary) do
    Evilution::Result::Summary.new(
      results: [survived_result, killed_result],
      duration: 0.6
    )
  end

  describe "#call" do
    it "returns valid JSON" do
      output = reporter.call(summary)

      expect { JSON.parse(output) }.not_to raise_error
    end

    it "writes a diff whose UTF-8 bytes arrived tagged binary as text" do
      mut = double("Mutation",
                   operator_name: "string_literal", file_path: "lib/greet.rb", line: 2,
                   diff: "- \"こんにちは\"\n+ \"\"".b, unified_diff: nil,
                   subject: double("Subject", name: "Greet#hello"))
      result = Evilution::Result::MutationResult.new(mutation: mut, status: :killed, duration: 0.1)
      binary_summary = Evilution::Result::Summary.new(results: [result], duration: 0.1)

      json = nil
      expect { json = reporter.call(binary_summary) }.not_to output.to_stderr
      expect(JSON.parse(json)["killed"].first["diff"]).to eq("- \"こんにちは\"\n+ \"\"")
    end

    it "includes the run's timings" do
      timed = Evilution::Result::Summary.new(
        results: [survived_result], duration: 0.6,
        timings: Evilution::Result::RunTimings.new(phases: { execution: 0.5 })
      )

      parsed = JSON.parse(reporter.call(timed))

      expect(parsed["timings"]["phases"]).to eq("execution" => 0.5)
    end

    it "includes each mutation's timings, rounded" do
      timed_result = Evilution::Result::MutationResult.new(
        mutation: killed_mutation, status: :killed, duration: 0.5,
        timings: Evilution::Result::MutationTimings.new(apply: 0.123456, test_run: 0.3)
      )

      parsed = JSON.parse(reporter.call(Evilution::Result::Summary.new(results: [timed_result])))

      expect(parsed["killed"].first["timings"]).to eq("apply" => 0.1235, "test_run" => 0.3)
    end

    it "names the test that killed a mutation, and counts the tests that ran" do
      counted = Evilution::Result::MutationResult.new(
        mutation: killed_mutation, status: :killed, duration: 0.5, killing_test: "/p/a_spec.rb[1:2]", examples_run: 3
      )

      parsed = JSON.parse(reporter.call(Evilution::Result::Summary.new(results: [counted])))

      expect(parsed["killed"].first).to include("killing_test" => "/p/a_spec.rb[1:2]", "examples_run" => 3)
    end

    it "names the sentinel that implied a survivor reported without a run" do
      implied = Evilution::Result::MutationResult.new(mutation: survived_mutation, status: :survived,
                                                      implied_by: "method_body_to_raise")

      parsed = JSON.parse(reporter.call(Evilution::Result::Summary.new(results: [implied])))

      expect(parsed["survived"].first).to include("status" => "survived", "implied_by" => "method_body_to_raise")
    end

    it "leaves implied_by off a survivor that ran" do
      ran = Evilution::Result::MutationResult.new(mutation: survived_mutation, status: :survived)

      parsed = JSON.parse(reporter.call(Evilution::Result::Summary.new(results: [ran])))

      expect(parsed["survived"].first.keys).not_to include("implied_by")
    end

    it "leaves the killing test and the count off a mutation whose run gave neither" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first.keys).not_to include("killing_test", "examples_run")
    end

    it "leaves timings off a mutation that measured none" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("timings")
    end

    it "includes version" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["version"]).to eq(Evilution::VERSION)
    end

    it "includes the current schema_version" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["schema_version"]).to eq(Evilution::Session::Schema::CURRENT_VERSION)
    end

    it "includes summary stats" do
      parsed = JSON.parse(reporter.call(summary))
      stats = parsed["summary"]

      expect(stats["total"]).to eq(2)
      expect(stats["killed"]).to eq(1)
      expect(stats["survived"]).to eq(1)
      expect(stats["score"]).to eq(0.5)
    end

    it "includes rounded metric fields in summary" do
      parsed = JSON.parse(reporter.call(summary))
      stats = parsed["summary"]

      expect(stats["duration"]).to eq(0.6)
      expect(stats["killtime"]).to eq(0.579)
      expect(stats["efficiency"]).to eq(0.965)
      expect(stats["mutations_per_second"]).to eq(3.33)
    end

    # Kills EV-t1qg / GH #1192 integer_literal on the `.round(4)` precision
    # constants in build_metrics_summary (score / duration / killtime /
    # efficiency). The values must be rounded to exactly 4 decimals, not 5
    # or another precision.
    it "rounds metric fields to exactly 4 decimal places" do
      precise_mutation = double(
        "Mutation",
        operator_name: "comparison_replacement",
        file_path: "lib/user.rb", line: 1, diff: "- a\n+ b", unified_diff: nil,
        subject: double("Subject", name: "User#check")
      )
      results = Array.new(7) do |i|
        Evilution::Result::MutationResult.new(
          mutation: precise_mutation,
          status: i < 3 ? :killed : :survived,
          duration: 0.123456 + (i * 0.000001)
        )
      end
      summary_with_precision = Evilution::Result::Summary.new(
        results: results, duration: 0.987654321
      )

      parsed = JSON.parse(reporter.call(summary_with_precision))
      stats = parsed["summary"]

      # 3/7 = 0.428571... -> round(4) = 0.4286, round(5) = 0.42857
      expect(stats["score"]).to eq(0.4286)
      # 0.987654321.round(4) = 0.9877, round(5) = 0.98765
      expect(stats["duration"]).to eq(0.9877)

      # killtime is the sum of all result durations (~0.864213); rounded at
      # 4 decimals it is 0.8642 — a round(5) mutation would surface 0.86421.
      expect(stats["killtime"]).to eq(0.8642)
      expect(stats["killtime"]).not_to eq(0.86421)
    end

    # Kills EV-t1qg / GH #1192 integer_literal on `.round(4)` for efficiency
    # specifically — the value must collapse exactly at 4 decimals, not 5.
    it "rounds efficiency to exactly 4 decimal places" do
      mut = double("Mutation",
                   operator_name: "comparison_replacement",
                   file_path: "lib/u.rb", line: 1, diff: "- a\n+ b", unified_diff: nil,
                   subject: double("Subject", name: "U#x"))
      result = Evilution::Result::MutationResult.new(
        mutation: mut, status: :killed, duration: 0.12345
      )
      # efficiency = 0.12345 / 1.0 = 0.12345 -> round(4) = 0.1235,
      # round(5) = 0.12345
      summary_eff = Evilution::Result::Summary.new(results: [result], duration: 1.0)

      parsed = JSON.parse(reporter.call(summary_eff))

      expect(parsed["summary"]["efficiency"]).to eq(0.1235)
      expect(parsed["summary"]["efficiency"]).not_to eq(0.12345)
    end

    # Kills EV-t1qg / GH #1192 symbol_literal on the
    # `select(&:timeout?)` / `select(&:error?)` predicates in
    # derived_categories. `select(&nil)` returns the unfiltered enumerator,
    # so the timed_out / errors arrays would include every result instead
    # of only the matching ones.
    it "isolates timed_out and errors arrays to their matching status" do
      survived_mut = double("Mutation",
                            operator_name: "comparison_replacement",
                            file_path: "lib/a.rb", line: 1, diff: "- a\n+ b",
                            unified_diff: nil,
                            subject: double("Subject", name: "A#x"))
      timed_out_mut = double("Mutation",
                             operator_name: "method_call_removal",
                             file_path: "lib/a.rb", line: 2, diff: "- foo\n+ ", unified_diff: nil,
                             subject: double("Subject", name: "A#y"))
      error_mut = double("Mutation",
                         operator_name: "send_mutation",
                         file_path: "lib/a.rb", line: 3, diff: "- a.b\n+ a.c", unified_diff: nil,
                         subject: double("Subject", name: "A#z"))

      mixed = Evilution::Result::Summary.new(
        results: [
          Evilution::Result::MutationResult.new(mutation: survived_mut, status: :survived, duration: 0.1),
          Evilution::Result::MutationResult.new(mutation: timed_out_mut, status: :timeout, duration: 0.2),
          Evilution::Result::MutationResult.new(mutation: error_mut, status: :error, duration: 0.3)
        ],
        duration: 0.6
      )

      parsed = JSON.parse(reporter.call(mixed))

      expect(parsed["timed_out"].map { |m| m["line"] }).to eq([2])
      expect(parsed["errors"].map { |m| m["line"] }).to eq([3])
    end

    it "gives a timed-out mutation the limit it ran under, and no other mutation one" do
      timed_out_mut = double("Mutation", operator_name: "loop_flip", file_path: "lib/a.rb", line: 2,
                                         diff: "- a\n+ b", unified_diff: nil, subject: double("Subject", name: "A#y"))
      timed_out = Evilution::Result::MutationResult.new(mutation: timed_out_mut, status: :timeout, duration: 10.2)
                                                   .with_time_limit(10.123456)
      parsed = JSON.parse(reporter.call(Evilution::Result::Summary.new(results: [timed_out, killed_result],
                                                                       duration: 11.0)))

      expect(parsed["timed_out"].first["time_limit"]).to eq(10.1235)
      expect(parsed["killed"].first).not_to have_key("time_limit")
    end

    # Kills EV-t1qg / GH #1192 integer_literal on the per-result
    # `.round(4)` precision in base_mutation_fields (duration).
    it "rounds per-mutation duration to exactly 4 decimal places" do
      precise_mutation = double(
        "Mutation",
        operator_name: "comparison_replacement",
        file_path: "lib/user.rb", line: 1, diff: "- a\n+ b", unified_diff: nil,
        subject: double("Subject", name: "User#check")
      )
      precise_result = Evilution::Result::MutationResult.new(
        mutation: precise_mutation, status: :killed, duration: 0.987654321
      )
      summary_with_precision = Evilution::Result::Summary.new(
        results: [precise_result], duration: 1.0
      )

      parsed = JSON.parse(reporter.call(summary_with_precision))

      expect(parsed["killed"].first["duration"]).to eq(0.9877)
    end

    it "includes count fields for all statuses in summary" do
      parsed = JSON.parse(reporter.call(summary))
      stats = parsed["summary"]

      expect(stats).to include(
        "timed_out" => 0,
        "errors" => 0,
        "neutral" => 0,
        "equivalent" => 0,
        "unresolved" => 0,
        "unparseable" => 0,
        "uncovered" => 0
      )
    end

    it "includes truncated flag when summary is truncated" do
      truncated_summary = Evilution::Result::Summary.new(
        results: [killed_result], duration: 0.4, truncated: true
      )
      parsed = JSON.parse(reporter.call(truncated_summary))

      expect(parsed["summary"]["truncated"]).to be(true)
    end

    it "omits truncated flag when summary is not truncated" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]).not_to have_key("truncated")
    end

    it "lists targeted lines that hold code outside every subject" do
      uncovered_summary = Evilution::Result::Summary.new(
        results: [], uncovered_code: [{ file: "app/models/order.rb", lines: %w[2-4 9] }]
      )
      parsed = JSON.parse(reporter.call(uncovered_summary))

      expect(parsed["summary"]["uncovered_code"]).to eq([{ "file" => "app/models/order.rb", "lines" => %w[2-4 9] }])
    end

    it "omits uncovered_code when every targeted line belongs to a subject" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]).not_to have_key("uncovered_code")
    end

    it "lists the targets that look like test files" do
      test_like_summary = Evilution::Result::Summary.new(results: [], test_like_target_files: ["spec/bar_spec.rb"])
      parsed = JSON.parse(reporter.call(test_like_summary))

      expect(parsed["summary"]["test_like_target_files"]).to eq(["spec/bar_spec.rb"])
    end

    it "omits test_like_target_files when no target looks like a test file" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]).to have_key("total")
      expect(parsed["summary"]).not_to have_key("test_like_target_files")
    end

    it "includes rounded peak_memory_mb when any result has child_rss_kb" do
      result_with_rss = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :killed,
        duration: 0.1,
        memory: Evilution::Result::MemoryStats.new(child_rss_kb: 51_300)
      )
      mem_summary = Evilution::Result::Summary.new(results: [result_with_rss], duration: 0.2)
      parsed = JSON.parse(reporter.call(mem_summary))

      expect(parsed["summary"]["peak_memory_mb"]).to eq(50.1)
    end

    it "omits peak_memory_mb when no result has child_rss_kb" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]).not_to have_key("peak_memory_mb")
    end

    it "includes survived mutations with details" do
      parsed = JSON.parse(reporter.call(summary))
      survived = parsed["survived"]

      expect(survived.length).to eq(1)
      expect(survived.first["operator"]).to eq("comparison_replacement")
      expect(survived.first["file"]).to eq("lib/user.rb")
      expect(survived.first["line"]).to eq(9)
      expect(survived.first["diff"]).to include(">= 10")
      expect(survived.first["suggestion"]).to eq(
        "Add a test for the boundary condition where the comparison operand equals the threshold exactly"
      )
    end

    it "includes unified_diff field for survived mutations" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["survived"].first["unified_diff"]).to eq(survived_unified_diff)
    end

    it "omits unified_diff for survived when slices are unavailable" do
      legacy_mutation = double(
        "Mutation",
        operator_name: "comparison_replacement",
        file_path: "lib/legacy.rb",
        line: 1,
        diff: "- a\n+ b",
        unified_diff: nil,
        subject: survived_subject
      )
      legacy_result = Evilution::Result::MutationResult.new(
        mutation: legacy_mutation, status: :survived, duration: 0.1
      )
      legacy_summary = Evilution::Result::Summary.new(results: [legacy_result], duration: 0.2)

      parsed = JSON.parse(reporter.call(legacy_summary))

      expect(parsed["survived"].first).not_to have_key("unified_diff")
    end

    it "exposes unified_diff inside coverage_gaps mutations" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["coverage_gaps"].first["mutations"].first["unified_diff"]).to eq(survived_unified_diff)
    end

    it "does not include unified_diff for killed mutations" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("unified_diff")
    end

    it "includes killed mutations" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].length).to eq(1)
      expect(parsed["killed"].first["status"]).to eq("killed")
    end

    it "does not include suggestion for killed mutations" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("suggestion")
    end

    context "with neutral mutations" do
      let(:neutral_mutation) do
        double(
          "Mutation",
          operator_name: "comparison_replacement",
          file_path: "lib/user.rb",
          line: 12,
          diff: "- x <= 5\n+ x < 5",
          subject: double("Subject", name: "U#x")
        )
      end

      let(:neutral_result) do
        Evilution::Result::MutationResult.new(
          mutation: neutral_mutation,
          status: :neutral,
          duration: 0.1
        )
      end

      let(:neutral_summary) do
        Evilution::Result::Summary.new(
          results: [killed_result, neutral_result],
          duration: 0.6
        )
      end

      it "includes neutral count in summary" do
        parsed = JSON.parse(reporter.call(neutral_summary))

        expect(parsed["summary"]["neutral"]).to eq(1)
      end

      it "includes neutral array with mutation details" do
        parsed = JSON.parse(reporter.call(neutral_summary))

        expect(parsed["neutral"].length).to eq(1)
        expect(parsed["neutral"].first["operator"]).to eq("comparison_replacement")
        expect(parsed["neutral"].first["status"]).to eq("neutral")
      end

      it "does not include suggestion for neutral mutations" do
        parsed = JSON.parse(reporter.call(neutral_summary))

        expect(parsed["neutral"].first).not_to have_key("suggestion")
      end

      it "excludes neutrals from score calculation" do
        parsed = JSON.parse(reporter.call(neutral_summary))

        expect(parsed["summary"]["score"]).to eq(1.0)
      end

      it "says nothing about the baseline when it neutralized nothing" do
        parsed = JSON.parse(reporter.call(neutral_summary))

        expect(parsed["summary"]).not_to have_key("baseline_neutralized")
        expect(parsed["summary"]).not_to have_key("baseline_failures")
      end

      context "when the baseline was red" do
        let(:baseline_failure) do
          Evilution::Baseline::SpecFailure.new(
            spec_file: "spec/user_spec.rb",
            example_count: 1,
            examples: [
              Evilution::Baseline::ExampleFailure.new(
                id: "./spec/user_spec.rb[1:1]", description: "User works", message: "NameError: nope"
              )
            ]
          )
        end

        let(:neutralized_result) do
          Evilution::Result::MutationResult.new(
            mutation: neutral_mutation,
            status: :neutral,
            neutral_reason: Evilution::Result::NeutralReason.baseline_failure("spec/user_spec.rb")
          )
        end

        let(:red_summary) do
          Evilution::Result::Summary.new(
            results: [killed_result, neutralized_result, neutralized_result],
            baseline_failures: [baseline_failure]
          )
        end

        it "counts the survivors the baseline turned neutral" do
          parsed = JSON.parse(reporter.call(red_summary))

          expect(parsed["summary"]["baseline_neutralized"]).to eq(2)
        end

        it "says why each spec file was red" do
          parsed = JSON.parse(reporter.call(red_summary))

          expect(parsed["summary"]["baseline_failures"]).to eq(
            [
              {
                "spec_file" => "spec/user_spec.rb",
                "error" => nil,
                "failing_examples" => 1,
                "examples" => [
                  { "id" => "./spec/user_spec.rb[1:1]", "description" => "User works", "message" => "NameError: nope" }
                ]
              }
            ]
          )
        end

        it "reports a red spec file even when it neutralized no survivor" do
          summary = Evilution::Result::Summary.new(results: [killed_result], baseline_failures: [baseline_failure])

          parsed = JSON.parse(reporter.call(summary))

          expect(parsed["summary"]["baseline_failures"].length).to eq(1)
          expect(parsed["summary"]).not_to have_key("baseline_neutralized")
        end
      end
    end

    context "with unresolved mutations" do
      let(:unresolved_mutation) do
        double(
          "Mutation",
          operator_name: "comparison_replacement",
          file_path: "lib/user.rb",
          line: 12,
          diff: "- x <= 5\n+ x < 5",
          subject: double("Subject", name: "U#x")
        )
      end

      let(:unresolved_result) do
        Evilution::Result::MutationResult.new(
          mutation: unresolved_mutation,
          status: :unresolved,
          duration: 0.0
        )
      end

      let(:unresolved_summary) do
        Evilution::Result::Summary.new(
          results: [killed_result, unresolved_result],
          duration: 0.6
        )
      end

      it "includes unresolved count in summary" do
        parsed = JSON.parse(reporter.call(unresolved_summary))

        expect(parsed["summary"]["unresolved"]).to eq(1)
      end

      it "includes unresolved array with mutation details" do
        parsed = JSON.parse(reporter.call(unresolved_summary))

        expect(parsed["unresolved"].length).to eq(1)
        expect(parsed["unresolved"].first["status"]).to eq("unresolved")
      end

      it "excludes unresolved from score calculation" do
        parsed = JSON.parse(reporter.call(unresolved_summary))

        expect(parsed["summary"]["score"]).to eq(1.0)
      end
    end

    context "with uncovered mutations" do
      let(:uncovered_mutation) do
        double(
          "Mutation",
          operator_name: "comparison_replacement",
          file_path: "lib/user.rb",
          line: 12,
          diff: "- x <= 5\n+ x < 5",
          unified_diff: "--- a/lib/user.rb",
          subject: double("Subject", name: "U#x")
        )
      end

      let(:uncovered_summary) do
        uncovered = Evilution::Result::MutationResult.new(mutation: uncovered_mutation, status: :uncovered)
        Evilution::Result::Summary.new(results: [killed_result, uncovered], duration: 0.6)
      end

      it "counts them in the summary, apart from the survivors" do
        parsed = JSON.parse(reporter.call(uncovered_summary))

        expect(parsed["summary"]).to include("uncovered" => 1, "survived" => 0)
      end

      it "lists them with a suggestion, as a survivor is" do
        entry = JSON.parse(reporter.call(uncovered_summary))["uncovered"].first

        expect(entry).to include("status" => "uncovered", "line" => 12, "unified_diff" => "--- a/lib/user.rb")
        expect(entry["suggestion"]).to be_a(String)
      end

      it "scores them as survivors" do
        parsed = JSON.parse(reporter.call(uncovered_summary))

        expect(parsed["summary"]["score"]).to eq(0.5)
      end
    end

    context "with unparseable mutations" do
      let(:unparseable_mutation) do
        double(
          "Mutation",
          operator_name: "method_body_replacement",
          file_path: "lib/broken.rb",
          line: 4,
          diff: "- def foo; end\n+ def foo; raise; end",
          subject: double("Subject", name: "U#x")
        )
      end

      let(:unparseable_result) do
        Evilution::Result::MutationResult.new(
          mutation: unparseable_mutation,
          status: :unparseable,
          duration: 0.0
        )
      end

      let(:unparseable_summary) do
        Evilution::Result::Summary.new(
          results: [killed_result, unparseable_result],
          duration: 0.6
        )
      end

      it "includes unparseable count in summary" do
        parsed = JSON.parse(reporter.call(unparseable_summary))

        expect(parsed["summary"]["unparseable"]).to eq(1)
      end

      it "includes unparseable array with mutation details" do
        parsed = JSON.parse(reporter.call(unparseable_summary))

        expect(parsed["unparseable"].length).to eq(1)
        expect(parsed["unparseable"].first["status"]).to eq("unparseable")
        expect(parsed["unparseable"].first["operator"]).to eq("method_body_replacement")
        expect(parsed["unparseable"].first["file"]).to eq("lib/broken.rb")
        expect(parsed["unparseable"].first["line"]).to eq(4)
      end

      it "excludes unparseable from score calculation" do
        parsed = JSON.parse(reporter.call(unparseable_summary))

        expect(parsed["summary"]["score"]).to eq(1.0)
      end

      it "always reports unparseable count in summary (zero when none)" do
        parsed = JSON.parse(reporter.call(summary))

        expect(parsed["summary"]["unparseable"]).to eq(0)
      end

      it "returns empty unparseable array when none present" do
        parsed = JSON.parse(reporter.call(summary))

        expect(parsed["unparseable"]).to eq([])
      end
    end

    it "includes coverage_gaps with grouped survived mutations" do
      parsed = JSON.parse(reporter.call(summary))
      gaps = parsed["coverage_gaps"]

      expect(gaps.length).to eq(1)
      expect(gaps.first["file"]).to eq("lib/user.rb")
      expect(gaps.first["line"]).to eq(9)
      expect(gaps.first["operators"]).to eq(["comparison_replacement"])
      expect(gaps.first["count"]).to eq(1)
      expect(gaps.first["mutations"].length).to eq(1)
    end

    it "preserves survived array unchanged alongside coverage_gaps" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["survived"].length).to eq(1)
      expect(parsed).to have_key("coverage_gaps")
    end

    it "handles empty results" do
      empty_summary = Evilution::Result::Summary.new(results: [], duration: 0.0)
      parsed = JSON.parse(reporter.call(empty_summary))

      expect(parsed["summary"]["total"]).to eq(0)
      expect(parsed["survived"]).to eq([])
      expect(parsed["killed"]).to eq([])
    end

    it "includes timestamp" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["timestamp"]).to match(/\d{4}-\d{2}-\d{2}T/)
    end

    it "rounds duration values" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]["duration"]).to eq(0.6)
      expect(parsed["killed"].first["duration"]).to eq(0.456)
    end

    it "includes efficiency metrics in summary" do
      parsed = JSON.parse(reporter.call(summary))
      stats = parsed["summary"]

      expect(stats).to have_key("killtime")
      expect(stats).to have_key("efficiency")
      expect(stats).to have_key("mutations_per_second")
      expect(stats["killtime"]).to eq(0.579)
      expect(stats["efficiency"]).to be_within(0.001).of(0.965)
      expect(stats["mutations_per_second"]).to be_within(0.01).of(3.33)
    end

    it "includes truncated when summary is truncated" do
      truncated_summary = Evilution::Result::Summary.new(results: [survived_result, killed_result], duration: 0.6, truncated: true)
      parsed = JSON.parse(reporter.call(truncated_summary))

      expect(parsed["summary"]["truncated"]).to be true
    end

    it "omits truncated when summary is not truncated" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["summary"]).not_to have_key("truncated")
    end

    it "includes test_command when present in mutation result" do
      result_with_command = Evilution::Result::MutationResult.new(
        mutation: survived_mutation,
        status: :survived,
        duration: 0.123,
        test_command: "rspec --format progress --no-color --order defined spec"
      )
      command_summary = Evilution::Result::Summary.new(results: [result_with_command], duration: 0.2)
      parsed = JSON.parse(reporter.call(command_summary))

      expect(parsed["survived"].first["test_command"]).to eq(
        "rspec --format progress --no-color --order defined spec"
      )
    end

    it "includes parent_rss_kb when present in mutation result" do
      result_with_rss = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :killed,
        duration: 0.456,
        memory: Evilution::Result::MemoryStats.new(parent_rss_kb: 50_000)
      )
      rss_summary = Evilution::Result::Summary.new(results: [result_with_rss], duration: 0.5)
      parsed = JSON.parse(reporter.call(rss_summary))

      expect(parsed["killed"].first["parent_rss_kb"]).to eq(50_000)
    end

    it "omits parent_rss_kb when not present in mutation result" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("parent_rss_kb")
    end

    it "includes child_rss_kb when present in mutation result" do
      result_with_rss = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :killed,
        duration: 0.456,
        memory: Evilution::Result::MemoryStats.new(child_rss_kb: 61_000)
      )
      rss_summary = Evilution::Result::Summary.new(results: [result_with_rss], duration: 0.5)
      parsed = JSON.parse(reporter.call(rss_summary))

      expect(parsed["killed"].first["child_rss_kb"]).to eq(61_000)
    end

    it "omits child_rss_kb when not present in mutation result" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("child_rss_kb")
    end

    it "includes memory_delta_kb when present in mutation result" do
      result_with_rss = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :killed,
        duration: 0.456,
        memory: Evilution::Result::MemoryStats.new(memory_delta_kb: 11_000)
      )
      rss_summary = Evilution::Result::Summary.new(results: [result_with_rss], duration: 0.5)
      parsed = JSON.parse(reporter.call(rss_summary))

      expect(parsed["killed"].first["memory_delta_kb"]).to eq(11_000)
    end

    it "omits memory_delta_kb when not present in mutation result" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("memory_delta_kb")
    end

    it "omits test_command when not present in mutation result" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["survived"].first).not_to have_key("test_command")
      expect(parsed["killed"].first).not_to have_key("test_command")
    end

    it "includes error_message when present in error mutation result" do
      error_result = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :error,
        duration: 0.1,
        error: Evilution::Result::ErrorInfo.new(message: "syntax error in mutated source: unexpected token")
      )
      error_summary = Evilution::Result::Summary.new(results: [error_result], duration: 0.2)
      parsed = JSON.parse(reporter.call(error_summary))

      expect(parsed["errors"].first["error_message"]).to eq(
        "syntax error in mutated source: unexpected token"
      )
    end

    it "omits error_message when not present in mutation result" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("error_message")
    end

    it "includes error_class when present in error mutation result" do
      error_result = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :error,
        duration: 0.1,
        error: Evilution::Result::ErrorInfo.new(message: "boom", klass: "SyntaxError")
      )
      error_summary = Evilution::Result::Summary.new(results: [error_result], duration: 0.2)
      parsed = JSON.parse(reporter.call(error_summary))

      expect(parsed["errors"].first["error_class"]).to eq("SyntaxError")
    end

    it "includes error_backtrace when present in error mutation result" do
      backtrace = ["lib/foo.rb:10:in `bar'", "lib/foo.rb:20:in `baz'"]
      error_result = Evilution::Result::MutationResult.new(
        mutation: killed_mutation,
        status: :error,
        duration: 0.1,
        error: Evilution::Result::ErrorInfo.new(
          message: "boom", klass: "RuntimeError", backtrace: backtrace
        )
      )
      error_summary = Evilution::Result::Summary.new(results: [error_result], duration: 0.2)
      parsed = JSON.parse(reporter.call(error_summary))

      expect(parsed["errors"].first["error_backtrace"]).to eq(backtrace)
    end

    it "omits error_class and error_backtrace when not present" do
      parsed = JSON.parse(reporter.call(summary))

      expect(parsed["killed"].first).not_to have_key("error_class")
      expect(parsed["killed"].first).not_to have_key("error_backtrace")
    end

    context "with skipped mutations" do
      let(:skipped_summary) do
        Evilution::Result::Summary.new(
          results: [killed_result],
          duration: 0.5,
          skipped: 4
        )
      end

      it "includes skipped count in summary" do
        parsed = JSON.parse(reporter.call(skipped_summary))

        expect(parsed["summary"]["skipped"]).to eq(4)
      end

      it "omits skipped when count is zero" do
        parsed = JSON.parse(reporter.call(summary))

        expect(parsed["summary"]).not_to have_key("skipped")
      end

      it "includes the skips per preset" do
        sites_summary = Evilution::Result::Summary.new(
          results: [killed_result], duration: 0.5, skipped: 4, skipped_sites: { logging: 1, error_messages: 2 }
        )

        expect(JSON.parse(reporter.call(sites_summary))["summary"]["skipped_sites"])
          .to eq("logging" => 1, "error_messages" => 2)
      end

      it "omits skipped_sites when no preset skipped anything" do
        expect(JSON.parse(reporter.call(skipped_summary))["summary"]).not_to have_key("skipped_sites")
      end
    end

    context "with disabled mutations" do
      let(:disabled_mutation) do
        double(
          "Mutation",
          operator_name: "boolean_literal_replacement",
          file_path: "lib/user.rb",
          line: 15,
          diff: "- true\n+ false",
          subject: double("Subject", name: "U#x")
        )
      end

      let(:disabled_summary) do
        Evilution::Result::Summary.new(
          results: [killed_result],
          duration: 1.0,
          disabled_mutations: [disabled_mutation]
        )
      end

      it "includes disabled mutations in report" do
        parsed = JSON.parse(reporter.call(disabled_summary))

        expect(parsed["disabled"]).to be_an(Array)
        expect(parsed["disabled"].length).to eq(1)
        expect(parsed["disabled"].first["operator"]).to eq("boolean_literal_replacement")
        expect(parsed["disabled"].first["file"]).to eq("lib/user.rb")
        expect(parsed["disabled"].first["line"]).to eq(15)
      end

      it "omits disabled when empty" do
        parsed = JSON.parse(reporter.call(summary))

        expect(parsed).not_to have_key("disabled")
      end
    end
  end
end
