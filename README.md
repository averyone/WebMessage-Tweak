# WebMessage-Tweak
iOS tweak companion for WebMessage client. Get it through my repo [https://sgtaziz.github.io/repo](https://sgtaziz.github.io/repo)

**To open issues, visit the [client's repo](https://github.com/sgtaziz/WebMessage).**
## Warnings
* This package requires the [client](https://github.com/sgtaziz/WebMessage/releases/latest) installed on your computer to work! Without it, this package will be useless.

* This package has not been tested against iOS 12 fully. It is still in its early stages.
  
## Description
WebMessage is a tweak exposing a REST API (and a WebSocket) from your phone, allowing for SMS and iMessage functionality. To work, the client used and the phone must be on the same network. Alternatively, tunneling can also be used.

The current features are as follows:
* Real-time sending and receiving of messages
* Sending attachments from your computer without needing to transfer it to your phone
* Native notifications
* SSL encryption using your own privately generated certificate
* Password-protected
* Always-running daemon
* Ability to download all attachments through client

More features are planned in the future, such as reactions, read receipts, and more.

If you would like to support my work, you can donate using [this link](https://paypal.me/sgtaziztweaks).

## Build Environment
This package uses [MonkeyDev](https://github.com/AloneMonkey/MonkeyDev/wiki/Installation) for its environment, alongside Theos for the Preferences.

## MCP server
The tweak can also serve your messages to AI assistants over the [Model Context Protocol](https://modelcontextprotocol.io). It can list chats, read messages, search for words or phrases across every conversation, find contacts and view images. It can't delete or mark anything as read, and it can't send unless you [allow it](#sending-messages).

It is off until you create a token on the device, then restart the tweak:

```
(umask 077; openssl rand -hex 32 > "/Library/Application Support/WebMessage/mcp-token")
launchctl stop com.sgtaziz.webmessage
```

It then listens at `http://localhost:8181/mcp`, on the device only, and expects the header `Authorization: Bearer <token>`. To try it from a computer, forward the port over SSH: `ssh -L 8181:localhost:8181 root@<device>`.

Anyone with the token can read all of your messages, including login codes. If you make the server reachable from elsewhere, use HTTPS and expose only port 8181, never the port the WebMessage app uses.

### Sending messages
Sending is off by default. To allow it, create this file on the device; delete the file to turn it off again. Neither needs a restart, but your assistant may take an hour or a reconnect to notice.

```
touch "/Library/Application Support/WebMessage/mcp-allow-sending"
```

**Consider the risk first.** Anyone can text you, and a message could be written to trick the assistant into sending something as you. Anyone with the token can also send as you. Keep your assistant's approval prompt on for `send_message`, and read each message before you approve it: the server can't check that you did.

It can only send text, only in chats that already exist, and at most 5 messages a minute.

Messages can also be scheduled, up to 20 at a time. You approve these when they are scheduled, and they are then sent without asking again. If the device is off when one is due, it is sent only if the server is back within 10 minutes; after that it is marked as missed. Any that come due while sending is turned off are also marked as missed. Nothing notifies you of this, so ask your assistant to list the scheduled messages if you want to check. Their text is kept on the device, in `mcp-scheduled.json`, for at least a week after they are due.

### Reaching it from anywhere
The device can open its own [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/), so no computer has to stay on. You need a domain on Cloudflare, and your messages will pass through Cloudflare.

1. In Cloudflare, create a tunnel with one public hostname, pointing to `http://localhost:8181`.
2. Add a firewall rule blocking that hostname for everyone except the service you will connect from, such as [Anthropic's addresses](https://platform.claude.com/docs/en/api/ip-addresses) for Claude. Bot Fight Mode can also block it, and ignores firewall exceptions.
3. Build the tunnel program and copy it over:

   ```
   ./build-cloudflared-ios14.sh
   scp LatestBuild/cloudflared/cloudflared root@<device>:/usr/bin/
   scp LatestBuild/cloudflared/com.sgtaziz.webmessage.tunnel.plist root@<device>:/Library/LaunchDaemons/
   ```
4. On the device, save the tunnel's token (paste it, then press Return and Ctrl-D) and start the tunnel:

   ```
   (umask 077; cat > "/Library/Application Support/WebMessage/tunnel-token")
   chown root:wheel /Library/LaunchDaemons/com.sgtaziz.webmessage.tunnel.plist
   launchctl load /Library/LaunchDaemons/com.sgtaziz.webmessage.tunnel.plist
   ```
5. Connect to `https://<hostname>/mcp` with the `Authorization` header above.

After a restart, neither the server nor the tunnel runs until the device is jailbroken again. To remove the tunnel, delete it in Cloudflare, then on the device:

```
launchctl unload /Library/LaunchDaemons/com.sgtaziz.webmessage.tunnel.plist
rm /Library/LaunchDaemons/com.sgtaziz.webmessage.tunnel.plist /usr/bin/cloudflared "/Library/Application Support/WebMessage/tunnel-token"
```
