# MongoDB MCP Server on Azure Container Apps

## Quick deploy (recommended)

Run the deploy script - it handles Azure login, resource creation, image build, and deployment:

```
MDB_MCP_CONNECTION_STRING='<Connection-string>' ./deploy-azure.sh
```

The script is idempotent, so re-running it updates the existing deployment with a freshly built image.

Override defaults via environment variables if needed:

| Variable | Default | Notes |
|---|---|---|
| `RESOURCE_GROUP` | `mongodb-mcp-rg` | |
| `LOCATION` | `eastus` | |
| `ENVIRONMENT` | `mongodb-mcp-env` | Container Apps environment |
| `APP_NAME` | `mongodb-mcp-server` | |
| `ACR_NAME` | derived from subscription id | Globally unique, lowercase alphanumeric - override if taken |

## Manual deployment

If you prefer to run the steps yourself:

1. Auth to Azure from terminal
   ```
   az login
   ```

2. Set variables
   ```
   RESOURCE_GROUP=mongodb-mcp-rg
   LOCATION=eastus
   ENVIRONMENT=mongodb-mcp-env
   APP_NAME=mongodb-mcp-server
   ACR_NAME=<unique-acr-name>   # lowercase alphanumeric only, globally unique
   ```

3. Install the Container Apps extension and create the resource group + environment
   ```
   az extension add --name containerapp --upgrade
   az group create --name $RESOURCE_GROUP --location $LOCATION
   az containerapp env create --name $ENVIRONMENT --resource-group $RESOURCE_GROUP --location $LOCATION
   ```

4. Build the container image in Azure Container Registry
   ```
   az acr create --resource-group $RESOURCE_GROUP --name $ACR_NAME --sku Basic --admin-enabled true
   az acr build --registry $ACR_NAME --image mongodb-mcp-server:latest .
   ```

5. Deploy the MCP server on Azure Container Apps
   Replace connection string
   ```
   az containerapp create --name $APP_NAME --resource-group $RESOURCE_GROUP --environment $ENVIRONMENT \
     --image $ACR_NAME.azurecr.io/mongodb-mcp-server:latest \
     --registry-server $ACR_NAME.azurecr.io \
     --ingress external --target-port 8080 \
     --cpu 1.5 --memory 3Gi \
     --min-replicas 1 --max-replicas 5 \
     --env-vars "MDB_MCP_CONNECTION_STRING=<Connection-string>"
   ```

## (Optional) Restrict access

Azure Container Apps has no direct equivalent of Cloud Run's `--no-allow-unauthenticated`. To require authentication, enable the built-in Microsoft Entra ID auth (Easy Auth) on the app:
```
az containerapp auth update --name $APP_NAME --resource-group $RESOURCE_GROUP \
  --unauthenticated-client-action Return401 \
  --aad-client-id <entra-app-client-id>
```

## Test Connection

Generate a session id and get the app URL:
```
SESSION_ID=$(uuidgen)
APP_URL=$(az containerapp show --name $APP_NAME --resource-group $RESOURCE_GROUP --query "properties.configuration.ingress.fqdn" -o tsv)
```

If you enabled auth above, also pass `-H "Authorization: Bearer $TOKEN"` where `TOKEN=$(az account get-access-token --query accessToken -o tsv)`.

```
curl -s https://$APP_URL/mcp -H "Content-Type: application/json"  -H "Accept: application/json, text/event-stream"  -H "Mcp-Session-Id: $SESSION_ID"  -d '{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/list",
  "params": {}
}'
```
