#!/bin/sh
# Unit tests of the container scripts, with stand-ins for Postfix, mlmmj and Apache.
# Usage (in the image of tests/unit/Dockerfile, as root):
#   sh tests/unit/run.sh                    run every script with /bin/sh
#   COVERAGE=DIR sh tests/unit/run.sh       run every script under kcov, report in DIR
# The checks passed to expect are single-quoted on purpose: expect evaluates them after the run.
# shellcheck disable=SC2016,SC2034
set -eu
cd "$(dirname "$0")/../.."
SRC=$PWD
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
FAILS=0
RC=0

# --- stand-ins on PATH, logging to $T/calls ---------------------------------------------------
mkdir -p "$T/stub" "$T/state"
export STUB_LOG="$T/calls" STATE="$T/state"
stub() {
    { echo '#!/bin/sh'; cat; } > "$T/stub/$1"
    chmod 755 "$T/stub/$1"
}
stub postconf <<'EOF'
echo "postconf $*" >> "$STUB_LOG"
EOF
stub postmap <<'EOF'
echo "postmap $*" >> "$STUB_LOG"
for f in "$@"; do : > "$f.db"; done
EOF
stub postfix <<'EOF'
echo "postfix $*" >> "$STUB_LOG"
case "$1" in
    status) exit "${POSTFIX_STATUS:-1}" ;;
    start-fg)
        # Wait for one round of the maintenance loop.
        i=0
        while [ ! -f "$STATE/slept" ] && [ "$i" -lt 100 ]; do /bin/sleep 0.1; i=$((i + 1)); done
        ;;
esac
exit "${POSTFIX_RC:-0}"
EOF
stub hostname <<'EOF'
echo host.example.test
EOF
stub sleep <<'EOF'
echo "sleep $*" >> "$STUB_LOG"
: > "$STATE/slept"
exit 1
EOF
stub mktemp <<'EOF'
case "${MKTEMP:-}" in
    fail) exit 1 ;;
    bad) echo /nonexistent/mail ;;
    *) exec /bin/mktemp "$@" ;;
esac
EOF
export PATH="$T/stub:$PATH"

# --- a fresh root with mlmmj and Apache stand-ins ----------------------------------------------
R=$T/root
export MLMMJ_TEST_ROOT="$R"
fresh() {
    rm -rf "$R" "$T/calls" "$STATE"
    mkdir -p "$R/usr/bin" "$R/usr/sbin" "$R/usr/share/mlmmj/text.skel/en" "$R/usr/share/mlmmj/text.skel/de" \
        "$R/var/spool/mlmmj" "$STATE"
    : > "$T/calls"
    unset MLMMJ_RELAYHOST MLMMJ_HOSTNAME MLMMJ_RELAY_TLS MLMMJ_INET_PROTOCOLS MLMMJ_MESSAGE_SIZE_LIMIT \
        MLMMJ_ALLOWED_CLIENTS MLMMJ_RELAY_USER MLMMJ_RELAY_PASSWORD_FILE MLMMJ_MAINTENANCE_INTERVAL \
        MLMMJ_WEB_USER MLMMJ_WEB_PASSWORD_FILE POSTFIX_STATUS POSTFIX_RC MAINTD_RC MKTEMP \
        RECEIVE_RC RECEIVE_COOKIE 2> /dev/null || true
    rstub mlmmj-maintd <<'EOF'
echo "maintd $*" >> "$STUB_LOG"
exit "${MAINTD_RC:-0}"
EOF
    rstub mlmmj-make-ml <<'EOF'
echo "make-ml $*" >> "$STUB_LOG"
while [ "$#" -gt 0 ]; do
    case "$1" in
        -f) cp "$2" "$STATE/answers"; shift 2 ;;
        -L) name=$2; shift 2 ;;
        -s) spool=$2; shift 2 ;;
        *) shift ;;
    esac
done
mkdir -p "$spool/$name/control"
echo wrong > "$spool/$name/control/listaddress"
EOF
    rstub mlmmj-list <<'EOF'
dir=$2
if [ "${3:-}" = -c ]; then
    [ ! -f "$dir/fail" ] || exit 1
    if [ -f "$dir/subs" ]; then wc -l < "$dir/subs"; else echo 0; fi
else
    cat "$dir/subs" 2> /dev/null || true
fi
EOF
    rstub mlmmj-receive <<'EOF'
