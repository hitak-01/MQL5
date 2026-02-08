//+------------------------------------------------------------------+
//|                                                TestRCILogic.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

// Define a minimal RCI calculation class based on RCIRealtime.mqh
class CRCICalculator
{
private:
   int m_period;

public:
   CRCICalculator(int period) : m_period(period) {}

   double calculate(const double &prices[])
   {
      double price_ranks[];
      ArrayResize(price_ranks, m_period);
      
      for (int i = 0; i < m_period; i++)
      {
         double rank = 1.0;
         int ties = 0;
         for (int j = 0; j < m_period; j++)
         {
            if (i == j) continue;
            if (prices[i] < prices[j]) rank += 1.0;
            else if (prices[i] == prices[j]) ties++;
         }
         if (ties > 0)
            price_ranks[i] = rank + (double)ties * 0.5;
         else
            price_ranks[i] = rank;
      }

      double d2_sum = 0;
      for (int i = 0; i < m_period; i++)
      {
         double time_rank = (double)(i + 1);
         double diff = price_ranks[i] - time_rank;
         d2_sum += diff * diff;
      }

      double n = (double)m_period;
      double divisor = n * (n * n - 1.0);
      if (divisor == 0) return 0;
      
      return (1.0 - (6.0 * d2_sum) / divisor) * 100.0;
   }
};

void OnStart()
{
   Print("--- Starting RCI Logic Verification ---");
   
   CRCICalculator rci(5); // Period 5 for simplicity
   
   // Test Case 1: Perfect Uptrend
   double uptrend[] = {5.0, 4.0, 3.0, 2.0, 1.0}; // [Newest...Oldest]
   // Price Ranks: Newest(5.0)=1, ... Oldest(1.0)=5
   // Time Ranks: Newest(i=0)=1, ... Oldest(5)=5
   // D^2 = 0. RCI should be 100.
   PrintFormat("Uptrend [5,4,3,2,1]: Expected 100.0, Got %.2f", rci.calculate(uptrend));

   // Test Case 2: Perfect Downtrend
   double downtrend[] = {1.0, 2.0, 3.0, 4.0, 5.0}; // [Newest...Oldest]
   // Price Ranks: Newest(1.0)=5, ... Oldest(5.0)=1
   // Time Ranks: 1, 2, 3, 4, 5
   // Diff: (5-1)=4, (4-2)=2, (3-3)=0, (2-4)=-2, (1-5)=-4
   // Diff^2: 16, 4, 0, 4, 16. Sum = 40.
   // Divisor: 5 * (25 - 1) = 120.
   // 1 - (6 * 40 / 120) = 1 - 2 = -1. RCI should be -100.
   PrintFormat("Downtrend [1,2,3,4,5]: Expected -100.0, Got %.2f", rci.calculate(downtrend));

   // Test Case 3: Mixed with Ties
   double mixed[] = {10.0, 20.0, 10.0, 30.0, 5.0}; // [Newest...Oldest]
   // Price Values: 10, 20, 10, 30, 5
   // Order: 30(R1), 20(R2), 10(R3), 10(R4), 5(R5)
   // Ranks:
   // 30 -> 1.0
   // 20 -> 2.0
   // 10 -> (3+4)/2 = 3.5
   // 10 -> 3.5
   // 5  -> 5.0
   // Price Ranks for prices array [10, 20, 10, 30, 5]:
   // [3.5, 2.0, 3.5, 1.0, 5.0]
   // Time Ranks: [1, 2, 3, 4, 5]
   // Diff: [2.5, 0, 0.5, -3.0, 0]
   // Diff^2: [6.25, 0, 0.25, 9.0, 0]
   // Sum = 15.5
   // 1 - (6 * 15.5 / 120) = 1 - (93 / 120) = 1 - 0.775 = 0.225
   // RCI = 22.5
   PrintFormat("Mixed with Ties [10, 20, 10, 30, 5]: Expected 22.5, Got %.2f", rci.calculate(mixed));

   Print("--- Verification Complete ---");
}
