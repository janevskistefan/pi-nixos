# Bitwarden Secrets Manager -> /run/hermes-secrets (tmpfs), at boot.
# Only a scoped machine token lives on disk: /var/lib/secrets/bws-token (0600).
{ pkgs, ... }:

let
  renderSecrets = pkgs.writeShellApplication {
    name = "hermes-secrets-render";
    runtimeInputs = with pkgs; [
      bws
      jq
      coreutils
    ];
    text = ''
      set -euo pipefail
      umask 077
      d=/run/hermes-secrets
      install -d -m 0750 -o root -g hermes "$d"
      BWS_ACCESS_TOKEN="$(cat /var/lib/secrets/bws-token)"
      export BWS_ACCESS_TOKEN

      tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
      bws secret list -o json > "$tmp/s.json"
      get() { jq -j --arg k "$1" '.[] | select(.key==$k) | .value' "$tmp/s.json"; }

      get RESTIC_PASSWORD   > "$d/restic-password"
      get RCLONE_CONF       > "$d/rclone.conf"
      get GOOGLE_SA_JSON    > "$d/google-sa.json"
      get TAILSCALE_AUTHKEY > "$d/tailscale-authkey"

      jq -r --argjson skip '["RESTIC_PASSWORD","RCLONE_CONF","GOOGLE_SA_JSON","TAILSCALE_AUTHKEY"]' \
        '.[] | select(.key as $k | $skip | index($k) | not) | "\(.key)=\(.value)"' \
        "$tmp/s.json" > "$d/hermes.env"

      chown root:hermes "$d"/*
      chmod 0640 "$d"/*
      chmod 0440 "$d/google-sa.json"
      test -s "$d/hermes.env"
      test -s "$d/restic-password"
      test -s "$d/rclone.conf"
    '';
  };
in
{
  systemd.tmpfiles.rules = [ "d /run/hermes-secrets 0750 root hermes -" ];

  systemd.services.hermes-secrets = {
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${renderSecrets}/bin/hermes-secrets-render";
      Restart = "on-failure";
      RestartSec = "30s";
      StartLimitIntervalSec = 0;
      StartLimitBurst = 0;
    };
  };

  environment.systemPackages = [ pkgs.bws ];
}
