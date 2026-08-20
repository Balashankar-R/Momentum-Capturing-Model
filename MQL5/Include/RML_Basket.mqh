//+------------------------------------------------------------------+
//|                                                   RML_Basket.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_StateMachine.mqh"
#include "RML_Settings.mqh"

class CBasket {
public:
    void UpdateState() {
        int buys = 0;
        int sells = 0;
        double buy_cost = 0;
        double sell_cost = 0;
        double profit = 0;
        
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == GlobalSettings.magic_number) {
                double vol = PositionGetDouble(POSITION_VOLUME);
                double price = PositionGetDouble(POSITION_PRICE_OPEN);
                profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) + PositionGetDouble(POSITION_COMMISSION);
                
                int order_count = (int)MathRound(vol / GlobalSettings.lot_size);
                if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) {
                    buys += order_count;
                    buy_cost += price * vol;
                } else {
                    sells += order_count;
                    sell_cost += price * vol;
                }
            }
        }
        
        CurrentCycle.buy_count = buys;
        CurrentCycle.sell_count = sells;
        CurrentCycle.basket_profit = profit;
        
        // Calculate Breakeven (Volume Weighted Average Open Price)
        double raw_be = 0;
        if(buys > sells) {
            double net_vol = (buys - sells) * GlobalSettings.lot_size;
            raw_be = (buy_cost - sell_cost) / net_vol;
            // For a buy basket to be truly breakeven when closing at Bid, 
            // the Bid must be high enough to cover the commission offset.
            // We add a 20 point offset (approx $20 per lot) to ensure net profit > 0
            CurrentCycle.basket_breakeven = NormalizeDouble(raw_be + (20 * _Point), _Digits);
        } else if(sells > buys) {
            double net_vol = (sells - buys) * GlobalSettings.lot_size;
            raw_be = (sell_cost - buy_cost) / net_vol;
            // For a sell basket, Ask must be low enough. We subtract 20 points.
            CurrentCycle.basket_breakeven = NormalizeDouble(raw_be - (20 * _Point), _Digits);
        } else {
            CurrentCycle.basket_breakeven = 0; 
        }
    }
};

CBasket BasketManager;
