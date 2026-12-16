#!/usr/bin/env python3
# Regulation ventilateur Pi 5 sur GPIO12 (pin 32), PWM 25 kHz
# Version 2 : moyenne glissante + marge de temperature + paliers de 5 %
import os, signal, sys, time
from collections import deque

CHIP = "/sys/class/pwm/pwmchip0"
PWM = CHIP + "/pwm0"
TEMP = "/sys/class/thermal/thermal_zone0/temp"
PERIOD = 40000  # 25 kHz
CURVE = [(45, 0), (50, 30), (60, 60), (70, 85), (75, 100)]  # (degres C, %)
SAMPLE = 2      # secondes entre deux mesures
AVG_N = 5       # moyenne sur 5 mesures (10 s)
UP = 1.0        # hausse en degres pour accelerer
DOWN = 3.0      # baisse en degres pour ralentir
QUANT = 5       # vitesse arrondie a 5 %

def write(path, value):
    with open(path, "w") as f:
        f.write(str(value))

def setup():
    if not os.path.exists(PWM):
        write(CHIP + "/export", 0)
        for _ in range(50):
            if os.path.exists(PWM + "/period"):
                break
            time.sleep(0.1)
    write(PWM + "/enable", 0)
    write(PWM + "/duty_cycle", 0)
    write(PWM + "/period", PERIOD)
    write(PWM + "/enable", 1)

def temp_c():
    with open(TEMP) as f:
        return int(f.read()) / 1000

def duty_for(t):
    if t <= CURVE[0][0]:
        return CURVE[0][1]
    for (t1, d1), (t2, d2) in zip(CURVE, CURVE[1:]):
        if t <= t2:
            return d1 + (d2 - d1) * (t - t1) / (t2 - t1)
    return CURVE[-1][1]

def quantize(d):
    return int(round(d / QUANT) * QUANT)

def set_duty(pct):
    write(PWM + "/duty_cycle", int(PERIOD * pct / 100))

def main():
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    setup()
    samples = deque(maxlen=AVG_N)
    last_t = None
    last_d = None
    try:
        while True:
            samples.append(temp_c())
            avg = sum(samples) / len(samples)
            if last_t is None or avg >= last_t + UP or avg <= last_t - DOWN:
                target = quantize(duty_for(avg))
                if target != last_d:
                    if (last_d is None or last_d == 0) and target > 0:
                        set_duty(100)   # demarrage franc
                        time.sleep(1)
                    set_duty(target)
                    print(f"{avg:.1f} C -> {target} %", flush=True)
                    last_d = target
                last_t = avg
            time.sleep(SAMPLE)
    finally:
        set_duty(100)  # securite : pleine vitesse si le script s'arrete

if __name__ == "__main__":
    main()
