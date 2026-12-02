# Changelog

## [2.0.0.alpha1] - 2026-12-02

The first prerelease of 2.0, a breaking release that modernises the whole gem. See
[UPGRADING.md][upgrading] for the complete before/after guide.

Everything below is what changed since 1.4.0. It is published as an alpha so that it can
still change: names, defaults and behaviour may differ in 2.0.0. A prerelease has to be
asked for, with `gem install zammad_api --pre` or `gem 'zammad_api', '~> 2.0.0.alpha'`.

### Breaking

- Ruby 3.4 or later is required.
- `Client.new` takes keyword arguments: `Client.new(**config)`. A positional Hash or an
  unknown option raises `ArgumentError`.
- `logger:` takes a `Logger`, or anything that responds to `debug`, rather than `true`.
- The resource readers are plural: `client.tickets`, `client.users`, `client.groups`,
  `client.organizations`, `client.ticket_articles`, `client.ticket_priorities` and
  `client.ticket_states`. The singular names raise `NoMethodError`.
- The readers are a fixed list; 1.x resolved any `client.<name>` to a class under
  `ZammadAPI::Resources`. For another endpoint, use `client.resource(YourClass)`.
- `client.on_behalf_of = 'login'` and `client.perform_on_behalf_of` are
  `client.on_behalf_of('login')`, which returns a new client and takes a block. A blank
  identifier raises `ArgumentError`.
- A configuration with more than one kind of credentials raises `ConfigurationError`.
  1.x sent the first and ignored the rest.
- A collection walks every page. `each` used to stop after the first: 100 records for
  `all`, 10 for `search`.
- A collection fetches as many records per request as the endpoint serves (1000 on most
  index endpoints, 100 on tickets, 200 on a search) rather than a fixed 100. `page(n)`
  without `per_page:` is a page of that size.
- `all` and `search` take no paging or filter keywords: `all(per_page: 50)` is
  `find_each(batch_size: 50)` or `page(1, per_page: 50)`, `search(query: 'zammad')` is
  `search('zammad')`, and `search(query: 'z', page: 2, per_page: 50)` is
  `search('z').page(2, per_page: 50)`. `all(active: true)` never filtered; use `search` or
  `detect`.
- `page(number, per_page)` with a block is `page(number, per_page: size)`, which returns a
  new collection. `page_next`, `page_prev` and `Collection#[]` were removed.
- `Collection#find` with an id raises `ArgumentError`: it is `Enumerable#find`. Look a
  record up with `client.tickets.find(1)`.
- `search` raises `ZammadAPI::Error` on `ticket_states`, `ticket_priorities` and
  `ticket_articles`, which Zammad has no search endpoint for.
- `record.save` returns `false` on a validation failure and leaves it in `record.error`.
  `save!` raises, and so does `create`. Every other failure raises from both.
- `record.destroy` and `record.reload` raise for a record that was never saved. `destroy`
  marks the record `destroyed?`, and `persisted?` is false for it.
- `record.id = ...` raises `ZammadAPI::Error`.
- `record.attributes` and `record.changes` are frozen, and `record.to_h` is a deep copy.
  Assign through a writer to stage a change.
- `record.attributes = {...}` is no longer a writer: it stages an attribute called
  `attributes`. Use `assign_attributes` or `update`.
- A reader for an attribute the record does not carry raises `NoMethodError` instead of
  answering `nil`. Use `record[:x]`, `fetch(:x, nil)` or `key?(:x)` where an attribute may
  be absent.
- `record.new_instance` is `new_record?` and `persisted?`, and the instance-level `url` is
  the class-level `resource_path`.
- `ticket.article(…)` is `ticket.add_article(…)`.
- `ZammadAPI::Error` descends from `StandardError` instead of `RuntimeError`.
- `ZammadAPI::ResourceNotFoundError` is `ZammadAPI::UnknownResourceError`, raised by
  `client.resource(:name)` for a name that is no resource. A 404 is
  `ZammadAPI::NotFoundError`.
- No Faraday exception leaves a request: an unreachable host raises
  `ZammadAPI::ConnectionError` and a timeout `ZammadAPI::TimeoutError`.
- `ResponseError#response` is a `ZammadAPI::Response`, not a Faraday object, and `#body` is
  the decoded payload.
- An error message names the request that failed:
  `GET api/v1/tickets/1 failed: Couldn't find Ticket with 'id'="1"`.
  `ResponseError#operation` and `#resource_class` were removed.
- `ZammadAPI::ListBase`, `ListAll` and `ListSearch` are `ZammadAPI::Collection`, and
  `ZammadAPI::Dispatcher` is `ZammadAPI::ResourceProxy`. `ZammadAPI::Log` and
  `ZammadAPI::JsonHelper` were removed.

### Added

