#!/usr/bin/env bash
# Integration test of the module against a real Scaleway account (terraform-testing).
#
#   MODE=owner tests/integration/run.sh   owner keys (SCW_ACCESS_KEY, SCW_SECRET_KEY)
#   MODE=least tests/integration/run.sh   least-privilege keys; prints SKIPPED when
#                                         SCW_ACCESS_KEY_LEAST / SCW_SECRET_KEY_LEAST are unset
#
# Environment:
#   SCW_ACCESS_KEY, SCW_SECRET_KEY, SCW_DEFAULT_PROJECT_ID   credentials and project (read by tofu and scw)
#   RUN_SUFFIX   optional, default the epoch (the CI workflow passes the run ID)
#
# Flow: plan, apply, server-side assertions with scw, secret checks (the random
# admin password must be in no plan artifact and no state), empty second plan,
# destroy, then the leftover listing. Everything is destroyed on exit, also on
# failure or interruption. The leftover check only lists, never deletes. No
# credential or password is ever printed or passed as an argument.
set -euo pipefail
set +x

mode=${MODE:?set MODE to owner or least}
case $mode in
  owner) ;;
  least)
    if [ -z "${SCW_ACCESS_KEY_LEAST:-}" ] || [ -z "${SCW_SECRET_KEY_LEAST:-}" ]; then
      echo "integration[least]: SKIPPED, SCW_ACCESS_KEY_LEAST / SCW_SECRET_KEY_LEAST are not set (TESTING.md)"
      exit 0
    fi
    export SCW_ACCESS_KEY=$SCW_ACCESS_KEY_LEAST SCW_SECRET_KEY=$SCW_SECRET_KEY_LEAST
    ;;
  *)
    echo "integration[$mode]: FAIL: MODE must be owner or least" >&2
    exit 1
    ;;
esac
: "${SCW_ACCESS_KEY:?set SCW_ACCESS_KEY (see TESTING.md)}" "${SCW_SECRET_KEY:?set SCW_SECRET_KEY}" "${SCW_DEFAULT_PROJECT_ID:?set SCW_DEFAULT_PROJECT_ID}"
export SCW_DEFAULT_ZONE=fr-par-1 SCW_DEFAULT_REGION=fr-par
zone=$SCW_DEFAULT_ZONE

suffix=$(printf '%s' "${RUN_SUFFIX:-${CI_PIPELINE_ID:-$(date +%s)}}" | tr -c 'a-zA-Z0-9-' '-')
suffix="${suffix%-}-$mode"
prefix=tfmod-redis-it-$suffix

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
dir=$root/tests/integration
work=$(mktemp -d)
state=$work/terraform.tfstate
export TF_IN_AUTOMATION=1 TF_INPUT=0 TF_DATA_DIR=$work/.terraform

# Random 28-character admin password (24 random characters, plus a prefix that
# satisfies the complexity rule), passed to tofu through the environment.
password="Aa1!$(head -c 64 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)"
export TF_VAR_admin_password=$password TF_VAR_suffix=$suffix

log() { echo "integration[$mode]: $*"; }
fail() {
  echo "integration[$mode]: FAIL: $*" >&2
  exit 1
}

# Prints what exists under this run's prefix (lists only, never deletes).
list_leftovers() {
  echo "integration[$mode]: resources named $prefix:" >&2
  scw redis cluster list name="$prefix" zone="$zone" -o json 2>&1 | python3 -I -c '
import json, sys
try:
    items = json.load(sys.stdin) or []
except ValueError:
    items = []
for i in items:
    print("  redis cluster %s (%s, %s)" % (i["id"], i["name"], i["status"]))' >&2 || true
  scw vpc private-network list name="$prefix" -o json 2>&1 | python3 -I -c '
import json, sys
try:
    items = json.load(sys.stdin) or []
except ValueError:
    items = []
for i in items:
    print("  private network %s (%s)" % (i["id"], i["name"]))' >&2 || true
}

leftover_count() {
  local redis pn
  redis=$(scw redis cluster list name="$prefix" zone="$zone" -o json | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin) or []))')
  pn=$(scw vpc private-network list name="$prefix" -o json | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin) or []))')
  echo $((redis + pn))
}

