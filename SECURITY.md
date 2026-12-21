# Security Policy

The mlmmj container accepts mail from the network, runs mlmmj on it and sends mail through a relay host
with credentials you give it. Reports are taken seriously.

## Reporting a vulnerability

**Please report vulnerabilities privately; do not open a public issue, pull request, or discussion for a
security problem.**

Use **GitHub's private vulnerability reporting**:

1. Go to the repository's **Security** tab ->
   **[Report a vulnerability](https://github.com/motwok/mlmmj/security/advisories/new)**.
2. Describe the issue with enough detail to reproduce and assess it.

### What to include

- A clear description of the vulnerability and its **impact**.
- **Steps to reproduce** (or a proof of concept).
- Affected **version** (image tag or digest), the **host platform** and the **Docker version**.
- Any suggested mitigation, if you have one.

## What to expect

This is a single-maintainer project, so responses are best-effort rather than bound to a fixed SLA. You
can expect an acknowledgement of your report, an assessment, and, for confirmed issues, a coordinated fix
and disclosure. Credit is given to reporters who want it.

## Supported versions

Only the **latest release** (`:latest`) receives security fixes.

| Version | Supported |
|---|---|
| Latest release (`:latest`) | yes |
| Older releases | no |

## Vulnerabilities in mlmmj or Postfix

Vulnerabilities in mlmmj are reported to the mlmmj project (https://codeberg.org/mlmmj/mlmmj), those in
Postfix to the Postfix project. The container picks up fixed Debian packages with the next image release.

## Scope

By design the mail container:

- accepts mail for its list addresses from any client unless `MLMMJ_ALLOWED_CLIENTS` is set,
- keeps the relay password in a Postfix table inside the container, readable by root only,
- runs Postfix as root, which starts mlmmj as the user `mlmmj`.

By design the web container:

- serves plain HTTP with HTTP Basic authentication; TLS belongs to a reverse proxy,
- has one login for all lists, and every logged-in user may change every list,
- lets the logged-in user add subscribers without confirmation.

Genuine security issues include, for example: mail relayed to addresses other than the list subscribers
from outside the container, a post reaching the readers without the owner's release, any page of the
web interface reachable without the login, switching off the double opt-in through the web interface,
or execution of attacker-controlled code.