echo "receive $*" >> "$STUB_LOG"
cat > "$STATE/received"
# RECEIVE_COOKIE=dir:cookie:address makes mlmmj ask for a confirmation.
if [ -n "${RECEIVE_COOKIE:-}" ]; then
    d=${RECEIVE_COOKIE%%:*}; rest=${RECEIVE_COOKIE#*:}
    mkdir -p "$3/$d"
    echo "${rest#*:}" > "$3/$d/${rest%%:*}"
fi
exit "${RECEIVE_RC:-0}"
EOF
    { echo '#!/bin/sh'; echo 'echo "apache2 $*" >> "$STUB_LOG"'; } > "$R/usr/sbin/apache2"
    chmod 755 "$R/usr/sbin/apache2"
}
rstub() {
    { echo '#!/bin/sh'; cat; } > "$R/usr/bin/$1"
    chmod 755 "$R/usr/bin/$1"
}

# --- running and checking -----------------------------------------------------------------------
run() {
    script=$1
    shift
    : > "$T/calls"
    set +e
    if [ -n "${COVERAGE:-}" ]; then
        kcov --include-path="$SRC/bin/mlmmj-container,$SRC/bin/mlmmj-pipe,$SRC/web/mlmmj-web" "$COVERAGE" "$SRC/$script" "$@" > "$T/out" 2> "$T/err"
    else
        sh "$SRC/$script" "$@" > "$T/out" 2> "$T/err"
    fi
    RC=$?
    set -e
}
expect() {
    if eval "$2"; then
        echo "ok   $1"
    else
        echo "FAIL $1 (exit $RC)"
        sed 's/^/     out: /' "$T/out"
        sed 's/^/     err: /' "$T/err"
        sed 's/^/     call: /' "$T/calls"
        FAILS=$((FAILS + 1))
    fi
}
rc() { [ "$RC" -eq "$1" ]; }
out() { grep -q -- "$1" "$T/out"; }
outx() { grep -qx -- "$1" "$T/out"; }
err() { grep -q -- "$1" "$T/err"; }
called() { grep -q -- "$1" "$T/calls"; }
has() { grep -q -- "$2" "$1"; }
C=bin/mlmmj-container
P=bin/mlmmj-pipe
W=web/mlmmj-web
S=$R/var/spool/mlmmj

# --- mlmmj-container ----------------------------------------------------------------------------
fresh
run $C help
expect "help" 'rc 0 && out "Usage: mlmmj-container"'
run $C --help
expect "--help" 'rc 0 && out "create LIST@DOMAIN"'
run $C -h
expect "-h" 'rc 0 && out "Usage"'
run $C nonsense
expect "unknown command" 'rc 2 && err "Usage"'

printf '1.2.3\n' > "$R/usr/share/mlmmj-container-version"
printf 'mlmmj 1.5.2\n' > "$R/usr/share/mlmmj-container-packages.txt"
run $C version
expect "version" 'rc 0 && outx 1.2.3 && outx "mlmmj 1.5.2"'

run $C health
expect "health: Postfix down" 'rc 1'
POSTFIX_STATUS=0 run $C health
expect "health: Postfix up" 'rc 0'

run $C create news@example.org
expect "create: too few arguments" 'rc 1 && err "usage: create"'
run $C create 'n ews@example.org' owner@example.org
expect "create: invalid list name" 'rc 1 && err "invalid list name: n ews"'
run $C create @example.org owner@example.org
expect "create: empty list name" 'rc 1 && err "invalid list name: $"'
for d in 'exa_mple.org' 'example.org.' '.example.org' 'example..org' 'localhost' 'news'; do
    run $C create "news@$d" owner@example.org
    expect "create: invalid domain $d" 'rc 1 && err "invalid domain"'
done
for o in owner first.last@localhost; do
    run $C create news@example.org "$o"
    expect "create: invalid owner $o" 'rc 1 && err "invalid owner address: $o"'
done
run $C create news@example.org owner@example.org fr
expect "create: unknown language" 'rc 1 && err "unknown language: fr (available: de en)"'