destroyed=false
cleanup() {
  local rc=$?
  trap - EXIT INT TERM
  if ! $destroyed && [ -f "$state" ]; then
    log "destroying"
    if ! tofu -chdir="$dir" destroy -auto-approve -no-color >"$work/destroy.txt" 2>&1; then
      grep -vF -f <(printf '%s' "$password") "$work/destroy.txt" | tail -20 >&2 || true
      # Keep the state: it lists what is left, and a later destroy can use it.
      echo "integration[$mode]: destroy failed; state kept in $work (TF_DATA_DIR=$work/.terraform): rerun the destroy from it, or delete the resources named $prefix by hand" >&2
      list_leftovers
      exit 1
    fi
  fi
  rm -rf "$work"
  exit "$rc"
}
# An interrupted run exits with the signal status after the cleanup (never PASS).
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Fails when the password appears in the file $1 (compared from a pattern file,
# so it is neither in an argument list nor printed).
contains_secret() { grep -qF -f <(printf '%s' "$password") "$1"; }
assert_no_secret() {
  if contains_secret "$1"; then
    fail "the admin password appears in $2"
  fi
}

# Positive control: the search must be able to fail. A temp file holding the
# password must be flagged, otherwise a broken search would pass every check.
self_test() {
  printf 'noise %s noise' "$password" >"$work/selftest.txt"
  if ! contains_secret "$work/selftest.txt"; then
    fail "self-test: the secret search does not detect a planted password"
  fi
  rm -f "$work/selftest.txt"
  log "self-test: the secret search detects a planted password"
}

# Plan artifacts and state must hold no secret (write-only argument).
secret_checks() {
  tofu -chdir="$dir" show -no-color -json "$work/plan.bin" >"$work/plan.json"
  python3 -I -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    for n in z.namelist():
        sys.stdout.buffer.write(z.read(n))' "$work/plan.bin" >"$work/plan.unzipped"
  assert_no_secret "$work/plan.bin" "the plan file"
  assert_no_secret "$work/plan.unzipped" "the plan file contents"
  assert_no_secret "$work/plan.json" "the plan JSON"
  assert_no_secret "$work/plan.txt" "the plan output"
  tofu -chdir="$dir" state pull >"$work/state.pulled"
  tofu -chdir="$dir" show -no-color -json >"$work/state.json"
  assert_no_secret "$work/state.pulled" "the raw state"
  assert_no_secret "$work/state.json" "the state JSON"
  assert_no_secret "$state" "the state file"
  # With password_wo the provider keeps password empty and builds the
  # connection string without user information.
  python3 -I -c '
import json, sys
state = json.load(open(sys.argv[1]))
res = [r for r in state["resources"] if r["type"] == "scaleway_redis_cluster"]
assert len(res) == 1, "one cluster in state"
attrs = res[0]["instances"][0]["attributes"]
assert not attrs.get("password"), "password is set in state"
assert not attrs.get("password_wo"), "password_wo is set in state"
assert "@" not in (attrs.get("connection_string") or ""), "connection_string carries user information"
assert attrs.get("password_wo_version") == 1, "password_wo_version"' "$work/state.pulled" ||
    fail "state content"
  log "the password is in no plan artifact and no state; connection_string has no user information"
}

# Asserts what the server holds.
check_server() {
  local id uuid
  id=$(tofu -chdir="$dir" output -raw cluster_id)
  uuid=${id#*/}
  scw redis cluster get "$uuid" zone="$zone" -o json >"$work/cluster.json"
  python3 -I -c '
import json, sys
c = json.load(open(sys.argv[1]))
name = sys.argv[2]
assert c["status"] == "ready", "status %s" % c["status"]
assert c["name"] == name, "name"
assert c["version"].startswith("8.6.6"), "version %s" % c["version"]
assert c["node_type"].upper() == "RED1-MICRO", "node type"
assert c["tls_enabled"] is True, "tls"
assert c["cluster_size"] == 1, "cluster size"
assert "purpose=module-test" in c["tags"], "tags"
eps = c["endpoints"]
assert any(e.get("private_network") for e in eps), "private endpoint missing"
assert not any(e.get("public_network") is not None for e in eps), "unexpected public endpoint"
assert not c.get("acl_rules"), "unexpected ACL rules"' "$work/cluster.json" "$prefix" ||
    fail "server-side assertions"
  tofu -chdir="$dir" output -json private_endpoint | python3 -I -c '
import json, sys
e = json.load(sys.stdin)
assert e and e["ips"] and e["port"], "private endpoint output"' || fail "private endpoint output"
  tofu -chdir="$dir" output -raw cluster_certificate | grep -q 'BEGIN CERTIFICATE' || fail "certificate output"
  # A null output is not kept in the state, so it is absent from `output -json`.
  tofu -chdir="$dir" output -json | python3 -I -c '
import json, sys
assert json.load(sys.stdin).get("public_endpoint") is None, "public_endpoint output is not null"' ||
    fail "public_endpoint output is not null"
  log "cluster ready: version, node type, TLS, size, tags, private endpoint only, certificate"
}

second_plan_empty() {
  local rc=0
  tofu -chdir="$dir" plan -no-color -detailed-exitcode >"$work/plan2.txt" 2>&1 || rc=$?
  if [ "$rc" -ne 0 ]; then
    # The diff is shown without the password (it is never in a plan).
    sed -n '/will be\|must be\|forces replacement/,+12p' "$work/plan2.txt" | grep -vF -f <(printf '%s' "$password") >&2 || true
    fail "second plan is not empty (exit $rc)"
  fi
  log "second plan empty (exit 0)"
}

self_test
tofu -chdir="$dir" init -no-color -backend-config="path=$state" >/dev/null
tofu -chdir="$dir" plan -no-color -out="$work/plan.bin" >"$work/plan.txt"
log "planned"
start=$(date +%s)
tofu -chdir="$dir" apply -no-color -auto-approve "$work/plan.bin" >"$work/apply.txt" 2>&1 || {
  grep -vF -f <(printf '%s' "$password") "$work/apply.txt" | tail -20 >&2
  fail "apply"
}
log "applied in $(($(date +%s) - start))s"

secret_checks
check_server
second_plan_empty

tofu -chdir="$dir" destroy -auto-approve -no-color >"$work/destroy.txt" 2>&1 || {
  grep -vF -f <(printf '%s' "$password") "$work/destroy.txt" | tail -20 >&2 || true
  fail "destroy"
}
destroyed=true
log "destroyed"
left=$(leftover_count)
if [ "$left" -ne 0 ]; then
  list_leftovers
  fail "$left resource(s) left over after destroy"
fi
log "no leftover named $prefix"
log "PASS"
