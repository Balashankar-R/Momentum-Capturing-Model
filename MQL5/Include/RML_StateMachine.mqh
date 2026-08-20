//+------------------------------------------------------------------+
//|                                             RML_StateMachine.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

enum ENUM_RML_STATE {
    STATE_IDLE = 0,               // No active cycle, waiting to calculate D
    STATE_WAITING = 1,            // D calculated, ladder placed, waiting for B1/S1
    STATE_TREND_BUY = 2,          // Breakout up, trending
    STATE_TREND_SELL = 3,         // Breakout down, trending
    STATE_RECOVERY_WAIT_LEVEL0 = 4, // Waiting for price to return to Level 0
    STATE_RECOVERY_WAIT_B1 = 5,   // Waiting for price to hit B1 for recovery
    STATE_RECOVERY_WAIT_S1 = 6,   // Waiting for price to hit S1 for recovery
    STATE_CLOSING = 7             // Cycle over, cleaning up
};

struct SCycleState {
    ulong             cycle_id;
    ENUM_RML_STATE    current_state;
    double            level_0;
    double            distance_d;
    int               trend_direction; // 1 for Buy, -1 for Sell, 0 for None
    int               recovery_direction; // 1 for recovering Buys, -1 for recovering Sells
    int               oscillation_count;
    int               buy_count;
    int               sell_count;
    int               expected_buy_count;
    int               expected_sell_count;
    double            basket_breakeven;
    double            basket_profit;
    double            trailing_price;
    datetime          start_time;
    
    void Reset() {
        cycle_id = GetTickCount64();
        current_state = STATE_IDLE;
        level_0 = 0;
        distance_d = 0;
        trend_direction = 0;
        recovery_direction = 0;
        oscillation_count = 0;
        buy_count = 0;
        sell_count = 0;
        expected_buy_count = 0;
        expected_sell_count = 0;
        basket_breakeven = 0;
        basket_profit = 0;
        trailing_price = 0;
        start_time = 0;
    }
};

SCycleState CurrentCycle;
