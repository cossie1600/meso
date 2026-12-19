#include "battery_monitor.h"

#if defined(CONFIG_IDF_TARGET_ESP32S3)
  #include "tusb.h"
#else
  #include "soc/usb_serial_jtag_struct.h"
#endif

namespace {
  uint8_t mapVoltageToPercentage(float cellVolts) {
    using namespace BatteryConfig;

    if (cellVolts >= LIPO_DISCHARGE_CURVE[0].volts) {
      return LIPO_DISCHARGE_CURVE[0].percent;
    }

    const size_t lastIdx = LIPO_CURVE_POINT_COUNT - 1U;
    if (cellVolts <= LIPO_DISCHARGE_CURVE[lastIdx].volts) {
      return LIPO_DISCHARGE_CURVE[lastIdx].percent;
    }

    for (size_t i = 0; i < lastIdx; ++i) {
      const SocCurvePoint &upper = LIPO_DISCHARGE_CURVE[i];
      const SocCurvePoint &lower = LIPO_DISCHARGE_CURVE[i + 1U];

      if (cellVolts <= upper.volts && cellVolts >= lower.volts) {
        const float spanVolts = upper.volts - lower.volts;
        if (spanVolts <= 0.0f) {
          return lower.percent;
        }
        const float fraction = (cellVolts - lower.volts) / spanVolts;
        const float interpolatedPct =
          static_cast<float>(lower.percent) +
          (fraction * static_cast<float>(upper.percent - lower.percent));
        return static_cast<uint8_t>(interpolatedPct + PERCENTAGE_ROUNDING_OFFSET);
      }
    }

    return EMPTY_CELL_PERCENT;
  }
}

namespace BatteryMonitor {

  void init() {
    if (!BatteryConfig::HAS_BATTERY_MONITOR) {
      return;
    }
    pinMode(BatteryConfig::BATTERY_ADC_PIN, INPUT);
    analogReadResolution(BatteryConfig::ADC_RESOLUTION_BITS);
    analogSetAttenuation(ADC_11db); // Full range 0 - 3.1V attenuation
  }

  bool isCharging() {
    if (static_cast<bool>(Serial)) {
      return true;
    }

#if defined(CONFIG_IDF_TARGET_ESP32S3)
    return tud_mounted();
#else
    static uint32_t lastSofFrame = USB_SERIAL_JTAG.fram_num.val;
    static uint32_t lastUsbSofSeenMs = 0;
    static bool hasSampledOnce = false;

    if (!hasSampledOnce) {
      hasSampledOnce = true;
      delay(BatteryConfig::USB_SOF_PROBE_DELAY_MS);
    }

    const uint32_t nowMs = millis();
    const uint32_t currentSofFrame = USB_SERIAL_JTAG.fram_num.val;
    if (currentSofFrame != lastSofFrame) {
      lastSofFrame = currentSofFrame;
      lastUsbSofSeenMs = nowMs;
      return true;
    }

    return (lastUsbSofSeenMs > 0) && ((nowMs - lastUsbSofSeenMs) < BatteryConfig::USB_SOF_HOLD_MS);
#endif
  }

  int8_t readPercentageAndVoltage(float &outVoltage) {
    if (!BatteryConfig::HAS_BATTERY_MONITOR) {
      outVoltage = BatteryConfig::UNINITIALIZED_VOLTAGE_SENTINEL;
      return BatteryConfig::NO_BATTERY_DETECTED_PERCENT;
    }

    static float s_filteredVoltage = BatteryConfig::UNINITIALIZED_VOLTAGE_SENTINEL;
    static uint8_t s_lastUntetheredPct = BatteryConfig::UNINITIALIZED_PERCENT_SENTINEL;

    uint32_t accumulatedMv = 0;
    for (uint8_t i = 0; i < BatteryConfig::ADC_OVERSAMPLE_COUNT; i++) {
      accumulatedMv += analogReadMilliVolts(BatteryConfig::BATTERY_ADC_PIN);
    }

    const float averagePinMv = static_cast<float>(accumulatedMv) /
                               static_cast<float>(BatteryConfig::ADC_OVERSAMPLE_COUNT);

    const float rawVoltage = (averagePinMv / BatteryConfig::MILLIVOLTS_PER_VOLT) *
                             BatteryConfig::VOLTAGE_DIVIDER_RATIO;

    // Below 1.50V means no physical LiPo cell is detected on the ADC pin
    if (rawVoltage < BatteryConfig::MIN_PHYSICAL_CELL_DETECT_VOLTS) {
      s_filteredVoltage = BatteryConfig::UNINITIALIZED_VOLTAGE_SENTINEL;
      s_lastUntetheredPct = BatteryConfig::UNINITIALIZED_PERCENT_SENTINEL;
      outVoltage = rawVoltage;
      return BatteryConfig::NO_BATTERY_DETECTED_PERCENT;
    }

    if (s_filteredVoltage < 0.0f) {
      s_filteredVoltage = rawVoltage;
    } else {
      s_filteredVoltage = (BatteryConfig::SOC_EMA_ALPHA * rawVoltage) +
                          ((1.0f - BatteryConfig::SOC_EMA_ALPHA) * s_filteredVoltage);
    }

    outVoltage = s_filteredVoltage;
    uint8_t computedPct = mapVoltageToPercentage(s_filteredVoltage);

    // Prevent upward SoC bounce when discharging on battery; allow rising SoC while charging
    if (!isCharging()) {
      if (s_lastUntetheredPct <= BatteryConfig::MAX_VALID_BATTERY_PERCENT &&
          computedPct > s_lastUntetheredPct) {
        computedPct = s_lastUntetheredPct;
      }
      s_lastUntetheredPct = computedPct;
    } else {
      s_lastUntetheredPct = BatteryConfig::UNINITIALIZED_PERCENT_SENTINEL;
    }

    return static_cast<int8_t>(computedPct);
  }

} // namespace BatteryMonitor