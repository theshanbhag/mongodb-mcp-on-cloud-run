FROM node:24-slim

ENV PORT=8080

ENV MDB_MCP_LOGGERS=stderr,mcp
ENV MDB_MCP_DISABLED_TOOLS=atlas-local
ENV MDB_MCP_EXTERNALLY_MANAGED_SESSIONS=true
ENV MDB_MCP_HTTP_RESPONSE_TYPE=json
# ENV MDB_MCP_TRANSPORT=https
ENV MDB_MCP_HTTP_HOST=0.0.0.0
ENV MDB_MCP_HTTP_PORT=8000

# Install the server globally during build time to speed up boot times
RUN npm install -g mongodb-mcp-server@latest

EXPOSE 8080

# Run the pre-installed global binary directly
CMD ["mongodb-mcp-server", "--transport", "http", "--httpHost=0.0.0.0", "--httpPort=8080", "--readOnly"]