#!/usr/bin/env bash
set -euo pipefail

# Deploy the MongoDB MCP server to Azure Container Apps.
#
# Usage:
#   MDB_MCP_CONNECTION_STRING='<connection-string>' ./deploy-azure.sh
#
# Optional overrides (environment variables):
#   RESOURCE_GROUP  (default: mongodb-mcp-rg)
#   LOCATION        (default: eastus)
#   ENVIRONMENT     (default: mongodb-mcp-env)
#   APP_NAME        (default: mongodb-mcp-server)
#   ACR_NAME        (default: derived from subscription id; must be globally
#                    unique, lowercase alphanumeric - override if taken)

RESOURCE_GROUP="${RESOURCE_GROUP:-mongodb-mcp-rg}"
LOCATION="${LOCATION:-eastus}"
ENVIRONMENT="${ENVIRONMENT:-mongodb-mcp-env}"
APP_NAME="${APP_NAME:-mongodb-mcp-server}"
IMAGE="mongodb-mcp-server:latest"

if [[ -z "${MDB_MCP_CONNECTION_STRING:-}" ]]; then
  echo "ERROR: MDB_MCP_CONNECTION_STRING is not set." >&2
  echo "Usage: MDB_MCP_CONNECTION_STRING='<connection-string>' $0" >&2
  exit 1
fi

echo "==> Checking Azure login"
if ! az account show >/dev/null 2>&1; then
  az login
fi

ACR_NAME="${ACR_NAME:-mdb$(az account show --query id -o tsv | shasum -a 256 | cut -c1-10)}"

echo "==> Installing the containerapp extension"
az extension add --name containerapp --upgrade --output none

echo "==> Creating resource group: $RESOURCE_GROUP ($LOCATION)"
az group create --name "$RESOURCE_GROUP" --location "$LOCATION" --output none

echo "==> Creating Container Apps environment: $ENVIRONMENT"
if ! az containerapp env show --name "$ENVIRONMENT" --resource-group "$RESOURCE_GROUP" >/dev/null 2>&1; then
  az containerapp env create --name "$ENVIRONMENT" --resource-group "$RESOURCE_GROUP" --location "$LOCATION" --output none
fi

echo "==> Creating container registry: $ACR_NAME"
if ! az acr show --name "$ACR_NAME" --resource-group "$RESOURCE_GROUP" >/dev/null 2>&1; then
  az acr create --resource-group "$RESOURCE_GROUP" --name "$ACR_NAME" --sku Basic --admin-enabled true --output none
fi

echo "==> Building image in ACR: $ACR_NAME.azurecr.io/$IMAGE"
az acr build --registry "$ACR_NAME" --image "$IMAGE" .

echo "==> Deploying container app: $APP_NAME"
if az containerapp show --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" >/dev/null 2>&1; then
  az containerapp update --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" \
    --image "$ACR_NAME.azurecr.io/$IMAGE" \
    --set-env-vars "MDB_MCP_CONNECTION_STRING=$MDB_MCP_CONNECTION_STRING" \
    --output none
else
  az containerapp create --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" --environment "$ENVIRONMENT" \
    --image "$ACR_NAME.azurecr.io/$IMAGE" \
    --registry-server "$ACR_NAME.azurecr.io" \
    --ingress external --target-port 8080 \
    --cpu 1.5 --memory 3Gi \
    --min-replicas 1 --max-replicas 5 \
    --env-vars "MDB_MCP_CONNECTION_STRING=$MDB_MCP_CONNECTION_STRING" \
    --output none
fi

APP_URL=$(az containerapp show --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" --query "properties.configuration.ingress.fqdn" -o tsv)

echo
echo "Deployed: https://$APP_URL/mcp"
echo
echo "Test the connection with:"
cat <<EOF
SESSION_ID=\$(uuidgen)
curl -s https://$APP_URL/mcp -H "Content-Type: application/json" -H "Accept: application/json, text/event-stream" -H "Mcp-Session-Id: \$SESSION_ID" -d '{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/list",
  "params": {}
}'
EOF