- `client.get`, `client.post`, `client.put` and `client.delete` reach any endpoint of the
  Zammad API, with `query:`, `body:` and `headers:`. They return a `ZammadAPI::Response`
  and keep authentication, timeouts, retries, credential redaction, JSON decoding and the
  error classes. A path is relative to the instance URL, and one that opens with a scheme
  raises `ArgumentError`, so the credentials stay with the configured instance.
- Request and connection timeouts (`timeout`, `open_timeout`), on by default at 60 and
  10 seconds. 1.x waited as long as the server took, so a call that used to hang now
  raises `TimeoutError`, or `ConnectionError` when the connection is not opened in time.
- Automatic retry with exponential backoff for a `GET` on connection failures, timeouts
  and the statuses 429, 500, 502, 503 and 504. A `Retry-After` within `timeout` is
  honoured, and a longer one ends the retries. A write is never retried: a repeated ticket
  update carrying an `article` adds that article, and sends its e-mail, twice.
- A specific error class per status: `AuthenticationError` (401), `AuthorizationError`
  (403), `NotFoundError` (404), `ValidationError` (422) and `RateLimitError` (429, with
  `#retry_after`). Network failures raise `ConnectionError` or `TimeoutError`.
- `Collection#order`, `#page`, `#in_batches`, `#find_each`, `#count`, `#pluck` and
  `#empty?`, plus `client.x.order(...)` as a shorthand for `all.order(...)`.
- `order` sorts on the server: `order(:name)`, `order(name: :desc)`,
  `order(:active, name: :desc)`, read the way ActiveRecord reads them, and a second
  `order` sorts within the first. `/api/v1/tickets` and `/api/v1/users` hardcode id order,
  so `order` on those raises `ArgumentError`; a search sorts for every resource that can be
  searched.
- `search(term, **filters)` passes its keywords on to the search endpoint, for what it
  narrows by besides the term: `condition:` and `ids:`, and `role_ids:`, `group_ids:` and
  `permissions:` on users. A blank term raises `ArgumentError`; `'*'` asks for every record.
- A resource proxy is `Enumerable` over `all`, so `client.tickets.each`,
  `client.tickets.first(5)`, `client.tickets.map`, `#find_each`, `#in_batches`, `#page`,
  `#pluck` and `#count` all work without naming `all`. `client.x.find(id)` keeps
  its own meaning rather than becoming `Enumerable#find`; `detect` is the block form.
- `Collection#count` costs a single request on a search endpoint, which Zammad can count
  without returning the records. Elsewhere it walks.
- `Collection#first` sizes its own request: `all.first` is one request for one record and
  `all.first(5)` one request for five. `empty?` asks for one record the same way.
- A walk of an index ends at the first page shorter than the size it asked for, and a
  search walk at the first empty page, since Zammad can serve a short page with more hits
  behind it.
- `client.<resource>.find_by(**params)` and `#find_by!`, which look a record up by
  attribute value, and `client.<resource>.exists?(id)`. `find_by` answers with the first
  record that carries all the values, or `nil`: by its id where `id:` is given, through a
  search for the longest String value where the resource has a search endpoint, and by
  walking the index everywhere else.
- The page size is clamped to what an endpoint serves (100 for `/api/v1/tickets`, 200 for
  a search, 1000 for the other index endpoints). Asking for more used to end iteration
  after the first page, because Zammad capped the response and the short page read as the
  end of the list.
- `ZammadAPI::PaginationError`, raised when an endpoint answers a page with the records of
  the page before it, instead of paging forever.
- `Base#reload`, `#persisted?`, `#destroyed?`, `#[]`, `#[]=`, `#fetch`, `#key?`, `#to_h` and
  a readable `#inspect` that blanks attributes naming a credential.
- `record.update(attributes)`, `record.update!(attributes)` and
  `record.assign_attributes(attributes)`. Attributes can be a Hash or anything with
  `to_hash`, such as permitted `ActionController::Parameters`.
- `ssl_verify`, `proxy`, `user_agent`, `retries` and `retry_interval` client options.
  The default `User-Agent` is now `zammad_api-ruby/<version>` rather than
  `Zammad API Ruby`.
- `adapter` and `middleware` client options, the seam into the Faraday stack, for a
  persistent-connection adapter or instrumentation. An adapter set inside the
  `middleware:` callable takes the place of `adapter:`. A Faraday error while building the
  connection surfaces as `ConfigurationError`.
- RBS signatures in `sig/`, verified by Steep in CI.
- `respond_to?` answers correctly for attribute readers and resource methods.
- Records implement `deconstruct_keys`, so they can be used with `case/in` pattern
  matching. `Config` and `Response` are `Data` objects and match as well.
- `Client#with(**options)` derives a new client with changed options. The options are
  re-validated, any `on_behalf_of` scope is carried over, and naming credentials replaces
  the ones the client has.
- `Client.from_env` builds a client from `ZAMMAD_URL`, `ZAMMAD_TOKEN`,
  `ZAMMAD_OAUTH2_TOKEN`, `ZAMMAD_USER` and `ZAMMAD_PASSWORD`, with
  passed-in options winning. A blank variable counts as unset.
