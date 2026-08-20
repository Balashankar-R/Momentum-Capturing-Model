//+------------------------------------------------------------------+
//|                                              RML_TrendEngine.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_DataTypes.mqh"
#include "RML_ExecutionEngine.mqh"
#include "RML_Logger.mqh"

class CTrendEngine {
public:
    void ProcessTrend() {
        if(CurrentCycle.current_state == STATE_WAITING) {
            // This is handled in main loop (B1 and B2 filling)
        }
        
        if(CurrentCycle.current_state == STATE_TREND_BUY) {
            double be = CurrentCycle.basket_breakeven;
            double current_bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double trailing_gap = CurrentCycle.d_distance * 0.5;
            
            if(be > 0) {
                double target_sl = current_bid - trailing_gap;
                if(target_sl > CurrentCycle.trailing_price && target_sl >= be) {
                    CurrentCycle.trailing_price = target_sl;
                }
                
                // If trailing SL hit
                if(CurrentCycle.trailing_price > 0 && current_bid <= CurrentCycle.trailing_price) {
                    Logger.LogInfo("Trend Virtual Trailing Stop hit. Closing cycle in profit.");
                    CurrentCycle.current_state = STATE_CLOSING;
                }
            }
        }
        else if(CurrentCycle.current_state == STATE_TREND_SELL) {
            double be = CurrentCycle.basket_breakeven;
            double current_ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            double trailing_gap = CurrentCycle.d_distance * 0.5;
            
            if(be > 0) {
                double target_sl = current_ask + trailing_gap;
                if((CurrentCycle.trailing_price == 0 || target_sl < CurrentCycle.trailing_price) && target_sl <= be) {
                    CurrentCycle.trailing_price = target_sl;
                }
                
                // If trailing SL hit
                if(CurrentCycle.trailing_price > 0 && current_ask >= CurrentCycle.trailing_price) {
                    Logger.LogInfo("Trend Virtual Trailing Stop hit. Closing cycle in profit.");
                    CurrentCycle.current_state = STATE_CLOSING;
                }
            }
        }
    }
};

CTrendEngine TrendEngine;
