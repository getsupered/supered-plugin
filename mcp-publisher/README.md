# MCP Registry listing

`server.json` describes the Supered remote MCP server (`https://app.supered.io/mcp`) for the [official MCP Registry](https://registry.modelcontextprotocol.io), under the name `io.supered/mcp`.

## Publishing an update

1. Bump `version` in `server.json`. The registry rejects a version it has already seen.
2. Install the publisher CLI: see the [MCP Registry publishing guide](https://github.com/modelcontextprotocol/registry/blob/main/docs/modelcontextprotocol-io/quickstart.mdx).
3. Log in with DNS authentication for `supered.io`. The Ed25519 private key is in the team password manager; save it locally as `key.pem` (outside the repo, or in this folder, where it is git-ignored):

   ```sh
   mcp-publisher login dns --domain supered.io \
     --private-key $(openssl pkey -in key.pem -noout -text | grep -A3 "priv:" | tail -n +2 | tr -d ' :\n')
   ```

4. Publish from this folder:

   ```sh
   mcp-publisher publish
   ```

5. Delete the local copy of the key.

## How DNS authentication works

The registry checks the login against a TXT record on the root of `supered.io`:

```
v=MCPv1; k=ed25519; p=<base64 public key>
```

To regenerate that value from the private key (for example, if the record is lost):

```sh
echo "v=MCPv1; k=ed25519; p=$(openssl pkey -in key.pem -pubout -outform DER | tail -c 32 | base64)"
```

Check that the record is live with `dig +short TXT supered.io`.

If the key is ever lost or exposed, generate a new one with `openssl genpkey -algorithm Ed25519 -out key.pem`, replace the TXT record, and store the new key in the password manager.

**Never commit the private key or its hex form.**
