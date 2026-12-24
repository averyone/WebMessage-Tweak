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

## MCP server (read-only)
The tweak can also serve your messages to AI assistants over the [Model Context Protocol](https://modelcontextprotocol.io). It can list chats, read messages, find contacts and view images. It can't send, delete or mark anything as read.

It is off until you create a token on the device, then restart the tweak:

```
(umask 077; openssl rand -hex 32 > "/Library/Application Support/WebMessage/mcp-token")
launchctl stop com.sgtaziz.webmessage
```

It then listens at `http://localhost:8181/mcp`, on the device only, and expects the header `Authorization: Bearer <token>`. To try it from a computer, forward the port over SSH: `ssh -L 8181:localhost:8181 root@<device>`.

Anyone with the token can read all of your messages, including login codes. If you make the server reachable from elsewhere, use HTTPS and expose only port 8181, never the port the WebMessage app uses.
