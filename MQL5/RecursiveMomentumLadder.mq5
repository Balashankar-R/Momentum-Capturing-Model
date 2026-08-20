//+------------------------------------------------------------------+
//|                                    RecursiveMomentumLadder.mq5 |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property version   "2.00"

#include "Include\RML_Settings.mqh"
#include "Include\RML_DataTypes.mqh"
#include "Include\RML_Logger.mqh"
#include "Include\RML_ExecutionEngine.mqh"
#include "Include\RML_LadderEngine.mqh"
#include "Include\RML_TrendEngine.mqh"
#include "Include\RML_RecoveryEngine.mqh"
#include "Include\RML_RiskEngine.mqh"

int OnInit() {
    InitializeSettings();
    CurrentCycle.Reset();
    Logger.LogInfo("Recursive Momentum Ladder EA Initialized");
    return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason) {
    ExecutionEngine.CloseAllPositions();
    ExecutionEngine.CancelAllOrders();
    Logger.LogInfo("EA Deinitialized");
}

bool IsTradingAllowed() {
    double current_spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
    if(current_spread > GlobalSettings.max_spread) {
        return false;
    }

    if(!GlobalSettings.enable_time_filter) return true;
    
    MqlDateTime time;
    TimeToStruct(TimeCurrent(), time);
    
    int current_hour = time.hour;
    int start = GlobalSettings.start_hour;
    int end = GlobalSettings.end_hour;
    
    if(start < end) {
        return (current_hour >= start && current_hour < end);
    } else {
        return (current_hour >= start || current_hour < end);
    }
}

void UpdateBasketState() {
    CurrentCycle.buy_count = 0;
    CurrentCycle.sell_count = 0;
    
    double total_buy_vol = 0;
    double total_sell_vol = 0;
    double weighted_buy_price = 0;
    double weighted_sell_price = 0;
    double total_profit = 0;
    
    for(int i = PositionsTotal() - 1; i >= 0; i--) {
        ulong ticket = PositionGetTicket(i);
        if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == GlobalSettings.magic_number) {
            double vol = PositionGetDouble(POSITION_VOLUME);
            double price = PositionGetDouble(POSITION_PRICE_OPEN);
            
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) {
                CurrentCycle.buy_count += (int)(vol / GlobalSettings.lot_size);
                total_buy_vol += vol;
                weighted_buy_price += (price * vol);
            } else if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL) {
                CurrentCycle.sell_count += (int)(vol / GlobalSettings.lot_size);
                total_sell_vol += vol;
                weighted_sell_price += (price * vol);
            }
            
            total_profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }
    }
    
    double total_vol = total_buy_vol + total_sell_vol;
    if(total_vol > 0) {
        if(CurrentCycle.current_state == STATE_RECOVERY_ACTIVE || CurrentCycle.current_state == STATE_RECOVERY_S1_FILLED || CurrentCycle.current_state == STATE_RECOVERY_B1_FILLED) {
            // Mixed basket breakeven formula: Price = (BuyVol * BuyAvg - SellVol * SellAvg) / (BuyVol - SellVol)
            if(total_buy_vol != total_sell_vol) {
                CurrentCycle.basket_breakeven = (weighted_buy_price - weighted_sell_price) / (total_buy_vol - total_sell_vol);
                
                // Add spread buffer for safety
                double spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
                if(total_buy_vol > total_sell_vol) {
                    CurrentCycle.basket_breakeven += spread;
                } else {
                    CurrentCycle.basket_breakeven -= spread;
                }
            } else {
                CurrentCycle.basket_breakeven = 0;
            }
        } else {
            // Trend engine (pure buy or pure sell)
            double weighted_price = weighted_buy_price + weighted_sell_price;
            CurrentCycle.basket_breakeven = weighted_price / total_vol;
            if(CurrentCycle.trend_direction == 1) {
                CurrentCycle.basket_breakeven += 20 * _Point;
            } else if(CurrentCycle.trend_direction == -1) {
                CurrentCycle.basket_breakeven -= 20 * _Point;
            }
        }
    } else {
        CurrentCycle.basket_breakeven = 0;
    }
    
    CurrentCycle.basket_profit = total_profit;
}

