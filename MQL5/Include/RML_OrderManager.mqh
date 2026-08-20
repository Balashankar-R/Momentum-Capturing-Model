//+------------------------------------------------------------------+
//|                                             RML_OrderManager.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_Settings.mqh"

class COrderManager {
public:
    int GetPendingOrdersCount() {
        int count = 0;
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number) {
                count++;
            }
        }
        return count;
    }
    
    int GetOpenPositionsCount() {
        int count = 0;
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket > 0 && PositionGetInteger(POSITION_MAGIC) == GlobalSettings.magic_number) {
                count++;
            }
        }
        return count;
    }
    
    int GetPendingOrdersCountByType(ENUM_ORDER_TYPE type) {
        int count = 0;
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket > 0 && OrderGetInteger(ORDER_MAGIC) == GlobalSettings.magic_number && OrderGetInteger(ORDER_TYPE) == type) {
                count++;
            }
        }
        return count;
    }
};

COrderManager OrderManager;