run $C create News@Example.org owner@example.org
expect "create: lower case address, Postfix down" 'rc 0 && outx "created news@example.org, owner owner@example.org" && ! called "postfix reload"'
ctl=$S/news@example.org/control
expect "create: answers" 'has "$STATE/answers" "^LISTNAME=.news@example.org.$" && has "$STATE/answers" "^TEXTLANG=.en.$" && has "$STATE/answers" "^SPOOLDIR=.$S.$"'
expect "create: control files" 'has "$ctl/listaddress" "^news@example.org$" && has "$ctl/moderators" "^owner@example.org$" && [ -f "$ctl/modonlypost" ] && [ -f "$ctl/moderated" ] && [ -f "$ctl/nomodonlydenymails" ]'
expect "create: headers" 'has "$ctl/customheaders" "^List-Id: <news.example.org>$" && has "$ctl/customheaders" "^List-Unsubscribe: <mailto:news+unsubscribe@example.org>$"'
expect "create: owned by mlmmj" '[ "$(stat -c %U:%G "$ctl/moderators")" = mlmmj:mlmmj ]'
expect "create: maps" 'has "$R/etc/postfix/mlmmj/recipients" "^news@example.org OK$" && has "$R/etc/postfix/mlmmj/transport" "^news@example.org mlmmj:news@example.org$" && [ -f "$R/etc/postfix/mlmmj/transport.db" ]'
run $C create news@example.org owner@example.org
expect "create: exists" 'rc 1 && err "list exists: news@example.org"'
POSTFIX_STATUS=0 run $C create info@example.com owner@example.com de
expect "create: Postfix up reloads" 'rc 0 && called "postfix reload"'

printf 'news@example.org\n\nalias@example.org' > "$ctl/listaddress"
printf 'a@example.net\nb@example.net\n' > "$S/news@example.org/subs"
: > "$S/info@example.com/fail"
mkdir -p "$S/broken"
run $C lists
expect "lists" 'rc 0 && outx "info@example.com ?" && outx "news@example.org 2" && outx "alias@example.org 2" && [ "$(wc -l < "$T/out")" -eq 3 ]'
run $C maps
expect "maps: second address, no reload" 'rc 0 && has "$R/etc/postfix/mlmmj/transport" "^alias@example.org mlmmj:news@example.org$" && ! called "postfix reload"'
POSTFIX_STATUS=0 run $C maps
expect "maps: reload" 'rc 0 && called "postfix reload"'

run $C log
expect "log: no list" 'rc 1 && err "usage: log"'
run $C log other@example.org
expect "log: unknown list" 'rc 1 && err "no such list: other@example.org"'
run $C log News@example.org
expect "log: empty" 'rc 0 && [ ! -s "$T/out" ]'
echo '{"event":"x"}' > "$S/news@example.org/subscriptions.log"
run $C log news@example.org
expect "log" 'rc 0 && outx "{\"event\":\"x\"}"'

fresh
run $C run
expect "run: no relay host" 'rc 1 && err "MLMMJ_RELAYHOST is not set"'
fresh
run $C
expect "run is the default" 'rc 1 && err "MLMMJ_RELAYHOST is not set"'

fresh
mkdir -p "$S/news@example.org/control"
echo news@example.org > "$S/news@example.org/control/listaddress"
MLMMJ_RELAYHOST='[relay]:587' MAINTD_RC=1 run $C run
expect "run: defaults" 'rc 0 && called "myhostname = host.example.test" && called "smtp_tls_security_level = may" && called "inet_protocols = all" && called "message_size_limit = 10240000" && called "smtpd_client_restrictions =$" && called "smtp_sasl_auth_enable = no" && called "postfix check" && called "postfix start-fg"'
expect "run: pipe transport, no chroot" 'called "pipe flags=ORhu user=mlmmj argv=/usr/local/bin/mlmmj-pipe" && called "chroot = n"'
expect "run: maintenance" 'called "maintd -F -d $S" && called "sleep 7200" && err "maintenance failed"'
expect "run: spool owned by mlmmj" '[ "$(stat -c %U "$S/news@example.org/control/listaddress")" = mlmmj ]'
expect "run: maps" 'has "$R/etc/postfix/mlmmj/recipients" "^news@example.org OK$"'

fresh
echo 'secret pass' > "$T/pw"
MLMMJ_RELAYHOST='[relay]:587' MLMMJ_HOSTNAME=lists.example.org MLMMJ_RELAY_TLS=encrypt MLMMJ_INET_PROTOCOLS=ipv4 \
    MLMMJ_MESSAGE_SIZE_LIMIT=5000 MLMMJ_ALLOWED_CLIENTS='172.22.1.0/24,10.0.0.1/32' MLMMJ_RELAY_USER=out@example.org \
    MLMMJ_RELAY_PASSWORD_FILE="$T/pw" MLMMJ_MAINTENANCE_INTERVAL=60 run $C run