void OnTick() {
    double current_bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    RiskEngine.UpdateTick(current_bid);
    
    // Crucial: Update basket profit on every tick so recovery engine knows when to close
    if(CurrentCycle.current_state != STATE_IDLE) {
        UpdateBasketState();
        
        // Safety check: if MT5 hit SL/TP and wiped all positions and orders, reset cycle
        if(PositionsTotal() == 0 && OrdersTotal() == 0 && CurrentCycle.current_state != STATE_CLOSING) {
            Logger.LogInfo("All positions and orders closed (likely by MT5 SL). Resetting cycle.");
            CurrentCycle.current_state = STATE_CLOSING;
        }
    }
    
    // Scalping Mode: Close instantly at target profit, bypassing Virtual Trailing Stop
    if(GlobalSettings.scalping_mode && CurrentCycle.basket_breakeven > 0 && CurrentCycle.current_state != STATE_CLOSING) {
        int net_direction = 0;
        if(CurrentCycle.buy_count > CurrentCycle.sell_count) net_direction = 1;
        else if(CurrentCycle.sell_count > CurrentCycle.buy_count) net_direction = -1;
        
        if(net_direction == 1 && current_bid >= CurrentCycle.basket_breakeven + GlobalSettings.scalp_target_points) {
            Logger.LogInfo("Scalping Target Hit! Closing cycle in profit.");
            CurrentCycle.current_state = STATE_CLOSING;
        }
        else if(net_direction == -1) {
            double current_ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            if(current_ask <= CurrentCycle.basket_breakeven - GlobalSettings.scalp_target_points) {
                Logger.LogInfo("Scalping Target Hit! Closing cycle in profit.");
                CurrentCycle.current_state = STATE_CLOSING;
            }
        }
    }
    
    // Cycle Management
    if(CurrentCycle.current_state == STATE_IDLE) {
        if(PositionsTotal() == 0 && OrdersTotal() == 0) {
            if(!IsTradingAllowed()) {
                // Do not start new cycles outside allowed trading hours
                return;
            }
            
            CurrentCycle.cycle_id = GetTickCount64();
            double d = RiskEngine.CalculateD();
            LadderEngine.CreateLadder(current_bid, d);
            LadderEngine.PlaceInitialOrders();
            
            CurrentCycle.current_state = STATE_WAITING;
            Logger.LogInfo("Started new cycle with D: " + IntegerToString((int)(d/_Point)));
        }
    }
    
    // Process Active States
    if(CurrentCycle.current_state == STATE_WAITING) {
        if(CurrentCycle.buy_count >= 1 && (CurrentCycle.sell_count == 0 || current_bid >= CurrentCycle.level_0)) {
            CurrentCycle.current_state = STATE_RECOVERY_B1_FILLED;
            CurrentCycle.recovery_direction = 1;
            ExecutionEngine.PlaceStopOrder(ORDER_TYPE_SELL_STOP, 2 * GlobalSettings.lot_size, CurrentCycle.level_0);
            Logger.LogInfo("B1 hit. Placed 2 Sells at Level 0.");
        }
        else if(CurrentCycle.sell_count >= 1) {
            CurrentCycle.current_state = STATE_RECOVERY_S1_FILLED;
            CurrentCycle.recovery_direction = -1;
            ExecutionEngine.PlaceStopOrder(ORDER_TYPE_BUY_STOP, 2 * GlobalSettings.lot_size, CurrentCycle.level_0);
            Logger.LogInfo("S1 hit. Placed 2 Buys at Level 0.");
        }
    }
    else if(CurrentCycle.current_state == STATE_RECOVERY_S1_FILLED) {
        if(CurrentCycle.sell_count >= 2) { // Hit S2
            ExecutionEngine.CancelOrdersAboveLevel(CurrentCycle.level_0 + 0.0001); // Cancel B1..B5, but KEEP L0 Buy Stops!
            CurrentCycle.current_state = STATE_TREND_SELL;
            CurrentCycle.trend_direction = -1;
            Logger.LogInfo("S2 hit. Cancelled B1..B5. Kept L0. Entering Sell Trend.");
        }
        else if(CurrentCycle.buy_count >= 2) { // Hit L0
            ExecutionEngine.CancelOrdersAboveLevel(CurrentCycle.level_0 + 0.0001); // Cancel B1..B5
            ExecutionEngine.CancelOrdersBelowLevel(CurrentCycle.sell_levels[0] - 0.0001); // Cancel S2..S5
            CurrentCycle.expected_buy_count = 2;
            CurrentCycle.expected_sell_count = 1;
            CurrentCycle.oscillation_count = 1;
            CurrentCycle.current_state = STATE_RECOVERY_ACTIVE;
            Logger.LogInfo("L0 hit. Cancelled remaining ladder. Entering Deep Recovery.");
        }
    }
    else if(CurrentCycle.current_state == STATE_RECOVERY_B1_FILLED) {
        if(CurrentCycle.buy_count >= 2) { // Hit B2
            ExecutionEngine.CancelOrdersBelowLevel(CurrentCycle.level_0 - 0.0001); // Cancel S1..S5, but KEEP L0 Sell Stops!
            CurrentCycle.current_state = STATE_TREND_BUY;
            CurrentCycle.trend_direction = 1;
            Logger.LogInfo("B2 hit. Cancelled S1..S5. Kept L0. Entering Buy Trend.");
        }
        else if(CurrentCycle.sell_count >= 2) { // Hit L0
            ExecutionEngine.CancelOrdersBelowLevel(CurrentCycle.level_0 - 0.0001); // Cancel S1..S5
            ExecutionEngine.CancelOrdersAboveLevel(CurrentCycle.buy_levels[0] + 0.0001); // Cancel B2..B5
            CurrentCycle.expected_buy_count = 1;
            CurrentCycle.expected_sell_count = 2;
            CurrentCycle.oscillation_count = 1;
            CurrentCycle.current_state = STATE_RECOVERY_ACTIVE;
            Logger.LogInfo("L0 hit. Cancelled remaining ladder. Entering Deep Recovery.");
        }
    }
    
    // Delegate to active engines
    if(CurrentCycle.current_state == STATE_TREND_BUY) {
        if(CurrentCycle.sell_count >= 2) { // Reversal: L0 hit from Buy Trend!
            ExecutionEngine.CancelOrdersBelowLevel(CurrentCycle.level_0 - 0.0001);
            ExecutionEngine.CancelOrdersAboveLevel(CurrentCycle.buy_levels[1] + 0.0001);
            CurrentCycle.expected_buy_count = 2; // B1, B2
            CurrentCycle.expected_sell_count = 2; // L0 x2
            CurrentCycle.oscillation_count = 1;
            CurrentCycle.current_state = STATE_RECOVERY_ACTIVE;
            Logger.LogInfo("Trend Reversal: L0 hit from Buy Trend. Entering Deep Recovery.");
        } else {
            TrendEngine.ProcessTrend();
        }
    }
    else if(CurrentCycle.current_state == STATE_TREND_SELL) {
        if(CurrentCycle.buy_count >= 2) { // Reversal: L0 hit from Sell Trend!
            ExecutionEngine.CancelOrdersAboveLevel(CurrentCycle.level_0 + 0.0001);
            ExecutionEngine.CancelOrdersBelowLevel(CurrentCycle.sell_levels[1] - 0.0001);
            CurrentCycle.expected_buy_count = 2; // L0 x2
            CurrentCycle.expected_sell_count = 2; // S1, S2
            CurrentCycle.oscillation_count = 1;
            CurrentCycle.current_state = STATE_RECOVERY_ACTIVE;
            Logger.LogInfo("Trend Reversal: L0 hit from Sell Trend. Entering Deep Recovery.");
        } else {
            TrendEngine.ProcessTrend();
        }
    }
    else if(CurrentCycle.current_state == STATE_RECOVERY_ACTIVE) {
        RecoveryEngine.ProcessRecovery();
    }
    
    // Handle cycle termination
    if(CurrentCycle.current_state == STATE_CLOSING) {
        ExecutionEngine.CloseAllPositions();
        ExecutionEngine.CancelAllOrders();
        Logger.LogInfo("Cycle Closed. Resetting.");
        CurrentCycle.Reset();
    }
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result) {
    if(trans.type == TRADE_TRANSACTION_DEAL_ADD || trans.type == TRADE_TRANSACTION_HISTORY_ADD || trans.type == TRADE_TRANSACTION_ORDER_DELETE) {
        UpdateBasketState();
    }
}
