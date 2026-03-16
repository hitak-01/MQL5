//+------------------------------------------------------------------+
//|                                             TestIdxNegative2.mq5 |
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
      static ulong s_next_retry_ms = 0;
      
      ulong now_ms = GetTickCount64();
      if(now_ms < s_next_retry_ms) return 0;

      int total_b = Bars(_Symbol, _Period);
      if(total_b <= 0) return 0;

      // 1. シリーズデータとしての端点チェック (実在する 0 と total_b-1 のみ)
      int test_indices[] = {0, total_b - 1};
      for(int k = 0; k < ArraySize(test_indices); k++)
      {
         int check_idx = test_indices[k];
         datetime bt = iTime(_Symbol, _Period, check_idx);
         if(bt == 0) continue;
         
         int bs = iBarShift(_Symbol, _Period, bt, false);
         if(bs < 0)
         {
            PrintFormat("[Series Error] iTime(%d)=%s, iBarShift=%d, Bars()=%d", 
                        check_idx, TimeToString(bt), bs, total_b);
            Alert(StringFormat("Series Boundary Err! idx=%d, Retry in 10s.", bs));
            s_was_failed = true;
            s_next_retry_ms = GetTickCount64() + 10000;
            return 0;
         }
      }

      // 2. 引数配列 time[0] (最古) の直接チェック
      // ※ iTime(total_b-1) と同じ時間のはずなのに挙動が違うケースを捕まえる
      int idx0 = iBarShift(_Symbol, _Period, time[0], false);
      if(idx0 < 0)
      {
         int bar_exists = Bars(_Symbol, _Period, time[0], time[0]);
         PrintFormat("[Array Error] time[0]=%s, iBarShift=%d, Bars(time,time)=%d, rates_total=%d", 
                     TimeToString(time[0]), idx0, bar_exists, rates_total);
         
         // バーが存在するのに iBarShift が失敗している場合のみ致命的とみなす
         if(bar_exists > 0)
         {
            Alert(StringFormat("time[0] Inconsistency! idx=%d, Bars=1. Retry in 10s.", idx0));
            s_was_failed = true;
            s_next_retry_ms = GetTickCount64() + 10000;
            return 0;
         }
      }
      
      if(s_was_failed)
      {
         Alert("Checked OK: TestIdxNegative2 recovered!");
         s_was_failed = false;
      }
   }
   
   return(rates_total);
}
