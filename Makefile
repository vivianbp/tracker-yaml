# tracker-yaml Makefile
#
# This is the only repo where real esphome builds happen. Component code
# lives in the sibling ../baseball-tracker and ../esphome-transit-tracker-ha
# repos and is pulled in via local external_components, which is why
# sync-remote mirrors all three repos to the remote host under a shared
# parent directory before compiling there.

KERRIGAN       := kerrigan
REMOTE_ROOT    := ~/trackers
REMOTE_DIR     := $(REMOTE_ROOT)/tracker-yaml
FIRMWARE_BIN   := firmware/.esphome/build/transit-tracker/.pioenvs/transit-tracker/firmware.factory.bin
FIRMWARE_ELF   := firmware/.esphome/build/transit-tracker/.pioenvs/transit-tracker/firmware.elf
REMOTE_PIOENVS := $(REMOTE_DIR)/firmware/.esphome/build/transit-tracker/.pioenvs

RSYNC_EXCLUDE_TRACKER_YAML := \
  --exclude='.direnv/' \
  --exclude='firmware/.esphome/' \
  --exclude='.platformio/' \
  --exclude='*.zsh_history'

RSYNC_EXCLUDE_BASEBALL := \
  --exclude='.direnv/' \
  --exclude='.platformio/' \
  --exclude='deps/imgui/' \
  --exclude='simulate/bin/' \
  --exclude='simulate/build/' \
  --exclude='.opencode/' \
  --exclude='backup/' \
  --exclude='*.zsh_history'

RSYNC_EXCLUDE_TRANSIT := \
  --exclude='.direnv/' \
  --exclude='*.zsh_history'

.PHONY: sync-remote remote-run remote-compile remote-sim \
        remote-clean remote-run-full remote-compile-full remote-fetch-elf \
        logs remote-kill

sync-remote:
	ssh $(KERRIGAN) "mkdir -p $(REMOTE_DIR) $(REMOTE_ROOT)/baseball-tracker $(REMOTE_ROOT)/esphome-transit-tracker-ha"
	rsync -az --delete $(RSYNC_EXCLUDE_TRACKER_YAML) ./ $(KERRIGAN):$(REMOTE_DIR)/
	rsync -az --delete $(RSYNC_EXCLUDE_BASEBALL) ../baseball-tracker/ $(KERRIGAN):$(REMOTE_ROOT)/baseball-tracker/
	rsync -az --delete $(RSYNC_EXCLUDE_TRANSIT) ../esphome-transit-tracker-ha/ $(KERRIGAN):$(REMOTE_ROOT)/esphome-transit-tracker-ha/

remote-run: sync-remote
	ssh $(KERRIGAN) "cd $(REMOTE_DIR) && nix develop --command esphome run firmware/local-tracker-vars.yaml --device 10.0.1.17"
	rsync -az $(KERRIGAN):$(REMOTE_DIR)/$(FIRMWARE_BIN) $(FIRMWARE_BIN)

remote-compile: sync-remote
	ssh $(KERRIGAN) "cd $(REMOTE_DIR) && nix develop --command esphome compile firmware/local-tracker-vars.yaml"
	rsync -az $(KERRIGAN):$(REMOTE_DIR)/$(FIRMWARE_BIN) $(FIRMWARE_BIN)

remote-sim: sync-remote
	ssh $(KERRIGAN) "cd $(REMOTE_ROOT)/baseball-tracker && nix develop --command make -C simulate"

remote-clean:
	ssh $(KERRIGAN) "rm -rf $(REMOTE_PIOENVS)"

remote-run-full: sync-remote
	ssh $(KERRIGAN) "cd $(REMOTE_DIR) && nix develop --command esphome run firmware/fullymine-vars.yaml --device 10.0.1.17"
	rsync -az $(KERRIGAN):$(REMOTE_DIR)/$(FIRMWARE_BIN) $(FIRMWARE_BIN)

remote-compile-full: sync-remote
	ssh $(KERRIGAN) "cd $(REMOTE_DIR) && nix develop --command esphome compile firmware/fullymine-vars.yaml"
	rsync -az $(KERRIGAN):$(REMOTE_DIR)/$(FIRMWARE_BIN) $(FIRMWARE_BIN)

remote-fetch-elf:
	rsync -az $(KERRIGAN):$(REMOTE_DIR)/$(FIRMWARE_ELF) $(FIRMWARE_ELF)

logs:
	esphome logs firmware/local-tracker-vars.yaml --device 10.0.1.17

remote-kill:
	pkill esphome
