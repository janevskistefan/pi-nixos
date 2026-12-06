# Outbound-only mesh VPN. No inbound ports; NAT traversal or DERP relay.
{ ... }:

{
  services.tailscale = {
    enable = true;
    openFirewall = false;
    useRoutingFeatures = "client";
    # authKeyFile = "/run/hermes-secrets/tailscale-authkey";
  };

  networking.firewall = {
    trustedInterfaces = [ "tailscale0" ];
    checkReversePath = "loose";
  };
}
