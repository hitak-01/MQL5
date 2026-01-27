//+------------------------------------------------------------------+
//|                                                orders.mqh        |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include "core.mqh"

enum OrderSide {
   ORDER_SIDE_BUY,
   ORDER_SIDE_SELL
};

enum OrderType {
   ORDER_TYPE_MARKET,
   ORDER_TYPE_LIMIT,
   ORDER_TYPE_STOP,
   ORDER_TYPE_STOP_LIMIT
};

enum TimeInForce {
   TIF_GTC,
   TIF_IOC,
   TIF_FOK
};

class Order : public CObject {
public:
   string         id;
   string         symbol;
   OrderSide      side;
   OrderType      order_type;
   double         quantity;
   double         price;
   TimeInForce    time_in_force;
   
   ulong          ticket; 
   string         comment;
   
   Order() : id(""), symbol(""), quantity(0), price(0), ticket(0), comment("Nautilus") {}
};

/**
 * ExecutionEngine
 * Inspired by standard library CTrade but simplified for Nautilus integration.
 */
class ExecutionEngine : public CObject {
private:
   ulong             m_magic;
   MqlTradeRequest   m_request;
   MqlTradeResult    m_result;
   ulong             m_deviation;
   
public:
   ExecutionEngine() : m_magic(123456), m_deviation(10) {
      ZeroMemory(m_request);
      ZeroMemory(m_result);
   }
   
   void set_magic(ulong magic) { m_magic = magic; }
   void set_deviation(ulong dev) { m_deviation = dev; }
   
   bool submit_order(Order *order) {
      if(CheckPointer(order) == POINTER_INVALID) return false;
      
      ZeroMemory(m_request);
      ZeroMemory(m_result);
      
      m_request.symbol = order.symbol;
      m_request.magic = m_magic;
      m_request.deviation = m_deviation;
      m_request.comment = order.comment;
      
      // Determine Blocking Mode (for Backtesting we want immediate result)
      // In Live, we might want Async, but for simplest parity, we use blocking OrderSend
      
      if(order.order_type == ORDER_TYPE_MARKET) {
         return _open_market(order);
      } else if(order.order_type == ORDER_TYPE_LIMIT) {
         return _submit_limit(order);
      } else {
         PrintFormat("Order Type %d not implemented", order.order_type);
         return false;
      }
   }

private:
   bool _submit_limit(Order *order) {
      if(order.price <= 0) {
         PrintFormat("Limit Order Error: Invalid price %.5f", order.price);
         return false;
      }
      
      m_request.action = TRADE_ACTION_PENDING;
      m_request.type = (order.side == ORDER_SIDE_BUY) ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT;
      m_request.price = order.price;
      m_request.volume = order.quantity;
      m_request.type_filling = _get_filling_mode(order.symbol);
      m_request.type_time = ORDER_TIME_GTC;
      
      if(OrderSend(m_request, m_result)) {
         if(m_result.retcode == TRADE_RETCODE_DONE || m_result.retcode == TRADE_RETCODE_PLACED) {
            order.ticket = m_result.order;
            PrintFormat("Limit Order Placed: #%I64u %s %s %.2f @ %.5f", 
               m_result.order, EnumToString(order.side), order.symbol, m_result.volume, m_result.price);
            return true;
         } else {
            PrintFormat("Limit Order Error: %s RetCode=%d", order.symbol, m_result.retcode);
         }
      } else {
         PrintFormat("OrderSend Failed (Limit): %d", GetLastError());
      }
      return false;
   }
   bool _open_market(Order *order) {
      if(order.side == ORDER_SIDE_BUY) {
         m_request.action = TRADE_ACTION_DEAL;
         m_request.type = ORDER_TYPE_BUY;
         m_request.price = SymbolInfoDouble(order.symbol, SYMBOL_ASK);
      } else {
         m_request.action = TRADE_ACTION_DEAL;
         m_request.type = ORDER_TYPE_SELL;
         m_request.price = SymbolInfoDouble(order.symbol, SYMBOL_BID);
      }
      
      m_request.volume = order.quantity;
      m_request.type_filling = _get_filling_mode(order.symbol);
      
      if(OrderSend(m_request, m_result)) {
         if(m_result.retcode == TRADE_RETCODE_DONE || m_result.retcode == TRADE_RETCODE_DONE_PARTIAL) {
            order.ticket = m_result.order;
            PrintFormat("Order Executed: #%I64u %s %s %.2f @ %.5f", 
               m_result.order, EnumToString(order.side), order.symbol, m_result.volume, m_result.price);
            return true;
         } else {
            PrintFormat("Order Error: %s RetCode=%d", order.symbol, m_result.retcode);
         }
      } else {
         PrintFormat("OrderSend Failed: %d", GetLastError());
      }
      return false;
   }
   
   ENUM_ORDER_TYPE_FILLING _get_filling_mode(string symbol) {
      // Robust filling mode selection similar to CTrade
      int filling = (int)SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
      if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK) return ORDER_FILLING_FOK;
      if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) return ORDER_FILLING_IOC;
      return ORDER_FILLING_RETURN;
   }
};
