//+------------------------------------------------------------------+
//|                                                StaticCounter.mq5 |
//|                                  Copyright 2025, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
#include <Object.mqh>
class countObj{
 int count;
 public:
 void increment(){
Print("count;",count++);
 }
};
input int period;
 countObj* G_obj;
int OnInit()
  {
 G_obj=new countObj();
//--- indicator buffers mapping
   
//---
   return(INIT_SUCCEEDED);
  }
   void  staticfunction(){
 static countObj* obj=G_obj;
 
  obj.increment();
  return;
  }
//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int32_t rates_total,
                const int32_t prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int32_t &spread[])
  {
//---
staticfunction();
   
//--- return value of prev_calculated for next call
   return(rates_total);
  }
//+------------------------------------------------------------------+
