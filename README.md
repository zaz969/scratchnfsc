# scratchnfsc

Hosted data for the NFSC Starfall chip (`chassis_port/starfall/nfsc.lua`, `CONFIG.BASE`).

- `nfsc/<version>/<car>.json`: the car's physics, camera and render numbers (`tools/export_car.py`).
- `nfsc/<version>/<car>.dat`: the car's body for the chip (`tools/export_chip.py`).
- `nfsc/<version>/hud.dat`: the in-drive HUD's FEng data (`tools/export_chip_fe.py`).
- `nfsc/<version>/cars.json`: the car names.

Files are served raw; a data change goes into a new version folder and the chip's `CONFIG.BASE` is bumped with it
(raw.githubusercontent.com caches by address, clients keep temp files by name).
