# frozen_string_literal: true

# Drives the Zammad that TEST_URL names, as its administrator.
#
# Each example makes the records it needs under a name of its own and
# destroys them afterwards, and none asserts on what else the instance
# holds, so the suite passes against the same Zammad as often as it is run.
RSpec.describe ZammadAPI do
  let(:client) { LiveZammad.client }
  let(:suffix) { SecureRandom.hex(4) }
  let(:made)   { [] }

  after { made.reverse_each(&:destroy) }

  def create_group(**attributes)
    client.groups.create(name: "spec-#{suffix}", **attributes).tap { made << it }
  end

  def create_ticket
    client.tickets.create(
      title:    "spec ticket #{suffix}",
      group:    'Users',
      customer: LiveZammad.login,
      article:  { subject: 'first', body: 'created by the integration specs', type: 'note' }
    ).tap { made << it }
  end

  describe 'signing in' do
    it 'reads the account the credentials belong to' do
      expect(client.me.login).to eq(LiveZammad.login)
    end

    it 'reads the version of the instance' do
      expect(client.version).to match(/\A\d+\.\d+/)
    end

    it 'accepts an access token' do
      name  = "spec-#{suffix}"
      token = client.post('api/v1/user_access_token', body: { name: name, permission: ['ticket.agent'] }).body.fetch(:token)

      expect(described_class::Client.new(url: LiveZammad.url, http_token: token).me.login).to eq(LiveZammad.login)
    ensure
      id = client.get('api/v1/user_access_token').body.fetch(:tokens).find { it[:name] == name }&.fetch(:id)
      client.delete("api/v1/user_access_token/#{id}") if id
    end

    it 'refuses credentials that are wrong' do
      stranger = LiveZammad.client(user: 'nobody', password: 'wrong')

      expect { stranger.me }.to raise_error(ZammadAPI::AuthenticationError) { expect(it.status).to eq(401) }
    end
  end

  describe 'every resource' do
    described_class::Client::RESOURCES.each do |name, resource_class|
      it "lists and finds #{name}" do
        create_ticket if %i[tickets ticket_articles].include?(name)
        first = client.resource(name).first

        expect(first).to be_a(resource_class)
        expect(client.resource(name).find(first.id)).to eq(first)
      end
    end
  end

  describe 'a record' do
    it 'is created and found again' do
      group = create_group(note: 'first')

      expect(client.groups.find(group.id)).to have_attributes(name: "spec-#{suffix}", note: 'first')
    end

    it 'saves only what changed' do
      group = create_group(note: 'first')
      group.note = 'second'

      expect(group.changes).to eq(note: %w[first second])
      expect(group.save).to be(true)
      expect(client.groups.find(group.id)).to have_attributes(name: group.name, note: 'second')
    end

    it 'is updated in one call' do
      group = create_group
      group.update!(note: 'updated')

      expect(client.groups.find(group.id).note).to eq('updated')
    end

    it 'drops unsaved changes on reload' do
      group = create_group(note: 'first')
      group.note = 'unsaved'

      expect(group.reload).to have_attributes(note: 'first', changed?: false)
    end

    it 'reports a save Zammad rejects, and raises from save!' do
      organization = client.organizations.new(name: '')

      expect(organization.save).to be(false)
      expect(organization.error).to be_a(ZammadAPI::ValidationError)
      expect { organization.save! }.to raise_error(ZammadAPI::ValidationError)
    end

    it 'is destroyed' do
      group = client.groups.create(name: "spec-#{suffix}")

      expect(group.destroy).to be(true)
      expect(group).to be_destroyed
      expect(client.groups.exists?(group.id)).to be(false)
    end

    it 'is destroyed by its id' do
      user         = client.users.create(firstname: 'Spec', lastname: suffix, email: "spec-#{suffix}@example.com")
      organization = client.organizations.create(name: "spec-#{suffix}")

      expect(client.users.destroy(user.id)).to be(true)
      expect(client.organizations.destroy(organization.id)).to be(true)
      expect([client.users.exists?(user.id), client.organizations.exists?(organization.id)]).to eq([false, false])
    end

    it 'is a NotFoundError where there is none' do
      expect { client.groups.find(0) }.to raise_error(ZammadAPI::NotFoundError, %r{\AGET api/v1/groups/0 failed: })
    end
  end

  describe 'a collection' do
    let!(:groups) { %w[a b].map { create_group(name: "spec-#{suffix}-#{it}") } }

    it 'walks every page' do
      ids = []
      client.groups.in_batches(of: 1) { |page| ids.concat(page.map(&:id)) }

      expect(ids).to eq(client.groups.pluck(:id)).and include(*groups.map(&:id))
    end

    it 'yields record by record' do
      expect(client.groups.find_each(batch_size: 1).map(&:id)).to eq(client.groups.pluck(:id))
    end

    it 'reads one page' do
      first, second = [1, 2].map { client.groups.page(it, per_page: 1).to_a }

      expect([first.size, second.size]).to eq([1, 1])
      expect(first).not_to eq(second)
    end

    it 'reads the first records' do
      expect(client.groups.first(2).size).to eq(2)
    end

    it 'sorts on the server' do
      names = groups.map(&:name)

      expect(client.groups.order(:name).pluck(:name) & names).to eq(names)
      expect(client.groups.order(name: :desc).pluck(:name) & names).to eq(names.reverse)
    end
  end

  describe 'a search' do
    it 'finds the account it is signed in as' do
      expect(client.users.search(LiveZammad.login).map(&:login)).to include(LiveZammad.login)
    end

    it 'finds tickets' do
      create_ticket

      expect(client.tickets.search('*').first).to be_a(ZammadAPI::Resources::Ticket)
    end

    it 'counts its hits' do
      create_ticket
      tickets = client.tickets.search('*')

      expect(tickets.count).to eq(tickets.to_a.size).and be_positive
    end

    # A search is served newest first unless it is told otherwise.
    it 'sorts its hits' do
      2.times { create_ticket }
      ids = client.tickets.search('*').order(:id).first(2).map(&:id)

      expect(ids.size).to eq(2)
      expect(ids).to eq(ids.sort)
    end

    it 'is empty where nothing matches' do
      expect(client.groups.search("no-such-group-#{suffix}")).to be_empty
    end
  end

  describe 'find_by' do
    it 'walks a resource that has no search' do
      expect(client.ticket_states.find_by(name: 'new')).to have_attributes(name: 'new')
    end

    it 'searches where it can, and compares every value' do
      me = client.me

      expect(client.users.find_by(login: me.login, email: me.email)).to eq(me)
    end

    it 'answers nil, and find_by! raises, where nothing matches' do
      expect(client.groups.find_by(name: "no-such-group-#{suffix}")).to be_nil
      expect { client.groups.find_by!(name: "no-such-group-#{suffix}") }.to raise_error(ZammadAPI::NotFoundError)
    end
  end

  describe 'a ticket' do
    let(:ticket) { create_ticket }

    it 'is created with its first article' do
      expect(ticket.number).not_to be_nil
      expect(ticket.articles.map(&:body)).to eq(['created by the integration specs'])
    end

    it 'takes another article' do
      article = ticket.add_article(subject: 'second', body: 'another one', type: 'note')

      expect(ticket.articles.map(&:id)).to eq([ticket.articles.first.id, article.id])
    end

    it 'carries a file there and back' do
      ticket.add_article(
        body:        'see attachment',
        type:        'note',
        attachments: [{ filename: 'hello.txt', data: ['hello world'].pack('m0'), 'mime-type': 'text/plain' }]
      )
      attachment = ticket.articles.last.attachments.first

      expect(attachment.filename).to eq('hello.txt')
      expect(attachment.download).to eq('hello world')
    end

    it 'is closed by an update' do
      expect(ticket.update(state: 'closed')).to be(true)
      expect(client.tickets.find(ticket.id).state).to eq('closed')
    end
  end

  describe 'acting on behalf of a user' do
    it 'reads as that user' do
      ticket = create_ticket

      expect(client.on_behalf_of(LiveZammad.login) { it.tickets.find(ticket.id) }).to eq(ticket)
    end

    # Acting for the account the client is signed in as reads the same with
    # the header as without. A user Zammad does not know is refused, which is
    # the answer that says the header arrived.
    it 'is refused for a user Zammad does not know' do
      stranger = client.on_behalf_of("nobody-#{suffix}@example.com")

      expect { stranger.groups.first }.to raise_error(ZammadAPI::AuthorizationError)
    end
  end

  describe 'a raw request' do
    it 'reads, writes and deletes by query' do
      tag  = { object: 'Ticket', o_id: create_ticket.id, item: 'integration-spec' }
      tags = -> { client.get('api/v1/tags', query: tag.slice(:object, :o_id)).body }

      client.post('api/v1/tags/add', query: tag)
      expect(tags.call).to eq(tags: ['integration-spec'])

      client.delete('api/v1/tags/remove', query: tag)
      expect(tags.call).to eq(tags: [])
    end

    it 'sends a body' do
      group    = create_group
      response = client.put("api/v1/groups/#{group.id}", body: { note: 'raw' })

      expect(response.status).to eq(200)
      expect(response.body).to include(id: group.id, note: 'raw')
    end
  end

  describe 'a resource of your own' do
    let(:role_class) { Class.new(ZammadAPI::Resources::Base) { path 'api/v1/roles' } }

    it 'is listed and found like the modelled ones' do
      roles = client.resource(role_class)

      expect(roles.pluck(:name)).to include('Admin', 'Agent', 'Customer')
      expect(roles.find_by(name: 'Agent')).to be_a(role_class)
    end
  end
end
