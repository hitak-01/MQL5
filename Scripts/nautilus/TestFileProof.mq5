//+------------------------------------------------------------------+
//|                                          TestFileProof.mq5       |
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
   Print("!!! TestFileProof START !!!");
   int handle = FileOpen("proof.txt", FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(handle == INVALID_HANDLE) {
      Print("!!! TestFileProof FAILED to open file !!!");
      return;
   }
   
   FileWrite(handle, "--- Trade Proof Log ---");
   FileWrite(handle, "Time: " + TimeToString(TimeLocal()));
   FileWrite(handle, "Symbol: " + _Symbol);
   
   CTrade trade;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   FileWrite(handle, "Price: " + (string)ask);
   
   bool res = trade.Buy(0.01, _Symbol, ask);
   
   FileWrite(handle, "Buy Attempt: " + (res ? "TRUE" : "FALSE"));
   FileWrite(handle, "Result Code: " + (string)trade.ResultRetcode());
   FileWrite(handle, "Result Ticket: " + (string)trade.ResultOrder());
   FileWrite(handle, "--- End Log ---");
   
   FileClose(handle);
   Print("!!! TestFileProof END !!!");
}
