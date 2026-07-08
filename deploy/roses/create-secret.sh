#!/usr/bin/env bash
# Create/update the externally-managed `golink-authkey` Secret on the roses
# cluster. This Secret holds the Tailscale auth key golink uses to join the
# tailnet. It is NOT managed by Helm (config.authKey.existingSecretName in
# values.yaml points the chart at it), so `helm upgrade` never overwrites it.
#
# The auth key is read from (first match wins):
#   1. the TS_AUTHKEY environment variable, or
#   2. a gitignored file `deploy/roses/.authkey` containing just the key.
#
# Generate a key at https://login.tailscale.com/admin/settings/keys
#   - Reusable, non-ephemeral (golink keeps persistent state on its PVC).
#   - Tag it (e.g. tag:golink) so the node isn't tied to a personal identity.
# NOTE: Tailnet Lock is enabled — golink will be locked out until you sign its
#       node key once after it first starts. See ./README.md.
#
# Usage:
#   KUBECONFIG=/path/to/talos-bootstrap/kubeconfig TS_AUTHKEY=tskey-auth-... ./create-secret.sh
set -euo pipefail

NS="${NAMESPACE:-golink}"
SECRET="${SECRET_NAME:-golink-authkey}"
KEY_NAME="${KEY_NAME:-golink-authkey}"
KEY_FILE="${KEY_FILE:-$(cd "$(dirname "$0")" && pwd)/.authkey}"

AUTHKEY="${TS_AUTHKEY:-}"
if [ -z "$AUTHKEY" ] && [ -f "$KEY_FILE" ]; then
  AUTHKEY="$(tr -d '[:space:]' < "$KEY_FILE")"
fi
[ -n "$AUTHKEY" ] || { echo "error: no auth key. Set TS_AUTHKEY or create $KEY_FILE" >&2; exit 1; }

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - >/dev/null

# create-or-update, idempotent, without echoing the key value.
kubectl create secret generic "$SECRET" -n "$NS" \
  --from-literal="$KEY_NAME=$AUTHKEY" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null

echo "applied Secret $NS/$SECRET (key: $KEY_NAME)"
