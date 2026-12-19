#ifndef BATTERY_MONITOR_H
#define BATTERY_MONITOR_H

#include <Arduino.h>
#include <cstddef>

namespace BatteryConfig {
  // Hardware Capability & Pin Assignment
  // Set to false on boards without a physical battery voltage divider (e.g. bare QT Py ESP32-S3 / Polverine)
  constexpr bool    HAS_BATTERY_MONITOR              = true;
  constexpr uint8_t BATTERY_ADC_PIN                  = 1; // GPIO 1 (ESP32-C6) or A2 / GPIO 9 (QT Py + LiPo BFF)

  // eFuse-Calibrated ADC & Divider Constants
  constexpr uint8_t ADC_RESOLUTION_BITS              = 12;
  constexpr uint8_t ADC_OVERSAMPLE_COUNT             = 4;
  constexpr float   MILLIVOLTS_PER_VOLT              = 1000.0f;
  constexpr float   VOLTAGE_DIVIDER_RATIO            = 2.0f;    // 100k / 100k divider network
  constexpr float   PERCENTAGE_FULL_SCALE            = 100.0f;

  // Physical Cell & Operational Voltage Boundaries
  constexpr float   MIN_PHYSICAL_CELL_DETECT_VOLTS   = 1.50f;
  constexpr float   MIN_BREATH_TEST_START_VOLTS      = 3.55f;
  constexpr uint8_t MIN_BREATH_TEST_START_PCT        = 10U;
  constexpr float PERCENTAGE_ROUNDING_OFFSET         = 0.5f;

struct SocCurvePoint {
  float   volts;
  uint8_t percent;
};

constexpr SocCurvePoint LIPO_DISCHARGE_CURVE[] = {
  { 4.18f, 100U },
  { 4.08f,  90U },
  { 3.98f,  75U },
  { 3.88f,  55U },
  { 3.80f,  40U },
  { 3.72f,  25U },
  { 3.64f,  16U },
  { 3.55f,  MIN_BREATH_TEST_START_PCT }, // 10% sag floor (3.55V)
  { 3.48f,   5U },
  { 3.40f,   0U }
};

constexpr size_t LIPO_CURVE_POINT_COUNT =
  sizeof(LIPO_DISCHARGE_CURVE) / sizeof(LIPO_DISCHARGE_CURVE[0]);

  // State-of-Charge Smoothing & Sentinel Constants (Zero Magic Numbers)
  constexpr int8_t  NO_BATTERY_DETECTED_PERCENT      = -1;
  constexpr uint8_t MAX_VALID_BATTERY_PERCENT        = 100U;
  constexpr uint8_t EMPTY_CELL_PERCENT               = 0U;
  constexpr uint8_t UNINITIALIZED_PERCENT_SENTINEL   = 255U;
  
  constexpr float   UNINITIALIZED_VOLTAGE_SENTINEL   = -1.0f;
  constexpr float   SOC_EMA_ALPHA                    = 0.25f;   // Smooths ADC ripple without lag

  // USB Hardware Start-of-Frame (SOF) Host Detection Constants (1 ms USB SOF cadence)
  constexpr uint32_t USB_SOF_PROBE_DELAY_MS          = 3UL;     // Captures >= 2 hardware SOF ticks
  constexpr uint32_t USB_SOF_HOLD_MS                 = 100UL;   // Holds tethered state across loop ticks
}

namespace BatteryMonitor {
  void init();
  bool isCharging();
  int8_t readPercentageAndVoltage(float &outVoltage);
}

#endif // BATTERY_MONITOR_H