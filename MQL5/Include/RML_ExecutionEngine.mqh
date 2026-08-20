//+------------------------------------------------------------------+
//|                                            RML_ExecutionEngine.mqh|
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include <Trade\Trade.mqh>
#include "RML_Settings.mqh"
#include "RML_Logger.mqh"

class CExecutionEngine {
private:
    CTrade trade;

public:
    CExecutionEngine() {
        trade.SetExpertMagicNumber(InpMagicNumber);
    }
    
    void PlaceOrder(ENUM_ORDER_TYPE type, double vol, double price, double sl = 0, double tp = 0) {
        price = NormalizeDouble(price, _Digits);
        trade.OrderOpen(_Symbol, type, vol, 0, price, sl, tp, ORDER_TIME_GTC, 0, GlobalSettings.order_comment);
    }
    
    void PlaceStopOrder(ENUM_ORDER_TYPE type, double vol, double price) {
        price = NormalizeDouble(price, _Digits);
        // MT5 requires the stop price for BuyStop/SellStop
        trade.OrderOpen(_Symbol, type, vol, price, price, 0, 0, ORDER_TIME_GTC, 0, GlobalSettings.order_comment);
    }
    
    void CancelAllOrders() {
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number) {
                trade.OrderDelete(ticket);
            }
        }
    }
    
    void CancelPendingOrders(ENUM_ORDER_TYPE type) {
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number && OrderGetInteger(ORDER_TYPE) == type) {
                trade.OrderDelete(ticket);
            }
        }
    }
    
    void CloseAllPositions() {
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == GlobalSettings.magic_number) {
                trade.PositionClose(ticket);
            }
        }
    }
    
    void CancelOrdersAboveLevel(double level) {
        level = NormalizeDouble(level, _Digits);
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number) {
                double price = OrderGetDouble(ORDER_PRICE_OPEN);
                if(price > level) {
                    trade.OrderDelete(ticket);
                }
            }
        }
    }
    
    void CancelOrdersBelowLevel(double level) {
        level = NormalizeDouble(level, _Digits);
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number) {
                double price = OrderGetDouble(ORDER_PRICE_OPEN);
                if(price < level) {
                    trade.OrderDelete(ticket);
                }
            }
        }
    }
    
    void UpdateTrailingStop(double new_sl, int direction) {
        new_sl = NormalizeDouble(new_sl, _Digits);
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == GlobalSettings.magic_number) {
                double current_sl = PositionGetDouble(POSITION_SL);
                // direction == 1 (Buy): increase SL. direction == -1 (Sell): decrease SL.
                if(current_sl == 0 || (direction == 1 && new_sl > current_sl) || (direction == -1 && new_sl < current_sl)) {
                    trade.PositionModify(ticket, new_sl, 0);
                }
            }
        }
    }
};

CExecutionEngine ExecutionEngine;