- `Client#me`, the user the credentials authenticate as, and `Client#version`, the version
  of the Zammad instance.
- `Response#decoded(:object | :array)` checks the shape of a response body in one place,
  so an unexpected payload raises `ParseError`.
- Records compare as the Zammad records they came from: two records of the same kind with
  the same id are equal, and `#hash` agrees, so `uniq`, `Set`, `include?` and records as
  Hash keys all work. A record with no id stays equal only to itself.
- `record.to_json` and `record.as_json` render a record's attributes. `to_json` previously
  fell through to `Object#to_json`, which serialized a record as the string
  `"#<ZammadAPI::Resources::Ticket:0x...>"`.
- `client.resource(SomeClass)` takes a subclass of `ZammadAPI::Resources::Base` and answers
  with a proxy for it, so an endpoint this gem does not model gets records, pagination,
  `find_by`, change tracking and `save` from a class that declares its `path`. `searchable`,
  `max_per_page` and `sortable` say what else is true of the endpoint.
- Typed records. `ResourceProxy` and `Collection` are generic over the resource they hold,
  so `client.tickets` is a `ResourceProxy[Resources::Ticket]` and `find`, `first`,
  `find_by`, the block of `each` and a search all answer with a `Ticket`. Each resource
  declares the long-standing attributes of its kind, so `ticket.title` is a
  `String` and `ticket.titel` is a type error. `spec/typed/usage.rb` is checked by
  `rake steep` the way a caller's code is.

### Fixed

- Credentials no longer reach the debug log or `inspect`: 1.x logged `user:password` when a
  client was built and wrote payloads out as they stood. Keys, query parameters and headers
  that name a credential are redacted, and a path is logged without its query string.
- An exception inside the block of `perform_on_behalf_of` no longer leaves the `From`
  header set on every later request; the block form of `on_behalf_of` scopes a client of
  its own.
- A Zammad served from a sub-path (`https://example.com/zammad/`) works; 1.x sent every
  request to the root of the host.
- Query parameters are encoded by Faraday; 1.x sent a list or a Hash, such as a search
  `condition`, as its Ruby `inspect`.
- A Hash inside an Array attribute has Symbol keys like every other; 1.x left it the
  String keys Zammad sent.
- A response body that is not JSON is no longer read as an empty Hash: a 2xx where a
  record was expected raises `ParseError`.
- A name that is no resource raises rather than resolving to a class that is not a
  resource, as `client.base` resolved to `Resources::Base`.
- Record ids are percent-encoded wherever they go into a path, attachment downloads and
  article lists included.
- `save` on a record with nothing staged sends no request; 1.x sent an empty `PUT`, which
  bumped `updated_at` and `updated_by`.
- `record[:x] = 1` stages the attribute it names; 1.x took it for an attribute called `[]`.
- `add_article` on a ticket that has not been saved raises `ZammadAPI::Error`, where 1.x's
  `article` posted it with `ticket_id: null`.
- A `url` carrying `user:password@` raises `ConfigurationError`, where 1.x sent those in
  place of a configured token, and so does one without a host, such as `http://:3000/`,
  which 1.x sent to localhost.
- A subclass of a resource inherits its API path; in 1.x `class MyTicket < Ticket; end`
  had none.

### Changed

- `client.<resource>.destroy(id)` deletes directly instead of fetching the record first.
- `client.<resource>` returns the same proxy each time rather than allocating one per call.
  The proxies are built with the client, so a client stays immutable once built and safe to
  share between threads.
- A String request body is sent as it is rather than encoded as a JSON string.

## [1.4.0] - 2026-08-25
- Follow up - c3af2a9 - Fixes #29 - [JSON::ParserError on gateway timeout when proxy responds with HTML](https://github.com/zammad/zammad-api-client-ruby/issues/29)
- Dependencies updated

## [1.3.1] - 2026-04-28
- Fixes #29 - [JSON::ParserError on gateway timeout when proxy responds with HTML](https://github.com/zammad/zammad-api-client-ruby/issues/29)

## [1.3.0] - 2026-04-28
- Maintenance update, added minimum Ruby version 3.0.

## [1.2.0] - 2023-07-20
- Updated dependency `faraday` to `v2`.

## [1.1.0] - 2023-05-11
- Switch to dual licensing under AGPL-3.0 or MIT licenses.

## [1.0.8] - 2022-04-28
- Fixed Faraday deprecation warnings.

## [1.0.7] - 2022-04-14
- Updated package dependencies and tests.

[upgrading]: https://github.com/zammad/zammad-api-client-ruby/blob/master/UPGRADING.md
[2.0.0.alpha1]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.4.0...v2.0.0.alpha1
[1.4.0]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.3.1...v1.4.0
[1.3.1]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.0.8...v1.1.0
[1.0.8]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.0.7...v1.0.8
[1.0.7]: https://github.com/zammad/zammad-api-client-ruby/compare/v1.0.6...v1.0.7
