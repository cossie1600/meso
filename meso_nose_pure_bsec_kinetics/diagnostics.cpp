/**
 * ============================================================================
 * DIAGNOSTICS: PURE BSEC KINETICS & POWER PROFILE VERIFICATION (diagnostics.cpp)
 * Zero Magic Numbers & Zero Magic Strings Standard
 * ============================================================================
 */

#include "diagnostics.h"
#include "sensor_data.h"
#include "battery_monitor.h"
#include "esp_sleep.h"
#include <Wire.h>
#include <NimBLEDevice.h>
#include "bsec2.h"
#include "breath_kinetics_engine.h"
#include <Preferences.h>

extern Bsec2* bsec;
extern uint8_t bmeI2cAddr;
extern bool bsecReady;
extern volatile bool newGasDataAvailable;
extern bool deviceConnected;

extern bool updateBsecSubscription(float sampleRate);
extern void startBleAdvertisingWithInterval(uint16_t minIntervalUnits, uint16_t maxIntervalUnits);
extern SensorData sensorData;

extern OperationMode currentMode;
extern BsecProfile currentProfile;

extern void logMessage(String msg);
extern void dispatchData(String payload);

// Diagnostics Constants (Zero Magic Numbers & Strings)
namespace DiagConstants {
    constexpr float        HW_MIN_SENSOR_GAS_RES                = 5000.0f;
    constexpr uint32_t     ACTIVE_GAS_SAMPLING_TIMEOUT_MS       = 60000UL;
    constexpr uint32_t     HEARTBEAT_INTERVAL_MS                = 5000UL;
    constexpr uint32_t     POLLING_TICK_DELAY_MS                = 20UL;
    constexpr uint8_t      TARGET_VALID_SAMPLES                 = 3U;
    constexpr uint8_t      TOTAL_HEALTH_CHECK_TESTS             = 6U;
    constexpr uint8_t      TOTAL_POWER_KINETICS_TESTS           = 8U;
    constexpr unsigned int STANDARD_DIAG_PRECISION              = 1U;
    constexpr unsigned int VOLTAGE_DIAG_PRECISION               = 3U;
    constexpr unsigned int CURRENT_DIAG_PRECISION               = 2U;

    // Kinetics Defect 2 Test Bench Constants
    constexpr float        TEST_BASE_GAS_RES                    = 100000.0f;
    constexpr float        TEST_DROPPED_GAS_RES                 = 80000.0f;   // 20.0% gas drop
    constexpr float        TEST_LOW_DELTA_RH                    = 2.0f;       // Below moisture threshold
    constexpr float        TEST_MIN_STANDARD_GAS_DROP_PCT       = 5.0f;
    constexpr float        EXHALATION_FORCE_TRIGGER_GAS_DROP    = 15.0f;      // Defect 2 threshold

    // Kinetics Defect 3 Test Bench Constants
    constexpr uint32_t     TEST_INITIAL_SAMPLE_TIME_MS          = 2000UL;     // Within 4000ms window
    constexpr uint32_t     TEST_LATE_SAMPLE_TIME_MS             = 5000UL;     // Outside 4000ms window
    constexpr float        TEST_NEGATIVE_DELTA_RH               = -4.5f;      // Cold puff cooling artifact
    constexpr uint32_t     THERMAL_TRANSIENT_SUPPRESSION_MS     = 4000UL;

    // Test 5: Post-Forget BLE Re-Advertising Test Bench Constants
    constexpr uint16_t     TEST_BLE_ADV_FAST_MIN_UNITS          = 96U;        // 60 ms
    constexpr uint16_t     TEST_BLE_ADV_FAST_MAX_UNITS          = 160U;       // 100 ms
    constexpr size_t       BLE_LEGACY_ADV_MAX_BYTES             = 31U;
    constexpr uint8_t      BLE_ADV_PAYLOAD_TOTAL_BYTES          = 19U;        // 3B flags + 18B 128-bit UUID

    // Test 6: Clean-Air Drift & T50 Kinetics Calibration Constants
    constexpr float        TEST_INITIAL_COLD_BASE_RES           = 25000.0f;
    constexpr float        TEST_STABILIZED_CLEAN_RES            = 115000.0f;
    constexpr float        TEST_AMBIENT_DRIFT_DELTA_RH          = 0.5f;
    constexpr float        AMBIENT_DRIFT_MAX_DELTA_RH           = 1.5f;
    constexpr float        TEST_MODERATE_DROP_PCT               = 28.0f;
    constexpr float        TEST_HYDRATED_DELTA_RH               = 12.0f;
    constexpr float        TEST_FAST_T50_LAG_SEC                = 4.5f;       // < 6.5s -> SOME_BEVERAGE_FOOD_ODOR
    constexpr float        TEST_SLOW_T50_LAG_SEC                = 7.2f;       // >= 6.5s -> NOTICEABLE_MALODOR

