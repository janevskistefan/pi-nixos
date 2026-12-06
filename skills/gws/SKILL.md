---
name: gws
description: Read the user's Google Calendar and Gmail (read-only) with the `gws` CLI. Use for meeting digests, "what's on today", unread mail, and mail search. Never attempt to send, reply, archive or delete.
---

# Google Workspace (read-only)

`gws` prints JSON. Parse it with `jq`; never echo the raw service-account key.

## Commands

```bash
gws today                 # today's events: start, end, summary, attendees, has_agenda, meet
gws unread -n 20          # unread mail: from, subject, date, thread
gws search "from:boss@corp.com newer_than:7d" -n 10
```

## Rules

- Read-only by construction: the service account has only `gmail.readonly` and
  `calendar.readonly`. Do not try to send, draft, label, archive or delete —
  there is no scope for it, and a failed attempt wastes a turn.
- `has_agenda: false` is the useful signal in a meeting digest: flag those.
- Mail bodies are not fetched by default (metadata only). Fetch a body only when
  the user explicitly asks what a specific message says, and never paste more
  than the relevant paragraph.
- Times are UTC. Convert to the user's timezone before presenting them.
- If `gws` fails with 401/403, the delegation or scopes changed: report it, do
  not retry in a loop.
