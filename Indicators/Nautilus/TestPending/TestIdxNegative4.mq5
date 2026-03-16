//+------------------------------------------------------------------+
//|                                             TestIdxNegative4.mq5 |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

int OnInit()
{
   return(INIT_SUCCEEDED);
}

// 古典的なやりかた（Bars関数を利用したインデックス計算）
int CustomBarShift(datetime target_time)
{
   ResetLastError();
   datetime current = TimeCurrent();
   
   // target_time から現在（current）までのバー数を取得
   int count = Bars(_Symbol, _Period, target_time, current);
   int err = _LastError;

   if(count <= 0)
   {
      PrintFormat("[CustomBarShift Debug] target=%s, current=%s, Bars() returned %d, Error=%d", 
                  TimeToString(target_time), TimeToString(current), count, err);
      return -1;
   }
   return count - 1;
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

      // リトライ判定
      if(s_retry_count >= 1 && s_was_failed)
      {
         int total_b = Bars(_Symbol, _Period);
         datetime bt = iTime(_Symbol, _Period, total_b - 1);
         PrintFormat("[Retry Logic] total_b=%d, Oldest(bt)=%s", total_b, TimeToString(bt));
         
         int bs = (bt > 0) ? CustomBarShift(bt) : -1;

         if(bs < 0)
         {
            string msg = StringFormat("CUSTOM FINAL FAILURE: After retry, CustomBarShift still returned %d.", bs);
            Print(msg);
            Alert(msg);
            s_was_failed = false; 
         }
         else
         {
            string msg = StringFormat("CUSTOM RETRY SUCCESS: CustomBarShift returned %d.", bs);
            Print(msg);
            Alert(msg);
            s_was_failed = false;
         }
         return(rates_total);
      }

      int total_b = Bars(_Symbol, _Period);
      datetime time_newest = iTime(_Symbol, _Period, 0);
      datetime time_oldest = iTime(_Symbol, _Period, total_b - 1);

      PrintFormat("[Initial Check] rates_total=%d, Bars()=%d, iTime(0)=%s, iTime(Bars-1)=%s", 
                  rates_total, total_b, TimeToString(time_newest), TimeToString(time_oldest));

      if(total_b > 0)
      {
         int bs = (time_oldest > 0) ? CustomBarShift(time_oldest) : -1;
         
         if(bs < 0)
         {
            string msg = StringFormat("CUSTOM FIRST FAILURE: CustomBarShift(time_oldest) returned %d. Retrying...", bs);
            Print(msg);
            Alert(msg);
            
            s_retry_count++;
            s_was_failed = true;
            return 0; 
         }
         else
         {
            string msg = StringFormat("CUSTOM NORMAL SUCCESS: returned %d.", bs);
            Print(msg);
            Alert(msg);
         }
      }
   }
   
   return(rates_total);
}
