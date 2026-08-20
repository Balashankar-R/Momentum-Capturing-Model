//+------------------------------------------------------------------+
//|                                             RML_LadderEngine.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_DataTypes.mqh"
#include "RML_ExecutionEngine.mqh"

class CLadderEngine {
public:
    void CreateLadder(double current_price, double d) {
        CurrentCycle.level_0 = current_price;
        CurrentCycle.d_distance = d;
        
        for(int i = 0; i < 10; i++) {
            CurrentCycle.buy_levels[i] = CurrentCycle.level_0 + (i + 1) * d;
            CurrentCycle.sell_levels[i] = CurrentCycle.level_0 - (i + 1) * d;
        }
    }
    
    void PlaceInitialOrders() {
        // We place B1 to B5 and S1 to S5
        for(int i = 0; i < 5; i++) {
            ExecutionEngine.PlaceStopOrder(ORDER_TYPE_BUY_STOP, GlobalSettings.lot_size, CurrentCycle.buy_levels[i]);
            ExecutionEngine.PlaceStopOrder(ORDER_TYPE_SELL_STOP, GlobalSettings.lot_size, CurrentCycle.sell_levels[i]);
        }
    }
};

CLadderEngine LadderEngine;
