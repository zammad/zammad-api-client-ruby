# frozen_string_literal: true

RSpec.describe ZammadAPI::ResponseError do
  def response(status, body, headers = {})
    ZammadAPI::Response.new(
      status:   status,
      headers:  headers,
      body:     body,
      raw_body: body.is_a?(String) ? body : JSON.generate(body)
    )
  end

  describe 'hierarchy' do
    {
      ZammadAPI::ConfigurationError   => ZammadAPI::Error,
      ZammadAPI::UnknownResourceError => ZammadAPI::Error,
      ZammadAPI::ParseError           => ZammadAPI::Error,
      ZammadAPI::PaginationError      => ZammadAPI::Error,
      ZammadAPI::ConnectionError      => ZammadAPI::TransportError,
      ZammadAPI::TimeoutError         => ZammadAPI::TransportError,
      ZammadAPI::ClientError          => described_class,
      ZammadAPI::ServerError          => described_class,
      ZammadAPI::AuthenticationError  => ZammadAPI::ClientError,
      ZammadAPI::AuthorizationError   => ZammadAPI::ClientError,
      ZammadAPI::NotFoundError        => ZammadAPI::ClientError,
      ZammadAPI::ValidationError      => ZammadAPI::ClientError,
      ZammadAPI::RateLimitError       => ZammadAPI::ClientError
    }.each do |error_class, parent|
      it "#{error_class} descends from #{parent}" do
        expect(error_class.ancestors).to include(parent)
      end
    end

    it 'roots every error at ZammadAPI::Error' do
      expect(ZammadAPI::TransportError.ancestors).to include(ZammadAPI::Error)
    end

    it 'roots ZammadAPI::Error at StandardError' do
      expect(ZammadAPI::Error.ancestors).to include(StandardError)
    end
  end

  describe '.build' do
    {
      401 => ZammadAPI::AuthenticationError,
      403 => ZammadAPI::AuthorizationError,
      404 => ZammadAPI::NotFoundError,
      422 => ZammadAPI::ValidationError,
      429 => ZammadAPI::RateLimitError,
      400 => ZammadAPI::ClientError,
      500 => ZammadAPI::ServerError
    }.each do |status, error_class|
      it "maps #{status} to #{error_class}" do
        result = described_class.build(response(status, {}), 'GET api/v1/users/1')
        expect(result).to be_an_instance_of(error_class)
      end
    end
  end

  describe '#message' do
    it "uses the body's error key" do
      error = described_class.build(response(404, { error: 'User not found' }), 'GET api/v1/users/1')
      expect(error.message).to eq('GET api/v1/users/1 failed: User not found')
    end

    it 'prefers error_human, which Zammad intends for end users' do
      error = described_class.build(
        response(422, { error: 'Validation failed', error_human: 'Name is required' }),
        'POST api/v1/groups'
      )
      expect(error.message).to eq('POST api/v1/groups failed: Name is required')
    end

    it 'falls back to the status when the body is not JSON' do
      error = described_class.build(response(502, '<html><body>Bad Gateway</body></html>'), 'GET api/v1/users/1')
      expect(error.message).to eq('GET api/v1/users/1 failed: HTTP 502')
    end

    it 'falls back to the status when the body has no error key' do
      error = described_class.build(response(400, { foo: 'bar' }), 'GET api/v1/users/1')
      expect(error.message).to eq('GET api/v1/users/1 failed: HTTP 400')
    end

    it 'falls back to the status when the error value is empty' do
      error = described_class.build(response(500, { error: '' }), 'GET api/v1/users/1')
      expect(error.message).to eq('GET api/v1/users/1 failed: HTTP 500')
    end

    it 'is the message alone without a response' do
      expect(ZammadAPI::NotFoundError.new('no ZammadAPI::Resources::User matched email').message)
        .to eq('no ZammadAPI::Resources::User matched email')
    end
  end

  describe 'accessors' do
    subject(:error) do
      described_class.build(response(404, { error: 'nope' }, 'x-request-id' => 'abc'), 'GET api/v1/users/1')
    end

    it 'exposes the status' do
      expect(error.status).to eq(404)
    end

    it 'exposes the decoded body' do
      expect(error.body).to eq({ error: 'nope' })
    end

    it 'exposes the headers' do
      expect(error.headers).to eq('x-request-id' => 'abc')
    end

    it 'exposes the server message' do
      expect(error.server_message).to eq('nope')
    end

    it 'returns nil accessors without a response' do
      bare = described_class.new('nothing matched')
      expect([bare.status, bare.body, bare.headers, bare.server_message]).to eq([nil, nil, {}, nil])
    end

    it 'reports the status its class is the name for, without a response' do
      bare = ZammadAPI::NotFoundError.new('nothing matched')
      expect(bare.status).to eq(404)
    end
  end

  describe ZammadAPI::RateLimitError do
    def retry_after(value)
      headers = value.nil? ? {} : { 'retry-after' => value }

      ZammadAPI::ResponseError.build(response(429, {}, headers), 'GET api/v1/users/1').retry_after
    end

    it 'exposes Retry-After as an integer' do
      expect(retry_after('30')).to eq(30)
    end

    it 'returns nil when the header is absent' do
      expect(retry_after(nil)).to be_nil
    end

    it 'returns nil when the header is not a number' do
      expect(retry_after('later')).to be_nil
    end

    it 'reads a figure with a zero in front in base ten' do
      expect(%w[010 08 0030].map { retry_after(it) }).to eq([10, 8, 30])
    end

    it 'reads a figure held as an Integer' do
      expect(retry_after(30)).to eq(30)
    end
  end
end
