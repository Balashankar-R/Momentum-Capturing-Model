//+------------------------------------------------------------------+
//|                                                RML_DataTypes.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

// State definitions
enum ENUM_RML_STATE {
    STATE_IDLE = 0,               // Doing nothing, ready to start
    STATE_WAITING = 1,            // Ladder is placed, waiting for B1 or S1 to trigger
    STATE_TREND_BUY = 2,          // B1 and B2 triggered, trending upwards
    STATE_TREND_SELL = 3,         // S1 and S2 triggered, trending downwards
    STATE_RECOVERY_S1_FILLED = 4, // S1 filled, waiting to see if it drops to S2 or returns to L0
    STATE_RECOVERY_B1_FILLED = 5, // B1 filled, waiting to see if it rises to B2 or returns to L0
    STATE_RECOVERY_ACTIVE = 6,    // Market chopped, deep recursive recovery logic is handling balancing
    STATE_CLOSING = 7             // Closing all positions and orders
};

// Main state tracking struct for the current cycle
struct SCycleState {
    ulong             cycle_id;
    ENUM_RML_STATE    current_state;
    
    double            level_0;            // The anchor price of the cycle
    double            d_distance;         // The dynamic step distance (D)
    
    int               oscillation_count;  // How many times price chopped
    int               trend_direction;    // 1 for Buy trend, -1 for Sell trend, 0 if not trending
    int               recovery_direction; // -1 if recovering failed Sell, 1 if recovering failed Buy
    
    int               buy_count;          // Number of active Buy positions (by lotsize)
    int               sell_count;         // Number of active Sell positions (by lotsize)
    int               expected_buy_count; // For race-condition gating
    int               expected_sell_count; // For race-condition gating
    
    double            basket_breakeven;   // Target breakeven price for recovery or trailing SL
    double            basket_profit;      // Current PnL
    double            trailing_price;     // The trailing stop loss level
    double            recovery_trailing_peak; // Peak price reached after breakeven
    
    // Limits
    double            buy_levels[10];     // B1..B10
    double            sell_levels[10];    // S1..S10
    
    void Reset() {
        cycle_id = 0;
        current_state = STATE_IDLE;
        level_0 = 0;
        d_distance = 0;
        oscillation_count = 0;
        trend_direction = 0;
        recovery_direction = 0;
        buy_count = 0;
        sell_count = 0;
        expected_buy_count = 0;
        expected_sell_count = 0;
        basket_breakeven = 0;
        basket_profit = 0;
        trailing_price = 0;
        recovery_trailing_peak = 0;
        ArrayInitialize(buy_levels, 0);
        ArrayInitialize(sell_levels, 0);
    }
};

SCycleState CurrentCycle;
