# Contributing

```sh
bin/setup            # bundle install, plus the overcommit git hooks
bundle exec rake     # unit specs, RuboCop, Steep and the shipped signatures
```

| Task                     | What it does                                          |
| ------------------------ | ----------------------------------------------------- |
| `rake spec:unit`         | Unit specs; stubbed, no Zammad needed                 |
| `rake spec:integration`  | Integration specs against a live Zammad               |
| `rake spec`              | Both; needs `TEST_URL`, like the integration specs    |
| `rake rubocop`           | Style checks                                          |
| `rake steep`             | Type-check `lib/` against `sig/`, and `spec/typed/` the way a caller is checked |
| `rake rbs_published`     | Validate the signatures the gem ships, without `sig/vendor/` |

Set `COVERAGE=true` to produce a coverage report in `coverage/`.

## Testing against a live Zammad

The integration specs need a reachable Zammad instance and **will create and delete
records**, so they run only where `TEST_URL` names one, and there is no default: point it
at something disposable. Without it, `rspec` runs the unit specs and says the integration
specs were left out, `rspec spec/integration` fails for having nothing to run, and
`rake spec:integration` and `rake spec` stop before running anything.

```sh
export TEST_URL=https://zammad.example/   # a disposable Zammad, never one you keep data in
export TEST_USER=admin@example.com        # an administrator
export TEST_PASSWORD=test

bundle exec rake spec:integration
```

`spec/integration/zammad_api_spec.rb` is the whole suite. Each example creates the records
it needs under a name of its own and destroys them afterwards, and none asserts on what
else the instance holds, so it can run against the same Zammad any number of times, in
any order. A freshly booted Zammad is set up by its auto wizard on the first request.

CI runs it against three Zammads booted from source: the `stable-7.0` branch, `stable` and
`develop`. For each, the `integration` job clones Zammad, starts it, waits for it to
answer, then runs the integration specs. Trigger it by hand from the Actions tab
(`workflow_dispatch`) to test against another Zammad branch or tag.
