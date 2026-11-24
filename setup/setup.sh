#!/usr/bin/env bash
# Swaiva pairing and family alerts demo: backend setup.
#
#   setup/setup.sh <project-id>
#
# Creates everything around the four Firestore collections (pair_invites,
# pairs, devices, alerts) in one run. Safe to re-run.
#
# Needs: the Blaze plan on the project, logged-in `firebase` and `gcloud`
# CLIs, and Node.js 22.
set -euo pipefail

PROJECT="${1:-}"
REGION="asia-south1"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[[ -n "$PROJECT" ]] || fail "usage: setup/setup.sh <project-id>"

say "1/8 Checking tools and logins"
for tool in gcloud firebase node npm curl; do
  command -v "$tool" >/dev/null || fail "$tool is not installed"
done
node_major="$(node -p 'process.versions.node.split(".")[0]')"
[[ "$node_major" == "22" ]] || fail "Node.js 22 is required (found $(node -v))"
gcloud auth print-access-token >/dev/null 2>&1 \
  || fail "gcloud is not logged in: run 'gcloud auth login'"
firebase projects:list >/dev/null 2>&1 \
  || fail "firebase is not logged in: run 'firebase login'"
gcloud projects describe "$PROJECT" >/dev/null 2>&1 \
  || fail "project $PROJECT not found or no access"

say "2/8 Checking billing (Blaze plan)"
billing="$(gcloud billing projects describe "$PROJECT" \
  --format='value(billingEnabled)' 2>/dev/null || true)"
[[ "$billing" == "True" ]] \
  || fail "billing is not enabled on $PROJECT; Cloud Functions need the Blaze plan"

say "3/8 Enabling APIs"
gcloud services enable --project "$PROJECT" \
  firestore.googleapis.com \
  identitytoolkit.googleapis.com \
  fcm.googleapis.com \
  cloudfunctions.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  run.googleapis.com \
  eventarc.googleapis.com \
  pubsub.googleapis.com

say "4/8 Firestore in $REGION"
if gcloud firestore databases describe --database='(default)' \
     --project "$PROJECT" >/dev/null 2>&1; then
  loc="$(gcloud firestore databases describe --database='(default)' \
    --project "$PROJECT" --format='value(locationId)')"
  echo "Firestore already exists (location: $loc)"
else
  gcloud firestore databases create --database='(default)' \
    --location="$REGION" --type=firestore-native --project "$PROJECT"
fi

say "5/8 Auto-deletion (TTL) for expired invites and alerts"
gcloud firestore fields ttls update expiresAt \
  --collection-group=pair_invites --enable-ttl --project "$PROJECT" --quiet \
  || echo "TTL on pair_invites.expiresAt may already be set"
gcloud firestore fields ttls update expireAt \
  --collection-group=alerts --enable-ttl --project "$PROJECT" --quiet \
  || echo "TTL on alerts.expireAt may already be set"

say "6/8 Anonymous sign-in"
token="$(gcloud auth print-access-token)"
curl -sf -X PATCH \
  "https://identitytoolkit.googleapis.com/admin/v2/projects/$PROJECT/config?updateMask=signIn.anonymous.enabled" \
  -H "Authorization: Bearer $token" \
  -H "x-goog-user-project: $PROJECT" \
  -H "Content-Type: application/json" \
  -d '{"signIn":{"anonymous":{"enabled":true}}}' >/dev/null \
  || fail "could not enable anonymous sign-in (open Authentication once in the console, then re-run)"
curl -sf "https://identitytoolkit.googleapis.com/admin/v2/projects/$PROJECT/config" \
  -H "Authorization: Bearer $token" \
  -H "x-goog-user-project: $PROJECT" | tr -d ' \n' | grep -q '"anonymous":{"enabled":true' \
  || fail "anonymous sign-in is not on: open Authentication > Get started in the console, enable Anonymous, then re-run"
echo "Anonymous sign-in is on"

say "7/8 Installing function dependencies"
(cd "$HERE/functions" && npm install --no-audit --no-fund --silent)

say "8/8 Deploying rules, the inbox index and two Cloud Functions"
(cd "$HERE" && firebase deploy --project "$PROJECT" --non-interactive \
  --only firestore:rules,firestore:indexes,functions:family)

cat <<MSG

Done. Two console steps stay manual:

  1. Remote Config (Firebase console > Remote Config): add two Boolean
     parameters, both default false, and publish:
        pairing_enabled = true
        alerts_enabled  = true

  2. Confirm auto-deletion is active (Firestore > Time-to-live): policies
     on pair_invites.expiresAt and alerts.expireAt should show "Serving".
     New policies can take a while to finish building.

MSG
