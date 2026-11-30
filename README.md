# scratchnfsc

Hosted code and data for the NFSC Starfall chip.

**To use it:** put [`nfsc_chip.lua`](nfsc_chip.lua) in `garrysmod/data/starfall/` (any name, e.g. `nfsc_chip.txt`), set
`CAR` (and any other choice) in its `CONFIG`, and upload it. Its `--@include https://...` lines download the rest of
the code from `nfsc/lua/` here when it's uploaded; the car data downloads while it runs.

- `nfsc_chip.lua`: the one file to share (`tools/sf_build.py --remote`).
- `nfsc/lua/<name>.lua`: the chip's code (built copies of `chassis_port/starfall/*.lua`; always the newest, unversioned).

- `nfsc/<version>/<car>.json`: the car's physics, camera and render numbers (`tools/export_car.py`).
- `nfsc/<version>/<car>.dat`: the car's body for the chip (`tools/export_chip.py`).
- `nfsc/<version>/hud.dat`: the in-drive HUD's FEng data (`tools/export_chip_fe.py`).
- `nfsc/<version>/cars.json`: the car names.

Files are served raw; a data change goes into a new version folder and `BASE` in `nfsc/lua/nfsc_main.lua` is bumped with it
(raw.githubusercontent.com caches by address, clients keep temp files by name).
