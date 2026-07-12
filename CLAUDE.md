# CLAUDE.md

Three sibling repos must stay on disk as siblings — all build targets depend on relative paths:

- `../tracker-yaml` — **this repo**: ESPHome YAML firmware config; the only place real `esphome` builds run
- `../baseball-tracker` — `baseball_tracker` ESPHome external component (MLB score display on hub75 LED matrix)
- `../esphome-transit-tracker-ha` — `transit_tracker` ESPHome external component (live transit arrivals)

---

## Dev Environment (shared across all three repos)

A `flake.nix` in each repo provides a dev shell:

```sh
nix develop        # enter the dev shell (direnv: `use flake` in .envrc)
```

Provides ESPHome, PlatformIO, esptool, Python (pyserial, fastapi, uvicorn, httpx), SDL2/SDL2_ttf, nlohmann_json, and curl. Shell hook sets `PLATFORMIO_CORE_DIR=$PWD/.platformio`.

**Never run `esphome` (compile/upload/config/etc.) locally** unless explicitly asked — this machine is a laptop, not a build box. Always go through a `make remote-*` target so the build happens on `kerrigan` instead.

---

## tracker-yaml

The only repo where real ESPHome builds/flashes happen. Contains only YAML — no C++ component code. The two component repos are pulled in as local `external_components`:

- `../../baseball-tracker/components` → `baseball_tracker`
- `../../esphome-transit-tracker-ha/components` → `transit_tracker`

### Common Commands

**Validate a config:**
```sh
esphome config firmware/local-tracker-vars.yaml
esphome config firmware/fullymine-vars.yaml
```

**Flash to device:**
```sh
esphome run firmware/local-tracker-vars.yaml --device /dev/ttyACM0
```

**View logs:**
```sh
esphome logs firmware/local-tracker-vars.yaml --device /dev/ttyACM0
```

**Save/restore a firmware backup:**
```sh
./fw-save.sh [label]           # save current build to firmware/backups/<label>.bin
./fw-save.sh --flash [file]    # flash a saved backup (or the latest one)
```

### Makefile / Remote Compiling

This is the only repo with a real `Makefile` — `../baseball-tracker` and `../esphome-transit-tracker-ha` each have a stub Makefile that forwards every target here. All targets sync the three repos to `kerrigan` over SSH via rsync and build there with `nix develop`:

- `sync-remote` — rsyncs all three repos to `~/trackers/<repo>` on `kerrigan` (excluding build dirs, `.direnv/`, etc.). All other remote targets depend on it.
- `remote-run` / `remote-compile` — run or compile `firmware/local-tracker-vars.yaml` on `kerrigan`.
- `remote-run-full` / `remote-compile-full` — run or compile `firmware/fullymine-vars.yaml` (uses local paths for **both** components). This is the standard "does it build" check when iterating on either sibling component.
- `remote-sim` — builds the desktop simulator in `../baseball-tracker/simulate` on `kerrigan`.
- `remote-clean` — removes the remote PlatformIO build output.
- `remote-kill` — kills any running `esphome` process on this machine.
- `logs` — tails device logs for `firmware/local-tracker-vars.yaml`.

If a remote target needs a new capability (e.g. compiling an arbitrary YAML file via a variable), add it here — the sibling repos only forward, they never define targets of their own.

### Architecture

**Two top-level firmware variants:**

- `firmware/local-tracker-vars.yaml` — packages `parts/local-tracker-base.yaml` + `parts/online-transit-tracker.yaml`. Pulls `transit_tracker` from `github://tjhorner/esphome-transit-tracker@main` (no local checkout needed), uses a local path for `baseball_tracker`.
- `firmware/fullymine-vars.yaml` — packages `parts/local-tracker-base.yaml` + `parts/local-transit-tracker.yaml`. Uses local paths for **both** components, for iterating on `transit_tracker` source locally.

**`firmware/parts/` (packages, included via `packages:` + `!include`):**

