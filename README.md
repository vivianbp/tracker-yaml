# tracker-yaml

ESPHome YAML firmware configuration for an ESP32-S3 LED matrix display that shows
live transit arrivals and MLB game scores. This is the only repo where real
`esphome` builds/flashes happen — the display and matrix hardware config live
here, while the two custom ESPHome components it depends on live in sibling repos.

This repo must sit on disk as a sibling to both:

- [`baseball-tracker`](https://github.com/violetbp/baseball-tracker) —
  `baseball_tracker` ESPHome external component. Renders live MLB score data on
  the hub75 LED matrix (inning, count, base runners, score).
- [`esphome-transit-tracker-ha`](https://github.com/vivianbp/esphome-transit-tracker-ha) —
  `transit_tracker` ESPHome external component. Connects to a
  [Transit Tracker API](https://github.com/tjhorner/transit-tracker-api)
  WebSocket stream and renders live arrival times.

All three repos are expected at `../tracker-yaml`, `../baseball-tracker`, and
`../esphome-transit-tracker-ha` relative to each other — build targets in this
repo's `Makefile` depend on those relative paths, and `firmware/fullymine-vars.yaml`
pulls both components in as local `external_components` for iterating on
component source without waiting on a GitHub release.

## Layout

- `firmware/local-tracker-vars.yaml` / `firmware/fullymine-vars.yaml` — the two
  top-level firmware variants (differ in whether `transit_tracker` comes from
  GitHub or a local checkout).
- `firmware/parts/` — shared YAML packages (`local-tracker-base.yaml` is the bulk
  of the device config: esp32/esp-idf settings, display layout, entities, fonts).
- `firmware/fonts/`, `firmware/secrets.yaml` (gitignored) — assets and wifi
  credentials.
- `Makefile` — all real builds happen on a remote host (`kerrigan`) over SSH/rsync;
  see `CLAUDE.md` for the full command reference.

See `CLAUDE.md` for detailed dev-environment setup, build commands, and
architecture notes for all three repos.

## Development

### 1. Clone all three repos as siblings

```sh
git clone https://github.com/vivianbp/tracker-yaml.git
git clone https://github.com/violetbp/baseball-tracker
git clone https://github.com/vivianbp/esphome-transit-tracker-ha
```

They must end up next to each other on disk (`../tracker-yaml`,
`../baseball-tracker`, `../esphome-transit-tracker-ha` relative to one
another) — the `Makefile` and `firmware/fullymine-vars.yaml` both depend on
those relative paths.

### 2. Install dependencies

Each repo ships a `flake.nix`. If you're on NixOS or have Nix with flakes
enabled, this is by far the easiest path — it gives you exact, matching
toolchains in all three repos:

```sh
nix develop        # enter the dev shell in each repo
# or, with direnv installed: `direnv allow` (each repo has a `.envrc` with `use flake`)
```

If you're not using Nix, install these manually (mirrors the packages listed in `flake.nix`):

- [ESPHome](https://esphome.io/guides/installing_esphome) (`pip install esphome`)
- [PlatformIO Core](https://docs.platformio.org/en/latest/core/installation/index.html)
- Python 3 with `pyserial`, `fastapi`, `uvicorn`, `httpx` (`pip install pyserial fastapi uvicorn httpx`)
- [`esptool`](https://github.com/espressif/esptool) (`pip install esptool`)
- A C++20 compiler (`g++`/`clang`) and `make`
- `pkg-config`
- SDL2 + SDL2_ttf development headers (only needed to build `baseball-tracker`'s
  desktop simulator)
- `glib` development headers (simulator only)
- `nlohmann-json` (header-only; simulator only)
- `libcurl` development headers (simulator only, enables the simulator's live MLB API polling)

On Debian/Ubuntu, the non-Python pieces are roughly:

```sh
sudo apt install build-essential pkg-config libsdl2-dev libsdl2-ttf-dev \
  libglib2.0-dev nlohmann-json3-dev libcurl4-openssl-dev
```

### 3. Local build commands

Run from inside `tracker-yaml/`:

```sh
# validate a config without building
esphome config firmware/local-tracker-vars.yaml
esphome config firmware/fullymine-vars.yaml

# compile + flash to a connected device
esphome run firmware/local-tracker-vars.yaml --device /dev/ttyACM0
esphome run firmware/fullymine-vars.yaml --device /dev/ttyACM0

# tail device logs
esphome logs firmware/local-tracker-vars.yaml --device /dev/ttyACM0
```

`local-tracker-vars.yaml` pulls `transit_tracker` from GitHub and
`baseball_tracker` from the local sibling checkout. `fullymine-vars.yaml` uses
local sibling checkouts for **both** components — use it when you're actively
editing `transit_tracker` source and want it picked up without a release.

### 4. Remote builds (not needed by most contributors)

This repo's `Makefile` also has targets that build on a personal remote host
(`kerrigan`) over SSH instead of locally — this is how I (Vivian) normally
iterate, since my laptop isn't meant to be a build box. You'd only need this
if you have your own always-on build machine and want to replicate the setup;
it requires an SSH host alias (`kerrigan` by default, edit the `Makefile` to
change it) with the same dependencies from step 2 installed.

```sh
make remote-compile        # rsync all 3 repos to kerrigan, compile local-tracker-vars.yaml, fetch the .bin
make remote-run             # same, but flashes the connected device on kerrigan too
make remote-compile-full   # compile fullymine-vars.yaml (local paths for both components)
make remote-run-full
make remote-sim            # build baseball-tracker's desktop simulator on kerrigan
make remote-clean          # wipe the remote PlatformIO build output
make logs                  # tail device logs for local-tracker-vars.yaml (runs locally)
make remote-kill           # kill any esphome process on this machine
```
