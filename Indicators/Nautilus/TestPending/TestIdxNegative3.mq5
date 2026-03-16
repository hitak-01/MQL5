//+------------------------------------------------------------------+
//|                                             TestIdxNegative3.mq5 |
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
   // リトライ回数を追跡するためのスタティック変数
   static int s_retry_count = 0;

   if(prev_calculated == 0)
   {
      static bool s_was_failed = false;

      // リトライ上限（1回）に達した状態でここに到達した場合（リトライ失敗）
      if(s_retry_count >= 1 && s_was_failed)
      {
         int total_b = Bars(_Symbol, _Period);
         datetime bt = iTime(_Symbol, _Period, total_b - 1);
         int bs = (bt > 0) ? iBarShift(_Symbol, _Period, bt, true) : -1;

         if(bs < 0)
         {
            string msg = StringFormat("FINAL FAILURE: After retry, iBarShift still returned %d.", bs);
            Print(msg);
            Alert(msg);
            s_was_failed = false; // アラート後はリセット
         }
         else
         {
            string msg = StringFormat("RETRY SUCCESS: iBarShift for %s returned %d.", TimeToString(bt), bs);
            Print(msg);
            Alert(msg);
            s_was_failed = false;
         }
         return(rates_total);
      }

      int total_b = Bars(_Symbol, _Period);
      if(total_b > 0)
      {
         datetime bt = iTime(_Symbol, _Period, total_b - 1);
         int bs = (bt > 0) ? iBarShift(_Symbol, _Period, bt, false) : -1;
         
         if(bs < 0)
         {
            string msg = StringFormat("FIRST FAILURE: iTime(Bars-1)=%s, returned %d. Retrying...", TimeToString(bt), bs);
            Print(msg);
            Alert(msg);
            
            s_retry_count++;
            s_was_failed = true;
            return 0; // 即リトライ
         }
         else
         {
            string msg = StringFormat("NORMAL SUCCESS: iBarShift for %s returned %d.", TimeToString(bt), bs);
            Print(msg);
            Alert(msg);
         }
      }
   }
   
   // 計算成功時またはリトライ上限到達時は通常通り全件数を返す
   return(rates_total);
}
