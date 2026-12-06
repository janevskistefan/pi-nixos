# pi-nixos

A small NixOS server on a Raspberry Pi 4B (2 GB, 128 GB SD). Tailnet-only
access, secrets fetched from Bitwarden at boot, nightly encrypted backups, and
automatic rollback if a deploy breaks the boot.

Hermes Agent is the first service, not the only one — anything added under
`modules/` comes along for free.

```
flake.nix            inputs + the `pi` configuration
hosts/pi/default.nix hardware, users, tuning, boot guard, imports
modules/             one file per service: hermes, backup, tailscale, secrets
scripts/gws.py       read-only Google Calendar/Gmail helper
skills/gws/          what the agent must know about it
.github/workflows/   checks on every PR, image on main, manual deploy
```

## Build

```bash
nix flake lock
nix build .#image
zstd -d result/sd-image/*.img.zst
sudo dd if=nixos-sd-image-*.img of=/dev/rdiskN bs=4m status=progress conv=fsync
```

Needs an `aarch64-linux` builder — CI uses `ubuntu-24.04-arm`; `make deploy`
builds remotely on the Pi.

## Secrets

Nothing sensitive is in this repo. Values live in Bitwarden Secrets Manager and
are rendered into `/run/hermes-secrets` (tmpfs) at boot; the only credential on
the card is one scoped, revocable machine token.

| Key in the `pi` project | Value |
|---|---|
| `OPENCODE_GO_API_KEY` | model provider |
| `NOTION_TOKEN` | read-only Notion connection token |
| `GOOGLE_SA_JSON` | service-account key, read-only scopes |
| `RESTIC_PASSWORD` | `openssl rand -base64 32` |
| `RCLONE_CONF` | full `rclone.conf` for the Drive remote |
| `TELEGRAM_BOT_TOKEN` | optional |

```bash
make token    # writes /var/lib/secrets/bws-token (0600)
sudo systemctl start hermes-secrets hermes-agent
```

## Adding a service

One file, one import:

```nix
# modules/node-exporter.nix
{ ... }: { services.prometheus.exporters.node.enable = true; }
```

```nix
# hosts/pi/default.nix
imports = [ ../../modules/node-exporter.nix ];
```

Put its secrets in the Bitwarden project — `modules/secrets.nix` renders every
key it finds into `hermes.env`, so most services need no extra wiring.

## Deploy

```bash
make deploy                                              # from your machine
gh workflow run ci.yml -f deploy=true -f dry_run=false   # from CI
```

Manual, `--dry-activate` by default. If the services are not healthy within two
minutes CI rolls back, and `boot-guard` on the Pi reverts a bad boot to the last
healthy generation after one retry. Add a unit to `criticalUnits` in
`hosts/pi/default.nix` and it is covered too. A regression that never reaches
systemd still needs the card pulled — keep the previous image.

## Checks on every PR

`make scan` · `nixfmt --check` · `deadnix` · `nix flake check` ·
`nix build …toplevel`. The last is the real gate: it compiles the system.

## Backup

Nightly 04:00, restic → `rclone:gdrive:hermes-backup`, with `state.db` captured
via `sqlite3 .backup` so the copy is consistent.

```bash
sudo restic-backups-hermes check --read-data-subset=5%
```

## Notes

- Google access is a service account with domain-wide delegation; set
  `GOOGLE_USER` in `modules/hermes.nix`.
- Notion runs as a local MCP server — share each page with the connection.
- No Chromium here; point `browser.cdp_url` at Chrome on your laptop instead.
- An assertion blocks building with the placeholder SSH key.

MIT licensed.
