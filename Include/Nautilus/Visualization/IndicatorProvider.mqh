//+------------------------------------------------------------------+
//|                                           IndicatorProvider.mqh  |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef INDICATOR_PROVIDER_MQH
#define INDICATOR_PROVIDER_MQH

#include "../core.mqh"
#include "../actor.mqh"

/**
 * CIndicatorDataProvider
 * Responsibility: Convert MQL5 raw arrays into Nautilus Bar objects 
 * and publish them to the MessageBus synchronously.
 */
class CIndicatorDataProvider
{
private:
   BarType           m_bt;
   string            m_topic;

public:
   CIndicatorDataProvider(string symbol, ENUM_TIMEFRAMES period)
   {
      m_bt.symbol = symbol;
      m_bt.spec.spec = EnumToString(period);
      m_topic = StringFormat("data.bars.%s.%s", symbol, m_bt.spec.spec);
   }

   /**
    * inject
    * Converts a single index from OnCalculate arrays and publishes to the Bus.
    * Due to the synchronous nature of MessageBus, any subscribers (Actors)
    * will have processed this bar before this method returns.
    */
   void inject(int i,
               const datetime &time[],
               const double &open[],
               const double &high[],
               const double &low[],
               const double &close[],
               const long &tick_volume[],
               bool historical = true)
   {
      MqlRates r;
      r.time = time[i];
      r.open = open[i];
      r.high = high[i];
      r.low = low[i];
      r.close = close[i];
      r.tick_volume = tick_volume[i];
      
      Bar b = Bar::from_rates(r, m_bt);
      
      // Synchronous publish:
      // publish -> Actor::on_message -> Actor::handle_bar -> Indicator::handle_bar
      MessageBus::GetInstance().publish(m_topic, new CBar(b), 0, "IndicatorProvider", historical);
   }
};

#endif // INDICATOR_PROVIDER_MQH