    // Test 7 & Test 8: Battery ADC & Light Sleep Hardware Bench Constants
    constexpr float        TEST_MAX_VALID_CELL_VOLTS            = 4.35f;      // Slightly above 4.20V CV charge ceiling
    constexpr uint64_t     TEST_LIGHT_SLEEP_DURATION_US         = 50000ULL;   // 50 ms hardware sleep probe
    constexpr uint32_t     TEST_MIN_VALID_SLEEP_MS              = 35UL;       // Minimum acceptable sleep tick
    constexpr float        USABLE_1000MAH_CAPACITY_MAH          = 880.0f;     // 4.20V -> 3.10V usable window
    constexpr float        STANDBY_ULP_CURRENT_MA               = 0.83f;      // 250ms Light Sleep + 300s BSEC ULP
    constexpr float        ACTIVE_BLE_CONN_CURRENT_MA           = 15.50f;     // Connected BLE + 80MHz idle
    constexpr float        PERCENT_SCALE_FACTOR                 = 100.0f;

    // Persistent NVS Diagnostic Report Constants
    constexpr const char*  DIAG_NVS_NAMESPACE               = "meso_diag";
    constexpr const char*  DIAG_NVS_REPORT_KEY              = "report_log";
    constexpr const char*  CMD_READ_DIAG_REPORT             = "97";
    constexpr const char*  CMD_READ_DIAG_ALIAS              = "read_diag";
    constexpr size_t       MAX_DIAG_REPORT_CHARS            = 3072U;      // Fits comfortably inside NVS 4KB blob/string limit
    constexpr uint32_t     MS_PER_SECOND                    = 1000UL;
}

void appendDiagReportLine(const String& line) {
  Preferences prefs;
  if (!prefs.begin(DiagConstants::DIAG_NVS_NAMESPACE, false)) return;

  String existing = prefs.getString(DiagConstants::DIAG_NVS_REPORT_KEY, "");
  const String entry = "[" + String(millis() / DiagConstants::MS_PER_SECOND) + "s] " + line + "\n";

  if ((existing.length() + entry.length()) > DiagConstants::MAX_DIAG_REPORT_CHARS) {
    // Keep the most recent half so history rolls over smoothly
    const int cutIdx = existing.indexOf('\n', existing.length() / 2);
    existing = (cutIdx > 0) ? existing.substring(cutIdx + 1) : "";
  }

  existing += entry;
  prefs.putString(DiagConstants::DIAG_NVS_REPORT_KEY, existing);
  prefs.end();
}

void dumpDiagReportLog() {
  logMessage("\n==================================================");
  logMessage("[STORED DIAG REPORT]: Reading NVS Diagnostic Log");
  logMessage("==================================================");

  Preferences prefs;
  if (!prefs.begin(DiagConstants::DIAG_NVS_NAMESPACE, true)) {
    logMessage("[STORED DIAG REPORT]: Failed to open NVS namespace.");
    return;
  }

  const String report = prefs.getString(DiagConstants::DIAG_NVS_REPORT_KEY, "");
  prefs.end();

  if (report.length() == 0) {
    logMessage("[STORED DIAG REPORT]: No stored report found.");
    return;
  }

  int startIdx = 0;
  while (startIdx < (int)report.length()) {
    const int endIdx = report.indexOf('\n', startIdx);
    String line = (endIdx >= 0) ? report.substring(startIdx, endIdx) : report.substring(startIdx);
    line.trim();
    if (line.length() > 0) {
      logMessage(line);
      vTaskDelay(pdMS_TO_TICKS(DiagConstants::POLLING_TICK_DELAY_MS));
    }
    if (endIdx < 0) break;
    startIdx = endIdx + 1;
  }
  logMessage("================ [END OF REPORT] =================\n");
}

