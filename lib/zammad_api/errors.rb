# frozen_string_literal: true

module ZammadAPI
  # Base class for every error raised by this gem.
  #
  # Rescuing +ZammadAPI::Error+ catches all of them.
  class Error < StandardError; end

  # Raised when {Config} cannot be built from the supplied options.
  class ConfigurationError < Error; end

  # Raised when a resource name is requested that this client does not know
  # about, e.g. +client.unicorn+.
  class UnknownResourceError < Error; end

  # Base class for failures that prevented a request from completing.
  class TransportError < Error; end

  # Raised when the connection to the Zammad instance could not be
  # established: DNS, a refused connection, a TLS failure, or no connection
  # within {Config#open_timeout}.
  class ConnectionError < TransportError; end

  # Raised when a response took longer than {Config#timeout}.
  class TimeoutError < TransportError; end

  # Raised when a response did not have the shape the caller expected.
  class ParseError < Error; end

  # Raised when an endpoint answers a page request with the same records as
  # the page before it. It is ignoring +page+ then, and a walk would never end.
  class PaginationError < Error; end

  # Base class for errors carrying an HTTP response.
  #
  # Use {.build} rather than +new+ to get the most specific subclass for a
  # given status code.
  class ResponseError < Error
    # @return [Response, nil] the decoded HTTP response
    attr_reader :response

    # Returns the most specific error class for +response+ and instantiates it.
    #
    # @param response [Response]
    # @param request [String] the request that was answered, such as
    #   +"GET api/v1/tickets/1"+
    # @return [ResponseError]
    def self.build(response, request)
      error_class = STATUS_ERRORS.fetch(response.status) { response.status >= 500 ? ServerError : ClientError }

      error_class.new("#{request} failed", response: response)
    end

    # @param message [String] what failed. What the response says about it,
    #   Zammad's own message or the status, is added to it.
    # @param response [Response, nil]
    def initialize(message, response: nil)
      @response = response
      super(response ? "#{message}: #{server_message || "HTTP #{status}"}" : message)
    end

    # The status of the response, or, for an error raised without one such as
    # {ResourceProxy#find_by!} finding nothing, the status its class stands for.
    #
    # @return [Integer, nil] HTTP status code
    def status
      response&.status || STATUS_ERRORS.key(self.class)
    end

    # @return [Hash, String, nil] parsed JSON body, or the raw body for
    #   non-JSON responses
    def body
      response&.body
    end

    # @return [Hash] response headers, empty when there is no response
    def headers
      response&.headers || {}
    end

    # @return [String, nil] the error message reported by Zammad, if any
    def server_message
      return nil if !body.is_a?(Hash)

      value = body[:error_human] || body[:error]
      value.to_s.empty? ? nil : value.to_s
    end
  end

  # Any 4xx response that has no more specific subclass.
  class ClientError < ResponseError; end

  # Any 5xx response.
  class ServerError < ResponseError; end

  # 401 - credentials missing, wrong, or expired.
  class AuthenticationError < ClientError; end

  # 403 - authenticated, but not permitted to perform the operation.
  class AuthorizationError < ClientError; end

  # 404 - the requested record does not exist.
  class NotFoundError < ClientError; end

  # 422 - Zammad rejected the submitted attributes.
  class ValidationError < ClientError; end

  # 429 - too many requests.
  class RateLimitError < ClientError
    # @return [Integer, nil] value of the +Retry-After+ response header, in seconds
    def retry_after = Integer(headers['retry-after'].to_s, 10, exception: false)
  end

  class ResponseError
    STATUS_ERRORS = {
      401 => AuthenticationError,
      403 => AuthorizationError,
      404 => NotFoundError,
      422 => ValidationError,
      429 => RateLimitError
    }.freeze
    private_constant :STATUS_ERRORS
  end
end
