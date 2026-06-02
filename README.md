## Installation steps

1. Auth to Google Cloud from terminal
   ```
   gcloud auth login
   ```

2. Deploy the MCP server on Cloud run
   Replace connection string
   ```
   gcloud run deploy mongodb-mcp-server   --source --memory=3Gi --region us-central1  --no-allow-unauthenticated --set-env-vars="MDB_MCP_CONNECTION_STRING='<Connection-string>'"
   ```

3. Generate session in and token
    ```
    SESSION_ID=$(uuidgen)                                               
    TOKEN=$(gcloud auth print-identity-token)
    ```

4. Create Service Proxy
    ```
    gcloud run services proxy mongodb-mcp-server --region us-central1
    ```

5. Test Connection
   Get the deployment Service URL from Terminal

    ```
    curl -s http://127.0.0.1:8080/mcp -H "Authorization: Bearer $TOKEN"  -H "Content-Type: application/json"  -H "Accept: application/json, text/event-stream"  -H "Mcp-Session-Id: $SESSION_ID"  -d '{
    "jsonrpc": "2.0",
    "id": 1,
    "method": "tools/list",
    "params": {}
  }'
    ```
