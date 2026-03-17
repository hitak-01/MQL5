//+------------------------------------------------------------------+
//|                                     TestIsStoppedControl.mq5     |
//|                                                                  |
//| 【目的】IsStopped() が重いループ処理を安全に中断できるかテストする。  |
//|                                                                  |
//|  1. USE_IS_STOPPED = true  → インジを消すと即座に描画を中断して掃除する |
//|  2. USE_IS_STOPPED = false → インジを消そうとしても無視して描き続ける   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Test"
#property link      ""
#property version   "1.01"
#property indicator_chart_window

//--- Inputs
input int  TOTAL_OBJECTS   = 10000;  // 描画するオブジェクト数
input int  SLEEP_MS        = 50000;      // 1個ごとのウェイト(ms)を少し短く
input bool USE_IS_STOPPED  = true;   // IsStopped() をチェックするか

// オブジェクト名の接頭辞
#define OBJ_PREFIX "StopTest_Rect_"

//+------------------------------------------------------------------+
int OnInit()
{
   Print(">>> IsStopped Rectangle Test Start <<<");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   PrintFormat("OnDeinit called. Reason code: %d", reason);
   // 通常のクリーンアップ
   ObjectsDeleteAll(0, OBJ_PREFIX);
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double   &open[],
                const double   &high[],
                const double   &low[],
                const double   &close[],
                const long     &tick_volume[],
                const long     &volume[],
                const int      &spread[])
{
   if(prev_calculated > 0) return(rates_total);

   PrintFormat("Starting heavy loop: Drawing %d RECTANGLES...", TOTAL_OBJECTS);

   // 色のリスト
   color colors[] = {clrRed, clrBlue, clrGreen, clrYellow, clrOrange, clrPurple, clrAqua};

   for(int i = 0; i < TOTAL_OBJECTS; i++)
   {
      // --- IsStopped() チェック ---
      if(USE_IS_STOPPED && IsStopped())
      {
         PrintFormat("!!! IsStopped() detected at index %d. Cleaning up and exiting...", i);
         ObjectsDeleteAll(0, OBJ_PREFIX);
         ChartRedraw();
         return(0);
      }

      // 描画インデックス（バーが足りない場合はループさせる）
      int idx = i % (rates_total - 1);
      
      string name = OBJ_PREFIX + IntegerToString(i);
      
      // 四角形の座標設定
      datetime t1 = time[idx];
      double   p1 = high[idx];
      datetime t2 = time[idx+1];
      double   p2 = low[idx];

      if(ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2))
      {
         ObjectSetInteger(0, name, OBJPROP_COLOR, colors[i % 7]);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, name, OBJPROP_BACK, true);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      }

      // 処理を重く見せる
      if(SLEEP_MS > 0) Sleep(SLEEP_MS);
      
      // 定期的に再描画して増えていく様子を見せる
      if(i % 100 == 0) 
      {
         ChartRedraw();
         PrintFormat("Processing... %d/%d", i, TOTAL_OBJECTS);
      }
   }

   Print("Loop completed normally.");
   ChartRedraw();
   return(rates_total);
}
