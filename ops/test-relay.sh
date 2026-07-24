#!/usr/bin/env bash
# Test suite for wow-magicops-memberpress-relay after deploy.
set -eu

WP_PATH="/home/a62523de/public_html"
BASE="https://worldofwalt.com/wp-json/wow-magicops/v1/memberpress-webhook"
: "${MP_RELAY_TOKEN:?MP_RELAY_TOKEN required}"
: "${MP_WEBHOOK_SECRET:?MP_WEBHOOK_SECRET required}"

pass=0
fail=0

assert_code() {
  local name="$1"
  local expect="$2"
  local url="$3"
  local body="${4:-}"
  local code
  if [ -n "$body" ]; then
    code=$(curl -sS -o /tmp/relay-test-body.txt -w '%{http_code}' -X POST "$url" \
      -H 'Content-Type: application/json' --data "$body")
  else
    code=$(curl -sS -o /tmp/relay-test-body.txt -w '%{http_code}' -X POST "$url")
  fi
  if [ "$code" = "$expect" ]; then
    echo "PASS $name ($code)"
    pass=$((pass+1))
  else
    echo "FAIL $name expected=$expect got=$code body=$(head -c 200 /tmp/relay-test-body.txt)"
    fail=$((fail+1))
  fi
}

echo "=== relay plugin tests ==="

# Plugin active
status=$(wp --path="$WP_PATH" plugin get wow-magicops-memberpress-relay --field=status 2>/dev/null || true)
if [ "$status" = "active" ]; then echo "PASS plugin active"; pass=$((pass+1)); else echo "FAIL plugin status=$status"; fail=$((fail+1)); fi

# REST route registered (wp-cli rest subcommand is not always installed)
route_code=$(curl -sS -o /dev/null -w '%{http_code}' -X POST "$BASE/$MP_RELAY_TOKEN")
if [ "$route_code" = "400" ] || [ "$route_code" = "401" ]; then
  echo "PASS REST route registered ($route_code)"
  pass=$((pass+1))
else
  echo "FAIL REST route missing (probe=$route_code)"
  fail=$((fail+1))
fi

assert_code "no token when token required" "401" "$BASE"
assert_code "wrong token" "401" "$BASE/bad-token-xyz"
assert_code "empty body" "400" "$BASE/$MP_RELAY_TOKEN" ""
assert_code "bad json to magicops via relay" "400" "$BASE/$MP_RELAY_TOKEN" "not-json"

# Valid JSON â€” MagicOps should accept header auth (200 received/disabled doesn't matter for auth test)
sample='{"event":"member-account-updated","type":"member","data":{"id":1,"email":"relay-test@invalid.example"}}'
code=$(curl -sS -o /tmp/relay-test-body.txt -w '%{http_code}' -X POST "$BASE/$MP_RELAY_TOKEN" \
  -H 'Content-Type: application/json' --data "$sample")
if [ "$code" = "200" ]; then
  echo "PASS relay forwards sample payload ($code)"
  pass=$((pass+1))
else
  echo "FAIL relay forward expected=200 got=$code body=$(head -c 200 /tmp/relay-test-body.txt)"
  fail=$((fail+1))
fi

# Direct MagicOps without header should 401
magicops_code=$(curl -sS -o /tmp/relay-test-body.txt -w '%{http_code}' -X POST \
  "https://my.worldofwalt.com/api/webhooks/memberpress" \
  -H 'Content-Type: application/json' --data "$sample")
if [ "$magicops_code" = "401" ]; then echo "PASS direct MP webhook rejects no auth ($magicops_code)"; pass=$((pass+1)); else echo "FAIL direct MP expected 401 got $magicops_code"; fail=$((fail+1)); fi

# Direct with header should 200
magicops_hdr=$(curl -sS -o /tmp/relay-test-body.txt -w '%{http_code}' -X POST \
  "https://my.worldofwalt.com/api/webhooks/memberpress" \
  -H 'Content-Type: application/json' \
  -H "X-MagicOps-Webhook-Secret: $MP_WEBHOOK_SECRET" \
  --data "$sample")
if [ "$magicops_hdr" = "200" ]; then echo "PASS direct MP header auth ($magicops_hdr)"; pass=$((pass+1)); else echo "FAIL direct MP header expected 200 got $magicops_hdr"; fail=$((fail+1)); fi

# mpdt_webhooks should point at relay not ?secret=
wh=$(wp --path="$WP_PATH" option get mpdt_webhooks --format=json)
if echo "$wh" | grep -q "my.worldofwalt.com/api/webhooks/memberpress?secret="; then
  echo "FAIL prod webhook still uses legacy ?secret= URL"
  fail=$((fail+1))
else
  echo "PASS no legacy prod ?secret= URL in mpdt_webhooks"
  pass=$((pass+1))
fi
if echo "$wh" | tr -d '\\' | grep -q "wow-magicops/v1/memberpress-webhook/$MP_RELAY_TOKEN"; then
  echo "PASS mpdt_webhooks contains relay URL"
  pass=$((pass+1))
else
  echo "FAIL mpdt_webhooks missing relay URL"
  fail=$((fail+1))
fi

echo "=== results: $pass passed, $fail failed ==="
[ "$fail" -eq 0 ]
