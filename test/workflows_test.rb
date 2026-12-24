# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class WorkflowsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def workflows
    Dir.glob(File.join(ROOT, ".github/workflows/*.yml")).to_h do |path|
      [File.basename(path), YAML.safe_load_file(path)]
    end
  end

  def test_actions_are_pinned_to_full_commit_shas
    workflows.each do |name, workflow|
      workflow.fetch("jobs").each_value do |job|
        job.fetch("steps").each do |step|
          next unless step.key?("uses")

          assert_match(/\A[\w.-]+\/[\w.\/-]+@[0-9a-f]{40}\z/, step.fetch("uses"), name)
        end
      end
    end
  end

  def test_jobs_are_bounded_and_checkouts_do_not_keep_credentials
    workflows.each do |name, workflow|
      assert_equal({ "contents" => "read" }, workflow.fetch("permissions"), name)
      workflow.fetch("jobs").each_value do |job|
        assert_operator job.fetch("timeout-minutes"), :>, 0, name
        job.fetch("steps").each do |step|
          next unless step["uses"]&.start_with?("actions/checkout@")

          assert_equal false, step.fetch("with").fetch("persist-credentials"), name
        end
      end
    end
  end

  def test_deployment_requires_main_and_both_validation_jobs
    jobs = workflows.fetch("pages.yml").fetch("jobs")
    condition = "github.ref == 'refs/heads/main' && github.event_name != 'pull_request'"
    assert_equal condition, jobs.fetch("deploy").fetch("if")
    assert_equal ["quality", "build"], jobs.fetch("deploy").fetch("needs")
    assert_equal({ "pages" => "write", "id-token" => "write" }, jobs.fetch("deploy").fetch("permissions"))
    assert_equal "github-pages", jobs.fetch("deploy").fetch("environment").fetch("name")
    jobs.fetch("build").fetch("steps").each do |step|
      next unless step["uses"]&.match?(/actions\/(configure-pages|upload-pages-artifact)@/)

      assert_equal condition, step.fetch("if")
    end
  end

  def test_branch_pushes_can_run_required_checks_without_a_pull_request
    workflow = workflows.fetch("pages.yml")
    # Psych uses YAML 1.1, which reads the unquoted GitHub Actions key `on` as true.
    triggers = workflow.fetch("on") { workflow.fetch(true) }
    assert triggers.key?("push")
    assert_nil triggers.fetch("push"), "Push validation must not be restricted to main"
  end

  def test_test_sources_are_not_published
    exclusions = YAML.safe_load_file(File.join(ROOT, "_config.yml")).fetch("exclude")
    ["lib", "test"].each { |directory| assert_includes exclusions, directory }
  end
end
