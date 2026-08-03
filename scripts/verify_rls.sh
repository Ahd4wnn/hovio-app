#!/usr/bin/env bash
# Verifies Step 1's checkpoint: two Supabase Auth accounts exist and neither
# can read the other's rows. Creates two throwaway test accounts via the
# Admin API (pre-confirmed, no inbox needed), provisions each through the
# running FastAPI backend, seeds one fixture row per user directly via the
# service role, then checks cross-user reads on profiles/conversations
# return empty via each user's own JWT + the anon key.
#
# Requires: curl, jq. Reads api/.env for Supabase creds.
# Usage: BACKEND_URL=http://<host>:8000 ./scripts/verify_rls.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/../api/.env"
BACKEND_URL="${BACKEND_URL:-http://localhost:8000}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE" >&2
  exit 1
fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

PASS=0
FAIL=0

check() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS  $label"
    PASS=$((PASS + 1))
  else
    echo "FAIL  $label (expected $expected, got $actual)"
    FAIL=$((FAIL + 1))
  fi
}

create_user() {
  local email="$1" password="$2"
  curl -s -X POST "$SUPABASE_URL/auth/v1/admin/users" \
    -H "apikey: $SUPABASE_SERVICE_KEY" \
    -H "Authorization: Bearer $SUPABASE_SERVICE_KEY" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$email\",\"password\":\"$password\",\"email_confirm\":true}"
}

sign_in() {
  local email="$1" password="$2"
  curl -s -X POST "$SUPABASE_URL/auth/v1/token?grant_type=password" \
    -H "apikey: $SUPABASE_ANON_KEY" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$email\",\"password\":\"$password\"}"
}

STAMP=$(date +%s)
EMAIL_1="hovio.test1+${STAMP}@example.com"
EMAIL_2="hovio.test2+${STAMP}@example.com"
PASSWORD="Hovio-Test-Pass-1!"

echo "Creating test account 1: $EMAIL_1"
USER1_JSON=$(create_user "$EMAIL_1" "$PASSWORD")
USER1_ID=$(echo "$USER1_JSON" | jq -r '.id // .user.id // empty')
if [[ -z "$USER1_ID" ]]; then
  echo "Failed to create user 1: $USER1_JSON" >&2
  exit 1
fi

echo "Creating test account 2: $EMAIL_2"
USER2_JSON=$(create_user "$EMAIL_2" "$PASSWORD")
USER2_ID=$(echo "$USER2_JSON" | jq -r '.id // .user.id // empty')
if [[ -z "$USER2_ID" ]]; then
  echo "Failed to create user 2: $USER2_JSON" >&2
  exit 1
fi

echo "Signing in as both test accounts"
TOKEN1=$(sign_in "$EMAIL_1" "$PASSWORD" | jq -r '.access_token')
TOKEN2=$(sign_in "$EMAIL_2" "$PASSWORD" | jq -r '.access_token')

echo "Provisioning user_keys via $BACKEND_URL/auth/provision"
curl -s -X POST "$BACKEND_URL/auth/provision" \
  -H "Authorization: Bearer $TOKEN1" -H "Content-Type: application/json" \
  -d '{"country_code":"US"}' > /dev/null
curl -s -X POST "$BACKEND_URL/auth/provision" \
  -H "Authorization: Bearer $TOKEN2" -H "Content-Type: application/json" \
  -d '{"country_code":"IN"}' > /dev/null

echo "Seeding a fixture conversation per user via the service role"
curl -s -X POST "$SUPABASE_URL/rest/v1/conversations" \
  -H "apikey: $SUPABASE_SERVICE_KEY" -H "Authorization: Bearer $SUPABASE_SERVICE_KEY" \
  -H "Content-Type: application/json" -H "Prefer: return=minimal" \
  -d "{\"user_id\":\"$USER1_ID\",\"persona_slug\":\"maya\"}" > /dev/null
curl -s -X POST "$SUPABASE_URL/rest/v1/conversations" \
  -H "apikey: $SUPABASE_SERVICE_KEY" -H "Authorization: Bearer $SUPABASE_SERVICE_KEY" \
  -H "Content-Type: application/json" -H "Prefer: return=minimal" \
  -d "{\"user_id\":\"$USER2_ID\",\"persona_slug\":\"kai\"}" > /dev/null

echo
echo "--- Checks ---"

# user_keys provisioned for both
UK1=$(curl -s "$SUPABASE_URL/rest/v1/user_keys?user_id=eq.$USER1_ID" \
  -H "apikey: $SUPABASE_SERVICE_KEY" -H "Authorization: Bearer $SUPABASE_SERVICE_KEY" | jq 'length')
UK2=$(curl -s "$SUPABASE_URL/rest/v1/user_keys?user_id=eq.$USER2_ID" \
  -H "apikey: $SUPABASE_SERVICE_KEY" -H "Authorization: Bearer $SUPABASE_SERVICE_KEY" | jq 'length')
check "user1 has a user_keys row" "1" "$UK1"
check "user2 has a user_keys row" "1" "$UK2"

# profiles: user1 cannot read user2's profile, and vice versa
CROSS_1_READS_2=$(curl -s "$SUPABASE_URL/rest/v1/profiles?id=eq.$USER2_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN1" | jq 'length')
CROSS_2_READS_1=$(curl -s "$SUPABASE_URL/rest/v1/profiles?id=eq.$USER1_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN2" | jq 'length')
check "user1 cannot read user2's profile" "0" "$CROSS_1_READS_2"
check "user2 cannot read user1's profile" "0" "$CROSS_2_READS_1"

# profiles: each user CAN read their own row (sanity check the policy isn't just blocking everything)
SELF_1=$(curl -s "$SUPABASE_URL/rest/v1/profiles?id=eq.$USER1_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN1" | jq 'length')
check "user1 can read own profile" "1" "$SELF_1"

# conversations: user1 cannot read user2's fixture conversation, and vice versa
CONV_CROSS_1=$(curl -s "$SUPABASE_URL/rest/v1/conversations?user_id=eq.$USER2_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN1" | jq 'length')
CONV_CROSS_2=$(curl -s "$SUPABASE_URL/rest/v1/conversations?user_id=eq.$USER1_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN2" | jq 'length')
check "user1 cannot read user2's conversations" "0" "$CONV_CROSS_1"
check "user2 cannot read user1's conversations" "0" "$CONV_CROSS_2"

# user_keys: user1 cannot read user2's key row
UK_CROSS=$(curl -s "$SUPABASE_URL/rest/v1/user_keys?user_id=eq.$USER2_ID" \
  -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $TOKEN1" | jq 'length')
check "user1 cannot read user2's user_keys row" "0" "$UK_CROSS"

echo
echo "$PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
