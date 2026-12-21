# Configuration

The project has two images with the same version: `ghcr.io/motwok/mlmmj` handles the mail,
`ghcr.io/motwok/mlmmj-web` is the optional web interface. Both use the same volume.

## Mail container

### Environment

| Variable | Default | Meaning |
|---|---|---|
| `MLMMJ_RELAYHOST` | (required) | Where all outgoing mail goes, in Postfix syntax, e.g. `[mail.example.org]:587`. |
| `MLMMJ_RELAY_USER` | none | SMTP AUTH user at the relay host. Without it no authentication is used. |
| `MLMMJ_RELAY_PASSWORD_FILE` | none | File with the password in its first line, e.g. a Docker secret. Required with `MLMMJ_RELAY_USER`. |
| `MLMMJ_RELAY_TLS` | `may` | Postfix `smtp_tls_security_level` towards the relay host: `may`, `encrypt`, `verify`, `secure`. |
| `MLMMJ_HOSTNAME` | container host name | Name in the SMTP greeting and `Received:` headers. |
| `MLMMJ_ALLOWED_CLIENTS` | any | Comma-separated networks (CIDR) that may deliver to the container. Mail from elsewhere is rejected. |
| `MLMMJ_INET_PROTOCOLS` | `all` | Postfix `inet_protocols`: `all`, `ipv4` or `ipv6`. |
| `MLMMJ_MESSAGE_SIZE_LIMIT` | `10240000` | Largest accepted mail in bytes. |
| `MLMMJ_MAINTENANCE_INTERVAL` | `7200` | Seconds between two maintenance runs (bounces, retries, expired requests). |

The container accepts mail only for the addresses of its lists, from any client unless
`MLMMJ_ALLOWED_CLIENTS` is set. Only mlmmj itself may send through it.

### Volumes

| Path | Content |
|---|---|
| `/var/spool/mlmmj` | All lists: settings, subscribers, texts, archive. **Back it up.** One directory per list, named after its address, e.g. `news@example.org/`. Shared with the web interface. |
| `/var/spool/postfix` | Optional: the Postfix queue, so mail not yet delivered survives a recreated container. |

### Commands

Run with `docker exec <container> mlmmj-container <command>`.

| Command | What it does |
|---|---|
| `create LIST@DOMAIN OWNER [LANG]` | Creates a newsletter (settings below). `LANG` is one of `ast cs de en fi fr gr it pt sk zh-cn`. |
| `lists` | Each list address with its number of subscribers. |
| `log LIST@DOMAIN` | The subscription log of the list (below). |
| `maps` | Rebuilds the Postfix tables from the lists, after you added or removed a list by hand. |
| `version` | Image version and all installed packages. |

The mlmmj tools work as well, for example:

```sh
docker exec -u mlmmj mlmmj /usr/bin/mlmmj-list -L /var/spool/mlmmj/news@example.org
docker exec -u mlmmj mlmmj /usr/bin/mlmmj-sub -L /var/spool/mlmmj/news@example.org -a reader@example.net -f -q -s
docker exec -u mlmmj mlmmj /usr/bin/mlmmj-unsub -L /var/spool/mlmmj/news@example.org -a reader@example.net -q -s
```

## Newsletter settings

`create` writes these files to `control/` of the list (see the mlmmj documentation of the list
tunables):

| File | Effect |
|---|---|
| `owner` | Receives mail to `news+owner@`. |
| `moderators` | The owner; the only one who may post and who releases posts. |
| `modonlypost` | Only moderators may post (checked against `From:`). |
| `moderated`, `ifmodsendonlymodmoderate` | Every post waits for the release by the moderator who sent it. |
| `nomodonlydenymails`, `notoccdenymails` | Posts from others are dropped without a reply. |
| `nodigestsub`, `nonomailsub`, `noget`, `nolistsubsemail` | No digest or nomail subscriptions, no archive retrieval, no subscriber list by mail. |
| `customheaders` | `List-Id`, `List-Unsubscribe` and `Precedence: list` on every issue. |

