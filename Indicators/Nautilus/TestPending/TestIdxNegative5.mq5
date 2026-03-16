//+------------------------------------------------------------------+
//|                                             TestIdxNegative5.mq5 |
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
   static int s_retry_count = 0;
   static bool s_was_failed = false;

   if(prev_calculated == 0)
   {
      // --- 対処法 1: 同期フラグのチェック ---
      ResetLastError();
      long is_synced = 0;
      if(!SeriesInfoInteger(_Symbol, _Period, SERIES_SYNCHRONIZED, is_synced) || is_synced == 0)
      {
         PrintFormat("SYNC WAITING: Series is not synchronized yet. (is_synced=%d)", is_synced);
         s_was_failed = true;
         return 0; // 同期されるまで待機
      }

      // --- 対処法 2: CopyTime による強制ロード (最古端を狙い撃ち) ---
      int total_b = Bars(_Symbol, _Period);
      if(total_b > 0)
      {
         datetime temp[1];
         // 最古のバーを1本コピーしてみる
         if(CopyTime(_Symbol, _Period, total_b - 1, 1, temp) <= 0)
         {
            PrintFormat("COPY WAITING: CopyTime failed at index %d. Error=%d", total_b - 1, _LastError);
            s_was_failed = true;
            return 0; // ロードできるまで待機
         }
         
         datetime bt_copy = temp[0];
         // シリーズデータ(iTime)も同時に確認
         datetime bt_series = iTime(_Symbol, _Period, total_b - 1);

         PrintFormat("[Sync Status] total_b=%d, CopyTime=%s, iTime=%s", 
                     total_b, TimeToString(bt_copy), TimeToString(bt_series));

         // 1970年問題や整合性チェック
         if(bt_series <= 0 || bt_series != bt_copy)
         {
            PrintFormat("INCONSISTENCY WAITING: iTime is still 1970 or differs from CopyTime.");
            s_was_failed = true;
            return 0;
         }

         // ここまで来れば iBarShift も通るはず
         int bs = iBarShift(_Symbol, _Period, bt_series, false);
         if(bs < 0)
         {
            string msg = StringFormat("IBARSHIFT FAILURE: All sync checks passed, but iBarShift still %d.", bs);
            Print(msg);
            Alert(msg);
            s_was_failed = true;
            s_retry_count++;
            
            // リトライは1回まで（無限ループ防止）
            if(s_retry_count > 1) return(rates_total);
            return 0;
         }
         else
         {
            string status = (s_was_failed) ? "RETRY SUCCESS" : "NORMAL SUCCESS";
            string msg = StringFormat("%s: iBarShift returned %d.", status, bs);
            Print(msg);
            Alert(msg);
            s_was_failed = false;
            s_retry_count = 0;
         }
      }
   }

   return(rates_total);
}