- `local-tracker-base.yaml` — the bulk of the device config: esp32/esp-idf settings, wifi/api/ota, switches/buttons/text/select entities for both pages, the hub75 `display:` block (with `transit_schedule`, `baseball_score`, and `ip_address_page` pages), fonts, `transit_tracker:` component config, sensors (lis3dh orientation, light sensor auto-brightness, wifi signal), and `serial_rpc:`.
- `online-transit-tracker.yaml` / `local-transit-tracker.yaml` — just the `external_components:` list, differing only in whether `transit_tracker` comes from GitHub or a local path. Both also pull `hub75` from a PR branch and `serial_rpc`/`lis3dh`/`project_version` from `tjhorner/esphome-custom-components`.

**Relative path resolution:** ESPHome resolves relative paths relative to the *main config file's directory* (`firmware/`), not the `!include`d snippet's directory. That's why `fonts/...` refs inside `parts/*.yaml` work without `../`, and why local component paths are `../../baseball-tracker/components`.

**Assets:** `firmware/fonts/` — 4 font files. `firmware/secrets.yaml` — wifi credentials, gitignored.

---

## baseball-tracker

An ESPHome external component for an ESP32-S3 that displays live MLB game data on a 128×32 hub75 LED matrix. Designed to slot into the transit tracker firmware as an additional page.

### Common Commands

**How to test a change:** run `make remote-compile-full` (forwards to `../tracker-yaml`). Syncs all three repos to `kerrigan` and compiles `firmware/fullymine-vars.yaml` there, then rsyncs the firmware binary back.

**Build and run the desktop simulator:**
```sh
make -C simulate
./simulate/bin/baseball-tracker-sim
```

**Run the game replay server** (emulates MLB Stats API locally):
```sh
scripts/replay.py ./gamereplay/mlb_live_<gamePk> --port 8000
```
Point the firmware at `http://<host>:8000` via the `base_url` config option to test against saved game data. `make remote-sim` builds the simulator on `kerrigan` instead.

**Download a live game feed for replay:**
```sh
scripts/dlreplay.sh
```

`scripts/` is on `PATH` inside `nix develop` (via `PATH_add scripts` in `.envrc`), so `dlreplay.sh`, `dlgame.sh`, `replay.py`, `pitch_replay.py`, `testfetch.sh` all work as bare commands.

### Architecture

**Component layout (`components/baseball_tracker/`):**

| File | Role |
|---|---|
| `baseball_tracker.h` | Core class definitions: `GameState`, `BaseballTracker`, `TeamSelect` |
| `baseball_tracker.cpp` | `setup()` / `loop()`: polling cadence, WiFi gating, auto-page logic |
| `mlb_api.cpp` | MLB Stats API HTTP fetches and JSON parsing |
| `draw_ui.cpp` | All display rendering (128×32 pixel layout) |
| `library.h/.cpp` | Utilities: `utc_time_from_tm()`, `to_upper()` |
| `__init__.py` | ESPHome Python codegen — config schema, validation, entity registration |

**Game lifecycle:** `NONE` → `PREVIEW` → `LIVE` → `FINAL`

Two independent poll timers run in `loop()`:
- **Schedule poll** (~5 min): discovers game_pk, start time, PREVIEW/FINAL state.
- **Live feed poll** (configurable default 5 s): only active when state is `LIVE`. Fetches count, runners, inning, and score.

**Display rendering:** `draw_game()` in `draw_ui.cpp` dispatches to one of four renderers based on `GameState::status`. The 128×32 canvas fits team abbreviations, scores, inning (with top/bottom arrow), a 3×3 base runner diamond, and ball/strike/out dot indicators.

**Simulator (`simulate/`):** Compiles the same rendering code (`draw_ui.cpp`) against `esp_shim.h` stubs and drives it with SDL2 + Dear ImGui. Two modes: manual controls (ImGui sliders/checkboxes) and live MLB API tab. Use it to test UI changes without flashing hardware.

