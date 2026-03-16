//+------------------------------------------------------------------+
//|                                             TestIdxNegative6.mq5 |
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
      int total_b = Bars(_Symbol, _Period);
      if(total_b <= 0) return 0;

      // --- 本日の主役: 理論上の最古時刻を計算 ---
      // 最新のバーの開始時刻を基準にする
      datetime newest_bar_time = iTime(_Symbol, _Period, 0); 
      if(newest_bar_time == 0) newest_bar_time = TimeCurrent();
      
      // 理論上の最古時刻 = 最新時刻 - (本数 - 1) * 周期(秒)
      datetime theoretical_oldest = newest_bar_time - (total_b - 1) * PeriodSeconds();

      // --- 各種実測値の取得 ---
      datetime array_oldest = time[0];
      datetime series_oldest = iTime(_Symbol, _Period, total_b - 1);

      PrintFormat("--- Timeline Consistency Check ---");
      PrintFormat(" Bars() total: %d", total_b);
      PrintFormat(" Newest Bar Time: %s", TimeToString(newest_bar_time));
      PrintFormat(" Theoretical Oldest: %s", TimeToString(theoretical_oldest));
      PrintFormat(" Array Oldest (time[0]): %s", TimeToString(array_oldest));
      PrintFormat(" Series Oldest (iTime): %s", TimeToString(series_oldest));
      
      // ズレの計算（秒）
      long diff_vs_array = (long)theoretical_oldest - (long)array_oldest;
      PrintFormat(" Diff (Theory vs Array): %d seconds (%d bars)", diff_vs_array, diff_vs_array / PeriodSeconds());
      
      // --- iBarShift の挙動再確認 ---
      int bs_theory = iBarShift(_Symbol, _Period, theoretical_oldest, false);
      int bs_array  = iBarShift(_Symbol, _Period, array_oldest, false);

      PrintFormat(" iBarShift(Theoretical): %d", bs_theory);
      PrintFormat(" iBarShift(Array[0]): %d", bs_array);
      PrintFormat("----------------------------------");

      // 理論値でも実測値でも iBarShift が死んでいる場合、理論値を使って無理やり計算
      if(bs_theory < 0 && bs_array < 0)
      {
         Alert("Both iBarShift failed! Theory suggests this index is the oldest.");
      }
   }

   return(rates_total);
}
