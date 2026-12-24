# frozen_string_literal: true

require "nokogiri"

module SiteChecks
  BEACON_URL = "https://static.cloudflareinsights.com/beacon.min.js"
  TRANSIENT_STATUSES = [0, 408, 429, 500, 502, 503, 504].freeze

  class ValidationError < StandardError; end

  def self.prove(retry_delays: [], sleeper: Kernel.method(:sleep), logger: $stderr)
    attempt = 0

    loop do
      proofer = yield
      proofer.run
      failures = proofer.failed_checks
      return proofer if failures.empty?

      transient = failures.all? do |failure|
        failure.check_name == "Links > External" && TRANSIENT_STATUSES.include?(failure.status)
      end
      unless transient && attempt < retry_delays.length
        raise ValidationError, "HTML-Proofer found #{failures.length} failure(s)"
      end

      delay = retry_delays.fetch(attempt)
      logger.puts "Transient external-link failures; retrying in #{delay}s (retry #{attempt + 1}/#{retry_delays.length})."
      sleeper.call(delay)
      attempt += 1
    end
  end

  def self.assert_analytics(directory, production:)
    files = Dir.glob(File.join(directory, "**", "*.html"))
    raise ValidationError, "No generated HTML found in #{directory}" if files.empty?

    expected = production ? 1 : 0
    files.each do |path|
      document = Nokogiri::HTML(File.read(path))
      count = document.css("script[src]").count { |script| script["src"] == BEACON_URL }
      next if count == expected

      raise ValidationError, "#{path}: expected #{expected} analytics beacon(s), found #{count}"
    end
  end
end
