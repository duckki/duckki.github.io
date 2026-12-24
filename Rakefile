require "html-proofer"
require "rake"
require "rake/testtask"
require "tmpdir"
require_relative "lib/site_checks"

SITE_DIR = "./_site"
GRAPHQL_DIRECTIVE_POST = File.join(
  SITE_DIR,
  "2026/08/30/static-analysis-for-graphql-verified-in-lean.html",
)
SHARE_URLS = [
  %r{linkedin\.com/sharing/share-offsite},
].freeze
EXTERNAL_IGNORE_URLS = SHARE_URLS + [
  %r{^https://duckki\.github\.io(?:/|$)},
  %r{linkedin\.com},
  %r{stackoverflow\.com},
]

def prove_site(options, retry_delays: [])
  SiteChecks.prove(retry_delays: retry_delays) do
    HTMLProofer.check_directory(SITE_DIR, options)
  end
end

Rake::TestTask.new(:unit) do |task|
  task.pattern = "test/**/*_test.rb"
end

desc "Build the production site"
task :build do
  sh({ "JEKYLL_ENV" => "production" }, "bundle", "exec", "jekyll", "build", "--strict_front_matter", "--trace")
end

desc "Validate generated HTML and internal links"
task proof: :build do
  prove_site(
    {
      disable_external: true,
      enforce_https: true,
      check_internal_hash: true,
      ignore_urls: SHARE_URLS,
    },
  )
end

desc "Check custom GraphQL highlighting"
task highlighting: :build do
  html = File.read(GRAPHQL_DIRECTIVE_POST)
  expected = [
    '<span class="nd">@cost</span>',
    '<span class="s2">"2"</span><span class="p">)</span>',
    '<span class="nl">label</span><span class="p">:</span>',
  ]
  broken = [
    '<span class="err">@</span><span class="n">cost</span>',
    '<span class="err">"2")</span>',
  ]

  unless expected.all? { |markup| html.include?(markup) } &&
      broken.none? { |markup| html.include?(markup) }
    raise "GraphQL syntax was not highlighted correctly"
  end
end

desc "Check that analytics appears only in production, exactly once per page"
task analytics: :build do
  SiteChecks.assert_analytics(SITE_DIR, production: true)
  Dir.mktmpdir("jekyll-development-") do |destination|
    sh({ "JEKYLL_ENV" => "development" }, "bundle", "exec", "jekyll", "build",
      "--strict_front_matter", "--destination", destination)
    SiteChecks.assert_analytics(destination, production: false)
  end
end

desc "Validate generated HTML and external links"
task links: :build do
  prove_site(
    {
      enforce_https: true,
      check_external_hash: false,
      ignore_status_codes: [403],
      ignore_urls: EXTERNAL_IGNORE_URLS,
      hydra: { max_concurrency: 5 },
      cache: { timeframe: { external: "1d" } },
      typhoeus: {
        connecttimeout: 10,
        timeout: 30,
        followlocation: true,
      },
    },
    retry_delays: [5, 15],
  )
end

desc "Run the deterministic site checks"
task test: [:unit, :proof, :highlighting, :analytics]

task default: :test
