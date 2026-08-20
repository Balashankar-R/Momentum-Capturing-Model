//+------------------------------------------------------------------+
//|                                                   RML_Logger.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_DataTypes.mqh"

class CLogger {
private:
    string GetStateString(ENUM_RML_STATE state) {
        switch(state) {
            case STATE_IDLE: return "STATE_IDLE";
            case STATE_WAITING: return "STATE_WAITING";
            case STATE_TREND_BUY: return "STATE_TREND_BUY";
            case STATE_TREND_SELL: return "STATE_TREND_SELL";
            case STATE_RECOVERY_S1_FILLED: return "STATE_RECOVERY_S1_FILLED";
            case STATE_RECOVERY_B1_FILLED: return "STATE_RECOVERY_B1_FILLED";
            case STATE_RECOVERY_ACTIVE: return "STATE_RECOVERY_ACTIVE";
            case STATE_CLOSING: return "STATE_CLOSING";
            default: return "UNKNOWN";
        }
    }

public:
    void LogInfo(string message) {
        PrintFormat("[INFO] Cycle: %llu | State: %s | %s", CurrentCycle.cycle_id, GetStateString(CurrentCycle.current_state), message);
    }
    
    void LogError(string message) {
        PrintFormat("[ERROR] Cycle: %llu | State: %s | %s", CurrentCycle.cycle_id, GetStateString(CurrentCycle.current_state), message);
    }
};

CLogger Logger;
