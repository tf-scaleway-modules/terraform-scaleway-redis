# Testing

Two suites: unit tests that never contact Scaleway, and an integration fixture that applies the module to a real account. Run the cheap checks first.

## Format, lint, validate, scan

```sh
tofu fmt -check -recursive
tflint --init && tflint --recursive
tofu init -backend=false && tofu validate
for d in examples/*/ tests/integration/; do (cd "$d" && tofu init -backend=false && tofu validate); done
mise run scan     # trivy config and trivy fs, as the Trivy CI job
```

`pre-commit run -a` runs the formatting and lint hooks and regenerates the terraform-docs block of the README.

## Unit tests

```sh
mise run test     # tofu test
```

`tests/main.tftest.hcl` uses `mock_provider "scaleway"`, so it needs no account, no key and no network beyond `tofu init`. It covers:

- the defaults and the arguments sent to the cluster (TLS on, write-only password and version, private network, ACL rules, settings, tags);
- one rejected-input run per validation block and per precondition in `main.tf`, each valid except for the rule under test;
- one run per `check` in `checks.tf` (`expect_failures = [check.<name>]`) and a clean configuration that raises none;
- the outputs of a private and a public cluster (`command = apply` on the mock provider).

CI runs the suite in the `validate-opentofu` job (GitHub Actions).

## Integration tests

`tests/integration/` applies the module to a real Scaleway account (region `fr-par`, zone `fr-par-1`). It is run by `mise run test-integration` and by the `integration` GitHub workflow, never by the unit suite. `tests/integration/run.sh` has two modes:

| Mode | Keys | What it proves |
|------|------|----------------|
| `owner` | `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` | Plan and apply of a standalone `RED1-MICRO` cluster on a private network with IPAM; the server reports `ready`, the version, node type, TLS, size, tags, a private endpoint and no public one; the random admin password is in no plan artifact (plan file, plan JSON, plan output) and no state (raw state, state JSON, state file), and `connection_string` carries no user information; the second plan is empty; destroy; no resource named with the run prefix is left |
| `least` | `SCW_ACCESS_KEY_LEAST`, `SCW_SECRET_KEY_LEAST`; prints `SKIPPED` when unset | The same flow with the least-privilege keys listed in `SECURITY.md` (IAM permission sets `RedisFullAccess` and `PrivateNetworksFullAccess`, project scope) |

Every name carries the prefix `tfmod-redis-it-<suffix>` (the GitHub run ID or the epoch, then the mode) and the tag `purpose=module-test`. The run destroys what it created on exit, also on failure or interruption (`EXIT`, `INT`, `TERM`). The leftover check only lists resources by prefix and never deletes; if a destroy fails, `run.sh` prints the listing and the path of the kept state.

`examples/complete` is the broad scenario (public endpoint with ACL rules, settings, tags) and is applied before a release: `tofu apply`, `tofu plan -detailed-exitcode` must exit 0, `tofu destroy`. The README compatibility table records the versions and date.

### Plan files

`run.sh` unpacks the saved plan (a zip) and searches every member, plus the plan JSON, the plan output, the raw state, the state JSON and the state file, for the random admin password. For `scaleway_redis_cluster` (provider 2.93.0) none contains it. Other Scaleway resources may keep write-only values in the provider-private data of a saved plan file (`tfplan`, `_new_extra_shim`); treat any saved plan file as a secret, never persist or upload it. State and plan JSON stay clean.

### Cost and duration

A standalone `RED1-MICRO` is billed hourly (a few cents per hour) and takes several minutes to become ready and again to be deleted; the VPC and private network are free. One `owner` run costs well under EUR 0.10 and takes about 6 to 8 minutes (apply about 4.5 minutes).

### Running in CI

The workflow `.github/workflows/integration.yml` needs `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` and `SCW_DEFAULT_PROJECT_ID` (and optionally `SCW_ACCESS_KEY_LEAST` and `SCW_SECRET_KEY_LEAST`) as **secrets of the GitHub environment `scaleway-sandbox`**, created by a maintainer. The environment is restricted to the `main` branch and `v*` tags (deployment branches and tags), so a pull request or any other ref never receives the keys, and only the integration job declares it: no other job (pre-commit, changelog check, release) can read them. The workflow never runs on pull requests. Without the secrets it shows the test job as skipped, with a `SKIPPED` warning. It runs on release tags, on pushes to `main` that change `*.tf` or `tests/**`, weekly (Monday 03:17 UTC) and on manual dispatch, one run at a time (`concurrency: scaleway-sandbox`), with `tofu` and `scw` downloaded and checksum-verified.

### Running locally

Pass the keys for the command only, from your secret store or `mise.local.toml` (gitignored), never through a committed file:

```sh
SCW_DEFAULT_PROJECT_ID=<project id> SCW_ACCESS_KEY=<key> SCW_SECRET_KEY=<secret> mise run test-integration
```

`MODE=owner tests/integration/run.sh` runs one mode.
