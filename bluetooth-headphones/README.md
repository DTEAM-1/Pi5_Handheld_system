# Bluetooth headphones for RetroPie

Adds **Bluetooth headphones** to the RetroPie menu, for RetroPie on 64-bit Raspberry Pi OS / Debian Trixie. Made on a Pi 5 with JBL Vibe Buds 2.

## Install

From SSH, without `sudo`:

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/bluetooth-headphones/install.sh
```

Restart EmulationStation. To take it out: `bash install.sh remove`.

## Use

| Menu line | What it does |
|---|---|
| Console speakers (default) | disconnects the headphones, sound back on the console |
| Connect my headphones | connects headphones that are already paired |
| Search for headphones | searches for 12 seconds, then shows a list to choose from. Only sound devices are listed |
| Headphones volume | 10 to 100 %, kept. A volume wheel on the console does not act on Bluetooth |
| Forget headphones (unpair) | removes the pairing |
| Show the log | for troubleshooting |

First time: put the headphones in pairing mode, turn off Bluetooth on the phone they know, then **Search for headphones**.

The menu is in English or French, like EmulationStation ([language](../language/README.md)).

## Good to know

- **Back to the speakers**: when EmulationStation is quit or restarted, when the console is shut down from its menu, and at every start, even after a power cut.
- **Wireless display**: one at a time. Using Wireless display turns the headphones off.
- **Delay**: Bluetooth sound arrives late, often 100 to 250 ms, mostly because of the buffer inside the headphones. A game or low latency mode in the headphones' own app helps the most.
- **Nothing runs while it is off**: PipeWire is started for the headphones, then stopped, and games go back to plain ALSA.

## How it works

| Part | Role |
|---|---|
| `bluetooth-headphones.sh` | the menu; also `on [address]`, `off`, `status` |
| silent stream and fixed 512-sample buffer | keep the Bluetooth link awake: no jump between the music and the game videos |
| `scripts/quit/bluetooth-headphones.sh` (EmulationStation) and `_boot` in `autostart.sh` | back to the speakers |
| `../system/retropiemenu.sh` | opens the menu without `sudo`, so quick arrow keys do not close it |