m=$R/etc/postfix/mlmmj
expect "run: settings" 'rc 0 && called "myhostname = lists.example.org" && called "smtp_tls_security_level = encrypt" && called "inet_protocols = ipv4" && called "message_size_limit = 5000" && called "sleep 60" && ! err "maintenance failed"'
expect "run: allowed clients" 'has "$m/clients" "^172.22.1.0/24 OK$" && has "$m/clients" "^10.0.0.1/32 OK$" && called "check_client_access cidr:$m/clients, reject"'
expect "run: relay login" 'has "$m/sasl_passwd" "^\[relay\]:587 out@example.org:secret pass$" && [ "$(stat -c %a "$m/sasl_passwd")" = 600 ] && called "postmap $m/sasl_passwd" && called "smtp_sasl_auth_enable = yes"'

fresh
MLMMJ_RELAYHOST=relay MLMMJ_RELAY_USER=out@example.org MLMMJ_RELAY_PASSWORD_FILE="$T/missing" run $C run
expect "run: password file missing" 'rc 1 && err "MLMMJ_RELAY_PASSWORD_FILE is not readable"'

# --- mlmmj-pipe ---------------------------------------------------------------------------------
fresh
L=$S/news@example.org
mkdir -p "$L/subconf" "$L/unsubconf"
log() { tail -n 1 "$L/subscriptions.log"; }
logged() { log | grep -qF -- "$1"; }
printf 'From: Alice <alice@example.net>\r\nSubject: post\r\n\r\nbody\r\n' > "$T/mail"

RECEIVE_RC=3 run $P listdir=news@example.org sender=alice@example.net extension= < "$T/mail"
expect "pipe: post goes to mlmmj" 'rc 3 && called "receive -F -L $L" && has "$STATE/received" "^body" && [ ! -f "$L/subscriptions.log" ]'

cat > "$T/mail" <<'EOF'
Return-Path: <bounce@example.net>
from: "Alice \"A\" Smith\" <alice@example.net>
Sender: Secretary
	<secretary@example.net>
Message-ID: <id@example.net>
Date: Mon, 21 Dec 2026 10:00:00 +0100
Subject: subscribe

From: not a header
EOF
printf 'old\n' > "$L/subconf/aaaa"
printf 'alice@example.net\n' > "$L/subconf/zzzz"
RECEIVE_COOKIE='subconf:bbbb:alice@example.net' run $P listdir=news@example.org sender=bounce@example.net \
    extension=subscribe client=172.22.1.5 queue=ABC123 < "$T/mail"
expect "pipe: subscribe request" 'rc 0 && logged "\"list\":\"news@example.org\",\"event\":\"subscribe-request\",\"result\":\"confirmation-sent\",\"address\":\"alice@example.net\",\"smtp_sender\":\"bounce@example.net\""'
want=$(cat <<'EOF'
"mime_sender":"Secretary <secretary@example.net>","from":"\"Alice \\\"A\\\" Smith\\\" <alice@example.net>","message_id":"<id@example.net>","date":"Mon, 21 Dec 2026 10:00:00 +0100","client":"172.22.1.5","queue_id":"ABC123"}
EOF
)
expect "pipe: headers, folded and escaped" 'logged "$want"'
expect "pipe: body not read" '! log | grep -q "not a header"'
expect "pipe: time" 'log | grep -q "^{\"time\":\"[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]T[0-9:]\{8\}Z\""'

printf 'Subject: x\nFrom: Bob <bob@example.net>' > "$T/mail"
run $P listdir=news@example.org sender=bob@example.net extension=subscribe < "$T/mail"
expect "pipe: no confirmation, headers only" 'rc 0 && logged "\"result\":\"no-confirmation\",\"address\":\"\"" && logged "\"from\":\"Bob <bob@example.net>\""'

printf 'From: a\001b\\c <a@example.net>\n\n' > "$T/mail"
want=$(cat <<'EOF'
"from":"a b\\c <a@example.net>"
EOF
)
RECEIVE_COOKIE='unsubconf:cccc:a@example.net' run $P listdir=news@example.org sender=a@example.net extension=unsubscribe-x < "$T/mail"
expect "pipe: unsubscribe request, control characters" 'rc 0 && logged "\"event\":\"unsubscribe-request\",\"result\":\"confirmation-sent\",\"address\":\"a@example.net\"" && logged "$want"'

