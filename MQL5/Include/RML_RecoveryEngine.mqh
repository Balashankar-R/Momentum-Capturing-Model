//+------------------------------------------------------------------+
//|                                           RML_RecoveryEngine.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_DataTypes.mqh"
#include "RML_ExecutionEngine.mqh"
#include "RML_Logger.mqh"

class CRecoveryEngine {
public:
    int CalculateNewBuys(int sell_count, int buy_count) {
        return (sell_count * 2) - buy_count;
    }
    
    int CalculateNewSells(int buy_count, int sell_count) {
        return (buy_count * 2) - sell_count;
    }

    void ProcessRecovery() {
        // 1. Breakeven target and trailing stop
        if(CurrentCycle.buy_count > 0 && CurrentCycle.sell_count > 0) {
            double current_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            int net_direction = (CurrentCycle.buy_count > CurrentCycle.sell_count) ? 1 : -1;
            
            // If the basket has crossed the mathematical breakeven point (or is already trailing)
            if( (net_direction == 1 && current_price >= CurrentCycle.basket_breakeven) ||
                (net_direction == -1 && current_price <= CurrentCycle.basket_breakeven) || 
                CurrentCycle.recovery_trailing_peak != 0 ) {
                
                // Initialize the trailing peak if not set
                if(CurrentCycle.recovery_trailing_peak == 0) {
                    CurrentCycle.recovery_trailing_peak = current_price;
                    Logger.LogInfo("Recovery Basket crossed Breakeven. Starting Virtual Trailing Stop.");
                }
                
                // Update trailing peak
                if(net_direction == 1 && current_price > CurrentCycle.recovery_trailing_peak) {
                    CurrentCycle.recovery_trailing_peak = current_price;
                } else if(net_direction == -1 && current_price < CurrentCycle.recovery_trailing_peak) {
                    CurrentCycle.recovery_trailing_peak = current_price;
                }
                
                // Check if trailing stop hit (Hard floor at breakeven to ensure no loss and fast cycle ends)
                double trailing_distance = CurrentCycle.d_distance * 0.5; // Fixed trailing distance
                if(net_direction == 1 && current_price <= MathMax(CurrentCycle.recovery_trailing_peak - trailing_distance, CurrentCycle.basket_breakeven)) {
                    Logger.LogInfo("Recovery Virtual Trailing Stop hit (Floor: Breakeven). Closing cycle.");
                    CurrentCycle.current_state = STATE_CLOSING;
                    return;
                } else if(net_direction == -1 && current_price >= MathMin(CurrentCycle.recovery_trailing_peak + trailing_distance, CurrentCycle.basket_breakeven)) {
                    Logger.LogInfo("Recovery Virtual Trailing Stop hit (Floor: Breakeven). Closing cycle.");
                    CurrentCycle.current_state = STATE_CLOSING;
                    return;
                }
            }
        }
        
        // 2. Active Recursive Balancing
        if(CurrentCycle.current_state == STATE_RECOVERY_ACTIVE) {
            // Race condition protection: wait for MT5 to confirm positions
            if(CurrentCycle.buy_count < CurrentCycle.expected_buy_count || CurrentCycle.sell_count < CurrentCycle.expected_sell_count) {
                return; // Wait
            }
            
            // Spread ping-pong protection: Do not place new recovery orders if spread is artificially huge
            double spread_points = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;
            if(spread_points > (CurrentCycle.d_distance / _Point) * 0.5) {
                // If spread is larger than half the channel, pause to avoid instant simultaneous triggering
                return;
            }
            
            int pending_buys = 0;
            int pending_sells = 0;
            for(int i = OrdersTotal() - 1; i >= 0; i--) {
                ulong ticket = OrderGetTicket(i);
                if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number) {
                    if(OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_BUY_STOP) pending_buys++;
                    if(OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_SELL_STOP) pending_sells++;
                }
            }
            
            // If all expected positions are open and NO pending orders exist, price hit a boundary!
            if(pending_buys == 0 && pending_sells == 0 && CurrentCycle.buy_count > 0 && CurrentCycle.sell_count > 0) {
                CurrentCycle.oscillation_count++;
                
                if(CurrentCycle.recovery_direction == -1) { // S1 filled first. Bounds: S1 and Level0
                    if(CurrentCycle.sell_count > CurrentCycle.buy_count) {
                        // Sells just filled at S1. Place Buys at Level 0
                        int new_buys = CalculateNewBuys(CurrentCycle.sell_count, CurrentCycle.buy_count);
                        CurrentCycle.expected_buy_count += new_buys;
                        ExecutionEngine.PlaceStopOrder(ORDER_TYPE_BUY_STOP, new_buys * GlobalSettings.lot_size, CurrentCycle.level_0);
                        Logger.LogInfo("Recovery [O-" + IntegerToString(CurrentCycle.oscillation_count) + "]: Placed " + IntegerToString(new_buys) + " Buys at Level 0.");
                    } else {
                        // Buys just filled at Level 0. Place Sells at S1
                        int new_sells = CalculateNewSells(CurrentCycle.buy_count, CurrentCycle.sell_count);
                        CurrentCycle.expected_sell_count += new_sells;
                        ExecutionEngine.PlaceStopOrder(ORDER_TYPE_SELL_STOP, new_sells * GlobalSettings.lot_size, CurrentCycle.sell_levels[0]);
                        Logger.LogInfo("Recovery [O-" + IntegerToString(CurrentCycle.oscillation_count) + "]: Placed " + IntegerToString(new_sells) + " Sells at S1.");
                    }
                }
                else if(CurrentCycle.recovery_direction == 1) { // B1 filled first. Bounds: Level0 and B1
                    if(CurrentCycle.buy_count > CurrentCycle.sell_count) {
                        // Buys just filled at B1. Place Sells at Level 0
                        int new_sells = CalculateNewSells(CurrentCycle.buy_count, CurrentCycle.sell_count);
                        CurrentCycle.expected_sell_count += new_sells;
                        ExecutionEngine.PlaceStopOrder(ORDER_TYPE_SELL_STOP, new_sells * GlobalSettings.lot_size, CurrentCycle.level_0);
                        Logger.LogInfo("Recovery [O-" + IntegerToString(CurrentCycle.oscillation_count) + "]: Placed " + IntegerToString(new_sells) + " Sells at Level 0.");
                    } else {
                        // Sells just filled at Level 0. Place Buys at B1
                        int new_buys = CalculateNewBuys(CurrentCycle.sell_count, CurrentCycle.buy_count);
                        CurrentCycle.expected_buy_count += new_buys;
                        ExecutionEngine.PlaceStopOrder(ORDER_TYPE_BUY_STOP, new_buys * GlobalSettings.lot_size, CurrentCycle.buy_levels[0]);
                        Logger.LogInfo("Recovery [O-" + IntegerToString(CurrentCycle.oscillation_count) + "]: Placed " + IntegerToString(new_buys) + " Buys at B1.");
                    }
                }
            }
            
            if(CurrentCycle.oscillation_count > GlobalSettings.max_oscillation && CurrentCycle.oscillation_count % 5 == 0) {
                Logger.LogInfo("High Oscillation warning: " + IntegerToString(CurrentCycle.oscillation_count) + " oscillations reached.");
            }
        }
    }
};

CRecoveryEngine RecoveryEngine;
