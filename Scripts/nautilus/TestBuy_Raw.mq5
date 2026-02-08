//+------------------------------------------------------------------+
//|                                              TestBuy_Raw.mq5     |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>

void OnStart()
{
   Print("!!! RAW TEST: START !!!");
   CTrade trade;
   string symbol = "EURUSD_z";
   double price = SymbolInfoDouble(symbol, SYMBOL_ASK);
   
   PrintFormat("!!! RAW TEST: Symbol=%s, Price=%.5f, Account=%lld !!!", symbol, price, AccountInfoInteger(ACCOUNT_LOGIN));
   
   if(price <= 0) {
      Print("!!! RAW TEST FAILED: Invalid Price !!!");
      return;
   }
   
   bool res = trade.Buy(0.01, symbol, price);
   
   PrintFormat("!!! RAW TEST RESULT: %s, Retcode=%d, Ticket=%lld !!!", (res ? "TRUE" : "FALSE"), trade.ResultRetcode(), trade.ResultOrder());
   Print("!!! RAW TEST: END !!!");
}
