# frozen_string_literal: true

if ENV['COVERAGE']
  require 'simplecov'
  SimpleCov.start do
    enable_coverage :branch
    skip '/spec/'
    minimum_coverage line: 90, branch: 75
  end
end

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)

# Unit specs run entirely against stubs; integration specs opt back out below.
require 'webmock/rspec'
require 'zammad_api'

Dir[File.expand_path('support/**/*.rb', __dir__)].each { require it }

RSpec.configure do |config|
  config.include ClientHelper

  config.expect_with(:rspec) { it.syntax = :expect }
  config.mock_with(:rspec) { it.verify_partial_doubles = true }

  config.disable_monkey_patching!
  config.filter_run_when_matching :focus
  config.example_status_persistence_file_path = 'tmp/rspec_status.txt'

  # Unit specs run against WebMock stubs and never touch the network.
  # Integration specs need a live Zammad and write to it, so they run only
  # where TEST_URL names one. Without it they are left out, and said to be,
  # so that a bare `rspec` is the unit specs; a run that selected nothing
  # else fails rather than passing with no examples.
  config.define_derived_metadata(file_path: %r{/spec/integration/}) { it[:integration] = true }
  config.fail_if_no_examples = true

  if LiveZammad.url.nil?
    config.filter_run_excluding :integration
    config.when_first_matching_example_defined(:integration) do
      warn 'Integration specs left out: they create and delete records, so they run only against the Zammad that ' \
           'TEST_URL names. Set TEST_URL, TEST_USER and TEST_PASSWORD to run them.'
    end
  end

  # They need the real network, so WebMock steps aside for them.
  config.around(:each, :integration) do |example|
    WebMock.allow_net_connect!
    WebMock.disable!
    LiveZammad.set_up!
    example.run
  ensure
    WebMock.enable!
    WebMock.disable_net_connect!
  end
end
