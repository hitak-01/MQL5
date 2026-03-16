//+------------------------------------------------------------------+
//|                                              TestIdxNegative.mq5 |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

int OnInit()
{
   return(INIT_SUCCEEDED);
}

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
   if(prev_calculated == 0)
   {
      static bool s_was_failed = false;
      
      for(int i = 0; i < rates_total; i++)
      {
         int idx = iBarShift(_Symbol, _Period, time[i], false);
         
         if(idx < 0)
         {
            // <0になった瞬間のループ変数i、その時刻ピンポイントでのBars()、idxなどを出力する
            int time_bars = Bars(_Symbol, _Period, time[i], time[i]);
            PrintFormat("idx < 0 検出: i=%d, idx=%d, Bars(time[i],time[i])=%d, rates_total=%d, 対象時間=%s", 
                        i, idx, time_bars, rates_total, TimeToString(time[i]));
                        
            Alert(StringFormat("idx < 0 at i=%d! idx=%d, Bars=%d. Return 0.", i, idx, time_bars));
            
            s_was_failed = true;
            // 異常を検出したため、0を返して計算リセットを促す
            return 0;
         }
      }
      
      // 無事に全件パスした場合
      if(s_was_failed)
      {
         Alert("Checked OK: idx < 0 recovered!");
         s_was_failed = false;
      }
   }
   
   return(rates_total);
}
