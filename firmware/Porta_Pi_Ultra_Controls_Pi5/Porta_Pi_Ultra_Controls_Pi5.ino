/* Porta Pi Ultra Controls — version optimisée Pi 5 (Teensy LC)
 *
 * Arduino IDE : Tools > Board = Teensy LC
 *               Tools > USB Type = (le même qu'avant, avec "Joystick")
 *               Tools > CPU Speed = 48 MHz
 * Aucune bibliothèque externe requise (Bounce.h n'est plus utilisé).
 *
 * Câblage et numérotation IDENTIQUES à Porta_Pi_Ultra_Controls_3original :
 *   - mêmes broches, mêmes numéros de boutons 1..16
 *   - stick droit -> X / Y, stick gauche -> Z / Zrotate
 *   => la config RetroPie / EmulationStation existante reste valide.
 *
 * Améliorations :
 *   1. ADC 12 bits + moyennage matériel x16 (au lieu de 10 bits bruts)
 *   2. Filtre adaptatif "One Euro" : très stable au repos, sans latence
 *      quand le stick bouge vite
 *   3. Centre calibré au démarrage (ne pas toucher les sticks à l'allumage)
 *   4. Plage de chaque demi-axe apprise automatiquement et sauvegardée en
 *      EEPROM -> 100 % de débattement dans chaque direction, sans le "x2"
 *      codé en dur sur l'axe X
 *   5. Zone morte RADIALE avec remise à l'échelle (pas de saut à la sortie
 *      de la zone morte, diagonales propres) + petite zone morte extérieure
 *      pour garantir d'atteindre le maximum
 *   6. Boucle cadencée à 1000 Hz, un seul rapport USB atomique par cycle
 *      (boutons + axes envoyés ensemble), envoyé seulement si changement
 *   7. Anti-rebond "immédiat" : l'appui est transmis au premier contact,
 *      les rebonds suivants sont ignorés pendant DEBOUNCE_US
 *
 * Réinitialiser la calibration : maintenir SELECT + START à la mise sous
 * tension, puis faire quelques grands cercles avec chaque stick.
 */

#include <EEPROM.h>
#include <math.h>

// ----------------------------------------------------------------------------
// Réglages (fine tuning)
// ----------------------------------------------------------------------------
const uint32_t LOOP_US     = 1000;    // 1000 Hz
const uint32_t DEBOUNCE_US = 10000;   // 10 ms (mettre 20000 si rebonds)

const float DEADZONE_IN  = 0.06f;     // zone morte centrale radiale (6 %)
const float DEADZONE_OUT = 0.03f;     // zone morte extérieure (3 %)

// Filtre One Euro (unités : comptes ADC 12 bits)
const float F_MINCUTOFF = 3.0f;       // Hz au repos (plus bas = plus stable)
const float F_BETA      = 0.005f;     // réactivité à la vitesse
const float F_DCUTOFF   = 10.0f;      // Hz, filtre de la dérivée

// Inversion éventuelle d'un axe (false = comportement d'origine)
const bool AXIS_INVERT[4] = { false, false, false, false };

// ----------------------------------------------------------------------------
// Câblage (identique à l'original)
// ----------------------------------------------------------------------------
// index i -> Joystick.button(i + 1)
const uint8_t BTN_PINS[16] = {
  13, 14, 15, 16,   // 1-4  : boutons d'action
  17,               // 5    : Select
  0, 1, 2, 3,       // 6-9  : D-Pad
  4,                // 10   : Start
  9, 10, 11, 12,    // 11-14: gâchettes / épaules
  5, 6              // 15-16: clic des sticks
};
const uint8_t PIN_SELECT = 17;
const uint8_t PIN_START  = 4;

// 0 = X, 1 = Y (stick droit) ; 2 = Z, 3 = Zrotate (stick gauche)
const uint8_t AXIS_PINS[4] = { 18, 19, 22, 23 };

