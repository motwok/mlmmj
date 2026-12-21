"""Helper of the smoke test: SMTP sink, sender, mailbox search and web interface client."""
import asyncio
import base64
import html.parser
import os
import re
import smtplib
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from email.message import EmailMessage
from email.utils import formatdate, make_msgid

SINK = "/sink"


class Handler:
    def __init__(self):
        self.n = 0

    async def handle_DATA(self, server, session, envelope):
        self.n += 1
        path = os.path.join(SINK, "%06d.eml" % self.n)
        head = "X-Rcpt: %s\nX-Mail-From: %s\n" % (",".join(envelope.rcpt_tos), envelope.mail_from)
        with open(path + ".tmp", "wb") as f:
            f.write(head.encode() + envelope.content)
        os.rename(path + ".tmp", path)
        return "250 OK"


def serve():
    from aiosmtpd.controller import Controller
    os.makedirs(SINK, exist_ok=True)
    c = Controller(Handler(), hostname="0.0.0.0", port=25)
    c.start()
    asyncio.get_event_loop().run_forever()


def send(host, sender, rcpt, subject, body="test", header_from="", header_sender=""):
    m = EmailMessage()
    m["From"] = header_from or sender
    if header_sender:
        m["Sender"] = header_sender
    m["To"] = rcpt
    m["Subject"] = subject
    m["Date"] = formatdate()
    m["Message-ID"] = make_msgid(domain="smoke.test")
    m.set_content(body)
    with smtplib.SMTP(host, 25, timeout=30) as s:
        s.send_message(m, from_addr=sender, to_addrs=[rcpt])


def find(rcpt, pattern, timeout="60"):
    """Prints the first match of pattern in a mail to rcpt; also prints the files read so far."""
    rx = re.compile(pattern)
    end = time.time() + int(timeout)
    while time.time() < end:
        for name in sorted(os.listdir(SINK)):
            if not name.endswith(".eml"):
                continue
            with open(os.path.join(SINK, name), "rb") as f:
                text = f.read().decode("utf-8", "replace")
            rcpts = text.split("\n", 1)[0][len("X-Rcpt: "):].split(",")
            if rcpt not in rcpts:
                continue
            hit = rx.search(text)
            if hit:
                print(hit.group(0))
                return
        time.sleep(1)
    sys.exit("no mail to %s matching %s" % (rcpt, pattern))


def count(rcpt, pattern):
    rx = re.compile(pattern)
    n = 0
    for name in os.listdir(SINK):
        if name.endswith(".eml"):
            with open(os.path.join(SINK, name), "rb") as f:
                text = f.read().decode("utf-8", "replace")
            if rcpt in text.split("\n", 1)[0] and rx.search(text):
                n += 1
    print(n)


def _http(url, user, password, data=None):
    body = urllib.parse.urlencode(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body)
    if user:
        token = base64.b64encode(("%s:%s" % (user, password)).encode()).decode()
        req.add_header("Authorization", "Basic " + token)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")


def http(url, user="", password=""):
    """Prints the status, then the body."""
    status, body = _http(url, user, password)
    print(status)
    print(body)


class _Form(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.fields = {}
        self.area = None

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "input" and a.get("type") == "checkbox":
            if "checked" in a:
                self.fields[a["name"]] = a.get("value", "1")
        elif tag == "input" and a.get("type") == "text":
            self.fields[a["name"]] = a.get("value") or ""
        elif tag == "textarea":
            self.area = a["name"]
            self.fields[self.area] = ""

    def handle_endtag(self, tag):
        if tag == "textarea":
            self.area = None

    def handle_data(self, data):
        if self.area:
            self.fields[self.area] += data


def setting(base, user, password, lst, name, value):
    """Changes one setting through the config form, keeping all others; value '' clears it."""
    q = urllib.parse.quote(lst)
    status, page = _http("%s/edit.php?list=%s" % (base, q), user, password)
    if status != 200:
        sys.exit("edit.php: %d" % status)
    form = _Form()
    form.feed(page)
    fields = form.fields
    if value:
        fields[name] = value.replace("\\n", "\n")
    else:
        fields.pop(name, None)
    fields["list"] = lst
    status, page = _http(base + "/save.php", user, password, fields)
    if status != 200 or "saved" not in page:
        sys.exit("save.php: %d %s" % (status, page))


def subscribers(base, user, password, lst, action, address):
    q = urllib.parse.quote(lst)
    data = {"tosubscribe": address} if action == "add" else {"email": address, "delete": "Remove"}
    status, page = _http("%s/subscribers.php?list=%s" % (base, q), user, password, data)
    if status != 200 or "error" in page.lower():
        sys.exit("subscribers.php: %d %s" % (status, page))


if __name__ == "__main__":
    commands = {
        "serve": serve, "send": send, "find": find, "count": count,
        "http": http, "setting": setting, "subscribers": subscribers,
    }
    commands[sys.argv[1]](*sys.argv[2:])
