# frozen_string_literal: true

require 'securerandom'

# The Zammad the integration specs run against: the one TEST_URL names.
#
# There is no default. The specs create and delete records, and
# `http://localhost:3000/` is where a Zammad under development listens.
module LiveZammad
  module_function

  # @return [String, nil] nil where TEST_URL is not set
  def url
    value = ENV['TEST_URL'].to_s.strip
    value.empty? ? nil : value
  end

  def login    = ENV.fetch('TEST_USER', 'admin@example.com')
  def password = ENV.fetch('TEST_PASSWORD', 'test')

  # @return [ZammadAPI::Client] signed in as the administrator, unless the
  #   options say otherwise
  def client(**options)
    ZammadAPI::Client.new(url: url, user: login, password: password, **options)
  end

  # A freshly booted Zammad has no administrator until its auto wizard has
  # run. Asked for once; an instance that is set up already does nothing.
  def set_up!
    @set_up ||= Faraday.new(url: url, request: { open_timeout: 10, timeout: 60 }).get('api/v1/getting_started/auto_wizard') && true
  end
end
