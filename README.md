# mlmmj container

[![Build](https://github.com/motwok/mlmmj/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/motwok/mlmmj/actions/workflows/build.yml)
[![Coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmotwok%2Fmlmmj%2Fbadges%2Fcoverage.json)](https://github.com/motwok/mlmmj/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/motwok/mlmmj)](https://github.com/motwok/mlmmj/releases/latest)
![Platform: linux/amd64, linux/arm64](https://img.shields.io/badge/platform-linux%2Famd64%20%7C%20linux%2Farm64-blue)
[![Image: ghcr.io/motwok/mlmmj](https://img.shields.io/badge/image-ghcr.io%2Fmotwok%2Fmlmmj-blue?logo=docker&logoColor=white)](https://github.com/motwok/mlmmj/pkgs/container/mlmmj)
[![Web image: ghcr.io/motwok/mlmmj-web](https://img.shields.io/badge/web%20image-ghcr.io%2Fmotwok%2Fmlmmj--web-blue?logo=docker&logoColor=white)](https://github.com/motwok/mlmmj/pkgs/container/mlmmj-web)
![Base: Debian stable](https://img.shields.io/badge/base-Debian%20stable-a81d33?logo=debian&logoColor=white)
![Audience: newsletter senders, Postfix admins](https://img.shields.io/badge/audience-newsletter%20senders%20%7C%20Postfix%20admins-blueviolet)
![Works with: Postfix, mailcow](https://img.shields.io/badge/works%20with-Postfix%20%7C%20mailcow-blue)
![Use case: newsletter by mail](https://img.shields.io/badge/use%20case-newsletter%20by%20mail-informational)
![Opt-in: double](https://img.shields.io/badge/opt--in-double-brightgreen)
![Polling: none](https://img.shields.io/badge/polling-none-brightgreen)
[![License](https://img.shields.io/github/license/motwok/mlmmj)](LICENSE)
[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20Me-ff5e5b?logo=ko-fi&logoColor=white)](https://ko-fi.com/motwok)

[mlmmj](https://codeberg.org/mlmmj/mlmmj) mailing lists in a small Docker container, set up as a
**newsletter driven by mail**: readers subscribe and unsubscribe by mail, you send an issue from your
normal mail client.

- **Nothing runs while nothing happens.** Postfix hands each incoming mail to `mlmmj-receive`, which
  handles it and exits. Besides that, one maintenance run every two hours (bounces, retries). No
  database, no web stack, no polling.
- **Generic SMTP in, relay host out.** The container accepts mail for its list addresses only and sends
  everything through the relay host you configure, so DKIM, SPF and the reputation of your existing
  mail server apply.
- **Debian packages only:** mlmmj and Postfix come from Debian stable. A new image is released when
  Debian ships an update.
- **Optional web interface** in an image of its own (`ghcr.io/motwok/mlmmj-web`) for the list
  settings, texts and subscribers. The double opt-in cannot be switched off there.

## How a newsletter works

```mermaid
sequenceDiagram
  participant R as Reader
  participant L as news@example.org
  participant O as Owner
  R->>L: mail to news+subscribe@
  L->>R: please confirm (reply)
  R->>L: reply to news+confsub-...@
  O->>L: mail to news@ (the issue)
  L->>O: release? (reply)
  O->>L: reply to news+release-...@
  L->>R: the issue
  R->>L: mail to news+unsubscribe@ and confirm
```

- A reader subscribes with a mail to `news+subscribe@` and has to reply to the confirmation request that
  comes back. Unsubscribing works the same way with `news+unsubscribe@`.
- Only the owner may post. Every post waits until the owner releases it by replying, so a forged
  `From:` cannot reach the readers. Posts from anyone else are dropped silently.
- Every issue carries `List-Id` and `List-Unsubscribe: <mailto:news+unsubscribe@...>`.
- Every subscription and unsubscription request and every confirmation is logged with time, envelope
  sender, `Sender:`, `From:` and `Message-ID:`, as proof of the double opt-in
  ([subscription log](docs/configuration.md#subscription-log)).

## Quick start

1. Start the container, for example with [examples/compose.yaml](examples/compose.yaml):

   ```sh
   docker compose up -d
   ```

2. Create a newsletter (the third argument is the language of the list texts, default `en`):

   ```sh
   docker exec mlmmj mlmmj-container create news@example.org you@example.org de
   ```

3. Route mail for `news@example.org` (with any `+extension`) from your mail server to the container
   on port 25. For mailcow see [docs/mailcow.md](docs/mailcow.md).
4. Optional: the web interface on `http://127.0.0.1:8080/`, with the login from `web_password`.

Configuration, commands and list settings: [docs/configuration.md](docs/configuration.md).

## Status

Early development; there is no release yet.

## Support Me

If this container helps you, you can support it: [Buy Me a Coffee](https://ko-fi.com/motwok)

## License

[GNU AGPL v3](LICENSE). See [NOTICE](NOTICE) for third-party components.

This is an independent project and is not affiliated with or endorsed by the mlmmj project.
