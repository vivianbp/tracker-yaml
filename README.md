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
