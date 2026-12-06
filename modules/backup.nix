# Nightly encrypted snapshot to Google Drive (restic over rclone).
{ pkgs, ... }:

{
  services.restic.backups.hermes = {
    repository = "rclone:gdrive:hermes-backup";
    passwordFile = "/run/hermes-secrets/restic-password";
    rcloneConfigFile = "/run/hermes-secrets/rclone.conf";
    rcloneOptions = {
      transfers = "2";
      "drive-chunk-size" = "8M";
    };
    initialize = true;

    # Only the agent state is worth backing up; the OS is reproducible.
    paths = [ "/var/lib/hermes-snap" ];
    backupPrepareCommand = ''
      set -euo pipefail
      rm -rf /var/lib/hermes-snap; install -d -m 0700 /var/lib/hermes-snap
      ${pkgs.sqlite}/bin/sqlite3 /var/lib/hermes/.hermes/state.db \
        ".backup /var/lib/hermes-snap/state.db"
      tar -czf /var/lib/hermes-snap/hermes-home.tgz -C /var/lib/hermes/.hermes \
        --exclude='logs' --exclude='state.db*' --exclude='sessions/*.jsonl' .
    '';
    backupCleanupCommand = "rm -rf /var/lib/hermes-snap";

    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 6"
    ];
    checkOpts = [ "--read-data-subset=5%" ];
    timerConfig = {
      OnCalendar = "04:00";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
  };

  systemd.services.restic-backups-hermes = {
    wants = [ "hermes-secrets.service" ];
    after = [ "hermes-secrets.service" ];
  };

  environment.systemPackages = with pkgs; [
    restic
    rclone
  ];
}
