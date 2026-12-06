#!/usr/bin/env python3
"""Read-only Gmail + Calendar for Hermes, via a delegated service account.

Auth: a service account JSON key with domain-wide delegation, impersonating
GOOGLE_USER. No interactive OAuth, so it works on a headless Pi.

  gws today [-n 20]        today's calendar events, JSON
  gws unread [-n 20]       unread mail, metadata only
  gws search "from:x is:unread newer_than:2d" [-n 20]
"""

import json
import os
import sys
from datetime import datetime, timedelta, timezone

from google.oauth2 import service_account
from googleapiclient.discovery import build

SCOPES = [
    "https://www.googleapis.com/auth/gmail.readonly",
    "https://www.googleapis.com/auth/calendar.readonly",
]
SA_FILE = os.environ.get("GOOGLE_SA_FILE", "/run/hermes-secrets/google-sa.json")
USER = os.environ.get("GOOGLE_USER", "me")


def services():
    creds = service_account.Credentials.from_service_account_file(
        SA_FILE, scopes=SCOPES, subject=USER
    )
    return (
        build("calendar", "v3", credentials=creds, cache_discovery=False),
        build("gmail", "v1", credentials=creds, cache_discovery=False),
    )


def arg(name, default=None):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return default


def today(cal, n):
    now = datetime.now(timezone.utc)
    end = now.replace(hour=23, minute=59, second=59)
    res = (
        cal.events()
        .list(
            calendarId="primary",
            timeMin=now.isoformat(),
            timeMax=end.isoformat(),
            singleEvents=True,
            orderBy="startTime",
            maxResults=n,
        )
        .execute()
    )
    out = []
    for e in res.get("items", []):
        start = e.get("start", {})
        out.append(
            {
                "start": start.get("dateTime", start.get("date")),
                "end": e.get("end", {}).get("dateTime"),
                "summary": e.get("summary", "(no title)"),
                "location": e.get("location"),
                "attendees": len(e.get("attendees", [])),
                "has_agenda": bool(e.get("description")),
                "meet": e.get("hangoutLink"),
                "status": e.get("status"),
            }
        )
    return out


def mail(gmail, query, n):
    res = (
        gmail.users()
        .messages()
        .list(userId="me", q=query, maxResults=n)
        .execute()
    )
    out = []
    for m in res.get("messages", []):
        msg = (
            gmail.users()
            .messages()
            .get(
                userId="me",
                id=m["id"],
                format="metadata",
                metadataHeaders=["From", "Subject", "Date"],
            )
            .execute()
        )
        h = {x["name"]: x["value"] for x in msg["payload"].get("headers", [])}
        out.append(
            {
                "id": m["id"],
                "from": h.get("From"),
                "subject": h.get("Subject"),
                "date": h.get("Date"),
                "thread": msg.get("threadId"),
            }
        )
    return out


def main():
    n = int(arg("-n", "20"))
    cmd = sys.argv[1] if len(sys.argv) > 1 else "today"
    cal, gmail = services()

    if cmd == "today":
        data = {"date": datetime.now(timezone.utc).date().isoformat(), "events": today(cal, n)}
    elif cmd == "unread":
        data = {"query": "is:unread", "messages": mail(gmail, "is:unread", n)}
    elif cmd == "search":
        q = arg("-q") or (sys.argv[2] if len(sys.argv) > 2 else "is:unread")
        data = {"query": q, "messages": mail(gmail, q, n)}
    else:
        print(__doc__, file=sys.stderr)
        return 2

    print(json.dumps(data, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
