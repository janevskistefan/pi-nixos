PI ?= pi
FLAKE ?= .#$(PI)

.PHONY: lock build deploy check scan token

lock:    ## pin nixpkgs + hermes-agent
	nix flake lock

build:   ## SD image -> result/sd-image/
	nix build .#image --print-out-paths

deploy:  ## push to the running Pi
	nixos-rebuild switch --flake $(FLAKE) --target-host $(PI) --use-remote-sudo

check:   ## evaluate without building
	nix eval $(FLAKE).config.system.build.toplevel.drvPath

scan:    ## fail if a credential ever reaches git
	@! grep -rniE '(sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|0\.[a-z0-9]{8}\.[a-z0-9-]+\.[A-Za-z0-9+/=]{10,})' \
	  --exclude-dir=.git --exclude-dir=result --exclude=Makefile . \
	  && echo "scan: clean"

token:   ## the one credential that lives on the Pi
	sudo install -d -m 0700 /var/lib/secrets
	sudo install -m 0600 /dev/stdin /var/lib/secrets/bws-token
	@echo "then: sudo systemctl start hermes-secrets && sudo systemctl restart hermes-agent"
