{ config, lib, pkgs, ... }:

let
  # Units that must be healthy for a boot to count as good. Add yours here.
  criticalUnits = [
    "hermes-secrets"
    "hermes-agent"
  ];

  # Revert to the last generation that booted healthy. No human needed.
  bootGuard = pkgs.writeShellApplication {
    name = "boot-guard";
    runtimeInputs = with pkgs; [
      systemd
      coreutils
      nix
      gnugrep
    ];
    text = ''
      set -uo pipefail
      s=/var/lib/boot-guard; mkdir -p "$s"
      cur=$(readlink -f /run/current-system)
      good=$(cat "$s/last-good" 2>/dev/null || true)

      healthy() {
        systemctl list-units --state=failed --no-legend | grep -q . && return 1
      ${lib.concatMapStringsSep "\n" (u: "  systemctl is-active -q ${u} || return 1") criticalUnits}
        return 0
      }

      for _ in $(seq 1 24); do   # 2 minutes to settle
        if healthy; then
          echo "$cur" > "$s/last-good"; rm -f "$s/attempts"
          echo "boot ok: $cur"; exit 0
        fi
        sleep 5
      done

      [ -z "$good" ] && { echo "no known-good yet; not rebooting"; exit 0; }
      [ "$cur" = "$good" ] && { echo "known-good is unhealthy; leaving it alone"; exit 0; }

      n=$(( $(cat "$s/attempts" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$s/attempts"
      if [ "$n" -lt 2 ]; then echo "unhealthy ($n); rebooting to retry"; systemctl reboot; fi

      echo "unhealthy after $n boots; reverting to $good"
      nix-env -p /nix/var/nix/profiles/system --set "$good"
      /run/current-system/bin/switch-to-configuration switch || true
      rm -f "$s/attempts"; systemctl reboot
    '';
  };
in
{
  imports = [
    ../../modules/secrets.nix
    ../../modules/hermes.nix
    ../../modules/backup.nix
    ../../modules/tailscale.nix
  ];

  networking.hostName = "pi";
  time.timeZone = "UTC";
  system.stateVersion = "26.05";

  users.users.admin = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJab5Gi4B9i8TM63zEw8pAfUZDXG9YGvZRv6IECliIrw 38108655+janevskistefan@users.noreply.github.com"
    ];
  };
  assertions = [
    {
      assertion = !(lib.any (k: lib.hasInfix "ReplaceThisWithYourOwnPublicKey" k) config.users.users.admin.openssh.authorizedKeys.keys);
      message = "Replace the placeholder SSH key in hosts/pi/default.nix.";
    }
  ];
  # CI deploys with `nixos-rebuild --use-remote-sudo`, which cannot prompt.
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # ---- 2 GB / SD-card tuning ----
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "admin"
    ];
    "min-free" = "5G";
  };
  # bws (Bitwarden Secrets Manager CLI) is marked unfree; allow just that one.
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "bws" ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  zramSwap = {
    enable = true;
    memoryPercent = 75;
  };
  boot.tmpOnTmpfs = true;
  services.journald.settings.Journal.Storage = "volatile";
  sdImage = {
    expandOnBoot = true;
    compressImage = true;
    firmwareSize = 512; # default 30 MB is not enough for generations
  };
  boot.loader.generic-extlinux-compatible.configurationLimit = 5;
  boot.kernelParams = [ "panic=15" ];
  boot.kernelModules = [ "bcm2835_wdt" ];
  systemd.settings.Manager.RuntimeWatchdogSec = "30s";

  # ---- no inbound ports ----
  networking.firewall.enable = true;

  # ---- boot guard ----
  systemd.services.boot-guard = {
    wantedBy = [ "multi-user.target" ];
    after = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${bootGuard}/bin/boot-guard";
    };
  };

  environment.systemPackages = with pkgs; [
    git
    tmux
    sqlite
  ];
}