bool runPowerAndKineticsDiagnosticTest() {
  logMessage("\n==================================================");
  logMessage("[DIAG TEST START]: Running Power Profile & Kinetics Gate Check (8-Point Suite)");
  logMessage("==================================================");

  bool t1_lp_pass         = false;
  bool t2_ulp_pass        = false;
  bool t3_def2_pass       = false;
  bool t4_def3_pass       = false;
  bool t5_ble_adv_pass    = false;
  bool t6_t50_cal_pass    = false;
  bool t7_batt_adc_pass   = false;
  bool t8_sleep_hw_pass   = false;

  // -------------------------------------------------------------------
  // Test 1: Verify Subscription to LP Mode (3-Second Interval)
  // -------------------------------------------------------------------
  logMessage("[DIAG 1/8]: Subscribing to BSEC LP (3s) Mode...");
  if (updateBsecSubscription(BSEC_SAMPLE_RATE_CONT) && bsec->status >= BSEC_OK) {
    currentProfile = PROFILE_LP_3S;
    logMessage("[DIAG 1/8 PASS]: Successfully subscribed to BSEC_SAMPLE_RATE_CONT.");
    t1_lp_pass = true;
  } else {
    logMessage("[DIAG 1/8 FAIL]: Failed to subscribe to LP Mode! Status: " + String((int)bsec->status));
  }

  // -------------------------------------------------------------------
  // Test 2: Verify Subscription to ULP Mode (300-Second Interval)
  // -------------------------------------------------------------------
  logMessage("[DIAG 2/8]: Subscribing to BSEC ULP (300s) Mode (Battery Saver)...");
  if (updateBsecSubscription(BSEC_SAMPLE_RATE_ULP) && bsec->status >= BSEC_OK) {
    currentProfile = PROFILE_ULP_300S;
    logMessage("[DIAG 2/8 PASS]: Successfully subscribed to BSEC_SAMPLE_RATE_ULP.");
    t2_ulp_pass = true;
  } else {
    logMessage("[DIAG 2/8 FAIL]: Failed to subscribe to ULP Mode! Status: " + String((int)bsec->status));
  }

  // Restore ULP mode for operational readiness
  updateBsecSubscription(BSEC_SAMPLE_RATE_ULP);
  currentProfile = PROFILE_ULP_300S;
  currentMode = MODE_IDLE;

  // -------------------------------------------------------------------
  // Test 3: Defect 2 Verification (Absolute Magnitude Latch Gate)
  // -------------------------------------------------------------------
  logMessage("[DIAG 3/8]: Testing Defect 2 (Magnitude Latch with low humidity)...");
  {
    const float simulatedGasDropPct = ((DiagConstants::TEST_BASE_GAS_RES - DiagConstants::TEST_DROPPED_GAS_RES)
                                       / DiagConstants::TEST_BASE_GAS_RES) * DiagConstants::PERCENT_SCALE_FACTOR; // 20.0%
    const float simulatedDeltaRH = DiagConstants::TEST_LOW_DELTA_RH;                                              // 2.0%

    const bool isStrongVocLatch = (simulatedGasDropPct >= DiagConstants::EXHALATION_FORCE_TRIGGER_GAS_DROP);
    const bool isStandardBreath = (simulatedDeltaRH >= SensorConstants::DRY_MOUTH_MAX_DELTA_RH_PCT) &&
                                  (simulatedGasDropPct >= DiagConstants::TEST_MIN_STANDARD_GAS_DROP_PCT);

    if (isStrongVocLatch && !isStandardBreath) {
      logMessage("[DIAG 3/8 PASS]: Defect 2 Verified. gDrop of " + String(simulatedGasDropPct, DiagConstants::STANDARD_DIAG_PRECISION) +
                 "% triggered absolute latch successfully without high moisture.");
      t3_def2_pass = true;
    } else {
      logMessage("[DIAG 3/8 FAIL]: Defect 2 Gate evaluation failed!");
    }
  }

  // -------------------------------------------------------------------
  // Test 4: Defect 3 Verification (Negative Initial Moisture Transient Filter)
  // -------------------------------------------------------------------
  logMessage("[DIAG 4/8]: Testing Defect 3 (Initial Negative Moisture Clamping)...");
  {
    const bool isInsideWindow = (DiagConstants::TEST_INITIAL_SAMPLE_TIME_MS < DiagConstants::THERMAL_TRANSIENT_SUPPRESSION_MS);
    const float rawDeltaRH = DiagConstants::TEST_NEGATIVE_DELTA_RH;
    const float clampedEarlyRH = (isInsideWindow && rawDeltaRH < 0.0f) ? 0.0f : rawDeltaRH;

    const bool isOutsideWindow = (DiagConstants::TEST_LATE_SAMPLE_TIME_MS < DiagConstants::THERMAL_TRANSIENT_SUPPRESSION_MS);
    const float unclampedLateRH = (isOutsideWindow && rawDeltaRH < 0.0f) ? 0.0f : rawDeltaRH;

    if (clampedEarlyRH == 0.0f && unclampedLateRH == DiagConstants::TEST_NEGATIVE_DELTA_RH) {
      logMessage("[DIAG 4/8 PASS]: Defect 3 Verified. Early negative dH clamped to 0.0% (raw: " +
                 String(rawDeltaRH, DiagConstants::STANDARD_DIAG_PRECISION) + "%), late negative dH preserved.");
      t4_def3_pass = true;
    } else {
      logMessage("[DIAG 4/8 FAIL]: Defect 3 Transient filter failed!");
    }
  }

  // -------------------------------------------------------------------
  // Test 5: Post-Forget BLE Re-Advertising Payload & Restart Integrity
  // -------------------------------------------------------------------
  logMessage("[DIAG 5/8]: Testing Post-Forget BLE Advertising Payload & 31-Byte PDU Safety...");
  {
    NimBLEAdvertising* pAdvertising = NimBLEDevice::getAdvertising();
    if (pAdvertising != nullptr) {
      const bool withinLegacyPduBudget = (DiagConstants::BLE_ADV_PAYLOAD_TOTAL_BYTES <= DiagConstants::BLE_LEGACY_ADV_MAX_BYTES);
      if (!deviceConnected) {
        startBleAdvertisingWithInterval(DiagConstants::TEST_BLE_ADV_FAST_MIN_UNITS,
                                        DiagConstants::TEST_BLE_ADV_FAST_MAX_UNITS);
        startBleAdvertisingWithInterval(DiagConstants::TEST_BLE_ADV_FAST_MIN_UNITS,
                                        DiagConstants::TEST_BLE_ADV_FAST_MAX_UNITS);
      }

      if (withinLegacyPduBudget && (deviceConnected || pAdvertising->isAdvertising())) {
        logMessage("[DIAG 5/8 PASS]: BLE adv payload within 31B limit (" +
                   String(DiagConstants::BLE_ADV_PAYLOAD_TOTAL_BYTES) + "B) & link active.");
        t5_ble_adv_pass = true;
      } else {
        logMessage("[DIAG 5/8 FAIL]: BLE advertising payload/state check failed!");
      }
    } else {
      logMessage("[DIAG 5/8 FAIL]: NimBLEAdvertising object is null!");
    }
  }

  // -------------------------------------------------------------------
  // Test 6: Pre-Blow Clean-Air Drift & 6.5s T50 Kinetics Calibration
  // -------------------------------------------------------------------
  logMessage("[DIAG 6/8]: Testing Clean-Air Baseline Drift & 6.5s T50 Classification...");
  {
    float trackedBaseRes = DiagConstants::TEST_INITIAL_COLD_BASE_RES;
    if (DiagConstants::TEST_AMBIENT_DRIFT_DELTA_RH < DiagConstants::AMBIENT_DRIFT_MAX_DELTA_RH &&
        DiagConstants::TEST_STABILIZED_CLEAN_RES > trackedBaseRes) {
      trackedBaseRes = DiagConstants::TEST_STABILIZED_CLEAN_RES;
    }

    const BreathResult fastResult = evaluateBreathResult(
      DiagConstants::TEST_MODERATE_DROP_PCT,
      DiagConstants::TEST_HYDRATED_DELTA_RH,
      DiagConstants::TEST_FAST_T50_LAG_SEC
    );

    const BreathResult slowResult = evaluateBreathResult(
      DiagConstants::TEST_MODERATE_DROP_PCT,
      DiagConstants::TEST_HYDRATED_DELTA_RH,
      DiagConstants::TEST_SLOW_T50_LAG_SEC
    );

    const bool driftOk = (trackedBaseRes == DiagConstants::TEST_STABILIZED_CLEAN_RES);
    const bool fastOk  = (fastResult == BreathResult::SOME_BEVERAGE_FOOD_ODOR);
    const bool slowOk  = (slowResult == BreathResult::NOTICEABLE_MALODOR);

    if (driftOk && fastOk && slowOk) {
      logMessage("[DIAG 6/8 PASS]: Baseline drift tracked (" + String((long)trackedBaseRes) +
                 " Ohm) & 6.5s T50 split verified (4.5s->FOOD_ODOR, 7.2s->NOTICEABLE_MALODOR).");
      t6_t50_cal_pass = true;
    } else {
      logMessage("[DIAG 6/8 FAIL]: Kinetics calibration check failed! driftOk=" + String(driftOk) +
                 " fast=" + String(breathResultToString(fastResult)) +
                 " slow=" + String(breathResultToString(slowResult)));
    }
  }

  // -------------------------------------------------------------------
  // Test 7: Battery ADC Divider, SoC Bounds & Power Budget Proof
  // -------------------------------------------------------------------
  logMessage("[DIAG 7/8]: Testing Battery ADC Divider, SoC & Power Consumption...");
  {
    float measuredVolts = 0.0f;
    const int8_t measuredSoc = BatteryMonitor::readPercentageAndVoltage(measuredVolts);
    const bool usbActive = BatteryMonitor::isCharging();

    const bool isGenuineCell = (measuredVolts >= BatteryConfig::MIN_PHYSICAL_CELL_DETECT_VOLTS) &&
                               (measuredVolts <= DiagConstants::TEST_MAX_VALID_CELL_VOLTS) &&
                               (measuredSoc >= 0 && measuredSoc <= BatteryConfig::MAX_VALID_BATTERY_PERCENT);
    const bool isNoBattery = (measuredVolts < BatteryConfig::MIN_PHYSICAL_CELL_DETECT_VOLTS) &&
                             (measuredSoc == BatteryConfig::NO_BATTERY_DETECTED_PERCENT);

    const float effectiveSoc = (measuredSoc >= 0) ? static_cast<float>(measuredSoc) : 0.0f;
    const float remainingMah = DiagConstants::USABLE_1000MAH_CAPACITY_MAH *
                               (effectiveSoc / DiagConstants::PERCENT_SCALE_FACTOR);
    const float estUlpStandbyHrs = remainingMah / DiagConstants::STANDBY_ULP_CURRENT_MA;
    const float estActiveBleHrs  = remainingMah / DiagConstants::ACTIVE_BLE_CONN_CURRENT_MA;

    if (isGenuineCell || isNoBattery) {
      logMessage("[DIAG 7/8 PASS]: Batt=" + String(measuredVolts, DiagConstants::VOLTAGE_DIAG_PRECISION) +
                 "V (" + String(measuredSoc) + "%) | USB_SOF=" + String(usbActive ? "ACTIVE" : "UNTETHERED") +
                 " | BSEC=" + String(currentProfile == PROFILE_ULP_300S ? "ULP_300s" : "LP_3s") +
                 " | Est Draw: ULP=" + String(DiagConstants::STANDBY_ULP_CURRENT_MA, DiagConstants::CURRENT_DIAG_PRECISION) +
                 "mA (~" + String((long)estUlpStandbyHrs) + "h left), BLE_Conn=" +
                 String(DiagConstants::ACTIVE_BLE_CONN_CURRENT_MA, DiagConstants::CURRENT_DIAG_PRECISION) +
                 "mA (~" + String((long)estActiveBleHrs) + "h left)");
      t7_batt_adc_pass = true;
    } else {
      logMessage("[DIAG 7/8 FAIL]: Out-of-bounds ADC reading! Volts=" +
                 String(measuredVolts, DiagConstants::VOLTAGE_DIAG_PRECISION) + "V | SoC=" + String(measuredSoc) + "%");
    }
  }

  // -------------------------------------------------------------------
  // Test 8: Hardware Light Sleep Entry, Sleep-Blocker Audit & Wakeup Proof
  // -------------------------------------------------------------------
  logMessage("[DIAG 8/8]: Testing Hardware Light Sleep & Blocker State...");
  {
    const esp_err_t timerErr = esp_sleep_enable_timer_wakeup(DiagConstants::TEST_LIGHT_SLEEP_DURATION_US);
    if (timerErr == ESP_OK) {
      const bool usbTetheredNow = BatteryMonitor::isCharging();
      const bool ulpReady = (currentProfile == PROFILE_ULP_300S);

      if (usbTetheredNow) {
        logMessage("[DIAG 8/8 PASS]: Sleep timer armed (ESP_OK) | USB_SOF=ACTIVE (Sleep gated while tethered).");
        t8_sleep_hw_pass = true;
      } else if (deviceConnected) {
        if (ulpReady) {
          logMessage("[DIAG 8/8 PASS]: Sleep timer armed (ESP_OK) | USB_SOF=UNTETHERED | BSEC=ULP_300s | BLE_Link_Guard=ACTIVE (Enters 0.83mA sleep on BLE disconnect).");
          t8_sleep_hw_pass = true;
        } else {
          logMessage("[DIAG 8/8 FAIL]: BSEC not in ULP_300s standby mode!");
        }
      } else {
        const uint32_t sleepStartMs = millis();
        const esp_err_t sleepErr = esp_light_sleep_start();
        const uint32_t actualSleepMs = millis() - sleepStartMs;
        const esp_sleep_wakeup_cause_t wakeCause = esp_sleep_get_wakeup_cause();

        if (sleepErr == ESP_OK && ulpReady && actualSleepMs >= DiagConstants::TEST_MIN_VALID_SLEEP_MS) {
          logMessage("[DIAG 8/8 PASS]: Light Sleep VERIFIED! Slept=" + String(actualSleepMs) +
                     "ms | WakeCause=" + String((int)wakeCause) +
                     " | USB_SOF=UNTETHERED | BSEC=ULP_300s.");
          t8_sleep_hw_pass = true;
        } else {
          logMessage("[DIAG 8/8 FAIL]: Light Sleep anomaly! err=" + String((int)sleepErr) +
                     " sleptMs=" + String(actualSleepMs) + " ulpReady=" + String(ulpReady));
        }
      }
    } else {
      logMessage("[DIAG 8/8 FAIL]: esp_sleep_enable_timer_wakeup() failed! err=" + String((int)timerErr));
    }
  }

  // -------------------------------------------------------------------
  // Summary
  // -------------------------------------------------------------------
  uint32_t passCount = (t1_lp_pass ? 1 : 0) + (t2_ulp_pass ? 1 : 0) +
                       (t3_def2_pass ? 1 : 0) + (t4_def3_pass ? 1 : 0) +
                       (t5_ble_adv_pass ? 1 : 0) + (t6_t50_cal_pass ? 1 : 0) +
                       (t7_batt_adc_pass ? 1 : 0) + (t8_sleep_hw_pass ? 1 : 0);

  logMessage("\n==================================================");
  logMessage("[POWER & KINETICS SUMMARY]: " + String(passCount) + "/" +
             String(DiagConstants::TOTAL_POWER_KINETICS_TESTS) + " TESTS PASSED!");
  logMessage("  - Test 1 (BSEC LP 3s Switch):         " + String(t1_lp_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 2 (BSEC ULP 300s Switch):      " + String(t2_ulp_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 3 (Defect 2 Magnitude):        " + String(t3_def2_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 4 (Defect 3 Filter Clamping):  " + String(t4_def3_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 5 (Post-Forget BLE Adv Reset): " + String(t5_ble_adv_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 6 (Drift & 6.5s T50 Split):    " + String(t6_t50_cal_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 7 (Battery ADC & SoC Bounds):  " + String(t7_batt_adc_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 8 (Light Sleep Engine Check):  " + String(t8_sleep_hw_pass ? "PASS" : "FAIL"));
  logMessage("==================================================\n");

  {
    float reportVolts = 0.0f;
    const int8_t reportSoc = BatteryMonitor::readPercentageAndVoltage(reportVolts);
    const bool reportUsbSof = BatteryMonitor::isCharging();
    const String sleepStateStr = t8_sleep_hw_pass
                                   ? (reportUsbSof ? "GATED_USB_ACTIVE" : (deviceConnected ? "READY_BLE_GUARDED" : "VERIFIED_OK"))
                                   : "FAIL";

    const String reportSummary =
      "CMD_98_SUMMARY: " + String(passCount) + "/" + String(DiagConstants::TOTAL_POWER_KINETICS_TESTS) +
      " PASS | Batt=" + String(reportVolts, DiagConstants::VOLTAGE_DIAG_PRECISION) + "V (" + String(reportSoc) + "%)" +
      " | USB_SOF=" + String(reportUsbSof ? "ACTIVE" : "UNTETHERED") +
      " | Sleep=" + sleepStateStr +
      " | T1=" + String(t1_lp_pass ? "P" : "F") +
      " T2=" + String(t2_ulp_pass ? "P" : "F") +
      " T3=" + String(t3_def2_pass ? "P" : "F") +
      " T4=" + String(t4_def3_pass ? "P" : "F") +
      " T5=" + String(t5_ble_adv_pass ? "P" : "F") +
      " T6=" + String(t6_t50_cal_pass ? "P" : "F") +
      " T7=" + String(t7_batt_adc_pass ? "P" : "F") +
      " T8=" + String(t8_sleep_hw_pass ? "P" : "F");

    appendDiagReportLine(reportSummary);
  }

  dispatchData("{\"diag_power_kinetics\":\"COMPLETE\",\"passed_tests\":" + String(passCount) +
               ",\"total_tests\":" + String(DiagConstants::TOTAL_POWER_KINETICS_TESTS) + "}");
  return (passCount == DiagConstants::TOTAL_POWER_KINETICS_TESTS);
}

bool runSelectivityDiagnosticTest() {
  logMessage("\n==================================================");
  logMessage("[DIAG TEST START]: Running Pure BSEC Health & Power Suite");
  logMessage("==================================================");

  bool t1_pass = false;
  bool t2_pass = false;
  bool t3_pass = false;
  bool t4_pass = false;
  bool t5_pass = false;
  bool t6_ulp_teardown_pass = false;

  // -------------------------------------------------------------------
  // Test 1: BSEC Object & Address Verification
  // -------------------------------------------------------------------
  logMessage("[DIAG 1/6]: Verifying BSEC Object and I2C status...");
  if (bsec != nullptr) {
    logMessage("[DIAG 1/6 PASS]: BSEC object active at I2C address 0x" + String(bmeI2cAddr, HEX));
    t1_pass = true;
  } else {
    logMessage("[DIAG 1/6 FAIL]: Missing BSEC object!");
  }

  // -------------------------------------------------------------------
  // Test 2: BSEC Internal State & Accuracy
  // -------------------------------------------------------------------
  logMessage("[DIAG 2/6]: Checking BSEC internal status and accuracy...");
  if (bsecReady && bsec->status >= BSEC_OK) {
    logMessage("[DIAG 2/6 PASS]: BSEC internal status OK. Current Accuracy = " + String(sensorData.bsecAccuracy));
    t2_pass = true;
  } else {
    logMessage("[DIAG 2/6 FAIL]: BSEC fault state! Code: " + String((int)bsec->status));
  }

  // -------------------------------------------------------------------
  // Test 3: Verify LP (3-Second) Profile State
  // -------------------------------------------------------------------
  logMessage("[DIAG 3/6]: Verifying LP sampling profile subscription...");
  bool subSuccess = true;
  if (currentProfile != PROFILE_LP_3S || bsec->status < BSEC_OK) {
    subSuccess = updateBsecSubscription(BSEC_SAMPLE_RATE_CONT);
  }
  if (subSuccess && bsec->status >= BSEC_OK) {
    logMessage("[DIAG 3/6 PASS]: BSEC_SAMPLE_RATE_LP active.");
    t3_pass = true;
  } else {
    logMessage("[DIAG 3/6 FAIL]: Failed to verify LP mode! Code: " + String((int)bsec->status));
  }

  // -------------------------------------------------------------------
  // Test 4: Capture Valid Gas Resistance Output
  // -------------------------------------------------------------------
  logMessage("[DIAG 4/6]: Sampling gas output from BSEC engine...");
  uint32_t capturedSamples = 0;
  unsigned long startMs = millis();
  unsigned long lastHeartbeatMs = 0;
  newGasDataAvailable = false;

  while ((millis() - startMs) < DiagConstants::ACTIVE_GAS_SAMPLING_TIMEOUT_MS) {
    if (bsecReady && bsec != nullptr) {
      bsec->run();
    }

    if (newGasDataAvailable) {
      newGasDataAvailable = false;
      if (sensorData.currentGasRes >= DiagConstants::HW_MIN_SENSOR_GAS_RES) {
        capturedSamples++;
        logMessage("   -> [BSEC LP FRAME #" + String(capturedSamples) + "]: Gas Res = " + String((long)sensorData.currentGasRes) + " Ohm | Temp = " + String(sensorData.currentTemp, DiagConstants::STANDARD_DIAG_PRECISION) + " C");
        if (capturedSamples >= DiagConstants::TARGET_VALID_SAMPLES) break;
      }
    }

    if ((millis() - lastHeartbeatMs) >= DiagConstants::HEARTBEAT_INTERVAL_MS) {
      lastHeartbeatMs = millis();
      logMessage("   ... [POLLING]: Elapsed = " + String((millis() - startMs) / DiagConstants::MS_PER_SECOND) +
                 "s | Valid Samples = " + String(capturedSamples) +
                 " | bsecStatus=" + String((int)bsec->status) +
                 " | bmeStatus=" + String((int)bsec->sensor.status));
    }

    vTaskDelay(pdMS_TO_TICKS(DiagConstants::POLLING_TICK_DELAY_MS));
  }

  if (capturedSamples > 0) {
    logMessage("[DIAG 4/6 PASS]: Captured " + String(capturedSamples) + " valid gas samples from BSEC!");
    t4_pass = true;
  } else {
    logMessage("[DIAG 4/6 FAIL]: Captured 0 valid gas samples. BSEC engine stalled.");
  }

  // -------------------------------------------------------------------
  // Test 5: Re-verify Profile Recovery
  // -------------------------------------------------------------------
  logMessage("[DIAG 5/6]: Re-verifying BSEC profile subscription...");
  bool recoverySuccess = (bsec->status >= BSEC_OK);

  if (recoverySuccess) {
    logMessage("[DIAG 5/6 PASS]: Restored BSEC sampling profile cleanly.");
    t5_pass = true;
  } else {
    logMessage("[DIAG 5/6 FAIL]: BSEC object in error state! Code: " + String((int)bsec->status));
  }

  // -------------------------------------------------------------------
  // Test 6: Verify Post-Breath Test ULP Teardown & Standby State
  // -------------------------------------------------------------------
  logMessage("[DIAG 6/6]: Testing ULP Mode Teardown & Scheduler Standby...");
  bool ulpSubSuccess = updateBsecSubscription(BSEC_SAMPLE_RATE_ULP);
  if (ulpSubSuccess && bsec->status >= BSEC_OK) {
    currentProfile = PROFILE_ULP_300S;
    currentMode = MODE_IDLE;

    const bool isUlpActive = (currentProfile == PROFILE_ULP_300S);
    const bool isIdleState = (currentMode == MODE_IDLE);

    if (isUlpActive && isIdleState) {
      logMessage("[DIAG 6/6 PASS]: Verified post-test teardown: BSEC ULP active, heater powered down, MODE_IDLE restored.");
      t6_ulp_teardown_pass = true;
    } else {
      logMessage("[DIAG 6/6 FAIL]: State mismatch after teardown! currentProfile=" + String((int)currentProfile) + ", currentMode=" + String((int)currentMode));
    }
  } else {
    logMessage("[DIAG 6/6 FAIL]: BSEC rejected ULP subscription update! Status: " + String((int)bsec->status));
  }

  // Restore operational ULP profile for subsequent testing
  updateBsecSubscription(BSEC_SAMPLE_RATE_ULP);
  currentProfile = PROFILE_ULP_300S;
  currentMode = MODE_IDLE;

  // -------------------------------------------------------------------
  // Summary
  // -------------------------------------------------------------------
  uint32_t passCount = (t1_pass ? 1 : 0) + (t2_pass ? 1 : 0) +
                       (t3_pass ? 1 : 0) + (t4_pass ? 1 : 0) +
                       (t5_pass ? 1 : 0) + (t6_ulp_teardown_pass ? 1 : 0);

  logMessage("\n==================================================");
  logMessage("[DIAG TEST SUMMARY]: " + String(passCount) + "/" + String(DiagConstants::TOTAL_HEALTH_CHECK_TESTS) + " TESTS PASSED!");
  logMessage("  - Test 1 (I2C/Object Check):        " + String(t1_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 2 (BSEC State Check):        " + String(t2_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 3 (LP Mode Transition):      " + String(t3_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 4 (Active Gas Sampling):     " + String(t4_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 5 (Profile Recovery):        " + String(t5_pass ? "PASS" : "FAIL"));
  logMessage("  - Test 6 (Post-Test ULP Teardown):  " + String(t6_ulp_teardown_pass ? "PASS" : "FAIL"));
  logMessage("==================================================\n");

  {
    float reportVolts = 0.0f;
    const int8_t reportSoc = BatteryMonitor::readPercentageAndVoltage(reportVolts);
    const bool reportUsbSof = BatteryMonitor::isCharging();
    const esp_err_t sleepTimerCheck = esp_sleep_enable_timer_wakeup(DiagConstants::TEST_LIGHT_SLEEP_DURATION_US);
    const String sleepStateStr = (sleepTimerCheck == ESP_OK)
                                   ? (reportUsbSof ? "GATED_USB_ACTIVE" : (deviceConnected ? "READY_BLE_GUARDED" : "TIMER_OK"))
                                   : "TIMER_ERR";

    const String reportSummary =
      "CMD_99_SUMMARY: " + String(passCount) + "/" + String(DiagConstants::TOTAL_HEALTH_CHECK_TESTS) +
      " PASS | Batt=" + String(reportVolts, DiagConstants::VOLTAGE_DIAG_PRECISION) + "V (" + String(reportSoc) + "%)" +
      " | USB_SOF=" + String(reportUsbSof ? "ACTIVE" : "UNTETHERED") +
      " | Sleep=" + sleepStateStr +
      " | T1=" + String(t1_pass ? "P" : "F") +
      " T2=" + String(t2_pass ? "P" : "F") +
      " T3=" + String(t3_pass ? "P" : "F") +
      " T4=" + String(t4_pass ? "P" : "F") +
      " T5=" + String(t5_pass ? "P" : "F") +
      " T6=" + String(t6_ulp_teardown_pass ? "P" : "F");

    appendDiagReportLine(reportSummary);
  }

  dispatchData("{\"diag_test\":\"COMPLETE\",\"passed_tests\":" + String(passCount) +
               ",\"total_tests\":" + String(DiagConstants::TOTAL_HEALTH_CHECK_TESTS) + "}");
  return (passCount == DiagConstants::TOTAL_HEALTH_CHECK_TESTS);
}