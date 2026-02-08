//+------------------------------------------------------------------+
//|                                       TestLimitFileProof.mq5     |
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
   Print("!!! TestLimitFileProof START !!!");
   int handle = FileOpen("limit_proof.txt", FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(handle == INVALID_HANDLE) {
      Print("!!! TestLimitFileProof FAILED to open file !!!");
      return;
   }
   
   FileWrite(handle, "--- Limit Order Proof Log ---");
   FileWrite(handle, "Time: " + TimeToString(TimeLocal()));
   FileWrite(handle, "Symbol: " + _Symbol);
   
   CTrade trade;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double limit_price = ask - 500 * _Point; // 50 pips below
   
   FileWrite(handle, "Ask: " + (string)ask);
   FileWrite(handle, "Limit Price: " + (string)limit_price);
   
   bool res = trade.BuyLimit(0.01, limit_price, _Symbol);
   
   FileWrite(handle, "BuyLimit Attempt: " + (res ? "TRUE" : "FALSE"));
   FileWrite(handle, "Result Code: " + (string)trade.ResultRetcode());
   FileWrite(handle, "Result Ticket: " + (string)trade.ResultOrder());
   FileWrite(handle, "--- End Log ---");
   
   FileClose(handle);
   Print("!!! TestLimitFileProof END !!!");
}
