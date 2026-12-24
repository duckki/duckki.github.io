# frozen_string_literal: true

require "minitest/autorun"
require "html-proofer"
require "stringio"
require "tmpdir"
require_relative "../lib/site_checks"

class SiteChecksTest < Minitest::Test
  Proofer = Struct.new(:failed_checks) do
    def run; end
  end

  def failure(status, check_name: "Links > External")
    HTMLProofer::Failure.new("page.html", check_name, "Failed check", status: status)
  end

  def prove_results(results, delays: [5, 15])
    @calls = 0
    @sleeps = []
    SiteChecks.prove(retry_delays: delays, sleeper: @sleeps.method(:push), logger: StringIO.new) do
      result = results.fetch(@calls)
      @calls += 1
      Proofer.new(result)
    end
  end

  def test_success_does_not_retry
    prove_results([[]])
    assert_equal 1, @calls
    assert_empty @sleeps
  end

  def test_transient_failures_retry_with_bounded_backoff
    SiteChecks::TRANSIENT_STATUSES.each do |status|
      prove_results([[failure(status)], [failure(status)], []])
      assert_equal 3, @calls
      assert_equal [5, 15], @sleeps
    end
  end

  def test_persistent_transient_failure_still_fails
    assert_raises(SiteChecks::ValidationError) do
      prove_results(Array.new(3) { [failure(503)] })
    end
    assert_equal 3, @calls
    assert_equal [5, 15], @sleeps
  end

  def test_permanent_and_internal_failures_do_not_retry
    [failure(404), failure(410), failure(nil), failure(503, check_name: "Links > Internal")].each do |issue|
      assert_raises(SiteChecks::ValidationError) { prove_results([[issue]]) }
      assert_equal 1, @calls
      assert_empty @sleeps
    end
  end

  def test_mixed_permanent_and_transient_failures_do_not_retry
    assert_raises(SiteChecks::ValidationError) { prove_results([[failure(503), failure(404)]]) }
    assert_equal 1, @calls
  end

  def test_deterministic_checks_never_retry
    assert_raises(SiteChecks::ValidationError) { prove_results([[failure(503)]], delays: []) }
    assert_empty @sleeps
  end

  def with_page(beacons)
    Dir.mktmpdir("site-checks-test-") do |directory|
      scripts = Array.new(beacons) { %(<script defer src="#{SiteChecks::BEACON_URL}"></script>) }.join
      File.write(File.join(directory, "page.html"), "<!doctype html><html><head>#{scripts}</head><body></body></html>")
      yield directory
    end
  end

  def test_development_has_no_analytics
    with_page(0) { |directory| SiteChecks.assert_analytics(directory, production: false) }
    with_page(1) do |directory|
      assert_raises(SiteChecks::ValidationError) { SiteChecks.assert_analytics(directory, production: false) }
    end
  end

  def test_production_has_exactly_one_beacon_per_page
    with_page(1) { |directory| SiteChecks.assert_analytics(directory, production: true) }
    [0, 2].each do |count|
      with_page(count) do |directory|
        assert_raises(SiteChecks::ValidationError) { SiteChecks.assert_analytics(directory, production: true) }
      end
    end
  end

  def test_empty_site_cannot_pass_analytics_checks
    Dir.mktmpdir("site-checks-empty-") do |directory|
      assert_raises(SiteChecks::ValidationError) { SiteChecks.assert_analytics(directory, production: true) }
    end
  end
end