// Demi-plage par défaut avant apprentissage (comptes 12 bits).
// L'axe X avait un gain x2 dans l'original : sa course physique est plus
// courte, d'où une valeur par défaut plus petite.
const float DEFAULT_HALFSPAN[4] = { 1000.0f, 1450.0f, 1450.0f, 1450.0f };

// ----------------------------------------------------------------------------
// Calibration persistante
// ----------------------------------------------------------------------------
const uint32_t CAL_MAGIC = 0x50503502UL;   // "PP5" v2
struct CalData {
  uint32_t magic;
  uint16_t minv[4];
  uint16_t maxv[4];
};

float    center[4];
float    minv[4], maxv[4];
CalData  saved;
bool     calDirty = false;
uint32_t lastGrowMs = 0;
const float    GROW_SAVE_THRESHOLD = 8.0f;   // comptes
const uint32_t SAVE_DELAY_MS       = 5000;   // sauvegarde après 5 s stables

// ----------------------------------------------------------------------------
// Filtre One Euro
// ----------------------------------------------------------------------------
const float DT = LOOP_US / 1000000.0f;

struct OneEuro {
  float x;
  float dx;
  bool  init;
};
OneEuro filt[4];
float   alphaD;

static inline float lpAlpha(float fc) {
  float tau = 1.0f / (6.2831853f * fc);
  return 1.0f / (1.0f + tau / DT);
}

static float oneEuro(OneEuro &f, float v) {
  if (!f.init) { f.x = v; f.dx = 0.0f; f.init = true; return v; }
  float d = (v - f.x) / DT;
  f.dx += alphaD * (d - f.dx);
  float fc = F_MINCUTOFF + F_BETA * fabsf(f.dx);
  f.x += lpAlpha(fc) * (v - f.x);
  return f.x;
}

// ----------------------------------------------------------------------------
// Boutons
// ----------------------------------------------------------------------------
bool     btnState[16];
uint32_t btnLast[16];

// ----------------------------------------------------------------------------
// Sortie
// ----------------------------------------------------------------------------
int lastOut[4] = { -1, -1, -1, -1 };

static inline float clamp1(float v) {
  return v > 1.0f ? 1.0f : (v < -1.0f ? -1.0f : v);
}

static inline int toHid(float n) {           // [-1,1] -> [0,1023], centre 512
  long v = lroundf(n * 511.5f + 511.5f);
  if (v < 0) v = 0;
  if (v > 1023) v = 1023;
  return (int)v;
}

static void applyRadial(float &x, float &y) {
  float m = sqrtf(x * x + y * y);
  if (m <= DEADZONE_IN) { x = 0.0f; y = 0.0f; return; }
  float k = ((m - DEADZONE_IN) / (1.0f - DEADZONE_IN - DEADZONE_OUT)) / m;
  x = clamp1(x * k);
  y = clamp1(y * k);
}

// ----------------------------------------------------------------------------
// Calibration
// ----------------------------------------------------------------------------
static void calibrateCenter() {
  delay(50);                                  // stabilisation alim / ADC
  float sum[4] = { 0, 0, 0, 0 };
  const int N = 200;
  for (int s = 0; s < N; s++) {
    for (int a = 0; a < 4; a++) sum[a] += analogRead(AXIS_PINS[a]);
    delay(1);
  }
  for (int a = 0; a < 4; a++) {
    center[a] = sum[a] / N;
    // Garde-fou si un stick était touché à l'allumage
    if (center[a] < 2048.0f - 600.0f || center[a] > 2048.0f + 600.0f)
      center[a] = 2048.0f;
  }
}

static void loadRanges(bool reset) {
  EEPROM.get(0, saved);
  bool ok = !reset && saved.magic == CAL_MAGIC;
  for (int a = 0; a < 4; a++) {
    float lo = center[a] - DEFAULT_HALFSPAN[a];
    float hi = center[a] + DEFAULT_HALFSPAN[a];
    if (ok) {
      float slo = saved.minv[a], shi = saved.maxv[a];
      // n'accepte que des plages cohérentes avec le centre mesuré
      if (slo < center[a] - 300.0f && shi > center[a] + 300.0f) {
        lo = slo; hi = shi;
      }
    }
    minv[a] = lo; maxv[a] = hi;
  }
  if (!ok) {
    saved.magic = CAL_MAGIC;
    for (int a = 0; a < 4; a++) {
      saved.minv[a] = (uint16_t)minv[a];
      saved.maxv[a] = (uint16_t)maxv[a];
    }
    EEPROM.put(0, saved);
  }
}