Change a setting by creating or deleting the file, for example a subject prefix:

```sh
docker exec mlmmj sh -c 'echo "[News]" > /var/spool/mlmmj/news@example.org/control/prefix'
```

The texts of the mails mlmmj sends (confirmation, welcome, goodbye) are in `text/` of the list.

## Subscription log

Every subscription and unsubscription request and every confirmation is appended to
`subscriptions.log` in the list directory, one JSON object per line, for example:

```json
{"time":"2026-12-21T09:14:03Z","list":"news@example.org","event":"subscribe-request","result":"confirmation-sent","address":"alice@example.net","smtp_sender":"alice@example.net","mime_sender":"","from":"Alice <alice@example.net>","message_id":"<abc@example.net>","date":"Mon, 21 Dec 2026 10:14:01 +0100","client":"172.22.1.253","queue_id":"A8E9394393"}
```

| Field | Content |
|---|---|
| `time` | When the container received the mail (UTC). |
| `event` | `subscribe-request`, `subscribe-confirm`, `unsubscribe-request`, `unsubscribe-confirm`. |
| `result` | Request: `confirmation-sent` or `no-confirmation`. Confirmation: `subscribed`, `not-subscribed` or `unknown-cookie` (expired or guessed). |
| `address` | Request: the address the confirmation was sent to. Confirmation: the address it confirms. |
| `smtp_sender` | Envelope sender (`MAIL FROM`). |
| `mime_sender` | The `Sender:` header of the mail; empty if there is none. |
| `from`, `message_id`, `date` | The `From:`, `Message-ID:` and `Date:` headers of the mail. |
| `client`, `queue_id` | The server that delivered the mail to the container and the Postfix queue id, to find the mail in the logs of your mail server. |

The log is part of the `/var/spool/mlmmj` volume and is never shortened by the container.

## Mail addresses of a list

| Address | Purpose |
|---|---|
| `news@` | Post an issue (owner only). |
| `news+subscribe@` | Subscribe; mlmmj asks for a confirmation by reply. |
| `news+unsubscribe@` | Unsubscribe; mlmmj asks for a confirmation by reply. |
| `news+help@` | Instructions by mail. |
| `news+owner@` | Reaches the owner. |

## Web interface

The web interface is the `mlmmj-php-web-admin` of Debian, served by Apache in a container of its own.
It reads and writes the list directories in the shared volume; it sends no mail and needs no network
connection to the mail container.

```yaml
services:
  mlmmj-web:
    image: ghcr.io/motwok/mlmmj-web:latest
    restart: unless-stopped
    environment:
      MLMMJ_WEB_USER: admin
      MLMMJ_WEB_PASSWORD_FILE: /run/secrets/web_password
    secrets:
      - web_password
    volumes:
      - lists:/var/spool/mlmmj
    ports:
      - "127.0.0.1:8080:8080"
```

| Variable | Meaning |
|---|---|
| `MLMMJ_WEB_USER` | (required) Login name. |
| `MLMMJ_WEB_PASSWORD_FILE` | (required) File with the password in its first line, e.g. a Docker secret. It is stored as a bcrypt hash inside the container. |

The interface listens on port 8080 with HTTP Basic authentication over plain HTTP. **Put it behind a
TLS reverse proxy** or publish it on `127.0.0.1` only, as above.

| Page | What it does |
|---|---|
| Config | All list settings of the mlmmj documentation, e.g. `prefix`, `owner`, `moderators`, `customheaders` (for example `Reply-To:`), `delheaders`, `footer`. |
| Text files | The texts of the mails mlmmj sends. |
| Subscribers | Show, add and remove subscribers. |
| Log | The log of mlmmj itself. |

Left out on purpose:

- `nosubconfirm`: the double opt-in cannot be switched off in the web interface.
- `listaddress`, `relayhost`, `smtpport`, `delimiter`: the mail container manages them.
- Creating lists: use `mlmmj-container create`.

Subscribers added or removed in the web interface skip the confirmation and are **not** in
`subscriptions.log`: the web interface calls mlmmj directly, without a mail.
