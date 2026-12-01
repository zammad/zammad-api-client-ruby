# frozen_string_literal: true

RSpec.describe ZammadAPI::Resources::Ticket do
  subject(:ticket) { described_class.from_response(unit_transport, id: 42, title: 'Help') }

  let(:articles_url) { "#{ClientHelper::BASE_URL}api/v1/ticket_articles/by_ticket/42" }
  let(:article_url) { "#{ClientHelper::BASE_URL}api/v1/ticket_articles" }

  describe '#articles' do
    it 'requests the articles of this ticket' do
      stub = stub_request(:get, articles_url).with(query: { 'expand' => 'true' }).to_return(json_response([]))
      ticket.articles
      expect(stub).to have_been_requested
    end

    it 'returns article records' do
      stub_request(:get, articles_url).with(query: hash_including({}))
        .to_return(json_response([{ id: 1, body: 'first' }, { id: 2, body: 'second' }]))

      expect(ticket.articles.map(&:body)).to eq(%w[first second])
    end

    it 'returns persisted articles' do
      stub_request(:get, articles_url).with(query: hash_including({})).to_return(json_response([{ id: 1 }]))

      expect(ticket.articles.first).to be_persisted
    end

    it 'raises ParseError when the response is not a list' do
      stub_request(:get, articles_url).with(query: hash_including({})).to_return(json_response({ id: 1 }))

      expect { ticket.articles }
        .to raise_error(ZammadAPI::ParseError, 'expected a JSON array, got Hash')
    end

    it 'says to save an unsaved ticket rather than requesting a path without an id' do
      unsaved = described_class.new(unit_transport, title: 'Help')

      expect { unsaved.articles }.to raise_error(ZammadAPI::Error, /Ticket has no id, save it first/)
    end

    it 'escapes a traversal in the id instead of reaching another endpoint' do
      escaped = "#{ClientHelper::BASE_URL}api/v1/ticket_articles/by_ticket/1%2F..%2F..%2Fusers"
      stub = stub_request(:get, escaped).with(query: hash_including({})).to_return(json_response([]))

      described_class.from_response(unit_transport, id: '1/../../users').articles

      expect(stub).to have_been_requested
    end
  end

  describe '#add_article' do
    it 'creates the article for this ticket' do
      stub = stub_request(:post, article_url)
        .with(query: { 'expand' => 'true' }, body: '{"body":"hello","ticket_id":42}')
        .to_return(json_response({ id: 9, body: 'hello', ticket_id: 42 }, status: 201))

      ticket.add_article(body: 'hello')
      expect(stub).to have_been_requested
    end

    it 'returns the created article' do
      stub_request(:post, article_url).with(query: hash_including({}))
        .to_return(json_response({ id: 9, body: 'hello' }, status: 201))

      expect(ticket.add_article(body: 'hello')).to be_a(ZammadAPI::Resources::TicketArticle)
    end

    # `ticket.add_article(params.require(:article).permit(:body))`, which is
    # taken apart here before the article is built from it.
    it 'reads strong parameters as the Hash they convert to' do
      stub = stub_request(:post, article_url)
        .with(query: { 'expand' => 'true' }, body: '{"body":"hello","ticket_id":42}')
        .to_return(json_response({ id: 9, body: 'hello', ticket_id: 42 }, status: 201))

      ticket.add_article(StrongParameters.new(body: 'hello'))
      expect(stub).to have_been_requested
    end

    it 'uses its own id over a ticket_id in the attributes' do
      stub = stub_request(:post, article_url)
        .with(query: { 'expand' => 'true' }, body: '{"ticket_id":42,"body":"hello"}')
        .to_return(json_response({ id: 9, ticket_id: 42 }, status: 201))

      ticket.add_article(ticket_id: 9, body: 'hello')
      expect(stub).to have_been_requested
    end

    context 'when the ticket has not been saved' do
      subject(:ticket) { described_class.new(unit_transport, title: 'Help') }

      it 'refuses locally' do
        expect { ticket.add_article(body: 'hello') }.to raise_error(ZammadAPI::Error, /has no id, save it first/)
      end
    end
  end

  describe 'an article given with the ticket' do
    let(:tickets_url) { "#{ClientHelper::BASE_URL}api/v1/tickets" }

    it 'is sent inside the ticket that is created' do
      stub = stub_request(:post, tickets_url)
        .with(query: { 'expand' => 'true' }, body: { title: 'Help', article: { body: 'It broke.', type: 'note' } })
        .to_return(json_response({ id: 43, title: 'Help' }, status: 201))

      unit_client.tickets.create(title: 'Help', article: { body: 'It broke.', type: 'note' })
      expect(stub).to have_been_requested
    end

    it 'is sent with the update it is staged for' do
      stub = stub_request(:put, "#{tickets_url}/42")
        .with(query: { 'expand' => 'true' }, body: { state: 'closed', article: { body: 'Done.', type: 'note' } })
        .to_return(json_response({ id: 42, title: 'Help', state: 'closed' }))

      ticket.update(state: 'closed', article: { body: 'Done.', type: 'note' })
      expect(stub).to have_been_requested
    end
  end
end