printf 'alice@example.net\n' > "$L/subconf/dddd"
printf 'Alice@Example.net\n' > "$L/subs"
run $P listdir=news@example.org sender=alice@example.net extension=confsub-dddd < "$T/mail"
expect "pipe: confirmed subscription" 'rc 0 && logged "\"event\":\"subscribe-confirm\",\"result\":\"subscribed\",\"address\":\"alice@example.net\""'

printf 'carol@example.net\n' > "$L/unsubconf/eeee"
run $P listdir=news@example.org sender=carol@example.net extension=confunsub-eeee < "$T/mail"
expect "pipe: confirmed unsubscription" 'rc 0 && logged "\"event\":\"unsubscribe-confirm\",\"result\":\"not-subscribed\",\"address\":\"carol@example.net\""'

for x in confsub- confsub-../subs confsub-ffff; do
    run $P listdir=news@example.org sender=mallory@example.net extension=$x < "$T/mail"
    expect "pipe: unknown cookie $x" 'rc 0 && logged "\"result\":\"unknown-cookie\",\"address\":\"\""'
done

MKTEMP=fail run $P listdir=news@example.org extension=subscribe < "$T/mail"
expect "pipe: no temporary file" 'rc 75'
MKTEMP=bad run $P listdir=news@example.org extension=subscribe < "$T/mail"
expect "pipe: temporary file not writable" 'rc 75'

# --- mlmmj-web ----------------------------------------------------------------------------------
fresh
printf '1.2.3\n' > "$R/usr/share/mlmmj-web-version"
printf 'apache2 2.4\n' > "$R/usr/share/mlmmj-web-packages.txt"
run $W version
expect "web: version" 'rc 0 && outx 1.2.3 && outx "apache2 2.4"'
run $W nonsense
expect "web: unknown command" 'rc 2 && err "Usage: mlmmj-web"'

run $W
expect "web: run is the default, no user" 'rc 1 && err "MLMMJ_WEB_USER is not set"'
MLMMJ_WEB_USER="admin" run $W run
expect "web: no password file" 'rc 1 && err "MLMMJ_WEB_PASSWORD_FILE is not readable"'
MLMMJ_WEB_USER=admin MLMMJ_WEB_PASSWORD_FILE="$T/missing" run $W run
expect "web: password file missing" 'rc 1 && err "MLMMJ_WEB_PASSWORD_FILE is not readable"'
printf 's3cret\r\n' > "$T/pw"
MLMMJ_WEB_USER=a:b MLMMJ_WEB_PASSWORD_FILE="$T/pw" run $W run
expect "web: colon in user" 'rc 1 && err "must not contain"'
rmdir "$S"
MLMMJ_WEB_USER=admin MLMMJ_WEB_PASSWORD_FILE="$T/pw" run $W run
expect "web: no spool" 'rc 1 && err "is not mounted"'
mkdir -p "$S"
printf '\n' > "$T/empty"
MLMMJ_WEB_USER=admin MLMMJ_WEB_PASSWORD_FILE="$T/empty" run $W run
expect "web: empty password" 'rc 1 && err "empty password"'

mkdir -p "$R/run/mlmmj-web"
: > "$R/run/mlmmj-web/httpd.pid"
MLMMJ_WEB_USER=admin MLMMJ_WEB_PASSWORD_FILE="$T/pw" run $W run
h=$R/run/mlmmj-web/htpasswd
expect "web: starts Apache" 'rc 0 && called "apache2 -f /etc/mlmmj-web/httpd.conf -DFOREGROUND" && [ ! -f "$R/run/mlmmj-web/httpd.pid" ]'
expect "web: password hash" 'php -r "[\$u, \$hash] = explode(\":\", trim(file_get_contents(\$argv[1])), 2); exit(\$u === \"admin\" && password_verify(\"s3cret\", \$hash) ? 0 : 1);" "$h"'
expect "web: htpasswd readable by Apache only" '[ "$(stat -c %U:%G:%a "$h")" = root:mlmmj:640 ]'

run $W health
expect "web: health, nothing listening" 'rc 1'
python3 -m http.server 8080 --bind 127.0.0.1 > /dev/null 2>&1 &
server=$!
i=0
until php -r 'exit(@fsockopen("127.0.0.1", 8080) ? 0 : 1);' || [ "$i" -ge 50 ]; do /bin/sleep 0.1; i=$((i + 1)); done
run $W health
expect "web: health, listening" 'rc 0'
kill "$server"

# --- result -------------------------------------------------------------------------------------
if [ "$FAILS" -ne 0 ]; then
    echo "$FAILS unit test(s) failed"
    exit 1
fi
echo "unit tests passed"