static void learnRange(int a, float v) {
  bool grew = false;
  if (v < minv[a]) { minv[a] = v; grew = true; }
  if (v > maxv[a]) { maxv[a] = v; grew = true; }
  if (grew) {
    if ((float)saved.minv[a] - minv[a] >= GROW_SAVE_THRESHOLD ||
        maxv[a] - (float)saved.maxv[a] >= GROW_SAVE_THRESHOLD) {
      calDirty = true;
      lastGrowMs = millis();
    }
  }
}

static void maybeSave() {
  if (!calDirty || millis() - lastGrowMs < SAVE_DELAY_MS) return;
  for (int a = 0; a < 4; a++) {
    saved.minv[a] = (uint16_t)minv[a];
    saved.maxv[a] = (uint16_t)maxv[a];
  }
  saved.magic = CAL_MAGIC;
  EEPROM.put(0, saved);
  calDirty = false;
}

static float normalize(int a, float v) {
  float d = v - center[a];
  float n = (d >= 0.0f) ? d / (maxv[a] - center[a])
                        : d / (center[a] - minv[a]);
  n = clamp1(n);
  return AXIS_INVERT[a] ? -n : n;
}

// ----------------------------------------------------------------------------
void setup() {
  for (int i = 0; i < 16; i++) pinMode(BTN_PINS[i], INPUT_PULLUP);

  analogReadResolution(12);
  analogReadAveraging(16);

  alphaD = lpAlpha(F_DCUTOFF);

  delay(5);
  bool reset = (digitalRead(PIN_SELECT) == LOW && digitalRead(PIN_START) == LOW);

  calibrateCenter();
  loadRanges(reset);

  uint32_t now = micros();
  for (int i = 0; i < 16; i++) {
    btnState[i] = false;
    btnLast[i]  = now - DEBOUNCE_US;
  }

  Joystick.useManualSend(true);
}

void loop() {
  static uint32_t next = micros();
  bool changed = false;
  uint32_t now = micros();

  // --- Boutons : anti-rebond immédiat (lock-out) ---
  for (int i = 0; i < 16; i++) {
    bool pressed = (digitalRead(BTN_PINS[i]) == LOW);
    if (pressed != btnState[i] && (uint32_t)(now - btnLast[i]) >= DEBOUNCE_US) {
      btnState[i] = pressed;
      btnLast[i]  = now;
      Joystick.button(i + 1, pressed ? 1 : 0);
      changed = true;
    }
  }

  // --- Axes ---
  float n[4];
  for (int a = 0; a < 4; a++) {
    float v = oneEuro(filt[a], (float)analogRead(AXIS_PINS[a]));
    learnRange(a, v);
    n[a] = normalize(a, v);
  }
  applyRadial(n[0], n[1]);   // stick droit
  applyRadial(n[2], n[3]);   // stick gauche

  int out[4];
  for (int a = 0; a < 4; a++) {
    out[a] = toHid(n[a]);
    if (out[a] != lastOut[a]) { lastOut[a] = out[a]; changed = true; }
  }

  if (changed) {
    Joystick.X(out[0]);
    Joystick.Y(out[1]);
    Joystick.Z(out[2]);
    Joystick.Zrotate(out[3]);
    Joystick.send_now();
  }

  maybeSave();

  // --- Cadence fixe 1000 Hz ---
  next += LOOP_US;
  while ((int32_t)(micros() - next) < 0) { }
  if ((int32_t)(micros() - next) > (int32_t)(4 * LOOP_US)) next = micros();
}
