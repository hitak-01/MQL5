//+------------------------------------------------------------------+
//|                                              ProofOfTrade.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>

CTrade g_trade;

int OnInit()
{
   Print("!!! PROOF OF TRADE: INIT !!!");
   
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   PrintFormat("!!! PROOF OF TRADE: Symbol=%s, Ask=%.5f !!!", _Symbol, ask);
   
   if(ask <= 0) {
      Print("!!! PROOF OF TRADE ERROR: No price available !!!");
      return(INIT_FAILED);
   }
   
   Print("!!! PROOF OF TRADE: Attempting BUY 0.01 !!!");
   bool res = g_trade.Buy(0.01, _Symbol, ask);
   
   if(res) {
      PrintFormat("!!! PROOF OF TRADE SUCCESS: Ticket=%d, Result=%d !!!", g_trade.ResultOrder(), g_trade.ResultRetcode());
   } else {
      PrintFormat("!!! PROOF OF TRADE FAILED: Retcode=%d !!!", g_trade.ResultRetcode());
   }
   
   return(INIT_SUCCEEDED);
}

void OnTick() {}