**ESPHome integration:** `__init__.py` validates ESPHome ≥ 2026.5.1. Works with both Arduino and esp-idf (firmware defaults to esp-idf). Registers: `game_in_progress` binary sensor, `TeamSelect` entity (30 MLB teams), `ServerSelect` entity, `PollDelayNumber`/`PollIntervalNumber`, `on_home_run` automation trigger. Required config keys: `team_id`, `display`, `font`.

**MLB API** (free, unauthenticated):
- Schedule: `/api/v1/schedule?sportId=1&teamId=<id>&hydrate=linescore,team`
- Live feed: `/api/v1.1/game/<gamePk>/feed/live` (with field-filter params — see `mlb_api.cpp`)

---

## esphome-transit-tracker-ha

An ESPHome external component for ESP32 that displays live transit arrivals on an LED matrix. Connects to a [Transit Tracker API](https://github.com/tjhorner/transit-tracker-api) WebSocket stream. Requires ESPHome 2025.11.0+ and the ESP-IDF framework (not Arduino).

### Common Commands

**How to test a change:** run `make remote-compile-full` (forwards to `../tracker-yaml`). Syncs all three repos to `kerrigan` and compiles `firmware/fullymine-vars.yaml` there. (`make remote-compile` builds `firmware/local-tracker-vars.yaml` instead — a different device config.)

`esphome-src/` is a git submodule pointing to the ESPHome source — used only for IDE IntelliSense (`.vscode/settings.json`), not during compilation.

### Architecture

**Python config layer** (`components/transit_tracker/__init__.py`): ESPHome's codegen system calls this at compile time. Validates the YAML config schema and emits C++ setter calls. Add new YAML config keys here.

**C++ runtime layer** (`components/transit_tracker/*.cpp/.h`): The main class `TransitTracker` extends ESPHome's `Component`:
- `setup()` — configures and starts the WebSocket client, registers a recurring stale-trip checker
- `loop()` — sends the `schedule:subscribe` message after connect and monitors heartbeat timeout
- `draw_schedule()` — called from the display lambda each frame; renders trips to the display

**Key classes:**
- `WebSocketClient` — thin RAII wrapper around ESP-IDF's `esp_websocket_client`. Callbacks fire on the ESP-IDF event loop thread, not the main task.
- `ScheduleState` — mutex-protected `std::vector<Trip>` shared between the WS callback thread (writer) and the display render thread (reader). Always lock `schedule_state_.mutex` when accessing `trips`.
- `Localization` — formats durations ("5min", "1h15m", "Now") with configurable unit strings.

**WebSocket protocol:** On connect, sends `schedule:subscribe` with feed code, route/stop pairs, limit, and list mode. Server pushes `schedule` events (full trip list replacements) and periodic `heartbeat` events. If no heartbeat arrives within 60 seconds, the client reconnects. After 15 consecutive disconnects, the device reboots.

**Thread safety:** The WS event handler fires on the ESP-IDF event loop task. Atomic flags (`pending_subscribe_`, `last_heartbeat_`, etc.) signal back to the main loop. `schedule_state_.mutex` protects the trips vector. `draw_schedule()` holds this lock for the entire frame render — keep the lock scope short.

**Device identity:** An `X-Device-Id` header is automatically computed as SHA256 of the device MAC address and sent on every connection, unless the user provides their own `X-Device-Id` in the `headers:` config.

**Files:**
```
components/transit_tracker/
  __init__.py             # ESPHome codegen: schema validation + C++ code generation
  transit_tracker.h/cpp   # Main Component: WS lifecycle, JSON parsing, display rendering
  websocket_client.h/cpp  # ESP-IDF websocket wrapper
  schedule_state.h        # Mutex-protected Trip list
  localization.h/cpp      # Duration formatting
  string_utils.h/cpp      # split() utility

examples/
  matrix-portal-s3.yaml   # Reference config for Adafruit Matrix Portal S3 (64x32 HUB75)
  fonts/Pixolletta8px.ttf
```
