# Hardware

The [eight diagrams](images) show everything below as pictures. Parts list: [sheet 7](images/7-parts-and-software.png).

## GPIO header

| Pin | Goes to | Signal |
|---|---|---|
| 1 | Amplifier, I2C VCC | 3.3 V |
| 2 | Slide switch SW 01, then amplifier VDD | 5 V |
| 3 | Amplifier SDA | I2C data |
| 4 | Fan, red | 5 V |
| 5 | Amplifier SCL | I2C clock |
| 6 | Fan, black | Ground |
| 14 | Amplifier GND | Ground (any free ground pin works) |
| 32 | Fan, blue | PWM, GPIO12 |

The fan's yellow wire is **not connected**. It only reports the speed. Cover its end with tape.

The fan is the one from the official Active Cooler. It is on the header because the FAN connector of this Pi is broken. With a good connector, plug it there instead and turn `fan.service` off.

## Sound

USB adapter → volume wheel → headphone jack → amplifier → speakers. Plugging in headphones cuts the speakers.

Volume wheel A103, seen from the back, label readable, legs down, pins 1 to 5 from left to right:

| Pin | Goes to |
|---|---|
| 1 | Adapter, left |
| 2 | Adapter, right |
| 3 | Jack ring (right) |
| 4 | Jack tip (left) |
| 5 | Ground: adapter, jack sleeve, amplifier L− and R− |

The switched contacts of the jack go to the amplifier's L+ and R+.

The amplifier forgets its settings each time SW 01 is turned off. `tpa2016.service` writes them again: 30 dB gain (register 5 = `0x1E`), limiter near 0.5 W (6 = `0x79`), automatic gain off (7 = `0xC0`).

## Teensy LC

Each button connects its pin to ground. Linux numbers buttons from 0, so Linux button = firmware button − 1.

| Teensy pin | Control | Linux button |
|---|---|---|
| 13 | Select | 0 |
| 14, 15, 16, 17 | Y, X, A, B | 1, 2, 3, 4 |
| 0, 1, 2, 3 | D-pad up, down, left, right | 5, 6, 7, 8 |
| 4 | Start | 9 |
| 9, 10, 11, 12 | L1, L2, R1, R2 | 10, 11, 12, 13 |
| 5, 6 | L3, R3 | 14, 15 |
| 18, 19 | Right stick X, Y | axes 0, 1 |
| 22, 23 | Left stick X, Y | axes 2, 3 |

### Button boards

The buttons sit on small pieces of perforated board, cut to size and screwed to the front. [Sheet 8](images/8-gamepad-boards.png) shows them from the solder side, wire by wire.

- On each board, one leg of every button is joined to the others: that is the ground. One ground wire per board goes to the Teensy.
- One signal wire per button, on the opposite corner from the ground leg.
- Each stick has four wires: 3.3 V, ground and two axes. Never 5 V.
- L3 and R3 are separate small buttons, because these sticks do not click.

The shapes are typical, not exact. The idea came partly from the [Portaberry Pi Ultra build log](https://imgur.com/a/portaberry-pi-ultra-build-log-rev-2-control-date-1-13-2017-0SBGt), whose photos show the same kind of wiring.

### Firmware

To flash it:

1. Install the Arduino IDE with Teensyduino.
2. Open `firmware/Porta_Pi_Ultra_Controls_Pi5/Porta_Pi_Ultra_Controls_Pi5.ino`.
3. Board: **Teensy LC**. CPU speed: **48 MHz**. USB type: **Keyboard + Mouse + Joystick** (USB ID `16c0:0482`).
4. Upload. Leave both sticks alone while it starts, then roll each one in a few full circles so it learns its range.

Known detail: the sketch has `PIN_SELECT = 17`, which is B on this console, so **B + Start** at power-up resets the stick calibration. Change it to `13` to get Select + Start.

## Power

- The power bank plugs into the Pi's USB-C port. A bent nail through the top edge presses its button.
- Use the official 27 W supply for installing and building.
- After a demanding game, `vcgencmd get_throttled` should answer `throttled=0x0`.
- Keep tape between every bare joint and the screen board or the power bank.

## To confirm

The diagrams give the screen as 5 in (127 mm). That size was worked out from the case and the photos. Check it before ordering a replacement.
